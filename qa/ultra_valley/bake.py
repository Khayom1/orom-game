"""Offline, no runtime dependencies. Arguments: little-endian Float32 1024² DEM and output directory.
See README for exact projection/extent. Only the baked original art is distributed.
"""
from pathlib import Path
from math import radians
import json,sys
import numpy as np
from scipy.ndimage import map_coordinates,gaussian_filter,maximum_filter,gaussian_filter1d
from PIL import Image,ImageDraw
root=Path(__file__).resolve().parents[2]
out=Path(sys.argv[2]); dem=np.fromfile(sys.argv[1],'<f4').reshape(1024,1024)
assert 349<dem[512,512]<365
H,W=128,2048
# Polar distance from mosque, r in metres. z+ = south; skyline UV is atan(x,-z)/tau+.5.
r=np.arange(4800,30001,30,dtype=np.float32)[None,:]
az=(np.arange(W)[:,None]+.5)/W*(2*np.pi)-np.pi
coords=np.array([511.5-np.cos(az)*r/60,511.5+np.sin(az)*r/60])
sample=lambda a:map_coordinates(a,coords,order=1,mode='nearest')
height=sample(dem)
angle=np.arctan2(height-357.-r*r/(2*6371000),r)
gx=sample(np.gradient(dem,60.,axis=1));gz=sample(np.gradient(dem,60.,axis=0))
# Highlight facing slopes of the existing afternoon key; concavity reveals folded foothills.
facing=(.616-gx*.714+gz*.333)/np.sqrt(1+gx*gx+gz*gz)
rel=sample(dem-gaussian_filter(dem,4.))
shade=np.clip(.5+(facing-.616)*1.82+np.tanh(rel/13)*.14,.02,.98)
maxa=np.maximum.accumulate(angle,axis=1)
polar=np.zeros((H,W,3),dtype=np.float32)
angles=(np.arange(H)+.5)/H*.25-.065
for i in range(W):
  ix=np.searchsorted(maxa[i],angles); valid=ix<r.size
  ix=np.minimum(ix,r.size-1)
  polar[:,i,0]=np.where(valid,shade[i,ix],.5)
  polar[:,i,1]=np.where(valid,(r[0,ix]-4800)/25200.,1.)
  polar[:,i,2]=np.where(valid,1.,0.)
Image.fromarray(np.uint8(polar*255+.5)).save(out/'ridge.png')
# Authored kitchen-garden beds. Never draw cultivation across mapped buildings, routes, home pads.
rows=json.loads((root/'assets/yozgand_real/garden_rows.json').read_text())
world=json.loads((root/'game/yozgand/yozgand.json').read_text())
homes=json.loads((root/'world/yozgand/family_sites.json').read_text())
n=512; x,z=np.meshgrid((np.arange(n)+.5)*920/n-360,(np.arange(n)+.5)*920/n-505)
packed=np.zeros((n,n,3),dtype=np.float32);packed[:,:,1]=.5
for rec in rows:
 if rec['kind']!='rear_crop':continue
 cx,cz=rec['p'];w,h=rec['size'];rad=radians(rec['yaw']);cs,sn=np.cos(rad),np.sin(rad)
 xp=x-cx;zp=z-cz;ux=xp*cs+zp*sn;uz=-xp*sn+zp*cs
 interior=np.minimum(w*.5-abs(ux),h*.5-abs(uz))
 mask=interior>0
 packed[:,:,0]=np.maximum(packed[:,:,0],np.clip(interior/4,0,1))
 packed[:,:,1]=np.where(mask,rad/np.pi+.5,packed[:,:,1])
 # Width of plots, cross aisle and pair of cushion beds are game materials, not a land-ownership map.
 distal=np.minimum(abs(uz+h*.22),abs(uz-h*.25))
 bed=np.clip((distal-.72)/1.05,0,1)
 packed[:,:,2]=np.where(mask,bed,packed[:,:,2])
xy=lambda p:((p[0]+360)*n/920,(p[1]+505)*n/920)
cover=Image.new('L',(n,n));draw=ImageDraw.Draw(cover)
for b in world['buildings']:draw.polygon([xy(p) for p in b['footprint']],fill=255)
for road in world['roads']:draw.line([xy(p) for p in road['points']],fill=255,width=max(2,round((road['width_m']+4)*n/920)))
for pad in homes['pads']+[site['pad'] for site in json.loads((root/'game/yozgand/civic.json').read_text())]:
 if 'size' not in pad:continue
 c=np.array(pad['center']);w,h=np.array(pad['size'])/2;rad=float(pad.get('yaw',0))
 cs,sn=np.cos(rad),np.sin(rad); pts=[]
 for a,b in [(-w,-h),(w,-h),(w,h),(-w,h)]:pts.append(xy(c+[cs*a+sn*b,-sn*a+cs*b]))
 draw.polygon(pts,fill=255)
blocked=gaussian_filter(maximum_filter(np.asarray(cover)/255.,size=3),.55)
packed[:,:,0]*=1-blocked
packed[packed[:,:,0]<.01]=[0,.5,0]
Image.fromarray(np.uint8(np.clip(packed,0,1)*255+.5)).save(out/'beds.png')
