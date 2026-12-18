#!/usr/bin/env python3
"""Pure-Python geometry/connectivity checks; not 3D, hydrology, or town-road tests."""
from pathlib import Path
from collections import defaultdict,deque,Counter
from itertools import combinations
from math import hypot
import json
root=Path(__file__).resolve().parent; data=json.loads((root/'yozgand-plan.json').read_text())
homes=data['houses'];sites=data['civic_and_farm_proposals'];paths=data['paths']
tests={}
def check(t,b):
 tests[t]=bool(b)
 if not b: raise AssertionError(t)
def box(c,wh):return [c[0]-wh[0]*.5,c[1]-wh[1]*.5,c[0]+wh[0]*.5,c[1]+wh[1]*.5]
def overlapping(a,b):return max(a[0],b[0])<min(a[2],b[2])-1e-7 and max(a[1],b[1])<min(a[3],b[3])-1e-7
lots=[box(h['lot_local_xz_m'],h['lot_size_m']) for h in homes]
blds=[box(h['house_local_xz_m'],h['approx_footprint_m']) for h in homes]
check('20 stable, unique addresses 121–140',sorted(h['address'] for h in homes)==list(range(121,141)))
check('20 unique source households and lots',len({h['household_id'] for h in homes})==len({h['lot_id'] for h in homes})==20)
check('81 residents, 35 school-age and 13/7 heights',sum(h['resident_count'] for h in homes)==81 and sum(h['registered_school_age_count'] for h in homes)==35 and Counter(h['storeys'] for h in homes)=={1:13,2:7})
check('no house footprint crosses its lot boundary',all(all(x>=y-1e-6 for x,y in zip(a[:2],b[:2])) and all(x<=y+1e-6 for x,y in zip(a[2:],b[2:])) for a,b in zip(blds,lots)))
check('all 20 gates face assigned lane on plot boundary and preserve odd/even',all(b[0]<=h['gate_local_xz_m'][0]<=b[2] and h['gate_local_xz_m'][1] in (b[1],b[3]) and abs(h['gate_local_xz_m'][1]-h['road_center_z_m'])==5 and ((h['gate_local_xz_m'][1]<h['road_center_z_m'])==(h['address']%2==1)) for b,h in zip(lots,homes)))
check('no two proposed site/registered lot interiors overlap',all(not overlapping(a,b) for a,b in combinations(lots+[s['bounds_xz'] for s in sites],2)))
# All paths axis-aligned. Split at every crossing & endpoint before connectivity checking.
def network(modes):
 segs=[(tuple(a),tuple(b)) for p in paths if p['mode'] in modes for a,b in zip(p['points_xz'],p['points_xz'][1:]) if a!=b]
 nodes={k for a,b in segs for k in (a,b)}
 def inside(k,a,b):return min(a[0],b[0])-1e-8<=k[0]<=max(a[0],b[0])+1e-8 and min(a[1],b[1])-1e-8<=k[1]<=max(a[1],b[1])+1e-8
 for (a,b),(c,d) in combinations(segs,2):
  if a[0]==b[0] and c[1]==d[1]:k=(a[0],c[1])
  elif a[1]==b[1] and c[0]==d[0]:k=(c[0],a[1])
  else:continue
  if inside(k,a,b) and inside(k,c,d):nodes.add(k)
 adj=defaultdict(set)
 for a,b in segs:
  assert a[0]==b[0] or a[1]==b[1],(a,b)
  ns=sorted(k for k in nodes if inside(k,a,b))
  for p,q in zip(ns,ns[1:]):adj[p].add(q);adj[q].add(p)
 def reachable(start):
  start=tuple(start); seen={start};queue=deque([start])
  while queue:
   n=queue.popleft()
   for c in adj[n]-seen:seen.add(c);queue.append(c)
  return seen
 return reachable
walk=network({'cross','ped'})(sites[0]['gate_xz'])
check('20/20 plot gates reach school via actual connected pedestrian graph',all(tuple(h['gate_local_xz_m']) in walk for h in homes))
check('six everyday services on same footway graph (school, mosque, store, first aid, transit, potable water)',all(tuple(s['gate_xz']) in walk for s in sites[:6]))
farm=network({'farm','road'})([-69,0])
check('five agricultural/service nodes connected to road + separate human-only vet gate',all(tuple(s['gate_xz']) in farm for s in sites if s['access']=='farm') and (183,111) in farm)
herd=network({'herd'})([269,80])
check('external livestock gateway reaches paddock through an isolated animal track',(242,88) in herd and all(tuple(h['gate_local_xz_m']) not in herd for h in homes))
check('school, potable source and housing not crossed by herd track', all(not overlapping([min(a[0],b[0])-1.75,min(a[1],b[1])-1.75,max(a[0],b[0])+1.75,max(a[1],b[1])+1.75],lot) for p in paths if p['mode']=='herd' for a,b in zip(p['points_xz'],p['points_xz'][1:]) for lot in lots+[sites[0]['bounds_xz'],sites[5]['bounds_xz']]))
check('road/walk corridors do not cut into homes',all(not overlapping([min(a[0],b[0])-p['width_m']/2,min(a[1],b[1])-p['width_m']/2,max(a[0],b[0])+p['width_m']/2,max(a[1],b[1])+p['width_m']/2],home) for p in paths for a,b in zip(p['points_xz'],p['points_xz'][1:]) for home in blds))
check('town-road/world & school assignments left unbound',data['world_anchor_xyz'] is None and not data['settlement_context']['road_distance_measured'] and not data['village_school']['allocation_changed'])
# True 2D segment-to-axis-aligned waste plot distance, not just distance to canal endpoints.
def interval_dist(a,b,c,d):return max(0,min(a,b)-max(c,d),min(c,d)-max(a,b))
waste=next(s['bounds_xz'] for s in sites if s['id']=='waste')
# Courtyard water and channels are separated geometrically; no physical-water safety certification.
def distrectseg(r,p,q):
 if p[0]==q[0] or p[1]==q[1]:return hypot(interval_dist(r[0],r[2],p[0],q[0]), interval_dist(r[1],r[3],p[1],q[1]))
 def point_segment(v):
  dx=q[0]-p[0];dz=q[1]-p[1];t=max(0,min(1,((v[0]-p[0])*dx+(v[1]-p[1])*dz)/(dx*dx+dz*dz)))
  return hypot(v[0]-p[0]-t*dx,v[1]-p[1]-t*dz)
 return min([hypot(interval_dist(r[0],r[2],xx,xx),interval_dist(r[1],r[3],zz,zz)) for xx,zz in (p,q)]+[point_segment((xx,zz)) for xx in (r[0],r[2]) for zz in (r[1],r[3])])
def wd(r):return min(distrectseg(r,a,b) for k in ('supply_xz','drain_xz') for a,b in zip(data['irrigation'][k],data['irrigation'][k][1:]))
water=next(s['bounds_xz'] for s in sites if s['id']=='water')
check('waste site and potable-water yard segregated from planned drains and irrigation',wd(waste)>50 and wd(water)>50 and not overlapping(waste,water))
report={'status':'PASS','checks':tests,'counts':{'lots':20,'everyday_services_reachable_on_foot':6,'proposed_sites':12},'min_planar_distance_waste_to_irrigation_or_drain_m':round(wd(waste),1),'min_planar_distance_potable_water_yard_to_irrigation_or_drain_m':round(wd(water),1),'excluded':['world integration','formal public-health standards','3D terrain slopes','turning radii','physical Android','player/NPC wayfinding']}
(root/'validation.json').write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
print(len(tests),'checks PASS; 20 gate routes + 6 common spaces; five work/utility sites + vet gate.')
