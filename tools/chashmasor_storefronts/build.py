"""Original dual walk-in shop shells, OROM, Y-up +Z front. Rebuild with Python 3, Pillow, NumPy and DejaVu fonts."""
from pathlib import Path
from math import *
from collections import defaultdict
from functools import lru_cache
import json, io, random, struct, sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from hashlib import sha256
D=Path(__file__).resolve().parent
OUT=D/'assets'/'storefronts'
OUT.mkdir(exist_ok=True,parents=True)
def rgb(c):
    return tuple(bytes.fromhex(c)) if isinstance(c,str) else tuple(c)
def linear(c):
    return tuple(round(255*((v/255/12.92) if v<10.31 else ((v/255+.055)/1.055)**2.4)) for v in rgb(c))
@lru_cache(maxsize=60)
def font(size,serif=False):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVu'+('Serif' if serif else 'Sans')+'-Bold.ttf',size)
def text(d,xy,w,h,s,col,serif=False,shadow=False):
    f=font(h,serif)
    b=d.textbbox((0,0),s,font=f)
    f=font(int(h*min(w/(b[2]-b[0]),h/(b[3]-b[1]))),serif)
    b=d.textbbox((0,0),s,font=f); x=round(xy[0]-(b[2]+b[0])*.5); y=round(xy[1]-(b[1]+b[3])*.5)
    if shadow:d.text((x+2,y+3),s,font=f,fill=rgb('241e1c'))
    d.text((x,y),s,font=f,fill=rgb(col))
def stroke(d,x0,y0,x1,y1,color,w=1): d.line((x0,y0,x1,y1),fill=rgb(color),width=w)
def deco(d,x,y,s,c,med):
    c=rgb(c)
    if med:
        d.polygon([(x-s*.32,y+s*.12),(x+s*.24,y-s*.6),(x+s*.68,y-s*.64),(x+s*.62,y-s*.03),(x+s*.32,y+s*.29),(x,y+s*.36)],fill=c)
        stroke(d,x-s*.45,y+s*.59,x+s*.34,y-s*.21,'256055',int(.093*s))
        stroke(d,x-s*.55,y+s*.69,x+.08*s,y+.03*s,c,int(.11*s))
        d.polygon([(x-.5*s,y+.08*s),(x-.75*s,y-.26*s),(x-.78*s,y-.57*s),(x-.31*s,y-.49*s),(x-.08*s,y-.25*s)],fill=c)
    else:
        for dx in [-.45,0,.45]:
            for i in range(3):
                for side in [-1,1]:
                    a=x+dx*s*.85; b=y+i*s*.28-.31*s+abs(dx)*.41*s
                    d.polygon([(a,b),(a+side*s*.18,b-s*.13),(a+side*s*.16,b-s*.32),(a+side*s*.033,b-s*.21)],fill=c)
            stroke(d,x+dx*s*.85,y+.12*s,x+.68*dx*s,y+.69*s,c,int(.044*s))
def atlas(med):
    global regions
    rng=np.random.default_rng(52720+med); R=random.Random(13+med)
    A=Image.new('RGB',(1024,1024),(243,243,243)); regions={}
    def put(key,im,x,y,pad=3):
        w,h=im.size; A.paste(im,(x,y))
        regions[key]=((x+pad)/1024,(y+pad)/1024,(x+w-pad)/1024,(y+h-pad)/1024)
    def n(w,h,a,b):
        return np.asarray(Image.fromarray(rng.normal(size=(b,a)).astype('f')).resize((w,h),Image.Resampling.BICUBIC))
    def noise(w,h):
        return 3*n(w,h,5,5)+3*n(w,h,18,20)+2*n(w,h,52,41)+4*n(w,h,w,h)
    def blend(I,s,shade=1):
        a=np.asarray(I,dtype='f')+s[:,:,None]*shade
        return Image.fromarray(np.uint8(np.clip(a,0,255)))
    def flat(w,h,c,s=1):return blend(Image.new('RGB',(w,h),rgb(c)),noise(w,h),s)
    mark='235d56' if med else '62301c'; gild='d0f2dc' if med else 'ffce78'; white='fbfcf4' if med else 'ffecb8'
    title='ДОРУХОНА' if med else 'МАҒОЗА'
    im=flat(1024,184,mark,.65); d=ImageDraw.Draw(im)
    for k,cl in [(4,gild),(9,mark),(12,gild)]: d.rounded_rectangle((k,k,1023-k,183-k),radius=4,outline=rgb(cl),width=2 if k==12 else 3)
    for i in (83,941):
        if med:
            d.ellipse((i-48,43,i+48,139),fill=rgb('f5ffed')); deco(d,i,91,48,'247764',True)
        else:
            deco(d,i,93,70,gild,False)
            for dx in [-58,58]:d.polygon([(i+dx,86),(i+dx+4,92),(i+dx,98),(i+dx-4,92)],fill=rgb(gild))
    text(d,(512,91),693,102,title,white,not med,True)
    put('title',im,0,0,4)
    im=flat(512,112,'e6f1e6' if med else '864529',.55); d=ImageDraw.Draw(im)
    text(d,(256,54),440,62,'ДОРУҲО' if med else 'ХӮРОКВОРӢ',mark if med else 'fff1cf',False)
    put('back',im,0,184)
    im=flat(256,112,mark,.48); d=ImageDraw.Draw(im)
    text(d,(128,55),207,50,'ХАЗИНА',white)
    put('till',im,512,184)
    im=flat(256,112,'f8f4e5',.34); d=ImageDraw.Draw(im)
    text(d,(128,35),207,28,'ҲАР РӮЗ',mark)
    text(d,(128,79),212,32,'08:00 – 20:00',mark)
    put('hours',im,768,184)
    im=flat(256,256,'e7e4d7',1.3)
    a=np.arange(256); s= -26*np.exp(-a[:,None]/12.)-14*np.exp(-(255-a[:,None])/8.)-13*np.exp(-a[None,:]/15.)-12*np.exp(-(255-a[None,:])/9.)+n(256,256,48,5)*3
    put('plaster',blend(im,s),0,296)
    im=flat(256,256,'deb381',.9); d=ImageDraw.Draw(im)
    for i in range(5):
        y=i*52; stroke(d,0,y,255,y,'704624',3);stroke(d,0,y+2,255,y+2,'ffe5b8')
    a=n(256,256,5,64); s=10*a+6*n(256,256,10,103)+6*np.sin(np.arange(256)[:,None]+a*.43+n(256,256,3,2))
    put('wood',blend(im,s),256,296)
    im=flat(256,256,'a69f91',1.1); d=ImageDraw.Draw(im)
    for j in range(7):
        yy=j*40
        for i in range(-1,4):
            x0=i*94+(j%2)*47; c=R.randrange(174,217)
            d.rectangle((x0,yy,x0+91,yy+37),fill=(c+6,c,c-12))
            stroke(d,x0+1,yy+1,x0+91,yy+1,(c+25,c+19,c+12),2)
            stroke(d,x0+1,yy+35,x0+91,yy+35,(c-14,c-17,c-24),2)
    put('stone',blend(im,noise(256,256)+n(256,256,54,79)*4),512,296)
    im=flat(256,256,'beb8a6',.85); d=ImageDraw.Draw(im)
    for j in range(4):
        for i in range(4):
            c=R.randrange(194,223)
            d.rectangle((i*64+1,j*64+1,i*64+62,j*64+62),fill=(c+5,c+1,c-4))
            for x in [i*64+7,i*64+56]:
                for y in [j*64+7,j*64+56]: d.polygon([(x,y-2),(x+2,y),(x,y+2),(x-2,y)],fill=rgb('bcae96'))
    put('tile',blend(im,noise(256,256),.6),768,296,1)
    # Sets of illustrated packaging for the back wall and side cabinets.
    pal=['b95543','11658c','518856','d68835','157d84','9f355b','6974a3','e5ae32','638f94','bc5757']
    for k in range(4):
        im=flat(256,160,'64625b' if med else '492e24',1.3); d=ImageDraw.Draw(im)
        x=3
        while x<238:
            w=R.randint(21,40) if med else R.randint(27,46); h=R.randint(87,141)
            tint=R.choice(pal)
            for j in range(R.randint(1,3)):
                if x>236:break
                x2=min(253,x+w-3); y=155-h+R.randint(-3,2)
                base='f5f5ee' if med else tint
                d.rounded_rectangle((x,y,x2,155),radius=2,fill=rgb(base))
                if med:
                    d.rectangle((x,y+8,x2,y+28),fill=rgb(tint)); d.rectangle((x,y+52,x2,y+58),fill=rgb(tint))
                    for yy in [35,41,47,66,72]:stroke(d,x+4,y+yy,x2-4,y+yy,'7b8c88',2)
                    if h>104: d.ellipse((x+4,y+80,x2-4,y+96),fill=rgb(tint))
                else:
                    d.rectangle((x+1,y+2,x2-1,y+8),fill=rgb('f9d592'))
                    d.ellipse((x+3,y+20,x2-3,y+62),fill=rgb('ffd877'))
                    for yy in [27,32,37,67]:stroke(d,x+5,y+yy,x2-5,y+yy,'faf1c9',2)
                    d.rounded_rectangle((x+5,126,x2-5,148),radius=3,fill=rgb('b16436'))
                stroke(d,x+1,y+3,x+1,153,'d4d7ca' if med else 'ffedbb',1)
                stroke(d,x,152,x2,152,'929f99' if med else 'd0b88e',2)
                x+=w
        put('goods'+str(k),blend(im,noise(256,160),.4),256*k,552)
    im=flat(512,200,'607776' if med else 'ce9b6b',.65); d=ImageDraw.Draw(im)
    for i in range(16):
        x=i*32
        d.rectangle((x,0,x+31,199),fill=rgb(('256759' if med else '913f2b') if i%2 else 'f8e5bc'))
        stroke(d,x,0,x,199,'b99569',1)
    put('awn',blend(im,noise(512,200),1.06),0,712)
    im=flat(256,200,'738c8e' if med else 'a98373',.96); d=ImageDraw.Draw(im)
    if med:
        for x in range(0,256,23):
            stroke(d,x,0,x,200,'58655d',2);stroke(d,x+3,0,x+3,200,'afc3c1',1)
    else:
        for x in range(0,256,4):
            stroke(d,x,0,x,200,R.choice(['a47c6c','95746a','ae806f']),1)
    put('metal',im,512,712)
    im=flat(256,200,'0b6963' if med else '88422d',.75); d=ImageDraw.Draw(im)
    for j in range(4):
        for i in range(5):
            x=i*60+(j%2)*30; y=j*56+13
            for a,b in [(28,gild),(25,mark),(15,gild),(10,mark)]:
                d.polygon([(x,y-a),(x+a,y),(x,y+a),(x-a,y)],fill=rgb(b))
    put('trim',im,768,712)
    im=flat(512,112,'e7e2ce' if med else 'ffe7b6',.45);d=ImageDraw.Draw(im)
    text(d,(256,55),452,56,'БЕҲДОШТ' if med else 'НОНИ ТАРУ ТОЗА',mark)
    put('side',im,0,912)
    im=flat(256,112,mark,.3); d=ImageDraw.Draw(im)
    text(d,(128,57),221,53,'КУШОДА',white)
    put('open',im,512,912)
    im=Image.new('RGB',(256,112),(255,255,255));put('solid',im,768,912,32)
    return A
def sub(a,b):return (a[0]-b[0],a[1]-b[1],a[2]-b[2])
def add(a,b):return (a[0]+b[0],a[1]+b[1],a[2]+b[2])
def mul(v,k):return (v[0]*k,v[1]*k,v[2]*k)
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def norm(v):return mul(v,1/sqrt(sum(x*x for x in v)))
def q(pt,c='ffffff',tex='solid',uv=None,glass=False,shade=True):
    V,I,M=parts[glass]
    u0,v0,u1,v1=regions[tex]
    if uv is None:uv=[(0,1),(1,1),(1,0),(0,0)] if len(pt)==4 else [(0,1),(1,1),(.5,0)]
    n=norm(cross(sub(pt[1],pt[0]),sub(pt[2],pt[0])))
    idx=[]
    cs=linear(c)
    for p,(u,v) in zip(pt,uv):
        # Contact darkening, slight soffit occlusion and local corner wear.
        ao=1.
        if shade:
            x,y,z=p
            ao*=.73+.27*min(1,max(0,y)*3.3)
            if abs(x)<3.89 and abs(z)<2.72 and y<3.28:
                ao*=1-.22*max(0.,1-min(3.86-abs(x),2.74-abs(z))/.45)
                ao*=1-.12*max(0,min(1,(y-2.81)*2.4))
            if n[1]<-.6:ao*=.80
            if tex=='tile':
                def footprint(d):return exp(-max(0,d)*4.6)
                ax=abs(x)
                f=max(.55*footprint(max(2.91-ax,abs(z+.12)-1.99)),.58*footprint(max(ax-2.14,abs(z+1.225)-.417)),.52*footprint(max(abs(ax-2.451)-1.243,abs(z-2.349)-.548)),.55*footprint(max(abs(ax-3.46)-.24,abs(z-3.17)-.18)))
                ao=(1-f)*(.998 if z>2.58 else .88)
            if tex.startswith('goods'):
                ao*=.69 if v>.5 else .94
            if y<.16 and n[1]<.01:ao*=.81
            if 2.54<z<2.99 and 2.28<y<2.61 and tex not in ('title','hours','open'):
                ao*=.77
            if 2.708<y<3.50 and 2.8<z<3.05 and tex!='title':
                ao*=.82
            if tex=='plaster' and .11<y<3.01:
                ao*=.91 if abs(x)>3.8 else 1

        color=[max(0,min(255,round(t*ao))) for t in cs]
        key=struct.pack('<6f2H4B',*p,*n,round((u0+(u1-u0)*u)*65535),round((v0+(v1-v0)*v)*65535),*color,255)
        if key not in M: M[key]=len(V);V.append(key)
        idx.append(M[key])
    I.extend(idx[:3])
    if len(pt)==4:I.extend((idx[0],idx[2],idx[3]))
def box(x,y,z,w,h,d,c='ffffff',tex='solid',faces='fbrltu',shade=True):
    x1=x-w*.5;x2=x+w*.5;y1=y-h*.5;y2=y+h*.5;z1=z-d*.5;z2=z+d*.5
    b1,b2,b3,b4=(x1,y1,z2),(x2,y1,z2),(x2,y1,z1),(x1,y1,z1)
    u1,u2,u3,u4=(x1,y2,z2),(x2,y2,z2),(x2,y2,z1),(x1,y2,z1)
    def side(ch,pp):
        if ch in faces:q(pp,c,tex,shade=shade)
    side('f',[b1,b2,u2,u1]);side('b',[b3,b4,u4,u3])
    side('r',[b2,b3,u3,u2]);side('l',[b4,b1,u1,u4])
    side('t',[u1,u2,u3,u4]);side('u',[b4,b3,b2,b1])
def front(x,y,z,w,h,tex,c='ffffff',glass=False):
    q([(x-w/2,y-h/2,z),(x+w/2,y-h/2,z),(x+w/2,y+h/2,z),(x-w/2,y+h/2,z)],c,tex,glass=glass)
def panel(x,y,z,w,h,tex,trim,depth=.04):
    box(x,y,z-depth*.5,w+.046,h+.046,depth,trim,faces='brltu')
    front(x,y,z+.0003,w+.046,h+.046,tex)
def rod(a,b,r,c,n=7,r2=None,cover=True):
    t=norm(sub(b,a)); f=norm(cross(t,(0,1,0) if abs(t[1])<.93 else (1,0,0))); g=cross(t,f)
    P=[add(mul(f,cos(tau*i/n)),mul(g,sin(tau*i/n))) for i in range(n)]
    A=[add(a,mul(k,r)) for k in P]; B=[add(b,mul(k,r if r2==None else r2)) for k in P]
    for j in range(n):
        i=j-1;q([A[i],A[j],B[j],B[i]],c)
        if cover:
            q([B[i],B[j],b],c);q([A[j],A[i],a],c)
def oval(p,scale,c,N=7):
    x,y,z=p; a,b,d=scale
    def ring(yy): return [(x+a*cos(tau*i/N)*sqrt(1-yy*yy),y+yy*b,z+d*sin(tau*i/N)*sqrt(1-yy*yy)) for i in range(N)]
    lo=ring(-.48);hi=ring(.52)
    for j in range(N):
        i=j-1
        q([lo[j],lo[i],hi[i],hi[j]],c)
        q([hi[j],hi[i],(x,y+b,z)],c)
        q([lo[i],lo[j],(x,y-b,z)],c)
def glb(A,kind,near):
    buffer=bytearray(); views=[]; access=[]; prim=[]
    def raw(dat,**kwargs):
        offset=len(buffer); buffer.extend(dat);buffer.extend(b'\0'*((-len(buffer))%4))
        views.append(dict(buffer=0,byteOffset=offset,byteLength=len(dat),**kwargs));return len(views)-1
    def acc(view,offset,count,component,typ,**kw):
        access.append(dict(bufferView=view,byteOffset=offset,count=count,componentType=component,type=typ,**kw));return len(access)-1
    im=io.BytesIO()
    if not near:A=A.resize((512,512),Image.Resampling.LANCZOS)
    A.save(im,format='JPEG',quality=85 if near else 79,subsampling=0,optimize=True)
    tview=raw(im.getvalue())
    mats=[dict(name='Local craft and joinery',pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=.02,roughnessFactor=.78))]
    for k,(V,I,M) in enumerate(parts):
        if not V:continue
        assert len(V)<65536
        if k:
            mats.append(dict(name='Smoky blue window',doubleSided=True,alphaMode='BLEND',pbrMetallicRoughness=dict(baseColorFactor=[.145,.275,.315,.20],baseColorTexture=dict(index=0),metallicFactor=.11,roughnessFactor=.14)))
        data=b''.join(V); b=raw(data,target=34962,byteStride=32); n=len(V)
        pos=np.ndarray(shape=(n,3),dtype='<f4',buffer=data,strides=(32,4))
        attrib=dict(POSITION=acc(b,0,n,5126,'VEC3',min=pos.min(0).tolist(),max=pos.max(0).tolist()),NORMAL=acc(b,12,n,5126,'VEC3'),TEXCOORD_0=acc(b,24,n,5123,'VEC2',normalized=True),COLOR_0=acc(b,28,n,5121,'VEC4',normalized=True))
        ib=raw(np.array(I,dtype='<u2').tobytes(),target=34963)
        prim.append(dict(attributes=attrib,indices=acc(ib,0,len(I),5123,'SCALAR'),material=k))
    js=dict(asset=dict(version='2.0',generator='OROM / Chashmasor / shop atlas mesh 1.0'),scenes=[dict(nodes=[0])],scene=0,nodes=[dict(mesh=0,name=kind.capitalize()+'Storefront')],meshes=[dict(primitives=prim,name=kind.capitalize()+'Mesh')],materials=mats,images=[dict(bufferView=tview,mimeType='image/jpeg')],textures=[dict(source=0,sampler=0)],samplers=[dict(wrapS=33071,wrapT=33071,magFilter=9729,minFilter=9987)],buffers=[dict(byteLength=len(buffer))],bufferViews=views,accessors=access)
    j=json.dumps(js,separators=(',',':'),ensure_ascii=True).encode(); j+=b' '*((-len(j))%4)
    out=struct.pack('<4sIII4s',b'glTF',2,28+len(j)+len(buffer),len(j),b'JSON')+j+struct.pack('<I4s',len(buffer),b'BIN\0')+buffer
    name=kind+('_near' if near else '_far')+'.glb';(OUT/name).write_bytes(out)
    return dict(file=name,sha256=sha256(out).hexdigest(),bytes=len(out),vertices=sum(len(p[0]) for p in parts),triangles=sum(len(p[1])//3 for p in parts),surfaces=len(prim))
def shell(med,near):
    R=random.Random(7842+med)
    chalk='f9f8ed' if med else 'ffefc7'; trim='1c5b54' if med else '523424'
    trim2='659e8f' if med else '9a5831'; metal='476666' if med else '52352a'; gold='d1e6d9' if med else 'edb873'
    fascia='286e63' if med else '65301c'; ivory='fffbec'; blue='485b5c'; ac='dbe5e2' if med else 'b9783d'
    # A fully cut entrance, eye-level windows and perpendicular bands. No decal pasted across a solid door.
    box(0,-.044,0,8.50,.12,7.,'b8b0a1','stone','fbrl',False)
    for i in range(4 if near else 1):
        for j in range(3 if near else 1):
            w=8.5/(4 if near else 1); h=7./(3 if near else 1)
            a=-4.25+w*i; b=-3.5+h*j
            # Smooth contact falloff is baked to the tiled floor, not a transparent plane.
            n=5 if near else 1
            for k in range(n):
                for l in range(n):
                    coords=[(k/n,(l+1)/n),((k+1)/n,(l+1)/n),((k+1)/n,l/n),(k/n,l/n)]
                    q([(a+u*w,.016,b+v*h) for u,v in coords],'f7f8f5' if med else 'ede4d6','tile',uv=coords,shade=near)

    box(0,1.70,-2.75,8,3.4,.2,chalk,'plaster','fb')
    box(0,.35,-2.86,8.02,.67,.04,'dfdfd1','stone','brl')
    box(0,3.31,0,8,.22,5.7,ivory,'plaster','fbrlu')
    box(0,2.90,2.75,8,1.,.2,chalk,'plaster','fbu')
    for s in [-1,1]:
        x=s*2.5
        box(s*3.9,1.7,0,.20,3.4,5.3,chalk,'plaster','rl')
        box(s*3.997,.34,0,.055,.67,5.71,'dedacf','stone','rl')
        box(x,.35,2.75,3,.70,.20,'eddfcd','stone','fbtu')
        box(x,2.43,2.75,3,.19,.2,chalk,'plaster','fbu')
        box(s*3.791,1.54,2.75,.418,1.72,.2,chalk,'plaster','fbrl')
        box(s*1.146,1.54,2.75,.292,1.72,.2,trim,'plaster','fbrl')
        xx=s*2.435
        if near:
            front(xx,1.522,2.764,2.292,1.662,'solid',glass=True)
            for f in [-1,1]:
                zz=2.762+f*.038
                for m in (-1.,0,1.):
                    box(xx+1.13*m,1.524,zz,.048,1.68,.054,trim,faces='fbrl')
                box(xx,2.092,zz,2.28,.043,.062,trim,faces='fbtu')
            for off in [-.982,.982]:
                box(xx+off,1.121,2.171,.044,.91,.042,trim)
            box(xx,1.318,2.24,2.049,.051,.33,trim2,faces="frltub")
            for i in range(3):
                if i==1 and s>0 and not med: continue
                xgood=xx+(i-1)*.662;gh=.337+.046*((i+s+2*med)%3)
                box(xgood,1.345+gh/2,2.24,.602,gh,.25,trim2,'wood',faces='brlt')
                front(xgood,1.345+gh/2,2.366,.60,gh,'goods'+str((i+med+int(s))%4))
        else:
            front(xx,1.524,2.782,2.29,1.662,'solid','435758' if med else '514038')
            box(xx,1.522,2.803,.055,1.70,.05,trim,faces='f')
            front(xx,1.3,2.798,2.17,.57,'goods1','b4bdad')
        box(xx,.687,2.777,2.44,.092,.342,'d9d5bf','stone','fbrlt')
        for h in (.764,2.342):
            box(xx,h,2.80,2.33,.085,.153,trim,faces='fbtu')
        if near:
            for m in [-1,1]:
                box(xx+1.16*m,1.566,2.838,.083,1.635,.13,trim,faces='fbrl')
                box(xx+1.16*m,1.561,2.908,.017,1.601,.014,gold,faces='f')
            for h in [.291,.338]:
                box(xx,h,2.873,2.38,.011,.052,trim2,faces='ft')
            box(s*1.038,1.214,2.763,.076,2.414,.24,trim)
            box(s*1.064,1.204,2.896,.026,2.39,.04,gold,faces='frl')
            # Sliding leaves secured in their pockets against the side display.
            box(s*1.535,.164,2.615,1.005,.22,.062,trim)
            box(s*1.535,2.325,2.615,1.005,.09,.062,trim)
            for m in [-1,1]:box(s*1.535+m*.48,1.21,2.615,.034,2.29,.048,trim)
            box(s*1.107,1.20,2.924,.034,.43,.034,gold)
            for h in [1.02,1.38]:box(s*1.107,h,2.894,.034,.034,.08,gold)
            if med:
                panel(s*1.69,1.868 if s<0 else 1.631,2.896,.449,.193,'hours' if s<0 else 'open',trim,.037)
            else:
                panel(s*1.728,1.842,2.897,.53,.221,'hours' if s>0 else 'open',trim,.037)
                for off in [-.162,.162]:
                    rod((s*1.728+off,1.96,2.896),(s*1.728,2.082,2.839),.005,metal,4,cover=False)

            box(s*3.82,1.482,2.86,.272,2.951,.096,trim2 if not med else 'cadbce','wood' if not med else 'plaster')
            box(s*3.82,1.50,2.914,.16,2.82,.032,trim)
            box(s*3.82,1.50,2.933,.025,2.792,.008,gold)
            for hh in [.115,.683,2.412,2.537]:
                box(s*3.82,hh,2.906,.318,.066,.145,gold)
            for h in [.72,2.45,3.265]:
                box(s*4.008,h,0,.064,.065,5.7,trim2 if h!=3.265 else trim)
            for z in (-2.61,-1.35,0,1.35,2.61):
                box(s*4.008,1.577,z,.032,1.66,.044,'c9bfa9')
            for h in [1.25,1.84]:
                box(s*4.012,h,0,.028,.028,5.22,'c1baa5')
            # Rear rainwater pipe, clips, elbow and side louvres.
            rod((s*3.73,.14,-2.935),(s*3.73,3.39,-2.935),.055,metal,8)
            for y in (.35,1.71,3.1):box(s*3.73,y,-2.94,.17,.055,.12,'8d887a')
            box(s*3.73,.176,-3.035,.13,.11,.23,metal)
            box(s*4.035,2.829,-.77,.085,.57,1.26,trim)
            for i in range(7):box(s*4.089,2.601+i*.069,-.77,.07,.032,1.18,'abb6a6' if med else 'b29270')
            for z in [-1.93,1.91]:
                box(s*4.047,2.62,z,.10,.232,.145,metal)
                box(s*4.09,2.60,z,.093,.138,.167,'feebbe')
        else:box(s*3.82,1.5,2.884,.21,2.95,.11,trim,faces='frl')
    box(0,2.447,2.777,2.19,.09,.212,trim)
    if near:
        box(0,.023,2.704,1.987,.014,.234,metal,faces='ftb')
        for i in range(5):box(0,.031,2.62+.042*i,1.96,.004,.011,'ae9981',faces='t')
        box(0,.023,2.078,1.79,.008,.69,'67594c','trim','t')
    else:
        front(0,1.2,2.655,2,2.4,'solid','302d29');front(0,1.48,2.667,1.93,.94,'goods0','909184')
    # Over-door nameboard, dimensional edge, original heraldic motifs.
    box(0,3.073,2.906,7.82,.733,.14,fascia,faces='fbrlt')
    box(0,3.091,3.012,4.351,.776,.162,gold)
    panel(0,3.093,3.126,4.24,.706,'title',trim,.042)
    if near:
        for s in [-1,1]:
            for j in range(7):
                box(s*(2.317+j*.213),3.104,2.997,.047,.579,.052,trim2)
            for h in [2.79,3.385]:
                box(s*3.047,h,2.994,1.66,.024,.046,gold)
    if med:
        # Stepped enamel fascia and shadow gap over a pale green parapet.
        box(0,3.434,0,8.19,.252,5.922,'dde3d8','plaster','fbrltu')
        box(0,3.583,0,8.28,.13,6.04,trim)
        box(0,3.650,0,8.22,.03,5.981,'9bb2a2','metal','t')
        box(0,2.658,3.139,7.86,.132,.642,'e3f2e8')
        box(0,2.74,3.133,7.88,.074,.666,'1a6558')
        if near:
            for x in [-3.45,-1.67,0.,1.67,3.45]:
                box(x,2.582,3.165,.51,.025,.16,'fefff2')
            for j in range(3):
                box(-1.986+j*1.762,3.678,.215,1.696,.062,2.537,'92a19a','metal')
            for s in [-1,1]:
                box(s*3.13,3.096,3.044,.453,.466,.058,trim)
                box(s*3.13,3.096,3.081,.135,.354,.047,'b5e6c2')
                box(s*3.13,3.096,3.083,.354,.135,.051,'b5e6c2')
    else:
        # Four proper hippeds, none of the end triangles extend past the lot.
        box(0,3.423,0,8.556,.175,6.26,trim,'wood','fbrltu')
        box(0,3.548,0,8.64,.084,6.30,'884735')
        a=(-4.32,3.59,3.15); b=(4.32,3.59,3.15); c=(4.32,3.59,-3.15); d=(-4.32,3.59,-3.15)
        u=(-2.25,4.64,0); v=(2.25,4.64,0)
        rc='e09978'
        q([a,b,v,u],rc,'metal',[(0,1),(1,1),(.76,0),(.24,0)])
        q([c,d,u,v],rc,'metal',[(0,1),(1,1),(.76,0),(.24,0)])
        q([b,c,v],rc,'metal'); q([d,a,u],rc,'metal')
        for p,t in [(a,u),(b,v),(c,v),(d,u),(u,v)]:rod(p,t,.045,'743e29',7 if near else 4,cover=False)
        if near:
            for s in [-1,1]:
                for j in range(-6,7):
                    x=.591*j
                    t=min(1,(4.32-abs(x))/2.07)
                    rod((x,3.593,3.15*s),(x,3.593+1.05*t,3.15*s*(1-t)),.013,'744432',4,cover=False)
                for j in range(-4,5):
                    z=.596*j;t=1-abs(z)/3.15
                    rod((4.32*s,3.593,z),((4.32-2.07*t)*s,3.593+1.05*t,z),.014,'744432',4,cover=False)
            for i in range(28):
                x=-4.075+i*.302
                box(x,3.348,2.982,.067,.132,.276,'915c33','wood',faces='frlu')
        q([(-3.9,2.619,3.46),(3.9,2.619,3.46),(3.9,2.809,2.857),(-3.9,2.809,2.857)],'ffffff','awn')
        q([(-3.9,2.809,2.857),(3.9,2.809,2.857),(3.9,2.619,3.46),(-3.9,2.619,3.46)],'f1caa0','awn')
        for i in range(16):
            x=-3.65625+i*.4875
            c='913f2b' if i%2 else 'f7dfaf'
            box(x,2.562,3.457,.488,.153,.023,c,faces='fbu')
            if near:
                for j in range(3):
                    left=x-.24375+j*.1625
                    xx=left+.1625
                    hh=lambda t:2.491-.055*sin((t-x+.24375)/.4875*pi)
                    q([(left,hh(left),3.469),(xx,hh(xx),3.469),(xx,2.497,3.469),(left,2.497,3.469)],c)

        box(0,2.625,3.466,7.81,.019,.026,gold)
        for s in [-1,1]:
            q([(s*3.9,2.619,3.46),(s*3.9,2.619,2.857),(s*3.9,2.809,2.857)][::s],'9a432e')
            if near:
                for x in (1.226,3.711):
                    rod((s*x,2.228,2.882),(s*x,2.583,3.408),.021,metal,6)
    if near:
        for h in [.17,.693,2.59,3.145]:
            box(0,h,-2.888,8.01,.044,.056,trim2 if h>2.58 else 'b4ab9a')
        for sx in (-1,1):
            x=sx*2.10
            box(x,1.72,-2.875,1.915,1.148,.115,trim)
            box(x,1.724,-2.944,1.81,1.037,.048,'56706d' if med else '534e3e')
            for off in [-.60,0,.60]:box(x+off,1.72,-2.97,.036,1.093,.051,'dedac3')
            for hh in [1.188,1.777,2.248]:box(x,hh,-2.99,1.821,.039,.05,'eee8d9')
            box(x,1.139,-2.964,2.022,.063,.24,'cbc1b4','stone')
    return trim,trim2,gold,fascia
def plant(x,z,med,near,R):
    vase='8a9f8a' if med else 'a55c39'
    if not near:
        box(x,.29,z,.52,.55,.45,vase,faces='brlft')
        oval((x,.86,z),(.264,.425,.215),'466343',5)
        return
    if med:
        rod((x,.026,z),(x,.564,z),.154,'e2eadf',12,.241)
        rod((x,.532,z),(x,.613,z),.243,'4e877b',12,.246)
        rod((x,.613,z),(x,.621,z),.222,'503e2d',12)
        for y in [.071,.102,.394]:
            rod((x,y,z),(x,y+.015,z),.162+y*.16,'7f978b',12,cover=False)
        for j in range(4):
            a=j*pi/2
            bx=x+.069*cos(a);bz=z+.078*sin(a);height=.958+.064*j
            rod((bx,.615,bz),(bx,height+.14,bz),.014,'6a523c',5,cover=False)
            for i in range(6):
                b=i*2.40+j
                xx=bx+cos(b)*.131;zz=bz+sin(b)*.105
                oval((xx,height-.177+.076*i,zz),(.110,.116,.090),R.choice(['457248','61884a','435f3f','7e9754']),5)
        return
    box(x,.298,z,.51,.556,.426,vase,'plaster',faces='frlbt')
    for y,h,c in [(.075,.059,'725143' if not med else '526352'),(.483,.045,'c9a46c' if not med else 'cdd8bd'),(.581,.063,vase)]:
        box(x,y,z,.555,h,.491,c)
    box(x,.616,z,.48,.017,.425,'553927',faces='t')
    for i in range(25):
        a=R.uniform(0,tau);l=R.uniform(.15,.325);h=R.uniform(.24,.72);w=R.uniform(.045,.105)
        dx=cos(a);dz=sin(a);u=x+dx*l;v=z+dz*l; y=.614
        p=(x+.15*l*dx,y,z+.15*l*dz);p1=(u+dz*w,y+h*.64,v-dx*w);p2=(u-dz*w,y+h*.64,v+dx*w)
        tip=(u+l*.31*dx,y+h,v+l*.31*dz); rib=(u+l*.14*dx,y+h*.58,v+l*.14*dz)
        color=R.choice(['647f45','5f7e44','395832','88a157','4e7040','586538'])
        for points in [[p,p1,tip,rib],[p,rib,tip,p2]]:
            q(points,color);q(points[::-1],color)
    for i in range(8):
        a=R.uniform(0,tau);l=R.uniform(.06,.208);h=R.uniform(.56,.75)
        p=(x+cos(a)*l,.61+h,z+sin(a)*l)
        rod((x,.6,z),p,.009,'588352',4,cover=False)
        oval(p,(.045,.044,.04),R.choice(['b77942','ead1a3','d39b48'] if med else ['d59039','c64b32','e5b74e']),5)
def bottle(x,y,z,h,r,label,col='896039'):
    rod((x,y,z),(x,y+h*.72,z),r,col,7,cover=False)
    rod((x,y+h*.72,z),(x,y+h*.89,z),r,col,7,r*.54,False)
    rod((x,y+h*.89,z),(x,y+h,z),r*.53,'f8ece0',7)
    rod((x,y+h*.19,z),(x,y+h*.58,z),r+.002,label,7,cover=False)
def furnish(med,colors):
    trim,trim2,gold,fascia=colors
    R=random.Random(4187+med)
    wood='eef5e8' if med else 'b07143'
    finish='plaster' if med else 'wood'
    accent='65ab9b' if med else 'd5a876'
    back='e0e9e6' if med else '795239'
    metal='526460' if med else '584535'
    # Main storage cases; products are full-depth blocks with original pack artwork.
    box(0,1.18,-2.598,7.35,2.30,.08,back,finish)
    for j in range(7):
        box((j-3)*1.222,1.183,-2.4,.049,2.317,.49,wood,finish,faces='frlt')
    for j in range(6):
        y=.235+j*.411
        box(0,y,-2.401,7.35,.046,.493,wood,finish,faces='ftu')
        box(0,y+.014,-2.149,7.34,.019,.013,accent,faces='f')
        if j==5:continue
        for i in range(6):
            x=(i-2.5)*1.222
            for subcol in [-1,1]:
                xx=x+subcol*.285;h=R.uniform(.188,.37);z=R.uniform(-2.315,-2.197)
                act=(i*8+j*7+(subcol+1)*2+int(med)*3)%17
                if act==0:continue
                if act in (1,9):
                    for wi in range(3):
                        cx=xx+(wi-1)*.168
                        bottle(cx,y+.023,z-.058,R.uniform(.207,.344),.064,R.choice(['e7edda','7d9f91','e9c177']),'73492b' if med else '718243')
                    continue
                if act in (5,12):
                    for kk in range(2):
                        box(xx,y+.108+kk*.136,z-.069,.529,.115,.164,'cfddd9' if med else 'ad8052','plaster' if med else 'wood',faces='frlt')
                        box(xx,y+.106+kk*.136,z+.021,.195,.041,.02,'6d9a96' if med else 'f5dd92',faces='f')
                    continue
                box(xx,y+.031+h*.5,z-.083,.547,h,.166,'c3d5d1' if med else '73523b',faces='rlt')
                front(xx,y+.031+h*.5,z+.002,.547,h,'goods'+str(R.randrange(4)),'f4f4ef' if med else 'f7efe5')
            box(x,y,-2.134,.15,.032,.022,'f4efd6',faces='f')
    box(0,2.35,-2.379,7.434,.121,.571,fascia,finish)
    panel(0,2.679,-2.071,2.142,.408,'back',trim,.155)
    for s in [-1,1]:
        for j in range(4):
            box(s*(1.456+.608*j),2.667,-2.597,.543,.334,.083,accent,'trim',faces='f')
        box(3.721*s,1.106,-.203,.12,2.15,3.56,back,finish)
        for h in [.23,.642,1.054,1.466,1.878,2.278]:
            box(s*3.512,h,-.185,.596,.044,3.598,wood,finish,faces='fbrltu')
            box(s*3.206,h,-.185,.012,.041,3.607,accent,faces='rl')
        for j in range(4):
            box(s*3.516,1.156,-1.957+j*1.18,.602,2.244,.05,wood,finish)
        for row in range(5):
            for j in range(6):
                z=-1.666+j*.59; y=.257+row*.412
                hh=R.uniform(.195,.369);xx=R.uniform(3.23,3.34)*s
                if (j*5+row*4+int(s))%19==1:continue
                if (row*6+j+int(s))%11==3:
                    for kk in range(2):
                        box(xx+.147*s,y+.077+kk*.153,z,.3,.132,.521,accent,finish)
                        box(xx-.014*s,y+.077+kk*.153,z,.036,.056,.138,'ded6bb')
                    continue
                box(xx+.11*s,y+hh*.5,z,.22,hh,.525,'bacbbe' if med else '865b3a',faces='fbt')
                coords=[(xx,y,z-.265),(xx,y,z+.265),(xx,y+hh,z+.265),(xx,y+hh,z-.265)]
                q(coords[::s],'fcf9ee','goods'+str(R.randrange(4)))
        box(s*3.538,2.35,-.186,.662,.12,3.664,fascia,finish)
        xx=3.392*s
        box(xx,2.623,-.176,.10,.41,1.845,trim)
        q([(3.332*s,2.436,-1.03),(3.332*s,2.436,.682),(3.332*s,2.81,.682),(3.332*s,2.81,-1.03)][::s],'ffffff','side')
    box(0,.492,-1.24,4.074,.924,.603,wood,finish)
    box(0,.098,-1.231,4.122,.137,.647,trim)
    box(0,.923,-1.241,4.17,.088,.642,fascia)
    box(0,.995,-1.234,4.225,.075,.701,'fcf8eb' if med else 'e0c2a2','stone')
    box(0,.842,-.928,4.096,.034,.053,gold)
    for i in range(13):
        if abs(i-6)<2:continue
        box((i-6)*.304,.502,-.929,.221,.551,.054,'d1ede4' if med else 'a77148',finish)
        box((i-6)*.304,.502,-.898,.043,.537,.019,trim2)
    panel(0,.528,-.889,.945,.344,'till',metal,.091)
    # Offline POS prop: no services, payments or identity.
    box(-1.12,1.067,-1.177,.389,.045,.302,'485859')
    box(-1.12,1.19,-1.213,.09,.241,.085,'526263')
    box(-1.12,1.37,-1.239,.567,.354,.078,'283b3c')
    box(-1.12,1.375,-1.194,.521,.303,.016,'3c5050')
    for k in range(6):box(-1.12,1.397+.018*k,-1.182,.224,.007,.011,'212c2a')
    box(-1.12,1.315,-1.182,.112,.033,.011,'607877')
    for k in range(3):box(-1.318+k*.025,1.26,-1.181,.012,.009,.012,'759c70' if k==0 else '243134')
    rod((-1.378,1.239,-1.189),(-1.442,1.046,-1.111),.011,'303832',6,cover=False)
    box(-.648,1.202,-1.105,.106,.03,.085,'fffae1')

    box(-.647,1.122,-1.122,.19,.172,.242,'656a69')
    box(-.647,1.197,-1.118,.125,.023,.15,'e4e2d6')
    if med:
        for i in range(4):
            bottle(.748+.166*i,1.036,-1.12,.30+R.uniform(-.05,.094),.065,R.choice(['d3e7de','d4915a','f6e8d0','e6efd6']))
        for x in [1.53,1.715,1.9]:
            box(x,1.224,-1.14,.15,.369,.188,'eae8d6')
            for yy in [1.284,1.328]:box(x,yy,-1.041,.138,.021,.016,'479c8e')
            box(x,1.168,-1.041,.071,.035,.016,'bb946c')

    else:
        box(1.139,1.134,-1.215,1.433,.215,.467,'bb874f','wood')
        for i in range(5):
            x=.618+i*.258
            oval((x,1.286,-1.209),(.125,.094,.196),R.choice(['cf923f','d3a155','e1bc71']),9)
            for off in [-.064,.021,.09]:box(x,1.363-.09*abs(off),-1.209+off,.124,.009,.021,'efd9a2')
        for xx in [.536,1.75]: box(xx,1.22,-.937,.115,.052,.096,'855333','wood')
        for yy in [1.102,1.173]:box(1.139,yy,-.979,1.423,.012,.006,'64331c')

    for s in [-1,1]:
        x=s*2.39
        box(x,.439,2.267,2.09,.824,.686,wood,finish)
        box(x,.855,2.26,2.11,.048,.709,trim)
        box(x,.105,2.26,2.092,.134,.69,trim2)
        box(x,.779,1.91,2.062,.035,.037,accent)
        if med:
            for i in range(7):
                xx=x-.852+.284*i
                bottle(xx,.88,2.508,R.uniform(.218,.399),.075,R.choice(['efe5b8','92c0bf','a2c790','ffe2bb']),'c1e4df' if i%2 else '8d552f')
        else:
            for i in range(3):
                xx=x-.657+i*.657
                box(xx,.955,2.525,.614,.17,.383,'bd8340','wood')
                for j in range(4):
                    for k in range(2):
                        oval((xx-.223+.145*j,1.042+.015*R.random(),2.419+.176*k),(.084,.082,.086),R.choice([('c14623','a82c1b','d35524'),('84a13c','7c9839','a4ad43'),('db962b','d67b26','e8b343')][i]),6)
    for x in [-2.64,0,2.64]:
        for z in [-1.38,1.18]:
            box(x,3.155,z,1.266,.066,.361,metal)
            box(x,3.119,z,1.182,.027,.305,'fffce7')
            for d in [-.096,.096]:box(x,3.101,z+d,1.14,.011,.016,'d3d5c4',faces='ru')
    for z in [-2.38,-.12,2.34]: box(0,3.168,z,7.63,.055,.125,'c5dbce' if med else 'a87646',finish)
def run():
    global parts
    reports=[]
    (D/'evidence').mkdir(exist_ok=True)
    for med,kind in [(False,'grocery'),(True,'pharmacy')]:
        A=atlas(med)
        for near in [False,True]:
            parts=[([],[],{}),([],[],{})]
            colors=shell(med,near)
            R=random.Random(3300+med)
            for s in [-1,1]:plant(s*3.46,3.17,med,near,R)
            if near:furnish(med,colors)
            result=glb(A,kind,near);print(result);reports.append(result)
    (D/'evidence'/'assets.json').write_text(json.dumps(reports,indent=2))
if __name__=='__main__':run()
