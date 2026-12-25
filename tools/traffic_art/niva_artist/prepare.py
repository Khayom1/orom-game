#!/usr/bin/env python3
"""Normalize the artist's original closed Niva panels and preserve provenance."""
import sys,json,struct,hashlib,io,math,os
from pathlib import Path
from PIL import Image
import numpy as np

SOURCE_HASH='cccd87352a0d6fbbbb6d3258d2fa46b9c03a91f870bed120e0731048409fa4f9'
src=Path(sys.argv[1]);out=Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True)
raw=src.read_bytes();assert hashlib.sha256(raw).hexdigest()==SOURCE_HASH
n=int.from_bytes(raw[12:16],'little');g=json.loads(raw[20:20+n]);buf=raw[n+28:]
def view(i):
 a=g['bufferViews'][i];return buf[a.get('byteOffset',0):a.get('byteOffset',0)+a['byteLength']]
def acc(i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']]
 d={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]
 size={'VEC3':3,'VEC2':2,'VEC4':4,'SCALAR':1}[a['type']]
 return np.ndarray((a['count'],size),dtype=d,buffer=view(a['bufferView']),offset=a.get('byteOffset',0),strides=(v.get('byteStride',np.dtype(d).itemsize*size),np.dtype(d).itemsize)).copy()
# Artist took the doors, hood and tailgate into showcase positions by
# assigning a shared rotation/translation to their assembly empties.
# Their *original rest-space* vertices remain precisely aligned.
names=[str(x.get('name','')) for x in g['nodes']]
canonical=np.array(g['nodes'][15]['matrix']).reshape(4,4).T
def mtx(k):
 m=g['nodes'][k];s=np.array(m.get('matrix',np.eye(4).T.flatten())).reshape(4,4).T
 return s
parents={c:i for i,n in enumerate(g['nodes']) for c in n.get('children',[])}
def close(i):
 n=names[i];m=mtx(i)
 if "mesh" in g["nodes"][i]:return m
 if n.startswith(('karosse_motorhaube','karosse_kofferraumklappe','gummi_r��ckscheibe','metall_r��ckscheibe','r��ckscheibe_halter.001')) or n=='r��ckscheibe':
  return canonical
 if n.startswith(('schutzbleche.001','scheibe_seite_vorne','gummi_scheibe_seite-vorne','metall_scheibe_seite_vorne','t��rgriff')):return canonical
 return m
def world(i):
 return world(parents[i])@close(i) if i in parents else close(i)
parts=[]
for i,node in enumerate(g['nodes']):
 if 'mesh' not in node:continue
 name=names[parents[i]];parent=parents[i]
 # Mirror set on the open door has a second rotation. The other original
 # complete mirror is closed and can be reflected across the centre plane.
 if name in ['au��enspiegel','au��enspiegel.002','au��enspiegel.003','Cube.047',
             'schutzbleche.004','scheibe_seite_vorne.002','gummi_scheibe_seite-vorne.001',
             'metall_scheibe_seite_vorne.002','t��rgriff.002','r��ckscheibe_halter','r��ckscheibe_halter.001']:continue
 for prim in g['meshes'][node['mesh']]['primitives']:
  p=acc(prim['attributes']['POSITION']);p=(np.column_stack([p,np.ones(len(p))])@world(i).T)[:,:3];p=p*np.array([-1.,1.,-1.]);f=acc(prim['indices']).reshape(-1,3).astype('i4');uv=acc(prim['attributes']['TEXCOORD_0']);mat=prim.get('material',0)
  parts.append([name,p,f,uv,mat])
  if name.startswith(('au��enspiegel.004','au��enspiegel.005','au��enspiegel.006')) or name in [
      'schutzbleche.001','scheibe_seite_vorne','scheibe_seite_vorne.003','gummi_scheibe_seite-vorne',
      'metall_scheibe_seite_vorne','t��rgriff']:
   q=p.copy();q[:,0]*=-1;parts.append([name+'_mirror',q,f[:,::-1].copy(),uv.copy(),mat])
# Current source coordinates are +Y up, -Z front.
t=[x for x in parts if x[0]=='tire'][0];fr=t[1];rr=[x for x in parts if x[0]=='tire.002'][0][1]
wheelx=(np.max(fr[:,0])+np.min(fr[fr[:,0]>0,0]))*.5
fy=(fr[:,1].min()+fr[:,1].max())*.5;radius=(fr[:,1].max()-fr[:,1].min())*.5
fz=(fr[:,2].min()+fr[:,2].max())*.5;rz=(rr[:,2].min()+rr[:,2].max())*.5
scale_x=.743/wheelx;scale_y=.3488/radius;zc=np.array([-212.062,fz,rz,211.876]);zr=np.array([-1.87,-1.1892,1.0531,1.87])
print('SOURCE_AXLES',wheelx,fy,radius,fz,rz,'scaleXY',scale_x,scale_y,'sourceZ',zc,'destZ',zr)
assert abs(fz+136.14)<2 and abs(rz-112.12)<2
def map_body(v):
 q=v.copy();q[:,0]*=scale_x;q[:,1]=(q[:,1]-fy)*scale_y+.3488
 # Piecewise body fit maps original axle and bumper landmarks to the
 # collision hull while preserving authored body geometry between them.
 q[:,2]=np.interp(q[:,2],zc,zr);return q
def map_wheel(p,front,side):
 z=fz if front else rz;z2=-1.1892 if front else 1.0531
 q=p.copy();q[:,0]=(p[:,0]-wheelx*side)*scale_y+side*.743;q[:,1]=(p[:,1]-fy)*scale_y+.3488;q[:,2]=(p[:,2]-z)*scale_y+z2
 return q
# Authored PBR, four guarded texture tiles with main coachwork & trim at
# ~1000px; smaller interior material regions at ~500px. No photo substitution.
# Base colour, packed metal/rough and tangent normal remain paired.
slots={0:(0,0,1024,0),1:(0,0,1024,0),4:(1024,0,1024,9),2:(0,1024,512,3),3:(512,1024,512,6),7:(1024,1024,512,12),5:(1536,1024,512,None),6:(0,0,1024,0)}
for mapindex,fname in enumerate(['base.png','orm.png','normal.png']):
 if os.environ.get('NIVA_REUSE_ATLAS')=='1' and (out/fname).is_file():continue
 atlas=Image.new('RGB',(2048,2048),(128,128,255) if mapindex==2 else (200,150,0) if mapindex==1 else (200,200,200))
 seen=set()
 for (x,y,w,start) in slots.values():
  if (x,y) in seen:continue
  seen.add((x,y));pad=6
  if start is not None:
   im=Image.open(io.BytesIO(view(g['images'][start+mapindex]['bufferView']))).convert('RGB').resize((w-2*pad,w-2*pad),Image.Resampling.LANCZOS)
  else:
   im=Image.new('RGB',(w-2*pad,w-2*pad),(128,128,255) if mapindex==2 else (255,47,255) if mapindex==1 else (71,71,71))
  # Exact guard texels for mip chain; UV clamps stay inside source tile.
  rgb=np.asarray(im).copy()
  if start==9 and mapindex==0:
   f=rgb.astype(np.float32)/255.;red,green,blue=f.transpose(2,0,1)
   sel=np.clip((np.minimum(red,green)-blue-.12)/.28,0,1)*np.clip((green-.40)/.26,0,1)*np.clip(1-abs(red-green)/.25,0,1)
   # Preserve actual original brightness variations and corrosion pattern.
   muted=f*np.array([.80,.84,1.])+np.array([.018,.025,.19])
   rgb=np.uint8(np.clip(f*(1-sel[:,:,None])+muted*sel[:,:,None],0,1)*255+.5)
  atlas.paste(Image.fromarray(np.pad(rgb,((pad,pad),(pad,pad),(0,0)),mode='edge')),(x,y))
 atlas.save(out/fname,optimize=True)
def mapped(uv,mat):
 x,y,w,s=slots[mat];u=np.clip(uv,0,1)
 return (u*np.array([w-13,w-13])+np.array([x+6.5,y+6.5]))/2048.
objects={};manifest=[]
def emit(name,p,f,uv,mat,group,ratio):
 if len(f)==0:return
 # Source GLTF v grows down; Blender's UV origin is bottom-left.
 uv=mapped(uv,mat);uv[:,1]=1.-uv[:,1]
 # Axis conversion from new right-handed Godot Y-up to Blender Z-up.
 q=np.stack([p[:,0],-p[:,2],p[:,1]],1)
 idx=len(manifest);key='part'+str(idx)
 objects[key+'_p']=q.astype('f4');objects[key+'_f']=f;objects[key+'_uv']=uv.astype('f4')
 manifest.append([key,name,group,ratio,len(f)])
for name,p,f,uv,mat in parts:
 bb0,bb1=p.min(0),p.max(0);center=(bb0+bb1)*.5
 if name in ['tire','tire.002','Circle.002','Circle.003']:
  front=name in ['tire','Circle.003']
  for side in [-1,1]:
   fs=f[(p[f,0].mean(1)*side)>0]
   group='Wheel'+('F' if front else 'R')+('L' if side<0 else 'R')
   emit(name,map_wheel(p,front,side),fs,uv,mat,group,.38 if name.startswith('tire') else .15)
  continue
 # Remove covered presentation-only engine/axle geometry, never the body.
 if mat==3 and (bb1[2]<-88 or bb1[1]<47):continue
 if mat==5 and bb1[2]<-88:continue
 glass=name.removesuffix('_mirror') in ['scheibe_seite_hinten','scheibe_seite_vorne','scheibe_seite_vorne.002','scheibe_seite_vorne.003','r��ckscheibe']
 # Front glass object shares a high-density weathered mesh. Preserve full
 # windshield contour and source frame details, but use glazing transparency.
 if name in ['front_scheibe','metall_frontscheibe']:glass=True
 q=map_body(p);ratio=.60
 if name=='karosse_r��ckscheibe':ratio=.071
 elif name.startswith('design_metall'):ratio=.046
 elif name.startswith(('schutzbleche.001','schutzbleche.004')):ratio=.18
 elif len(f)>4000:ratio=.14
 elif len(f)>1000:ratio=.36
 elif len(f)<240:ratio=1.
 emit(name,q,f,uv,mat,'Glass' if glass else 'Coachwork',ratio)
np.savez_compressed(out/'geometry.npz',**objects)
(out/'parts.json').write_text(json.dumps(manifest))
print('PARTS',len(manifest),'source-visible triangles',sum(x[-1] for x in manifest),'initial budget',sum(x[-1]*x[-2] for x in manifest))
