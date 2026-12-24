#!/usr/bin/env python3
"""Deterministic illustrative garden/verge plant positions. Uses existing
map/lot/road/civic geometry and all established traffic route exclusions.
No external geographic claims or source asset downloads.
"""
from pathlib import Path
from collections import Counter
import numpy as np, json, random, math
ROOT=Path(__file__).resolve().parents[2]
M=ROOT/'game/yozgand'
def read(p):return json.loads((ROOT/p).read_text())
def local(f):return json.loads((M/(f+'.json')).read_text())
regions={name:local(f) for name,f in [('yozgand','yozgand'),('west','west-neighborhood'),('panj','panj-quarter')]}
rand=random.Random(372423)
A=[];B=[];W=[]
for name,d in regions.items():
 for r in d['roads']+d.get('game_access',[]):
  width=float(r.get('width_m',4.6))
  for a,b in zip(r['points'],r['points'][1:]):
   if np.linalg.norm(np.array(a)-b)>.01:A.append(a);B.append(b);W.append(width*.5)
for r in local('civic'):
 A.append(r['gate']);B.append(r['join']);W.append(.95)
for site in read('world/yozgand/family_sites.json')['placements']:
 if 'gate_xz' in site and 'road_join_xz' in site:A.append(site['gate_xz']);B.append(site['road_join_xz']);W.append(.85)
for site in read('world/dehbaland/house_sites.json')['sites']:
 A.append(site['gate_xz']);B.append(site['road_edge_xz']);W.append(.85)
A=np.array(A);D=np.array(B)-A;DS=(D*D).sum(axis=1);W=np.array(W)
raw=np.array(local('route')['samples'])[:,:2];R=raw[:-1];RD=np.diff(raw,axis=0);RDS=(RD*RD).sum(axis=1)
def minline(p,a,d,ds,w=0):
 q=p-a;t=np.clip((q*d).sum(axis=1)/np.maximum(ds,1e-8),0,1)
 return float(np.min(np.linalg.norm(q-d*t[:,None],axis=1)-w))
def extent(poly):
 p=np.array(poly);return np.r_[p.min(axis=0),p.max(axis=0)]
boxes=[extent(r['footprint']) for d in regions.values() for r in d['buildings']]
boxes.extend(extent(r['polygon']) for r in local('civic'))
boxes.extend(extent(r['lot_corners']) for r in read('world/yozgand/family_sites.json')['placements'])
boxes.extend(extent(r['corners']) for r in read('world/dehbaland/house_sites.json')['sites'])
boxes.append(extent(regions['panj']['protected_civic_polygon']))
boxes=np.array(boxes)
# Preserve actual frontage openings, historic drain/utility pieces and
# village rural utility poles and their conductor corridors.
P=[];Q=[]
for r in local('frontages')['borders']+local('frontages')['gate_aprons']:
 pts=r['points']
 for a,b in zip(pts,pts[1:]):P.append(a);Q.append(b)
for run in read('assets/yozgand_real/rural_sites.json')['pole_runs']:
 for a,b in zip(run,run[1:]):P.append(a);Q.append(b)
P=np.array(P);PD=np.array(Q)-P;PDS=(PD*PD).sum(axis=1)
already=np.array([r[:2] for reg in local('district-landscape')['regions'] for r in reg['records']])
old=np.array([r[1:3] for r in local('corridor_landscape')['records']]+[r[1:3] for r in local('corridor-relief')['verges']['records'] if r[0]<2])
already=np.r_[already,old]
def building_gap(p):
 q=np.maximum(np.maximum(boxes[:,:2]-p,p-boxes[:,2:]),0)
 return float(np.min(np.linalg.norm(q,axis=1)))
seen={};tree_grid={};tree_positions=[]
def used(p,kind):
 step=5 if kind<3 else .57
 key=(round(float(p[0])/step),round(float(p[1])/step))
 d=tree_grid if kind<3 else seen
 if key in d:return True
 if kind<3:
  if any(np.linalg.norm(p-q)<4.3 for q in tree_positions):return True
  tree_positions.append(p)
 d[key]=True;return False
def accept(p,kind):
 size=kind<3
 if minline(p,A,D,DS,W)<(4.0 if size else (1.65 if kind==4 else 1.3)):return False
 if minline(p,R,RD,RDS)<(27. if size else 22.):return False
 if building_gap(p)<(4.7 if size else (1.4 if kind==4 else .82)):return False
 if minline(p,P,PD,PDS)<(4.6 if size else 1.1):return False
 if size and np.linalg.norm(already-p,axis=1).min()<5.0:return False
 return not used(p,kind)
out=[]
for name,data in regions.items():
 rows=[]
 for r in data['roads']:
  if r.get('kind') in ('footway','path','steps','track'):continue
  width=float(r.get('width_m',4.6))*.5
  for a,b in zip(r['points'],r['points'][1:]):
   a=np.array(a);b=np.array(b);d=b-a;l=np.linalg.norm(d)
   if l<9:continue
   u=d/l;n=np.array([-u[1],u[0]])
   for side in (-1,1):
    s=rand.uniform(3,8)
    while s<l-3:
     s+=rand.uniform(9,17)
     if s>l-3:break
     patch=a+u*s+n*side*(width+rand.uniform(1.9,3.4))
     for j in range(rand.randrange(3,8)):
      kind=3 if rand.random()<.78 else 4
      p=patch+u*rand.uniform(-1.9,1.9)+n*side*rand.uniform(.02,.72)
      if not accept(p,kind): continue
      sz=rand.randrange(66,132) if kind==3 else rand.randrange(63,115)
      rows.append([round(float(p[0]),2),round(float(p[1]),2),kind,sz,rand.randrange(88,117),rand.randrange(628),rand.randrange(0,125)])
     if rand.random()<.30:
      p=a+u*(s+rand.uniform(-2,2))+n*side*(width+rand.uniform(5.2,10.0))
      kind=0 if rand.random()<.43 else 2
      if accept(p,kind):rows.append([round(float(p[0]),2),round(float(p[1]),2),kind,rand.randrange(72,104),rand.randrange(91,114),rand.randrange(628),rand.randrange(0,125)])
 out.append({"name":name,"records":rows})
 print(name,len(rows),dict(Counter(x[2] for x in rows)))
(M/'local-street-verges.json').write_text(json.dumps({"schema":1,"classification":"Illustrative game greenery outside mapped streets, house lots, civic paths, utility corridors, and the previously detailed trunk road; not surveyed individual plants.","regions":out},separators=(",",":"))+"\n")
