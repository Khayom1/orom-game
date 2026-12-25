#!/usr/bin/env python3
"""Use the original public-domain W202 photograph; never sample body/plate/emblem pixels."""
import hashlib,sys
from pathlib import Path
from PIL import Image,ImageOps
import numpy as np

def bake(photo):
 if hashlib.sha256(photo.read_bytes()).hexdigest() != '13d4520904ad6134799c53d636e3aae93a83aeee966a68741a1959de1be69254':
  raise SystemExit('Use Ben griffiths uk original 2094 x 1239 W202 - C class.jpg; see W202.md')
 im=Image.open(photo).convert('RGB')
 atlas=Image.new('RGB',(512,256),'white')
 # Clockwise in captured source coordinates: top-left, top-right, bottom-right, bottom-left.
 # The lamp outer amber and inner reflector have different local perspective.
 def warp(points,w,h):
  dst=((0,0),(w,0),(w,h),(0,h)); A=[]; b=[]
  for (u,v),(x,y) in zip(dst,points):
   A.extend([[u,v,1,0,0,0,-x*u,-x*v],[0,0,0,u,v,1,-y*u,-y*v]]);b.extend([x,y])
  return im.transform((w,h),Image.Transform.PERSPECTIVE,np.linalg.solve(A,b),Image.Resampling.BICUBIC)
 amber=warp(((1128,777),(1224,738),(1269,852),(1144,844)),58,104)
 white=warp(((1248,732),(1430,717),(1494,815),(1287,846)),166,104)
 lamp=Image.new('RGB',(224,104));lamp.paste(amber);lamp.paste(white,(58,0))
 grille=warp(((1538,708),(1848,637),(1862,743),(1569,827)),224,104)
 def tile(src,x,y,kind):
  a=np.asarray(src,dtype=float)/255.
  # Compress incident sun, neutralize the photographed colour cast on reflector glass;
  # keep actual reflector pattern and isolated original amber, never bake emission.
  if kind=='lamp':
   lum=a@np.array([.2126,.7152,.0722]); grey=np.clip((lum-.48)*.81+.55,.09,.85)
   a[:,:58]=np.minimum(a[:,:58]**1.20*.82+.014,.85);a[:,58:]=grey[:,58:,None]*np.array([.984,1,1.015])
  else:
   lum=a@np.array([.2126,.7152,.0722]);grey=np.clip(.035+.87*lum**1.2,.065,.82);a=grey[:,:,None]*np.array([.97,1,1.01])
  ar=np.uint8(np.clip(a,0,1)*255+.5); pad=8
  atlas.paste(Image.fromarray(np.pad(ar,((pad,pad),(pad,pad),(0,0)),mode='edge')),(x-pad,y-pad))
 tile(lamp,16,16,'lamp');tile(grille,272,16,'grille')
 return atlas
if __name__=='__main__':
 bake(Path(sys.argv[1])).save(sys.argv[2],optimize=True)
