#!/usr/bin/env python3
"""Fit both Corolla S E140-US dress meshes to photo-referenced body sections.
Works on the released optical-body baseline. Positions, normal covectors and tangent
frames use the SAME continuous car-space warp so bumper inserts do not float.
Wheels, pivots, cabin, seating, steering, collision and physical chassis not edited.
Run: python tools/sculpt_corolla_s_shell.py <input.glb> <output.glb>.
"""
import argparse, hashlib, json
from pathlib import Path
import numpy as np
from corolla_exterior_finish import unpack, pack, ar, PAINT, GLASS

PINS={"ed4131cbcedbaa51f7b9e4fc65990958d0cd98f1044b3aeb7e5aa6c3b1f0db64","7ee6dd8a419878af212a7a2cf3cea6f21c625958b09d320614bb2351e284f7f3"}
def ramp(x,a,b):
 # Quintic smoothstep: zero first AND second derivatives at each end.
 t=np.clip((x-a)/(b-a),0,1);return t**3*(10.+t*(-15.+6.*t))
def bell(x,c,w):return np.exp(-((x-c)/w)**2)
def warp(P):
 x,y,z=P.T;u=np.abs(x);sg=np.sign(x)
 # Broad fair longitudinal sections, anchored around the rolling gear.
 # Never cut a Gaussian fog-sized recess in the painted skin: the original
 # lamp/valance and aperture already supply the localized pocket depth.
 side=ramp(u,.49,.83)*ramp(z,-1.76,-1.03)*(1-ramp(z,1.03,1.81))
 # Toyota's continuous upper shoulder and gentle tuck below the door handles.
 # No localized adjustments at hinges, wheel arches or individual door gaps.
 dx=-.014*side*(1-ramp(y,.20,.92))
 # Sculpt the low S-grade skirting in one longitudinal profile: rocker ends
 # rise into the wheelhousing returns, without changing radius of the arch.
 rocker=ramp(u,.62,.82)*(1-ramp(y,.235,.57))*ramp(z,-1.54,-1.17)*(1-ramp(z,1.16,1.57))
 dy=rocker*.010*ramp(np.abs(z),.53,1.38)
 dx+=rocker*.004
 # Broad bonnet crown, aligned to fender top height. This is one smoothly
 # convex section rather than successive humps and valleys. Hood and front
 # fascia are intentionally NOT changed near the optic emitters.
 hood=ramp(z,-2.22,-1.84)*(1-ramp(z,-.96,-.62))*ramp(y,.71,.94)
 dy+=hood*.063*(1.-ramp(u,.09,.77))
 # The production windshield is long and raked; move its lower end forward
 # and upper end back in broad sections without the crumpling of the cowl.
 # Deck/C-pillar rake continues in the same low-curvature field. Use a y
 # gate to fix both the lower fascia and the wheelhouse regions pointwise.
 upper=ramp(y,.76,1.13)
 dz=upper*(-.068*bell(z,-1.00,.68)+.042*bell(z,-.26,.47))
 dz+=upper*(-.038*bell(z,1.38,.63)+.023*bell(z,.27,.64))
 # The roof rain gutter is fuller near the arch (gently rolled cross-section).
 edge=ramp(y,1.12,1.40)*bell(z,.18,1.15)
 dx+=.008*edge*ramp(u,.34,.69)
 # Smooth corner taper, changing the whole bumper/fender arc together. Gate
 # the change off across the entire headlamp belt, not on individual lenses.
 # The upper and mid front fascia can share its original inherently smooth
 # section. Lower spoiler and bumper are only tucked slightly, not dented.
 front=(1-ramp(z,-2.18,-1.47))*(1-ramp(y,.40,.65))
 dx-=front*.021*ramp(u,.36,.82)
 dy+=front*.012
 back=ramp(z,1.42,2.22)*(1-ramp(y,.43,.70))
 dx-=back*.019*ramp(u,.36,.83)
 dy+=back*.007
 # Keep tail/trunk extremity, root seat envelopes and front beam emitters
 # stable; wheel meshes are not passed through this field.
 dz*=ramp(z,-2.2,-1.9)*(1-ramp(z,2.1,2.335))
 return P+np.stack((sg*dx,dy,dz),axis=1)

def un(a):return a/np.maximum(np.linalg.norm(a,axis=1)[:,None],1e-16)

def close_cantrails(g,b,near):
 """Continuous rolled steel below split A-pillar/roof/C-pillar panels. A
 1-mm daylight crack through the original decimated panel seams exposed the
 bright liner. Opaque source-material backing, tapering into both pillars.
 40 new triangles replace 40 proven zero-area exterior faces, no new draw.
 """
 from corolla_exterior_finish import TRACKS, acc
 body=next(n for n in g['nodes'] if n['name']=='CorollaBody')
 pm=next(p for p in g['meshes'][body['mesh']]['primitives'] if g['materials'][p['material']]['name']==PAINT)
 paid=0
 for n in g['nodes']:
  if n['name'] not in ['CorollaBody','Rear glass L','Rear glass R']:continue
  for p in g['meshes'][n['mesh']]['primitives']:
   I=ar(g,b,p['indices']).ravel().reshape(-1,3).copy();P=ar(g,b,p['attributes']['POSITION']).astype(float)
   area=np.linalg.norm(np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]),axis=1)
   keep=area>1e-10
   # Warping a degenerate collinear face can produce a tiny nonzero area;
   # only discard actual zero-area triangles in the corrected scene.
   if (~keep).any():
    paid+=int((~keep).sum());p['indices']=acc(g,b,I[keep].reshape(-1,1),'SCALAR')
 table=np.array(TRACKS[0]+TRACKS[1])
 stations=[-.90,-.68,-.45,-.24,.02,.25,.48,.70,.92,1.10,1.29]
 pts=[];ns=[];faces=[]
 for sign in [-1,1]:
  for j,z in enumerate(stations):
   y=np.interp(z,table[:,0],table[:,1]);u=np.interp(z,table[:,0],table[:,2])
   for t in [0,1]:
    # Outer finished rail is in front of this backing; liner is inboard.
    pts.append([sign*(u-.013-.026*t),y-.003+(.059+.025*bell(z,-.31,.19))*t,z]);ns.append([sign*.9,.436,0])
   if j:
    k=len(pts)-4
    q=[[k,k+1,k+3],[k,k+3,k+2]]
    faces.extend(q if sign==1 else [f[::-1] for f in q])
 I=ar(g,b,pm['indices']).ravel().reshape(-1,3).copy()
 extra=len(pts);count=g['accessors'][pm['attributes']['POSITION']]['count']
 for key,idx in pm['attributes'].copy().items():
  A=ar(g,b,idx).copy()
  nxt=warp(np.array(pts)) if key=='POSITION' else un(np.array(ns)) if key=='NORMAL' else np.zeros((extra,A.shape[1]))
  pm['attributes'][key]=acc(g,b,np.vstack([A,nxt]).astype(A.dtype),'VEC%d'%A.shape[1])
 pm['indices']=acc(g,b,np.vstack([I,np.array(faces)+count]).astype(I.dtype).reshape(-1,1),'SCALAR')
 return len(faces),paid

def run(source,dest):
 raw=source.read_bytes();assert hashlib.sha256(raw).hexdigest() in PINS
 g,b=unpack(raw);parts=[];seen=set();worst=0.;least=1.
 for n in g['nodes']:
  if 'mesh' not in n or n['name']=='CorollaCabin' or n['name'].startswith(('Rolling','Wheel','Corolla_LowBeam_Emitter')):continue
  for p in g['meshes'][n['mesh']]['primitives']:
   a=p['attributes']; assert a['POSITION'] not in seen;seen.add(a['POSITION'])
   P=ar(g,b,a['POSITION']).copy().astype(float);Q=warp(P)
   d=np.linalg.norm(Q-P,axis=1)
   # Inverse-transpose of each local Jacobian preserves panel smooth normals
   # and trim hard edges; finite differences are offline, not per game frame.
   h=.00004;J=np.stack([(warp(P+e)-warp(P-e))/(2*h) for e in np.eye(3)*h],axis=-1)
   det=np.linalg.det(J);assert det.min()>.38
   least=min(least,float(det.min()))
   N=ar(g,b,a['NORMAL']);N[:]=un(np.linalg.solve(J.transpose(0,2,1),N.astype(float)[...,None])[...,0])
   if 'TANGENT'in a:
    T=ar(g,b,a['TANGENT']);T[:,:3]=un((J@T[:,:3,None])[...,0])
   ar(g,b,a['POSITION'])[:]=Q;v=ar(g,b,a['POSITION'])
   g['accessors'][a['POSITION']].update(min=v.min(0).tolist(),max=v.max(0).tolist())
   parts.append([len(P),int((d>.01).sum()),float(d.max())])
 # Trim roof liner and interior side-door backing inboard only; boundary
 # box of the cabin fittings, steering and occupant anchors remains untouched.
 # Before this refit the old headliner already penetrated the left gutter.
 for n in g['nodes']:
  if n['name']!='CorollaCabin':continue
  for p in g['meshes'][n['mesh']]['primitives']:
   name=g['materials'][p['material']]['name']
   if name!='Cabin · headliner':continue
   v=ar(g,b,p['attributes']['POSITION']);q=v.copy()
   edge=ramp(np.abs(q[:,0]),.51,.64)*ramp(q[:,1],1.22,1.37)
   v[:,0]-=np.sign(q[:,0])*.027*edge;v[:,1]-=.020*edge
   g['accessors'][p['attributes']['POSITION']].update(min=v.min(0).tolist(),max=v.max(0).tolist())
 for m in g['materials']:
  p=m['pbrMetallicRoughness']
  if m['name']==PAINT:
   # Toyota Magnetic Gray Metallic. Clearcoat without extra geometry/material
   # passes; keep original slot for dent/damage shader and scene overrides.
   p.update(baseColorFactor=[.139,.148,.158,1],metallicFactor=.59,roughnessFactor=.285)
   m.setdefault('extensions',{})['KHR_materials_clearcoat']={'clearcoatFactor':.56,'clearcoatRoughnessFactor':.225}
  elif m['name']==GLASS and m.get('alphaMode')=='BLEND':
   p.update(baseColorFactor=[.092,.128,.146,.46],metallicFactor=.22,roughnessFactor=.10)
  elif m['name']=='EXT | Graphite privacy side and rear':
   p.update(baseColorFactor=[.032,.043,.049,.855],metallicFactor=.22,roughnessFactor=.125)
 if 'KHR_materials_clearcoat' not in g.setdefault('extensionsUsed',[]):g['extensionsUsed'].append('KHR_materials_clearcoat')
 b=bytearray(b)
 added,removed=close_cantrails(g,b,any(n['name']=='CorollaCabin' for n in g['nodes']))
 # Repack only referenced immutable accessors/views; no orphan geometry or
 # temporary vertex streams travel in the shipping buffers.
 assert not any(k in g for k in ('animations','skins'))
 needed=set()
 for mesh in g['meshes']:
  for p in mesh['primitives']:
   assert not p.get('targets');needed.update(p['attributes'].values());needed.add(p['indices'])
 selected=sorted(needed);mapping={j:i for i,j in enumerate(selected)}
 g['accessors']=[g['accessors'][j] for j in selected]
 for mesh in g['meshes']:
  for p in mesh['primitives']:
   p['indices']=mapping[p['indices']];p['attributes']={k:mapping[j] for k,j in p['attributes'].items()}
 refs=g['accessors']+[im for im in g.get('images',[]) if 'bufferView'in im]
 assert all('bufferView' in v and 'sparse' not in v for v in refs)
 views=sorted({v['bufferView'] for v in refs});mapping={j:i for i,j in enumerate(views)};packed=bytearray()
 for j in views:
  v=g['bufferViews'][j];o=v.get('byteOffset',0);packed.extend(bytes((-len(packed))%4));v['byteOffset']=len(packed)
  packed.extend(b[o:o+v['byteLength']])
 g['bufferViews']=[g['bufferViews'][i] for i in views]
 for v in refs:v['bufferView']=mapping[v['bufferView']]
 dest.write_bytes(pack(g,packed))
 return {'input':source.name,'vertices_reviewed':sum(p[0] for p in parts),'vertices_moved_over_1cm':sum(p[1] for p in parts),'max_movement_mm':round(max(p[2] for p in parts)*1000,2),'minimum_jacobian':round(least,3),'new_cantrail_triangles':added,'zero_area_faces_removed':removed,'net_new_triangles':added-removed}
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('source',type=Path);p.add_argument('destination',type=Path);a=p.parse_args();print(json.dumps(run(a.source,a.destination)))
