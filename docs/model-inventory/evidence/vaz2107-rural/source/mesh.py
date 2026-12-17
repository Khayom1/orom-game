"""Core glTF triangle kit for one original automotive model (OROM)."""
from math import sqrt, sin, cos, pi, exp, copysign
from pathlib import Path
from collections import defaultdict
from hashlib import sha256
from PIL import Image,ImageDraw,ImageFont
import numpy as np, struct, json, io, math

def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def mul(a,t):return tuple(x*t for x in a)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a):
    d=dot(a,a)
    return mul(a,1/sqrt(d)) if d>1.e-22 else (0,1,0)
def pack_rgb(c):
    if isinstance(c,str):c=tuple(bytes.fromhex(c))
    return tuple(round(255*((x/255/12.92) if x<10.31 else ((x/255+.055)/1.055)**2.4)) for x in c)

def textures():
    """Independent material work; no source photographs; one neutral shared atlas."""
    A=Image.new('RGB',(512,512),(255,255,255))
    B=Image.new('RGB',(512,512),(255,185,30))
    R={}
    rng=np.random.default_rng(270111)
    for n,(key,rgb,rough,metal) in enumerate([
       ('paint',(244,240,232),151,52), ('rubber',(221,217,208),224,5),
       ('chrome',(233,233,222),103,188), ('lens',(241,241,238),103,6),
       ('trim',(231,226,216),200,22), ('cloth',(202,198,184),229,5),
       ('vinyl',(224,217,201),201,5), ('flat',(255,255,255),194,3),
       ('plate',(238,237,227),181,3), ('stitch',(255,255,255),211,0),
       ('metal',(220,215,204),179,129), ('brick',(224,222,205),198,11)
    ]):
        xx=(n%4)*128; yy=(n//4)*160
        X,Y=np.meshgrid(np.arange(128),np.arange(160))
        j=rng.normal(0,1,(160,128))
        noise=j*2.1
        if key=='paint':
            noise+=3.1*(np.cos(X*.118+.44*np.sin(Y*.092))+np.sin(Y*.063))-.024*Y
        if key in ('rubber','trim','vinyl'):
            noise+=4.*np.sin(Y*1.43+X*1.89+j*.98)+2.3*np.cos(Y*2.33-X*2.19+j)
        if key in ('chrome','metal'):
            noise+=4.5*np.sin(Y*1.12+1.7*np.sin(X*.024))+5.*np.cos(Y*.057)+j
        if key=='cloth':
            u=(1+np.sin(X*1.108+Y*.402))/2
            v=(1+np.sin(Y*1.244-X*.218))/2
            dust=np.where((X//5+Y//6)%2==0,u,v)
            noise+=dust*20-11+4.0*np.cos((X+Y)*.13)
        if key=='lens':
            noise+=9.*np.cos(X*.71)+4.5*np.cos(Y*.73)+2.7*np.sin((X+Y)*.66)
        if key in ('flat','plate','stitch'):noise*=0
        A.paste(Image.fromarray(np.uint8(np.clip(np.array(rgb)[None,None,:]+noise[:,:,None],0,255))),(xx,yy))
        RR=np.uint8(np.clip(rough+.79*noise,0,255))
        B.paste(Image.fromarray(np.stack([np.broadcast_to(255,RR.shape).astype('u1'),RR,np.broadcast_to(metal,RR.shape).astype('u1')],2)),(xx,yy))
        R[key]=((xx+6)/512,(yy+6)/512,(xx+122)/512,(yy+154)/512)
        if key=='plate':
            # Readable make-believe prop tag, not a valid person's plate number.
            # Author at physical aspect, then reparameterize its allotted atlas tile.
            tile=Image.new('RGB',(432,94),(235,233,222))
            D=ImageDraw.Draw(tile)
            D.rounded_rectangle((2,2,429,91),10,outline=(58,60,56),width=4)
            D.line((66,7,66,85),fill=(107,105,102),width=2)
            for cy,color in [(12,(149,38,41)),(21,(238,235,223)),(30,(55,97,59))]:
                D.rectangle((13,cy,52,cy+8),fill=color)
            fontpath='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
            fsmall=ImageFont.truetype(fontpath,26)
            fbig=ImageFont.truetype(fontpath,60)
            D.text((14,47),'TJ',font=fsmall,fill=(39,43,40),stroke_width=0)
            D.text((84,6),'OROM 07',font=fbig,fill=(33,36,33))
            for x0 in (8,416):
                D.ellipse((x0,45,x0+6,51),fill=(80,86,78))
            A.paste(tile.resize((116,148),Image.Resampling.LANCZOS),(xx+6,yy+6))
    return A,B,R

MATERIAL=[
 ('Paint','paint',(.457,.496,.411),.98,.92,1.),
 ('Dark polymer','trim',(.12,.123,.114),1.,1.,1.),
 ('Brushed metal','chrome',(.69,.67,.59),1.,1.,1.),
 ('Glass','flat',(.22,.304,.32),.02,.16,.19),
 ('Reflector glass','lens',(.91,.88,.81),1.,1.,1.),
 ('Amber lens','lens',(.71,.214,.038),1.,1.,1.),
 ('Ruby lens','lens',(.48,.033,.025),1.,1.,1.),
 ('Rubber','rubber',(.089,.089,.081),1.,1.,1.),
 ('Upholstery','cloth',(.36,.318,.235),1.,1.,1.),
 ('Dark vinyl','vinyl',(.175,.157,.131),1.,1.,1.),
 ('Bare steel','metal',(.52,.49,.415),1.,1.,1.),
 ('Fictional plate','plate',(1.,1.,1.),.03,.87,1.),
 ('Offwhite details','flat',(.77,.76,.70),1.,1.,1.),
 ('Onyx dials','flat',(.018,.022,.021),.58,.06,1.)
]
IDX={t[0]:i for i,t in enumerate(MATERIAL)}
class Mesh:
    def __init__(self, near=True):
        self.parts=defaultdict(lambda:[[],[],{}])
        self.near=near
        self.vertex_transform=None
        self.atlas,self.rough,self.reg= textures() if near else (None,None,{})
    def emit(self,p,mat,norms=None,uv=None,c='ffffff',rev=False):
        # Rearrangement must keep positions, tangents and texture pixel assignment coherent.
        if rev:p=list(reversed(p));norms=list(reversed(norms)) if norms else None;uv=list(reversed(uv)) if uv else None
        n0=cross(sub(p[1],p[0]),sub(p[2],p[0]))
        if dot(n0,n0)<1.e-20:return
        n=unit(n0)
        i=IDX[mat]
        V,T,lookup=self.parts[i]
        hsv=pack_rgb(c)
        idx=[]
        for j,q in enumerate(p):
            nv=norms[j] if norms else n
            # Continuous lower road-wear and contact from world height, not a painted graphic overlay.
            AO=.94+.06*max(0,min(1,q[1]*1.55))
            if mat=='Paint':
                AO*=1-max(0.,.62-q[1])*(.09+.11*(.5+.5*cos(q[2]*16.+q[0]*2.1)))
            if mat in ('Upholstery','Dark vinyl'):
                AO*=.86+.14*min(1.,max(0.,q[1])*1.44)
            rgba=bytes([min(255,max(0,round(a*AO))) for a in hsv]+[255])
            if not uv:
                if abs(n[2])>.7:U,VV=.5+q[0]*.55,1-q[1]*.61
                elif abs(n[1])>.7:U,VV=.5+q[0]*.52,.51+q[2]*.21
                else:U,VV=.52+q[2]*.19,.94-q[1]*.55
            else:U,VV=uv[j]
            if self.near:
                x0,y0,x1,y1=self.reg[MATERIAL[i][1]]
                U=x0+(x1-x0)*min(1,max(0,U));VV=y0+(y1-y0)*min(1,max(0,VV))
            else:U,VV=0,0
            if self.vertex_transform:q,nv=self.vertex_transform(q,nv)
            key=struct.pack('<6f2H',*(round(x,6)+0.0 for x in q),*(round(x,6)+0.0 for x in nv),
                round(U*65535),round(VV*65535))+rgba
            if key not in lookup:lookup[key]=len(V);V.append(key)
            idx.append(lookup[key])
        for j in range(1,len(idx)-1):T.extend([idx[0],idx[j],idx[j+1]])
    def grid(self,rows,mat,rev=False,c='ffffff'):
        # Shared, genuinely smooth curved pressed sheet normals: no per-cell hard squares.
        nr,nc=len(rows),len(rows[0])
        normals=[]
        for i,rr in enumerate(rows):
            bb=[]
            for j,q in enumerate(rr):
                A=sub(rows[min(nr-1,i+1)][j],rows[max(0,i-1)][j])
                B=sub(rr[min(nc-1,j+1)],rr[max(0,j-1)])
                n=unit(cross(A,B));bb.append(mul(n,-1) if rev else n)
            normals.append(bb)
        for i in range(nr-1):
            for j in range(nc-1):
                ii=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]
                self.emit([rows[a][b] for a,b in ii],mat,[normals[a][b] for a,b in ii],
                    [(b/(nc-1),a/(nr-1)) for a,b in ii],c=c,rev=rev)
    def box(self,x,y,z,w,h,d,mat,c='ffffff',omit='',edge=0.0):
        # Rounded offsets are authored per outer face, no tiny exploded cube bevel strips.
        x1,x2=x-w/2,x+w/2;y1,y2=y-h/2,y+h/2;z1,z2=z-d/2,z+d/2
        b1,b2,b3,b4=(x1,y1,z2),(x2,y1,z2),(x2,y1,z1),(x1,y1,z1)
        u1,u2,u3,u4=(x1,y2,z2),(x2,y2,z2),(x2,y2,z1),(x1,y2,z1)
        face={'f':[b1,b2,u2,u1],'b':[b3,b4,u4,u3],'r':[b2,b3,u3,u2],'l':[b4,b1,u1,u4],'t':[u1,u2,u3,u4],'u':[b4,b3,b2,b1]}
        for key,pp in face.items():
            if key in omit:continue
            if edge<=0:self.emit(pp,mat,c=c)
            else:
                N=unit(cross(sub(pp[1],pp[0]),sub(pp[2],pp[0])))
                a,bb,cc,dd=pp
                U=unit(sub(bb,a));W=unit(sub(dd,a))
                r=min(edge,w*.234,h*.234,d*.234)
                ring=[add(add(q,mul(U,r*si)),mul(W,r*sj)) for q,si,sj in [(a,1,1),(bb,-1,1),(cc,-1,-1),(dd,1,-1)]]
                self.emit(ring,mat,c=c)
                c0=(x,y,z)
                for k in range(4):
                    j=(k+1)%4
                    outer=[add(pp[k],mul(sub(ring[k],pp[k]),.26)),add(pp[j],mul(sub(ring[j],pp[j]),.26)),ring[j],ring[k]]
                    outer=[sub(q,mul(N,r*.51)) if a<2 else q for a,q in enumerate(outer)]
                    self.emit(outer,mat,c=c,norms=[unit(sub(outer[0],c0)),unit(sub(outer[1],c0)),N,N])
    def tube(self,pts,r,mat,c='ffffff',n=7,closed=False):
        rows=[]; normals=[]
        for j,q in enumerate(pts):
            t=unit(sub(pts[(j+1)%len(pts) if closed else min(len(pts)-1,j+1)],pts[(j-1)%len(pts) if closed else max(0,j-1)]))
            A=unit(cross(t,(0,1,0) if abs(t[1])<.96 else (0,0,1)))
            B=cross(t,A);nr=[]
            for ii in range(n):nr.append(add(mul(A,cos(ii*2*pi/n)),mul(B,sin(ii*2*pi/n))))
            rows.append([add(q,mul(a,r)) for a in nr]);normals.append(nr)
        for j in range(len(pts) if closed else len(pts)-1):
            I=(j+1)%len(pts)
            for k in range(n):
                m=(k+1)%n
                indices=[(j,k),(j,m),(I,m),(I,k)]
                self.emit([rows[a][b] for a,b in indices],mat,[normals[a][b] for a,b in indices],c=c)
    def wheel_ring(self,coords,mat,c='ffffff',n=64,radial_angle=0.0):
        rows=[]
        for j,(x,r) in enumerate(coords):
            rows.append([(x,r*cos(radial_angle+i*2*pi/n),r*sin(radial_angle+i*2*pi/n)) for i in range(n+1)])
        self.grid(rows,mat,c=c,rev=True)
    def lathe_z(self,cx,cy,coords,mat,c='ffffff',n=20):
        rows=[]
        for z,r in coords:
            rows.append([(cx+r*cos(i*2*pi/n),cy+r*sin(i*2*pi/n),z) for i in range(n+1)])
        self.grid(rows,mat,c=c)
    def finish(self,dst):
        ir=[];bw=[];acs=[];bin=bytearray(); imgs=[]; tx=[]
        def raw(b,target=None,st=None):
            bin.extend(b'\0'*((-len(bin))%4));v={'buffer':0,'byteOffset':len(bin),'byteLength':len(b)}
            if target:v['target']=target
            if st:v['byteStride']=st
            bin.extend(b);bw.append(v);return len(bw)-1
        def access(v,c,n,t,bounds=None,offset=None,norm=False):
            d=dict(bufferView=v,componentType=c,count=n,type=t)
            if norm:d['normalized']=True
            if offset:d['byteOffset']=offset
            if bounds:d['min'],d['max']=bounds
            acs.append(d);return len(acs)-1
        def jpg(img,name):
            mem=io.BytesIO();img.save(mem,format='JPEG',quality=85,subsampling=0,optimize=True)
            imgs.append(dict(bufferView=raw(mem.getvalue()),mimeType='image/jpeg',name=name))
            tx.append(dict(source=len(imgs)-1,sampler=0))
        if self.near:
            jpg(self.atlas,"Original compact VAZ texture atlas")
            jpg(self.rough,"Original roughness and metal")
        mat=[]
        for k,(V,T,lookup) in sorted(self.parts.items()):
            if not T:continue
            d,n,R,M,L,A=MATERIAL[k]
            pbr=dict(baseColorFactor=(*R,A),metallicFactor=M,roughnessFactor=L)
            if self.near and d!='Glass':
                pbr['baseColorTexture']={'index':0};pbr['metallicRoughnessTexture']={'index':1}
            elif not self.near and d!='Glass':
                pbr['metallicFactor']=.11;pbr['roughnessFactor']=.61
            K=dict(name=d,doubleSided=d in ('Glass','Paint','Dark polymer','Bare steel','Brushed metal','Rubber','Fictional plate'),pbrMetallicRoughness=pbr)
            if A<1:K['alphaMode']='BLEND'
            if d=='Paint' and self.near:K['extensions']={'KHR_materials_clearcoat':{'clearcoatFactor':.30,'clearcoatRoughnessFactor':.29}}
            mid=len(mat);mat.append(K)
            z=b''.join(V)
            vv=raw(z,34962,32)
            xyz=np.ndarray((len(V),3),dtype='<f4',buffer=z,strides=(32,4))
            a=dict(POSITION=access(vv,5126,len(V),'VEC3',(xyz.min(0).tolist(),xyz.max(0).tolist())),
                    NORMAL=access(vv,5126,len(V),'VEC3',offset=12),
                    COLOR_0=access(vv,5121,len(V),'VEC4',offset=28,norm=True))
            if self.near and d!='Glass':a['TEXCOORD_0']=access(vv,5123,len(V),'VEC2',offset=24,norm=True)
            assert max(T)<65536
            ix=access(raw(np.asarray(T,dtype='<u2').tobytes(),34963),5123,len(T),'SCALAR')
            ir.append(dict(attributes=a,indices=ix,material=mid,mode=4))
        name=Path(dst).stem
        j=dict(asset=dict(version='2.0',generator='OROM original VAZ-2107 native hand-shaped profile'),scene=0,scenes=[{'nodes':[0]}],
          nodes=[{'name':name,'mesh':0}],meshes=[{'name':name,'primitives':ir}],materials=mat,accessors=acs,bufferViews=bw)
        if any('extensions' in x for x in mat):j['extensionsUsed']=['KHR_materials_clearcoat']
        if imgs:j.update(images=imgs,textures=tx,samplers=[dict(magFilter=9729,minFilter=9987,wrapS=33071,wrapT=33071)])
        bin.extend(b'\0'*((-len(bin))%4));j['buffers']=[dict(byteLength=len(bin))]
        doc=json.dumps(j,separators=(',',':')).encode();doc+=b' '*((-len(doc))%4)
        data=struct.pack('<4s4I',b'glTF',2,28+len(doc)+len(bin),len(doc),0x4e4f534a)+doc+struct.pack('<2I',len(bin),0x004e4942)+bin
        Path(dst).write_bytes(data)
        return dict(bytes=len(data),sha256=sha256(data).hexdigest(),triangles=sum(len(v[1])//3 for v in self.parts.values()),surfaces=len(mat))
