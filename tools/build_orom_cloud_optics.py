"""Bake original, static atmospheric optical-depth data (not a sky photograph).
Run from repository root: python tools/build_orom_cloud_optics.py
RGB = low cloud extinction, local sun-facing relief, upper filament extinction.
One linear, mipmapped fetch; azimuth wraps, zenith is continuous.
"""
import numpy as np
from PIL import Image

W,H=1536,256
a,h=np.meshgrid(((np.arange(W)+.5)/W-.5)*2*np.pi,(np.arange(H)+.5)/H*np.pi/2)
x=np.sin(a)*np.cos(h); z=-np.cos(a)*np.cos(h); y=np.sin(h)
rng=np.random.default_rng(36844)
lattice=rng.random((256,256))
def noise(x,y):
    u=np.floor(x).astype(int); v=np.floor(y).astype(int)
    fx=x-u; fy=y-v; fx=fx*fx*(3-2*fx); fy=fy*fy*(3-2*fy)
    def g(i,j):return lattice[(v+j)%256,(u+i)%256]
    return (g(0,0)*(1-fx)+g(1,0)*fx)*(1-fy)+(g(0,1)*(1-fx)+g(1,1)*fx)*fy
def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0.,1.)
    return t*t*(3-2*t)
def fractal(p,q):
    d=0
    for f,v in [(1,.49),(2,.24),(4,.14),(8,.076),(16,.036),(32,.018)]:
        d+=v*noise(f*p+f*.71, f*q-f*.43)
    return d
# Perspective projects a broken cloud deck; angular distortion is finite
# at the horizon. A separate high streak layer has its own coordinates.
p=(x*.93-z*.37)/(y+.21)*2.58+4.46
q=(z*.93+x*.37)/(y+.21)*2.30-3.52
p,q=p+.94*(noise(p*.63-8,q*.72+2)-.5),q+.63*(noise(p*.54+17,q*.63-3)-.5)
f=fractal(p,q)
cover=smooth(.455,.635,f)*smooth(.028,.18,y)
# Baked single-scatter proxy for this region's fixed clear-day directional key.
# At sun azimuth +115 degrees, sample optical depth upstream of each patch.
up=fractal(p-.065,q+.09)
direction=np.clip(.54+(f-up)*4.+(f-.51)*.86,0,1)
tx=(x*.39+z*.92)/(y+.24)*4.; ty=(x*.92-z*.39)/(y+.24)*1.25
veil=smooth(.47,.78,fractal(tx+.68*noise(tx*.4,ty*.7),ty))*.78*smooth(.045,.28,y)
data=np.stack([cover,direction,veil],axis=-1)
Image.fromarray((np.clip(data,0,1)*255+.5).astype('uint8'),'RGB').save('game/yozgand/clear_sky_optics.png',optimize=True)
