"""Transfer the authored Astra master tread onto its 1,015-triangle driving tyre.
Runtime packing uses stdlib only. --bake reads the master GLB and uses numpy/Pillow.
Authored 195/60 R15 tread repeats every 1/56 revolution; reuse that measured tile.
"""
from pathlib import Path
import struct, json, math, hashlib, subprocess, copy, sys
HERE = Path(__file__).resolve().parents[1]
STUDIO = HERE / 'prototypes/astra_studio'
BANK = HERE / 'assets/astra_wheel'
SOURCE = '61bdfcd068a23824c0d694180d12f1e1e19893bc26faa5737dc299c94efef1f3'
MASTER = '98375c3ab37fffa0cb99bce539d255121c6737f09a201c63bb28e609292f6bb7'
def unpack(b):
    n=struct.unpack_from('<I',b,12)[0]; return json.loads(b[20:20+n]),bytearray(b[28+n:])
def read(g,buf,i):
    a=g['accessors'][i]; v=g['bufferViews'][a['bufferView']]
    o=v.get('byteOffset',0)+a.get('byteOffset',0)
    keys={5123:'H',5125:'I',5126:'f'}; dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
    f=struct.Struct('<'+keys[a['componentType']]*dims[a['type']]); step=v.get('byteStride',f.size)
    return [f.unpack_from(buf,o+j*step) for j in range(a['count'])]
def mesh(g,node):
    return g['meshes'][next(n['mesh'] for n in g['nodes'] if n['name']==node)]
def bake():
    from PIL import Image
    import numpy as np
    from scipy.ndimage import gaussian_filter
    data=subprocess.check_output(['zstd','-dc',STUDIO/'viewer/models/Astra.glb.zst'])
    assert hashlib.sha256(data).hexdigest()==MASTER
    g,b=unpack(data); p=next(p for p in mesh(g,'Rubber195FL')['primitives'] if g['materials'][p['material']]['name']=='AstraWheelTread')
    pts=np.array(read(g,b,p['attributes']['POSITION'])); tris=np.array(read(g,b,p['indices'])).reshape(-1,3)
    assert len(tris)==8960
    # Sample radial depth along the actual angular/axial coordinates. Radius minus
    # the smooth shoulder is the tooth relief; slope of the casing is already in the mesh.
    w,h=96,256; x=(np.arange(h)+.5)/h*.2-.1
    mask=np.zeros((h,w)); a0=math.tau/56
    for ids in tris:
        pp=pts[ids]; phase=np.unwrap(np.arctan2(pp[:,1],-pp[:,2]))/a0
        for k in [-56,0,56]:
            u=phase+k
            if u.max()<0 or u.min()>1:continue
            v=(pp[:,0]+.1)/.2; r=np.hypot(pp[:,1],pp[:,2])
            y0=max(0,math.floor(min(v)*h));y1=min(h,math.ceil(max(v)*h))
            x0=max(0,math.floor(min(u)*w));x1=min(w,math.ceil(max(u)*w))
            if x0>=x1 or y0>=y1:continue
            Y,X=np.mgrid[y0:y1,x0:x1];X=(X+.5)/w;Y=(Y+.5)/h
            d=(v[1]-v[2])*(u[0]-u[2])+(u[2]-u[1])*(v[0]-v[2])
            if abs(d)<1e-12:continue
            s=((v[1]-v[2])*(X-u[2])+(u[2]-u[1])*(Y-v[2]))/d
            t=((v[2]-v[0])*(X-u[2])+(u[0]-u[2])*(Y-v[2]))/d
            raw=s*r[0]+t*r[1]+(1-s-t)*r[2]
            baseline=np.interp(np.abs(x[y0:y1]),[0,.057,.072,.080,.088,.092,.1],[.294,.293,.291,.287,.279,.270,.267])
            values=np.where((s>=-1e-5)&(t>=-1e-5)&(s+t<=1.00001),np.clip(raw-baseline[:,None],0,.009),0)
            mask[y0:y1,x0:x1]=np.maximum(mask[y0:y1,x0:x1],values)
    assert .005<mask.max()<.010 and .4<(mask>.003).mean()<.8
    field=gaussian_filter(mask,sigma=(.9,1.1),mode=('nearest','wrap'))
    tang=-(np.roll(field,-1,axis=1)-np.roll(field,1,axis=1))/(2*.300*a0/w)
    bit=-np.gradient(field,axis=0)/(.2/h)
    vec=np.stack([tang,bit,np.ones_like(tang)],axis=-1);vec/=np.linalg.norm(vec,axis=-1,keepdims=True)
    relief=np.clip(field/.005,0,1)
    shoulder=np.clip((.094-np.abs(x))/.006,0,1)[:,None]
    # Light occlusion in channels, subtly brighter tread crowns. Neutral beyond shoulder.
    srgb=np.rint(255*(1-.39*shoulder*(1-relief))).astype('uint8')
    BANK.mkdir(parents=True,exist_ok=True)
    Image.fromarray(srgb).save(BANK/'rubber-occlusion.png',optimize=True)
    Image.fromarray(np.uint8(np.clip(np.rint(127.5+127.5*vec),0,255))).save(BANK/'tread-normal.png',optimize=True)
def enhance(raw):
    assert hashlib.sha256(raw).hexdigest()==SOURCE
    g,b=unpack(raw)
    def add_view(bl):
        b.extend(b'\0'*(-len(b)%4));offset=len(b); b.extend(bl)
        item=dict(buffer=0,byteOffset=offset,byteLength=len(bl));i=len(g['bufferViews']);g['bufferViews'].append(item);return i
    def accessor(rows,kind,dim):
        fmt={5126:'f',5123:'H'}[kind]
        desc=dict(bufferView=add_view(b''.join(struct.pack('<'+fmt*dim,*r) for r in rows)),componentType=kind,count=len(rows),type={1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4'}[dim])
        i=len(g['accessors']);g['accessors'].append(desc);return i
    p,=mesh(g,'Rubber195FL')['primitives']; old=p['attributes']; pts=read(g,b,old['POSITION']);N=read(g,b,old['NORMAL']); indices=[row[0] for row in read(g,b,p['indices'])]
    assert len(indices)==3045 and set(old)=={'POSITION','NORMAL'}
    P=[]; normals=[];uv=[];tan=[];out=[]; old_to_new={}
    def proj(x,y,z):
        angle=math.atan2(y,-z); v=.5+x/.2
        # The tyre turns inward onto the bead. Move the inner sidewall into the flat,
        # neutral margin, instead of projecting an outer tread pattern onto its side.
        t=min(1.,max(0.,(math.hypot(y,z)-.262)/.018))
        return angle/math.tau,(v*t+(1-t)*(1 if x>0 else 0))
    for j in range(0,len(indices),3):
        tri=indices[j:j+3]; frac=[proj(*pts[i])[0] for i in tri]
        seam=max(frac)-min(frac)>.5
        for i,a in zip(tri,frac):
            shift=int(seam and a<0);key=(i,shift)
            if key not in old_to_new:
                old_to_new[key]=len(P);x,y,z=pts[i]; axis=N[i];P.append(pts[i]);normals.append(axis)
                u,v=proj(x,y,z);uv.append(((u+shift)*56.,v))
                rr=max(1e-9,math.hypot(y,z)); tt=[0.,-z/rr,y/rr]
                dot=sum(aa*bb for aa,bb in zip(tt,axis)); tt=[aa-dot*bb for aa,bb in zip(tt,axis)]
                ll=math.sqrt(sum(aa*aa for aa in tt)) or 1
                tan.append((*[aa/ll for aa in tt],1))
            out.append((old_to_new[key],))
    p['attributes']={'POSITION':accessor(P,5126,3),'NORMAL':accessor(normals,5126,3),'TEXCOORD_0':accessor(uv,5126,2),'TANGENT':accessor(tan,5126,4)}
    pa=g['accessors'][p['attributes']['POSITION']]; pa.update(min=list(map(min,zip(*P))),max=list(map(max,zip(*P))))
    p['indices']=accessor(out,5123,1)
    # The runtime binds Godot-imported mipmapped images. Direct GLTFDocument
    # imports have a base image only; don't ship a second copy of the textures.
    material=copy.deepcopy(g['materials'][p['material']]);material['name']='Astra 195-60R15 master tread'
    p['material']=len(g['materials']);g['materials'].append(material)
    b.extend(b'\0'*(-len(b)%4));g['buffers'][0]['byteLength']=len(b)
    j=json.dumps(g,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    return struct.pack('<4sIII4s',b'glTF',2,len(j)+len(b)+28,len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\0')+b
if __name__=='__main__':bake()
