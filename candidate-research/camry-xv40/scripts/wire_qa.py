import json,struct,sys,math,numpy as np
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
p=Path(sys.argv[1]);out=Path(sys.argv[2]);out.mkdir(exist_ok=True,parents=True)
f=p.open('rb');f.read(12);ln,_=struct.unpack('<II',f.read(8));g=json.loads(f.read(ln));ln,_=struct.unpack('<II',f.read(8));buf=f.read(ln)
ct={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1',5120:'i1',5122:'<i2'};dd={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def access(ai):
 a=g['accessors'][ai];v=g['bufferViews'][a['bufferView']];dt=np.dtype(ct[a['componentType']]);sz=dd[a['type']];off=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',dt.itemsize*sz)
 return np.ndarray((a['count'],sz),dtype=dt,buffer=buf,offset=off,strides=(stride,dt.itemsize)).copy()
def mat(n):
 if 'matrix' in n:return np.array(n['matrix']).reshape(4,4).T
 t=np.asarray(n.get('translation',[0,0,0]));s=np.asarray(n.get('scale',[1,1,1]));x,y,z,w=n.get('rotation',[0.,0.,0.,1.]);m=np.eye(4);m[:3,:3]=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])@np.diag(s);m[:3,3]=t;return m
parts=[];stations={}
def visit(i,parent):
 n=g['nodes'][i];m=parent@mat(n);nname=n.get('name','');
 if nname in ('WheelFL','WheelFR','WheelRL','WheelRR'):stations[nname]=m[:3,3]
 if 'mesh' in n:
  for pr in g['meshes'][n['mesh']]['primitives']:
   if 'indices' not in pr:continue
   v=access(pr['attributes']['POSITION']);w=v@m[:3,:3].T+m[:3,3];fa=access(pr['indices']).ravel().reshape(-1,3);name=g['materials'][pr['material']]['name'];parts.append((nname,name,w,fa))
 for c in n.get('children',[]):visit(c,m)
for i in g['scenes'][g.get('scene',0)]['nodes']:visit(i,np.eye(4))
# Full metal exterior (excluding mirror, lights, pull handles and sill add-ons) actual vertex extents.
body=[v for name,ma,v,fa in parts if ('metallic' in ma.lower() and any(s in name.lower() for s in ['door','quarter','fascia','wing','hood','roof','trunk','rocker','structural']))]
allv=np.concatenate([a[2] for a in parts]);bodyv=np.concatenate(body)
roof=bodyv[:,1].max();wheelbase=float(abs(stations['WheelFL'][2]-stations['WheelRL'][2]));front_track=float(abs(stations['WheelFL'][0]-stations['WheelFR'][0]));rear_track=float(abs(stations['WheelRL'][0]-stations['WheelRR'][0]));full=(allv.max(0)-allv.min(0)).tolist();bodydim=(bodyv.max(0)-bodyv.min(0)).tolist()
metrics={'candidate':p.name,'axes':'Godot XYZ (X lateral, Y up, Z rearward)','whole_envelope_m':full,'pressed_body_only_m':bodydim,'roof_height_m':float(roof),'wheel_station_global':{k:v.tolist() for k,v in stations.items()},'wheelbase_m':wheelbase,'front_track_m':front_track,'rear_track_m':rear_track,'triangles':sum(len(a[3]) for a in parts),'min_ground_height_m':float(allv[:,1].min()),'materials':len(g['materials']),'mesh_surfaces':len(parts)};(out/'geometry-measurements.json').write_text(json.dumps(metrics,indent=2));print(json.dumps(metrics,indent=2))
# Four view orthographic line proof. Lines trace actual glTF exported geometry (not OEM drawing, not an AI generated visual).
W,H=1600,1080;im=Image.new('RGB',(W,H),(240,245,249));d=ImageDraw.Draw(im);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16);head=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',25)
d.text((30,18),'TOYOTA CAMRY XV40 — authored model geometry / actual glTF orthographic projection',font=head,fill=(19,41,63))
d.text((32,50),f'Wheelbase measured {wheelbase*1000:.1f} mm; factory 2775 mm | track {front_track*1000:.1f}/{rear_track*1000:.1f} mm | triangles {metrics["triangles"]:,}  |  isolated candidate',font=font,fill=(59,87,102))
# Each projection includes visible structural panel triangulation and wheel silhouettes; no hidden cabin clutter.
angles=[('LEFT SIDE',(2,1),0,-1),('TOP',(2,0),1,1),('FRONT',(0,1),2,-1),('REAR',(0,1),2,1)]
for i,(label,ax,depth,sg) in enumerate(angles):
 x0=30+(i%2)*785;y0=90+(i//2)*485;ww=754;hh=440;d.rounded_rectangle((x0,y0,x0+ww,y0+hh),radius=12,fill=(250,252,253),outline=(188,205,216));d.text((x0+16,y0+12),label,font=font,fill=(27,54,80))
 a=allv[:,ax];lo=a.min(0);hi=a.max(0);s=min((ww-60)/(hi[0]-lo[0]),(hh-64)/(hi[1]-lo[1]));mid=(lo+hi)/2;ctr=np.array([x0+ww/2,y0+hh/2+10]);
 for name,ma,v,fa in parts:
  name_=name.lower()
  if 'cabin' in name_ or 'needle' in name_ or 'steering' in name_:continue
  if len(fa)>20000:continue
  face=v[fa];norm=np.cross(face[:,1]-face[:,0],face[:,2]-face[:,0]);visible=norm[:,depth]*sg>1e-12;fa=fa[visible]
  xy=(v[:,ax]-mid)*s;xy[:,1]*=-1;xy+=ctr
  color=(75,128,150) if any(z in ma.lower() for z in ('metallic','glass')) else (101,113,119)
  # Unique visible edges only to avoid over-darkening.
  es=np.unique(np.sort(np.concatenate([fa[:,[0,1]],fa[:,[1,2]],fa[:,[0,2]]],axis=0),axis=1),axis=0)
  for j,k in es:d.line([tuple(xy[j]),tuple(xy[k])],fill=color,width=1)
 d.text((x0+14,y0+hh-30),'Actual exported geometry, no reference photo overlay',font=font,fill=(77,92,101))
im.save(out/'authored-geometry-orthographic.png')
