"""Original, periodic 2.54-m rail of alluvium. Not imagery, a survey or a tire scan.
Run with NumPy, Pillow and SciPy, then bake_res.gd. RGB: signed stone luma and
surface slopes. A: desiccation margin; its actual placement is by road shader."""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

n, side = 320, 2.54
rng = np.random.default_rng(492995)
y, x = np.indices((n,n))
def filtered(scale):
    a=gaussian_filter(rng.normal(size=(n,n)),scale,mode='wrap');return a/a.std()
cluster=filtered(12)
top=np.zeros((n,n));luma=np.zeros_like(top)
# Keep most metalled road bare. Flat alluvial chips settle in small patches.
for _ in range(1400):
    i,j=rng.integers(0,n,2)
    if rng.random() > np.clip(.40+.29*cluster[j,i],.08,.91):continue
    size=np.clip(rng.lognormal(1.12,.58),1.55,8.65)  # semi-axis in texels
    theta=rng.uniform(0,6.283)
    reach=int(np.ceil(size*1.5));off=np.arange(-reach,reach+1)
    a,b=np.meshgrid(off,off)
    u=(a*np.cos(theta)+b*np.sin(theta))/size;v=(-a*np.sin(theta)+b*np.cos(theta))/(size*rng.uniform(.42,.89))
    rho=np.hypot(u,v)
    rho*=1.+.10*np.cos(3*np.arctan2(v,u)+theta)+.07*np.sin(5*np.arctan2(v,u)-theta)
    face=np.clip((1.-rho)*4.,0.,1.)
    profile=np.sqrt(np.maximum(0.,1.-rho**2))*rng.uniform(.75,2.2)
    index=np.ix_((j+off)%n,(i+off)%n)
    under=top[index];new=profile>under
    rim=np.exp(-((rho-1.02)*6.4)**2)
    col=rng.uniform(-.13,.38)+.12
    luma[index]=np.where(new,col*face-.115*rim,luma[index]-.095*rim*(under<.05))
    top[index]=np.maximum(under,profile)
def grad(a,i):return (np.roll(a,-1,axis=i)-np.roll(a,1,axis=i))*.5
h=gaussian_filter(top,.43,mode='wrap');sx=-grad(h,1);sy=-grad(h,0)
# Discontinuous flaking clay lobes (roughly 9–23 cm). A bank-level mask in
# the shader admits these only where a dry shoulder, not water/traffic, exists.
seeds=rng.uniform(0,n,(220,2))
q=np.stack(((x+filtered(3)*.82)%n,(y+filtered(3)*.82)%n),axis=-1)
d=cKDTree(seeds,boxsize=n).query(q,k=2)[0];gap=d[...,1]-d[...,0]
fault=np.exp(-((gap/.92)**2)) * np.clip(.47+.95*filtered(13),0,1)
channels=np.stack((.5+luma,.5+.64*sx,.5+.64*sy,fault),axis=-1)
Image.fromarray((255*np.clip(channels,0,1)).round().astype('uint8'),'RGBA').save(sys.argv[1])
