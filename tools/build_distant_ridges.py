#!/usr/bin/env python3
"""Bake original periodic alpine ridge silhouettes and relief for the lake sky.

This is original procedural scenery, not a photograph or claimed real location.
A single colour/coverage atlas is shared by direct view and water reflections.
No photographed sky is colour-keyed, so tree ghosts and blue holes cannot remain.
"""
from pathlib import Path
import hashlib,json
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d,gaussian_filter,map_coordinates
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'assets/surfaces'
W,H=4096,512
rng=np.random.default_rng(504051)
MAX_ELEV=.34;MIN_ELEV=-.018
x=np.arange(W,dtype=np.float32)/W
h=np.linspace(MAX_ELEV,MIN_ELEV,H,dtype=np.float32)[:,None]
def periodic_noise(sigmas,falloff=.6):
 values=np.zeros(W)
 for i,sigma in enumerate(sigmas):
  row=gaussian_filter1d(rng.normal(size=W),sigma,mode='wrap')
  values+=falloff**i*row/max(1e-7,np.std(row))
 return values/(sum(falloff**(i*2) for i in range(len(sigmas)))**.5)
color=np.zeros((H,W,3),dtype=np.float32);alpha=np.zeros((H,W),dtype=np.float32)
# Detailed relief is baked once; the runtime uses one texture lookup per ray.
y=np.arange(H,dtype=np.float32)[:,None]/H
u=x[None,:]
relief=np.zeros((H,W),dtype=np.float32)
for i,sigma in enumerate([23,11,5,2.2,.9]):
 layer=gaussian_filter(rng.normal(size=(H,W)),(sigma*.35,sigma),mode=('reflect','wrap'))
 relief+=.56**i*layer/(np.std(layer)+1e-7)
relief/=2.3
strata=(np.sin(u*910+y*64+relief*1.7)*.3+np.sin(u*1700-y*95+relief*2.8)*.15)
profiles=[]
for index,(base,amplitude,basecolor,haze) in enumerate([
 (.177,.054,(.46,.52,.54),.52),(.112,.038,(.34,.39,.37),.29),(.050,.022,(.235,.305,.285),.08)]):
 profile=base+amplitude*periodic_noise([W/28,W/75,W/180,W/500],.54)
 profile=np.maximum(profile,.023 if index else .10)
 profile=np.minimum(profile,.31)
 # Local sharp peaks interrupt smooth foothills while keeping wrap continuity.
 ridge_detail=periodic_noise([32,12,4,1.8],.62)
 profile+=np.maximum(ridge_detail,0)**.75*(.0055 if index<2 else .0028)
 profiles.append(profile)
 # A retreating slope above each valley produces visible gully shading.
 slope=np.gradient(gaussian_filter1d(profile,40,mode="wrap"))*W
 # Warp the drainage direction toward the valleys. A column-wise derivative
 # would paint artificial vertical streaks across the whole mountain face.
 relative=np.clip(h/(profile[None,:]+1e-6),0,1)
 warp=(1-relative)**1.6*(55*np.sin(u*74+y*9)+25*relief)
 coordinates=np.mod(np.arange(W)[None,:]+warp,W)
 facing=map_coordinates(slope,[coordinates],order=1,mode="wrap")
 gully=np.sin(coordinates*(.075+index*.011)+y*46+relief*2.8)
 light=np.clip(.91+.075*np.tanh(facing)+relief*.13+gully*.025+strata*.035,.64,1.16)
 c=np.ones((H,W,3),dtype=np.float32)*np.array(basecolor)[None,None,:]
 ochre=np.clip(relief*.30+strata*.20,0,.40)
 c=c*(1-ochre[:,:,None])+np.array([.48,.39,.29])[None,None,:]*ochre[:,:,None]
 c*=light[:,:,None]
 # Small snow shelves on the distant high ridges, not a constant white cap.
 if index==0:
  line=.205+relief*.009+np.sin(u*129)*.004
  snow=np.clip((h-line)*65,0,1)*np.clip((h/(profile[None,:]+1e-6)-.72)*12,0,1)
  snow*=np.clip(.75+relief*.35+strata*.25,0,1)
  c=c*(1-snow[:,:,None])+np.array([.82,.87,.88])[None,None,:]*snow[:,:,None]*light[:,:,None]
 # More atmosphere at the base provides depth between independent ridge chains.
 atmospheric=haze+np.clip((1-h/(profile[None,:]+1e-6))*.11,0,.11)
 c=c*(1-atmospheric[:,:,None])+np.array([.54,.66,.74])[None,None,:]*atmospheric[:,:,None]
 coverage=np.clip((profile[None,:]-h)/(.65*(MAX_ELEV-MIN_ELEV)/H)+.5,0,1)
 color=color*(1-coverage[:,:,None])+c*coverage[:,:,None]
 alpha=np.maximum(alpha,coverage)
# Premultiplied edge colours would be multiplied again by the shader's blend.
# Recover straight alpha only where terrain is present.
color=np.divide(color,np.maximum(alpha[:,:,None],1e-6),out=color,where=alpha[:,:,None]>.0)
rgba=np.dstack((np.clip(color,0,1),alpha));data=(rgba*255).round().astype('uint8')
out=OUT/'distant_ridges.png';Image.fromarray(data,'RGBA').save(out,optimize=True)
manifest={'name':'OROM alpine lake distant ridges','source':'tools/build_distant_ridges.py','creator':'OROM project','license':'CC0-1.0','method':'original deterministic periodic layered profiles with baked rock relief, atmospheric depth and snow shelves','location':'fictional; not a photographic replica of Sarband','dimensions':[W,H],'angular_y_bounds':[MIN_ELEV,MAX_ELEV],'file':out.name,'bytes':out.stat().st_size,'sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'runtime':'one shared atlas lookup for direct sky and reflected mountain silhouettes; no extra mesh or draw call','notes':'Distant scenery is not traversable. Existing separate Poly Haven HDR is retained only as broad lighting data.'}
(OUT/'distant_ridges.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps(manifest))
