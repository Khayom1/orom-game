"""Convert the exact CC0 scanned cabin maps into compact tileable mobile PBR inputs."""
from pathlib import Path
import sys, io, zipfile, numpy as np
from PIL import Image
out=Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True)
z=zipfile.ZipFile(sys.argv[1]);res=1024

def read(n):return Image.open(io.BytesIO(z.read('leather-source/'+n))).convert('RGB').resize((res,res),Image.Resampling.LANCZOS)
# Retain actual scanned grain and pore pattern. Convert white source into black leather.
a=np.asarray(read('leather_white_diff_4k.jpg'),dtype=np.float32)/255
v=a.mean(2); v=(v-v.mean())/max(1e-4,v.std());rgb=np.clip(.155+.025*v,0.075,.29)
Image.fromarray((np.repeat(rgb[:,:,None],3,axis=2)*255).astype('u1')).save(out/'leather_color.jpg',quality=91,optimize=True)
read('leather_white_nor_gl_4k.jpg').save(out/'leather_normal.png',optimize=True)
a=np.asarray(read('velour_velvet_diff_4k.jpg'),dtype=np.float32).mean(2)/255;u=(a-a.mean())/max(1e-5,a.std());rgb=np.clip(.20+.035*u,.085,.34)
Image.fromarray(np.uint8(np.dstack([rgb*.96,rgb,rgb*1.03])*255)).save(out/'velour_color.jpg',quality=90,optimize=True)
h=np.asarray(read('velour_velvet_disp_4k.jpg'),dtype=np.float32).mean(2)/255

def normal(h,strength):
 gy,gx=np.gradient(h);n=np.stack([-gx*strength,-gy*strength,np.ones_like(h)],axis=2);n/=np.maximum(np.linalg.norm(n,axis=2,keepdims=True),1e-5)
 return Image.fromarray(np.uint8((n*.5+.5)*255))
normal(h,3.8).save(out/'velour_normal.png',optimize=True)
# Source cinematic carbon is a procedural 2x2 satin weave. Preserve its weave via a tiny tile rather than a costly shader graph.
y,x=np.indices((512,512),dtype=np.float32);xx=x/32;yy=y/32;warp=((np.floor(xx)-np.floor(yy))%4)<2
fiber=np.where(warp,.75+.25*np.cos(2*np.pi*yy*7),.75+.25*np.cos(2*np.pi*xx*7));ridge=np.where(warp,np.sin(np.pi*(xx%1))**.55,np.sin(np.pi*(yy%1))**.55);h=.55*ridge+.16*fiber
c=np.clip(.068+.105*ridge+.014*fiber,0,.3)
Image.fromarray(np.uint8(np.dstack([c*.96,c,c*1.03])*255)).save(out/'carbon_color.jpg',quality=90,optimize=True)
normal(h,1.5).save(out/'carbon_normal.png',optimize=True)
print('Six mobile texture inputs from two real CC0 scans and source-style procedural weave',sum(f.stat().st_size for f in out.iterdir()))
