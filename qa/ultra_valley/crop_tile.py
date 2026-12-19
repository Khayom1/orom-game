"""Original metres-based crop relief, not a photo/atlas of a real species. Input: output PNG path."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image
rng=np.random.default_rng(736251)
n=256; w=4.8; h=2.76
U,V=np.meshgrid((np.arange(n)+.5)*w/n,(np.arange(n)+.5)*h/n)
canopy=np.zeros((n,n)); faces=canopy.copy(); contact=canopy.copy()
def wrap(v,l):return (v+l*.5)%l-l*.5
for row in range(2):
 a=-.05
 while a<w-.06:
  step=rng.uniform(.275,.43)
  a+=step
  if a>=w-.045 or rng.random()<.095:continue
  cx=a;cy=h*row*.5+rng.uniform(-.12,.12);size=rng.uniform(.68,1.18)
  dx=wrap(U-cx,w);dy=wrap(V-cy,h)
  contact=np.maximum(contact,.7*np.exp(-((dx-.016)**2/.028+(dy-.028)**2/.017)/(size**2)))
  phase=rng.uniform(0.,6.28)
  for j in range(rng.integers(5,10)):
   angle=phase+j*2.4+rng.uniform(-.3,.3)
   u=dx*np.cos(angle)+dy*np.sin(angle);v=-dx*np.sin(angle)+dy*np.cos(angle)
   L=rng.uniform(.105,.225)*size;B=rng.uniform(.024,.051)*size
   t=np.clip(u/L,0.,1.);width=(np.sin(t*np.pi)**.7)*B
   curl=(t**1.5)*rng.uniform(-.045,.045);lateral=abs(v-curl)
   leaf=np.clip((width-lateral)/.009+.35,0,1)*(u>0)*(u<L)
   # Origin darker, sun-facing half and midrib lighter, pointed tips as in broad leaves.
   tone=.37+.35*t+.14*(v>curl)+.11*np.exp(-lateral/.007)+rng.uniform(-.09,.09)
   faces=np.where(leaf>canopy*.68,np.maximum(faces*canopy,leaf*tone)/np.maximum(leaf,.001),faces)
   canopy=np.maximum(canopy,leaf)
out=np.stack([canopy,np.clip(faces,0,1)*canopy,contact],axis=-1)
Image.fromarray(np.uint8(np.clip(out,0,1)*255+.5)).save(sys.argv[1])
