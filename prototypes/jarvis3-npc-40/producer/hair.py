"""Short side part. Author strand bundles and a real fitted scalp from hm08.
Each card follows a guide on its own sphere of angles via a ray fit to the skin.
"""
from math import pi
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter,map_coordinates
def _unit(x):return x / np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-12)
def _dirs(theta,beta):
    return np.stack([np.cos(beta)*0+np.sin(theta)*np.sin(beta),np.cos(beta)+theta*0,np.cos(theta)*np.sin(beta)],axis=-1)
def radius_map(x,f,center):
    # First outward intersection from within the skull, excluding the face.
    pts=x[f[:,:,0]]-center; pos=pts.mean(axis=1)
    can=(pos[:,1]>.012)|(pos[:,2]<.051)
    can&=(pos[:,1]>-.13)&(abs(pos[:,0])<.079)
    tri=pts[can]
    # Inverse per-triangle position matrix maps a direction to barycentrics.
    # Use a median radial prior for directions landing behind an ear or neck.
    orient=np.linalg.det(tri)
    M=np.linalg.inv(tri[orient>1e-11])
    theta=np.linspace(-pi,pi,144,endpoint=False)[:,None];beta=np.linspace(.001,2.65,106)[None,:]
    dirs=_dirs(theta,beta);d=dirs.reshape(-1,3)
    rEl=1/np.linalg.norm(d/np.array([.074,.105,.102]),axis=1)
    result=[]
    for batch in np.array_split(d,80):
        a=np.einsum('ij,kjl->ikl',batch,M)
        q=a.sum(axis=2); q[(a.min(axis=2)<-1e-6)|(q<1)]=0
        radius=1/np.maximum(q.max(axis=1),1)
        result.extend(radius)
    radii=np.array(result)
    radii=np.where((radii<.063)|(radii>rEl*1.16),rEl,radii)
    return gaussian_filter(radii.reshape(dirs.shape[:2]),(.7,.45),mode=('wrap','nearest'))
def hairline(theta):
    # Sideburn in front of the ear, peaked at temple, with a separately shaped nape.
    a=abs((theta+pi)%(2*pi)-pi)
    beta=np.interp(a,[0,.25,.45,.585,.78,.90,1.04,1.11,1.17,1.24,1.37,1.56,1.7,1.95,2.2,2.47,2.88,pi],
        [1.125,1.053,1.013,1.029,1.181,1.295,1.579,1.831,1.96,1.702,1.478,1.464,1.532,1.803,2.132,2.27,2.36,2.33])
    return beta+.010*np.sin(theta*13)+.006*np.sin(theta*31)+.02*np.sin(4*theta)
def thick(theta,beta):
    # Lift at swept fringe, no extra volume behind the ears.
    p=np.exp(-(theta-.14)**2/.69-(beta-.55)**2/.32)
    return .003+.0045*np.clip((1.48-beta)/1.2,0,1)+.006*p
def fibers():
    # Bake a procedural physical fibre material. Four independent card patches,
    # two variations each. The right-most quarter is an opaque, striated root.
    rng=np.random.default_rng(77214)
    h,w=512,512
    tex=np.zeros((h,w,4),np.uint8)
    tex[:,:,:3]=[34,22,15]
    for strip in range(8):
        row,col=divmod(strip,4)
        u=(np.arange(128)+.5)/128
        v=(np.arange(256)+.5)/256
        texel=tex[row*256:(row+1)*256,col*128:(col+1)*128]
        if strip==7:
            for i in range(256):
                z=u+.014*np.sin(v[i]*6+u*9)
                bright=1+.18*np.cos(82*z)+.12*np.sin(303*z)+.14*np.sin(181*z)
                texel[i,:,:3]=np.clip(bright[:,None]*[36,24,17],0,255)
            texel[:,:,3]=255
            continue
        n=[31,26,26,16,20,32,11][strip]
        for k in range(n):
            origin=.11+.78*(k+rng.uniform(.15,.85))/n
            phase=rng.uniform(0,6.28)
            tip=rng.uniform(.59,.99)
            x=origin+v*rng.uniform(-.078,.078)+(.011+.021*v)*np.sin(phase+v*6.6)
            width=rng.uniform(.005,.021)*(1-np.clip((v-tip+.33)/.34,0,1))
            cover=np.clip((width[:,None]-abs(x[:,None]-u[None,:]))*128+.52,0,1)*(v[:,None]<tip)
            tone=(rng.uniform(.625,1.55)*np.array([52,35,26]))[None,None,:]
            a=cover*255
            m=a>texel[:,:,3]
            rgb=tone*(.74+.28*np.sin(v*2.9))[:,None,None]
            texel[m,:3]=np.broadcast_to(rgb,(256,128,3))[m]
            texel[m,3]=a[m].round().astype(np.uint8)
    # The whole upper scalp has a second, high-frequency undercoat. Its fibre
    # curvature is continuous across the crown and sides, not a flat solid fill.
    out=np.zeros((512,1024,4),np.uint8);out[:,:512]=tex
    row,col=np.mgrid[0:512,0:512]
    x=col/512.;y=row/512.
    g=x+.089*np.sin(x*2*np.pi)*y+.009*np.sin(x*31.4+4*y)+.002*np.sin(x*82+13*y)
    fibre=(.18*np.sin(2*np.pi*148*g+5*y)+.15*np.cos(2*np.pi*87*g+9*y)+.135*np.sin(2*np.pi*229*g-3*y)
           +.085*np.cos(2*np.pi*68*g+8*y)+.13*np.sin(2*np.pi*42*g+2*y))
    base=1.01+.12*np.cos(g*12*np.pi+4*y)+fibre
    out[:,512:,:3]=np.clip(base[:,:,None]*[47,32,24],0,255).astype(np.uint8)
    out[:,512:,3]=255
    # Taper the hairline by clipping only the last few millimetres of undercoat.
    edge=y-.939-.018*np.sin(212*np.pi*g)-.01*np.sin(71*np.pi*g)-.016*np.sin(155*np.pi*g)
    out[:,512:,3]=(np.clip(.9-edge*20,0,1)*255).astype(np.uint8)
    return Image.fromarray(out)
def hair(x,f,rig,seed=905,far=False):
    rng=np.random.default_rng(seed)
    center=np.array([0.,1.637,.047])
    table=radius_map(x,f,center)
    def surface(t,b,lift):
        direction=_dirs(t,b)
        coords=np.stack(((t+pi)%(2*pi)*table.shape[0]/(2*pi),(b-.001)*(table.shape[1]-1)/2.649))
        r=map_coordinates(table,coords,order=1,mode='grid-wrap')
        return center+direction*(r+lift)[...,None]
    pos=[];uv=[];faces=[]
    # Base undergrowth, following the exact scalp, not a free-standing solid cap.
    n=68 if not far else 36
    m=12 if not far else 9
    t=np.linspace(-pi,pi,n+1)[:,None];s=np.linspace(0,1,m+1)[None,:]
    b=.014+s*(hairline(t)-.001-.014)
    h=thick(t,b)*np.clip((1.04-s)*4,.18,1)
    h+=.0007*np.sin(t*11+3*s)*np.sin(np.pi*s)+.00095
    xyz=surface(t+0*s,b,h)
    for i in range(n+1):
        for j in range(m+1):
            pos.append(xyz[i,j]);uv.append([.504+.492*(i/n),.003+.994*(j/m)])
            if i<n and j<m:
                a=i*(m+1)+j;r=a+m+1
                faces.extend(((a,a+1,r+1),(a,r+1,r)))
    for i in range(1,n-1):
        faces.append((0,(i+1)*(m+1),i*(m+1)))
    def card(theta,beta,dt,db,width,arc,offset,frequency=6,slip=0.,strip=None):
        # Positive db = downward feathering; particles at the front comb upward.
        z=np.linspace(0,1,frequency+1)
        t=theta+dt*z+slip*np.sin(pi*z)
        b=beta+db*z+.017*np.sin(1.72*pi*z)
        # Avoid negative latitude near the crown.
        angle=t.copy(); angle[b<0]+=pi
        b=np.abs(b)
        height=thick(angle,b)*np.clip((hairline(angle)-b+.04)*5,.22,1)
        h=height+arc*np.sin(pi*z)+offset*z-.0058*(1-z)**3+.00165
        p=surface(angle,b,h)
        out=_unit(p-center)
        tangent=_unit(np.gradient(p,axis=0))
        axis=_unit(np.cross(tangent,out))
        bank=rng.uniform(-.48,.48)
        axis=axis*np.cos(bank)+out*np.sin(bank)
        wid=width*(.05+.95*np.sin(z*pi)**.83-.016*z)
        first=len(pos)
        vstrip,hstrip=divmod(int(rng.integers(0,6) if strip is None else strip),4)
        for j in range(len(p)):
            for side in [-1,1]:
                pos.append(p[j]+axis[j]*wid[j]*side*.5)
                uv.append([(hstrip+.5+.48*side)/8,(vstrip+.009+.975*z[j])/2])
            if j<len(p)-1:
                a=first+2*j
                faces.extend(((a,a+1,a+3),(a,a+3,a+2)))
    # Lift strands out of the dashed edge; separate temple sections.
    nf=26 if far else 90
    for j in range(nf):
        t=-.92+1.84*(j+rng.random())/nf
        b=hairline(t)+rng.uniform(-.040,.022)
        right=t>-.55
        card(t,b,(.5 if right else -.35)+rng.uniform(-.15,.15),rng.uniform(-.58,-.25),
             rng.uniform(.003,.008),rng.uniform(.001,.005),rng.uniform(-.001,.004),4 if far else 6,rng.uniform(-.05,.085) if right else rng.uniform(-.065,.02))
    # Dense crown with a side-part accent and waves across frontal ridges.
    if not far:
        for j in range(113):
            t=rng.uniform(-1.1,1.22);b=rng.uniform(.37,.99)
            card(t,b,rng.uniform(.30,.81)*(1 if t>-.55 else -1),
                 rng.uniform(-.55,-.18),rng.uniform(.006,.016),rng.uniform(.002,.006),rng.uniform(0,.004),5,
                 rng.uniform(-.15,.14))
        for j in range(40):
            t=rng.uniform(-.83,.88);b=hairline(t)+rng.uniform(-.041,.057)
            card(t,b,rng.uniform(.29,.67)*(1 if t>-.55 else -1),
                 rng.uniform(-.41,-.18),rng.uniform(.0018,.006),rng.uniform(.001,.006),rng.uniform(.001,.006),5,
                 rng.uniform(-.10,.1),6)
    # Taper the sides and nape with a layer of fibres crossing the undercoat.
    for side in (-1,1):
        for j in range(17 if far else 72):
            t=side*rng.uniform(.77,2.84)
            b=hairline(t)+rng.uniform(-.09,.075)
            card(t,b,side*rng.uniform(.09,.24),rng.uniform(-.37,-.15),rng.uniform(.003,.008),
                 rng.uniform(.0003,.0028),rng.uniform(-.003,.001),3,0.)
        if not far:
            for j in range(72):
                t=side*rng.uniform(.74,2.95)
                b=(hairline(t)-.05)*rng.uniform(.17,.81)
                card(t,b,side*rng.uniform(.16,.34),rng.uniform(.32,.53),rng.uniform(.008,.017),
                     rng.uniform(.0003,.0017),rng.uniform(-.0009,.0012),4,0.)
    # Fine, tapered roots where the swept forehead meets the temples.
    if not far:
        for side in (-1,1):
            for j in range(27):
                t=side*(.06+1.24*(j+rng.random())/27)
                b=hairline(t)+rng.uniform(-.006,.033)
                card(t,b,.155 if t>-.6 else -.132,-rng.uniform(.115,.243),
                    rng.uniform(.0023,.0053),.00145,.0004,5,rng.uniform(-.024,.02),6)
    pts=np.asarray(pos);idx=np.array(faces,np.int32)
    w=np.zeros((len(pts),len(rig.i)));w[:,rig.i['head']]=1.
    return [pts,np.asarray(uv),np.stack([idx,idx],axis=-1),w],fibers()
