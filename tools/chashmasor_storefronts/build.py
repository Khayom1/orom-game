"""Original dual walk-in shop shells, OROM, Y-up +Z front. Rebuild with Python 3, Pillow, NumPy and DejaVu fonts."""
from pathlib import Path
from math import *
from collections import defaultdict
from functools import lru_cache
import argparse, json, io, random, struct, sys, subprocess
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from hashlib import sha256
from finish import final_atlas, extra_decals
from retail import fit
from curated import design
D=Path(__file__).resolve().parent
OUT=D/'assets'/'storefronts'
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
def q(pt,c='ffffff',tex='solid',uv=None,glass=False,shade=True,normals=None,alpha=255):
    V,I,M=parts[glass]
    if tex.startswith('sku'):tex='pack'+tex[3:]
    u0,v0,u1,v1=regions[tex]
    if uv is None:uv=[(0,1),(1,1),(1,0),(0,0)] if len(pt)==4 else [(0,1),(1,1),(.5,0)]
    if tex in ('wood','timber'):
        ctr=tuple(sum(v[i] for v in pt)/len(pt) for i in range(3))
        rv=sin(ctr[0]*4.13+ctr[1]*2.51+ctr[2]*7.181)**2
        rw=cos(ctr[0]*2.28-ctr[2]*12.59+ctr[1]*3.67)**2
        # Tile visible varnish and grain within its sub-region, not into the lettering.
        if len(pt)==4:
            w=.63+.25*rv;h=.61+.24*rw
            uv=[((1.-w)*rw+u*w,(1.-h)*rv+v*h) for u,v in uv]

    n0=cross(sub(pt[1],pt[0]),sub(pt[2],pt[0]))
    if sum(f*f for f in n0)<1e-19:return
    n=norm(n0)
    idx=[]
    cs=linear(c)
    for ai,(p,(u,v)) in enumerate(zip(pt,uv)):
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
            if tex.startswith(('goods','sku','pack')):
                ao*=.81+.19*(1-v)
            if tex in ('wood','timber') and 0.31<y<2.39 and z<0:
                ao*=.81+.19*min(1.,((y-.35)% .403)/.09)
            # Interpolated micro variation for bottles and sculpted produce.
            if tex.startswith(('fruit','produce')):
                ao*=.84+.16*sin(p[0]*42.6+p[1]*29.7+p[2]*33.1)**2

            if y<.16 and n[1]<.01:ao*=.81
            if 2.54<z<2.99 and 2.28<y<2.61 and tex not in ('title','hours','open'):
                ao*=.77
            if 2.708<y<3.50 and 2.8<z<3.05 and tex!='title':
                ao*=.82
            if tex=='plaster' and .11<y<3.01:
                ao*=.91 if abs(x)>3.8 else 1

        if tex in ('wood','timber'):
            # Slight field variation in varnish layers, anchored to actual wood UV.
            ao*=.91+.085*sin(u*6.1+v*11.41)**2
        color=[max(0,min(255,round(t*ao))) for t in cs]
        nn = n if normals is None else normals[ai]
        if glass:
            # Stronger low corner in daylight, transparent enough to read window merchandise.
            ap = round(255*(.77+.23*sin(p[1]*1.31+p[0]*.56)**2))
        else:ap=alpha
        key=struct.pack('<6f2H4B',*(round(k,6)+0.0 for k in p),*(round(k,6)+0.0 for k in nn),round((u0+(u1-u0)*u)*65535),round((v0+(v1-v0)*v)*65535),*color,ap)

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
def moulded(x,y,z,w,h,d,r,c,by_y=False):
    """Eight round corners/controlled hard seams, planar UV for trim."""
    hx=w/2;hy=h/2
    outline=[]
    for corner,(u,v) in enumerate([(hx-r,hy-r),(-hx+r,hy-r),(-hx+r,-hy+r),(hx-r,-hy+r)]):
        for j in range(4):
            a=(corner+j/3)*pi*.5
            outline.append((u+r*cos(a),v+r*sin(a)))
    def convert(u,v,t):
        return (x+u,y+t,z-v) if by_y else (x+u,y+v,z+t)
    for i,pt in enumerate(outline):
        nu,nv=pt
        u,v=outline[i-1]
        a=convert(u,v,d*.5);b=convert(nu,nv,d*.5)
        c0=convert(u,v,-d*.5); d0=convert(nu,nv,-d*.5)
        q([a,b,convert(0,0,d*.5)],c,'plaster',[(.5+u/w,.5-v/h),(.5+nu/w,.5-nv/h),(.5,.5)])
        q([b,a,c0,d0],c)
        if not by_y:q([d0,c0,convert(0,0,-d*.5)],c)
def lathe(x,y,z,profile,c,n=8,theta=0.,tex='solid',variation=.021,cap=True,bands=None,top=None,tilt=0.):
    """True separated pots, bottles and fruit; smooth shared normals, indexed rings with only one UV seam."""
    vs=[]; ns=[]
    for j,(r,h) in enumerate(profile):
        j1=max(0,j-1); j2=min(len(profile)-1,j+1)
        r1,h1=profile[j1];r2,h2=profile[j2]
        dy=h2-h1; dr=r2-r1
        if abs(dy)+abs(dr)<.00001:dy=1.
        V=[];N=[]
        for i in range(n+1):
            ai=theta+tau*(i%n)/n
            cx=cos(ai);cz=sin(ai)
            a=r*(1.+variation*sin(3*ai+2.7*j)+variation*.31*sin(4.*ai+.58*j))
            nx=cx*dy; ny=-dr
            V.append((x+a*cx*cos(tilt)-h*sin(tilt),y+h*cos(tilt)+a*cx*sin(tilt),z+a*cz))
            N.append(norm((nx*cos(tilt)-ny*sin(tilt),ny*cos(tilt)+nx*sin(tilt),cz*dy)))

        vs.append(V);ns.append(N)
    vlo=profile[0][1];vhi=profile[-1][1];hr=max(.00001,vhi-vlo)
    for j in range(1,len(profile)):
        default=(c,tex)
        col,tx=default if bands is None else bands.get(j-1,default)
        changed=(col,tx)!=default
        va=1 if changed else 1-(profile[j-1][1]-vlo)/hr
        vb=0 if changed else 1-(profile[j][1]-vlo)/hr
        for i in range(n):
            w=(i+1)/n;u=i/n
            if changed and tx.startswith(('pack','sku')):
                if i in (1,2,3):
                    u,w=(i-1)/3,i/3
                else:
                    u=w=.96
            q([vs[j-1][i+1],vs[j-1][i],vs[j][i],vs[j][i+1]],col,tx,
               [(w,va),(u,va),(u,vb),(w,vb)],normals=[ns[j-1][i+1],ns[j-1][i],ns[j][i],ns[j][i+1]])
    if cap:
        for i in range(n):
            ai=theta+tau*i/n;b=theta+tau*(i+1)/n
            t=lambda an:(.5+.47*cos(an),.5+.47*sin(an))
            q([vs[-1][i+1],vs[-1][i],(x-vhi*sin(tilt),y+vhi*cos(tilt),z)],top if top else c,tex,[t(b),t(ai),(.5,.5)],normals=[(-sin(tilt),cos(tilt),0)]*3)
    # Invisible bottom caps can be omitted against the shelf.
def glb(A,normal,mro,kind,near):
    buffer=bytearray(); views=[]; access=[]; prim=[]
    def raw(dat,**kwargs):
        offset=len(buffer); buffer.extend(dat);buffer.extend(b'\0'*((-len(buffer))%4))
        views.append(dict(buffer=0,byteOffset=offset,byteLength=len(dat),**kwargs));return len(views)-1
    def acc(view,offset,count,component,typ,**kw):
        access.append(dict(bufferView=view,byteOffset=offset,count=count,componentType=component,type=typ,**kw));return len(access)-1
    images=[]; textures=[]
    def tex(image,name,quality):
        mem=io.BytesIO()
        image.save(mem,format='JPEG',quality=quality,subsampling=0,optimize=True)
        images.append(dict(name=name,bufferView=raw(mem.getvalue()),mimeType='image/jpeg'))
        textures.append(dict(source=len(images)-1,sampler=0))
        return dict(index=len(textures)-1)
    if not near:A=A.resize((512,512),Image.Resampling.LANCZOS)
    base=tex(A,'Craft and finish / albedo',79 if near else 76)
    mr=dict(baseColorTexture=base,metallicFactor=.02,roughnessFactor=.72)
    material=dict(name='Balanced townhouse materials',pbrMetallicRoughness=mr)
    if near:
        material['normalTexture']={**tex(normal,'Craft and finish / cotangent',76),'scale':.84}
        mr['metallicRoughnessTexture']=tex(mro,'Craft and finish / rough-metal',72)
        mr['metallicFactor']=.93
        mr['roughnessFactor']=1.
    mats=[material]
    for k,(V,I,M) in enumerate(parts):
        if not V:continue
        assert len(V)<65536
        if k:
            mats.append(dict(name='Smoky blue window',doubleSided=True,alphaMode='BLEND',pbrMetallicRoughness=dict(baseColorFactor=[.19,.30,.325,.20],baseColorTexture=dict(index=0),metallicFactor=.11,roughnessFactor=.14)))
        data=bytearray(b''.join(V)); n=len(V)
        if near and not k:
            vertex=np.ndarray((n,6),dtype='<f4',buffer=data,strides=(32,4))
            u32=np.asarray(I,dtype='<u4')
            args=struct.pack('<III',n,u32.size//3,int(kind=='pharmacy'))+np.ascontiguousarray(vertex).tobytes()+u32.tobytes()
            signal=subprocess.run([str(AO)],input=args,stdout=subprocess.PIPE,check=True).stdout
            occl,fixture,door=np.frombuffer(signal,dtype='<f4').reshape((n,3)).T
            valid=(vertex[:,1]>0.007) & (vertex[:,1]<3.42)
            indoors=(np.abs(vertex[:,0])<3.85) & (np.abs(vertex[:,2])<2.665)
            # Deterministic small, localized and shadowed baked irradiance. No shader, draw or light count increase.
            shadow=1.-occl*(.52+indoors*.19)*valid
            tint=np.ndarray((n,4),dtype='u1',buffer=data,offset=28,strides=(32,1))
            physical=1.-indoors[:,None]*.135 + np.clip(fixture[:,None],0,1.15)*indoors[:,None]*(
                [.57,.507,.436] if kind=='pharmacy' else [.68,.512,.327]) + np.clip(door[:,None],0,.48)*indoors[:,None]*[.26,.31,.35]
            tint[:,:3]=np.uint8(np.clip(np.rint(tint[:,:3]*shadow[:,None]*physical),0,255))
        b=raw(data,target=34962,byteStride=32)

        pos=np.ndarray(shape=(n,3),dtype='<f4',buffer=data,strides=(32,4))
        attrib=dict(POSITION=acc(b,0,n,5126,'VEC3',min=pos.min(0).tolist(),max=pos.max(0).tolist()),NORMAL=acc(b,12,n,5126,'VEC3'),TEXCOORD_0=acc(b,24,n,5123,'VEC2',normalized=True),COLOR_0=acc(b,28,n,5121,'VEC4',normalized=True))
        if near and k==0:
            norms=np.ndarray((n,3),dtype='<f4',buffer=data,offset=12,strides=(32,4)).astype('f8')
            uv=np.ndarray((n,2),dtype='<u2',buffer=data,offset=24,strides=(32,2)).astype('f8')/65535
            tri=np.asarray(I,dtype='i4').reshape((-1,3))
            e1=pos[tri[:,1]].astype('f8')-pos[tri[:,0]]; e2=pos[tri[:,2]].astype('f8')-pos[tri[:,0]]
            t1=uv[tri[:,1]]-uv[tri[:,0]];t2=uv[tri[:,2]]-uv[tri[:,0]]
            den=t1[:,0]*t2[:,1]-t2[:,0]*t1[:,1]
            ready=np.abs(den)>1e-10
            T=np.zeros((n,3)); B=np.zeros_like(T)
            j=tri[ready];rr=1./den[ready,None]
            ta=(e1[ready]*t2[ready,1,None]-e2[ready]*t1[ready,1,None])*rr
            bi=(e2[ready]*t1[ready,0,None]-e1[ready]*t2[ready,0,None])*rr
            for c in range(3):
                np.add.at(T,j[:,c],ta)
                np.add.at(B,j[:,c],bi)
            T-=norms*(T*norms).sum(1,keepdims=True)
            fallback=np.linalg.norm(T,axis=1)<1e-8
            U=norms[fallback]
            I1=np.abs(U[:,1])<.9
            T[fallback]=np.cross(U,np.stack([~I1,I1,np.zeros_like(I1)],axis=1))
            T/=np.linalg.norm(T,axis=1,keepdims=True)
            w=np.where((np.cross(norms,T)*B).sum(1)<0.,-1.,1.)
            enc=np.column_stack([T,w]).astype('<f4')
            tv=raw(enc.tobytes(),target=34962)
            attrib['TANGENT']=acc(tv,0,n,5126,'VEC4')
        ib=raw(np.array(I,dtype='<u2').tobytes(),target=34963)
        prim.append(dict(attributes=attrib,indices=acc(ib,0,len(I),5123,'SCALAR'),material=k))
    js=dict(asset=dict(version='2.0',generator='OROM / Chashmasor / shop atlas mesh 1.0'),scenes=[dict(nodes=[0])],scene=0,nodes=[dict(mesh=0,name=kind.capitalize()+'Storefront')],meshes=[dict(primitives=prim,name=kind.capitalize()+'Mesh')],materials=mats,images=images,textures=textures,samplers=[dict(wrapS=33071,wrapT=33071,magFilter=9729,minFilter=9987)],buffers=[dict(byteLength=len(buffer))],bufferViews=views,accessors=access)
    j=json.dumps(js,separators=(',',':'),ensure_ascii=True).encode(); j+=b' '*((-len(j))%4)
    out=struct.pack('<4sIII4s',b'glTF',2,28+len(j)+len(buffer),len(j),b'JSON')+j+struct.pack('<I4s',len(buffer),b'BIN\0')+buffer
    name=kind+('_near' if near else '_far')+'.glb';(OUT/name).write_bytes(out)
    return dict(file=name,sha256=sha256(out).hexdigest(),bytes=len(out),vertices=sum(len(p[0]) for p in parts),triangles=sum(len(p[1])//3 for p in parts),surfaces=len(prim))
def shell(med,near):
    R=random.Random(7842+med)
    chalk='eeeeea' if med else 'e5d2ad'; trim='235b54' if med else '574130'
    trim2='719b8d' if med else '94643f'; metal='516861' if med else '4f4541'; gold='c8ded1' if med else 'd4b07d'
    fascia='2f7063' if med else '683f2a'; ivory='f6ebd7' if not med else 'f1eee7'; blue='485b5c'; ac='dbe5e2' if med else 'b9783d'
    # A fully cut entrance, eye-level windows and perpendicular bands. No decal pasted across a solid door.
    box(0,-.044,0,8.50,.12,7.,'b8b0a1','stone','fbrl',False)
    for i in range(4 if near else 1):
        for j in range(3 if near else 1):
            w=8.5/(4 if near else 1); h=7./(3 if near else 1)
            a=-4.25+w*i; b=-3.5+h*j
            # Smooth contact falloff is baked to the tiled floor, not a transparent plane.
            n=4 if near else 1
            for k in range(n):
                for l in range(n):
                    coords=[(k/n,(l+1)/n),((k+1)/n,(l+1)/n),((k+1)/n,l/n),(k/n,l/n)]
                    q([(a+u*w,.016,b+v*h) for u,v in coords],'f7f8f5' if med else 'ede4d6','tile',uv=coords,shade=near)

    box(0,1.70,-2.75,8,3.4,.2,chalk,'plaster','fb')
    box(0,.35,-2.86,8.02,.67,.04,'dfdfd1','stone','brl')
    box(0,3.31,0,8,.22,5.7,'d9d7c8' if med else 'e8ddc6','solid' if med else 'plaster','fbrlu')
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
            if med:
                for h in [.798,.830,.862]:
                    front(xx,h,2.824,2.260,.007,'solid','baccc0')
            else:
                # Thin tan finish to the semi-open bed of the bakery window.
                for h in [.828,1.315]:
                    box(xx,h,2.414,2.039,.018,.296,'886949','wood',faces='tf')
        else:
            # The optical proxy preserves the bright pharmacy and timber grocery
            # displays using the same printed inventory, without transparent overdraw.
            light='b1c0b9' if med else '775848'
            front(xx,1.524,2.782,2.29,1.662,'solid',light)
            front(xx,1.547,2.792,2.18,.423,'goods1','dde3dd' if med else 'c5c9b9')
            front(xx,1.986,2.793,2.18,.371,'goods2','dbded1' if med else 'b6aaa2')
            front(xx,1.009,2.794,2.19,.346,'goods0','d0d2c2' if med else 'd8be9f')
            for ax in (-1,0,1):
                front(xx+1.12*ax,1.53,2.851,.061,1.632,'solid',trim)
            for y in (1.298,2.089):
                front(xx,y,2.847,2.22,.057,'solid',trim)
            front(1.654*s,1.74,2.909,.45,.20,'hours' if s<0 else 'open')
            front(1.05*s,1.216,2.902,.103,2.4,'solid',trim)

        box(xx,.687,2.777,2.44,.092,.342,'d9d5bf','stone','fbrlt')
        for h in (.764,2.342):
            box(xx,h,2.80,2.33,.085,.153,trim,faces='fbtu')
        if near:
            for k in [-1,1]:
                for h in [.771,2.335]:
                    xw=xx+k*.578
                    box(xw,h,2.852,1.06,.025,.060,'687566' if med else '7e644d',faces='ftb')
            for h in [.873,1.662,2.155]:
                box(xx, h,2.891,.018,.045,.028,'7f988a' if med else 'a18565',faces='f')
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
            # Glazed panel and cedar transom: bevel strips are part of the one opaque surface.
            for h in [.758,2.362]:
                box(xx,h,2.921,2.311,.018,.038,'d8d9c1' if med else 'b18b63',faces='ft')
            for i in range(6):
                h=.713+s*.001
                box(xx+(.196*(i-2.5)),h,2.942,.018,.019,.027,'798b7d' if med else '75644b',faces='f')
            for xc in [s*3.78]:
                box(xc,2.548,3.024,.212,.164,.137,trim,faces='frltu')
                box(xc,2.516,3.098,.134,.083,.033,'f2dfad',faces='f')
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
        for side in [-1,1]:
            x=side*.98
            box(x,2.328,2.876,.027,.083,.056,metal,faces='frlt')
            for k in range(4):box(side*(.509+k*.113),2.366,2.862,.043,.017,.114,trim2,faces='tfb')
            box(side*1.116,2.405,2.912,.216,.011,.037,gold,faces='f')
        box(0,.023,2.704,1.987,.014,.234,metal,faces='ftb')
        for i in range(5):box(0,.031,2.62+.042*i,1.96,.004,.011,'ae9981',faces='t')
        box(0,.023,2.078,1.79,.008,.69,'67594c','trim','t')
    else:
        front(0,1.2,2.655,2,2.4,'solid','b4c4bf' if med else '64432a')
        for i in range(3):front(0,1.306+i*.399,2.667,1.93,.346,'goods'+str(i),'f0eef0' if med else 'cabda5')
        front(0,.676,2.668,1.962,.715,'solid','d4e6de' if med else '9b6543')
        front(0,.727,2.681,.713,.316,'till')
        front(0,.278,2.672,1.983,.088,'solid',trim)
        front(0,.138,2.672,1.983,.19,'tile','eee9db')
        front(0,1.016,2.687,1.986,.074,'solid','f8f3e8' if med else 'bb976b')
        front(0,2.286,2.687,1.756,.228,'back')
        for s in (-1,1):
            box(s*3.73,1.764,-2.937,.116,3.247,.116,metal,faces='rlb')
            box(s*2.1,1.72,-2.912,1.91,1.145,.124,'526560' if med else '504d42',faces='brl')
            box(s*2.1,1.151,-2.98,2.04,.074,.22,'cabbad',faces='brlt')
            for h in (.71,2.45,3.27):
                box(s*4.027,h,0,.041,.064,5.66,trim2,faces='r' if s>0 else 'l')
            box(s*4.068,2.825,-.77,.129,.573,1.25,'6e7c6f',faces='lrfb')
            for j in range(5):
                box(s*4.133,2.635+.096*j,-.77,.022,.041,1.17,'d2d1c3',faces='r' if s>0 else 'l')

    # Over-door nameboard, dimensional edge, original heraldic motifs.
    box(0,3.073,2.906,7.82,.733,.14,fascia,faces='fbrlt')
    box(0,3.091,3.012,4.351,.776,.162,gold)
    panel(0,3.093,3.126,4.24,.706,'title',trim,.042)
    if near:
        for s in [-1,1]:
            for j in range(7):
                x=s*(2.317+j*.213)
                box(x,3.104,2.997,.047,.579,.052,trim2,'timber' if not med else 'plaster',faces='frlt')
                if not med:
                    for k in [.024,.077]:
                        box(x,3.335+k,3.031,.027,.013,.007,'d1a872',faces='f')
                        box(x,2.868-k/2,3.031,.025,.014,.007,'ca9d66',faces='f')
                else:
                    for t in [2.842,3.366]:box(x,t,3.029,.029,.018,.007,'c3d7c8',faces='f')

            for h in [2.79,3.385]:
                box(s*3.047,h,2.994,1.66,.024,.046,gold)
    if med:
        # Stepped enamel fascia and shadow gap over a pale green parapet.
        box(0,3.434,0,8.19,.252,5.922,'dde3d8','plaster','fbrltu')
        box(0,3.583,0,8.28,.13,6.04,trim)
        box(0,3.650,0,8.22,.03,5.981,'9bb2a2','metal','t')
        box(0,2.658,3.139,7.86,.132,.642,'e3f2e8')
        for h,w,col in [(2.619,.027,'91ab9d'),(2.705,.011,'c0d7ca'),(2.745,.027,'247265')]:
            box(0,h,3.453,7.828,w,.021,col,faces='f')
        for z in (-2.867,-2.798):box(0,3.624,z,8.18,.027,.041,'719489',faces='b')
        box(0,2.74,3.133,7.88,.074,.666,'1a6558')
        if not near:
            for s in (-1,1):
                front(s*3.13,3.096,3.081,.135,.354,'solid','b5e6c2')
                front(s*3.13,3.096,3.082,.354,.135,'solid','b5e6c2')
        if near:
            for x in [-3.45,-1.67,0.,1.67,3.45]:
                box(x,2.582,3.165,.51,.025,.16,'fefff2')
            for j in range(3):
                x=-1.986+j*1.762
                box(x,3.666,.215,1.696,.047,2.537,'789189','metal',faces='frlt')
                box(x,3.699,1.451,1.698,.019,.078,'90a69d',faces='ft')
                for sx in [-1,1]:box(x+sx*.818,3.7,.216,.035,.016,2.511,'63786c',faces='t')
            box(-2.97,3.668,-1.782,.778,.078,.515,'638477','metal',faces='t')
            box(-2.97,3.776,-1.782,.65,.139,.399,'738681','metal',faces='frlbt')
            for j in range(6):box(-2.97,3.798,-1.931+j*.060,.588,.006,.02,'516e63',faces='t')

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
    if near:
        for s in [-1,1]:
            xx=s*4.051
            Z=-2.0 if s>0 else -.63
            yy=1.56 if s<0 else 1.59
            box(xx,yy,Z,.085,.67,1.05,trim,faces='lrftb')
            v=.052*s
            coords=[(xx+v,yy-.308,Z-.498),(xx+v,yy-.308,Z+.498),(xx+v,yy+.308,Z+.498),(xx+v,yy+.308,Z-.498)]
            q(coords[::-s],'ffffef','side2' if s<0 else 'side')
        # Mortar seams, aged column caps and continuous vent trim were designed within the original footprint.
        for i in range(6):
            x=(i-2.5)*.083
            front(x,2.475,2.856,.046,.006,'solid','777664')
        for s in [-1,1]:
            for y,z in [(.67,2.871),(.70,2.913),(.33,2.887)]:
                box(s*2.51,y,z,2.372,.021,.021,'a9a288','stone',faces='f')
    return trim,trim2,gold,fascia
def plant(x,z,med,near,R):
    vase='8a9f8a' if med else 'a55c39'
    if not near:
        box(x,.29,z,.43 if med else .52,.55,.45,'cbdaca' if med else vase,faces='brlft')
        oval((x,.961,z),(.264,.449,.215),'7b964f' if med else '587444',5)
        return
    if med:
        lathe(x,.026,z,[(.136,0),(.160,.038),(.190,.116),(.222,.414),(.242,.538),(.237,.556)],'dce8dc',n=12,tex='plaster')
        lathe(x,.539,z,[(.24,0),(.249,.035),(.243,.062),(.217,.074)],'5e867a',n=12)
        lathe(x,.607,z,[(.219,0),(.218,.014)],'6a513c',n=12,cap=True)
        for j in range(4):
            a=j*pi/2; u=x+.068*cos(a);v=z+.057*sin(a)
            h=R.uniform(.92,1.36)
            rod((u,.61,v),(u,h,v),.009,'635943',5,r2=.002,cover=False)
            for k in range(9):
                a=R.uniform(0,tau);l=R.uniform(.061,.200);Y=.673+(h-.67)*(k/8.)
                dx=cos(a);dz=sin(a)
                w=R.uniform(.024,.061);L=R.uniform(.084,.161)
                X=u+l*dx;Z=v+l*dz;H=Y+.068
                b=[(u,Y,v),(X+dz*w,H+.017,Z-dx*w),(X+L*dx,H+.028,Z+L*dz),(X-dz*w,H+.017,Z+dx*w)]
                ridge=(X,H+.056,Z)
                cl=R.choice(['47653e','547049','6a8352','76905b','81955f'])
                for P in ([b[0],b[1],ridge],[b[1],b[2],ridge],[b[2],b[3],ridge],[b[3],b[0],ridge]):q(P,cl);q(P[::-1],cl)
        return
    box(x,.298,z,.51,.556,.426,vase,'plaster',faces='frlbt')
    for y,h,c in [(.075,.059,'725143' if not med else '526352'),(.483,.045,'c9a46c' if not med else 'cdd8bd'),(.581,.063,vase)]:
        box(x,y,z,.555,h,.491,c)
    box(x,.616,z,.48,.017,.425,'553927',faces='t')
    for i in range(18):
        a=R.uniform(0,tau);l=R.uniform(.15,.325);h=R.uniform(.24,.72);w=R.uniform(.045,.105)
        dx=cos(a);dz=sin(a);u=x+dx*l;v=z+dz*l; y=.614
        p=(x+.15*l*dx,y,z+.15*l*dz);p1=(u+dz*w,y+h*.64,v-dx*w);p2=(u-dz*w,y+h*.64,v+dx*w)
        tip=(u+l*.31*dx,y+h,v+l*.31*dz); rib=(u+l*.14*dx,y+h*.58,v+l*.14*dz)
        color=R.choice(['647f45','5f7e44','395832','88a157','4e7040','586538'])
        for points in [[p,p1,tip,rib],[p,rib,tip,p2]]:
            q(points,color);q(points[::-1],color)
    for i in range(7):
        a=R.uniform(0,tau);l=R.uniform(.06,.208);h=R.uniform(.56,.75)
        p=(x+cos(a)*l,.61+h,z+sin(a)*l)
        rod((x,.6,z),p,.009,'588352',4,cover=False)
        oval(p,(.045,.044,.04),R.choice(['b77942','ead1a3','d39b48'] if med else ['d59039','c64b32','e5b74e']),5)
def run():
    global parts,OUT
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ao-exec",required=True,type=Path,help="Compiled AO helper in a temporary writable directory")
    parser.add_argument("--stage",type=Path,required=True,help="Fresh local Godot fixture project (not the shipping source checkout)")
    opts=parser.parse_args()
    where=opts.stage.resolve()
    global AO
    AO=opts.ao_exec.resolve()
    if not AO.is_file(): parser.error("Compile ao.cpp to the --ao-exec path first")
    if (where/'game'/'main.tscn').exists():
        parser.error("Use an isolated fixture, not the shipping game checkout")
    OUT=where/'assets'/'storefronts'
    OUT.mkdir(exist_ok=True,parents=True)
    reports=[]
    (where/'evidence').mkdir(exist_ok=True)
    for med,kind in [(False,'grocery'),(True,'pharmacy')]:
        A=atlas(med)
        A,N,M=final_atlas(A,regions,med)
        A,N,M=design(A,N,M,regions,med)
        for near in [False,True]:
            parts=[([],[],{}),([],[],{})]
            colors=shell(med,near)
            R=random.Random(3300+med)
            for s in [-1,1]:plant(s*3.46,3.17,med,near,R)
            if near:fit(sys.modules[__name__],med,colors)
            result=glb(A,N,M,kind,near);print(result);reports.append(result)
    (where/'evidence'/'assets.json').write_text(json.dumps(reports,indent=2))
if __name__=='__main__':run()
