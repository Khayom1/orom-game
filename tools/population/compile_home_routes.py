"""Build fictional visit pairs at doors of unmodified in-game exterior shells.
No residents, addresses, occupations or road permissions are inferred for real people.
Run from project root: python3 tools/population/compile_home_routes.py
"""
from collections import defaultdict, Counter
import math, json, heapq
from pathlib import Path
from functools import lru_cache
D=Path("game/yozgand")
def read(p):return json.loads(Path(p).read_text())
def xy(p):return complex(*p)
def arr(p):return [round(p.real,2),round(p.imag,2)]
def dot(a,b):return (a*b.conjugate()).real
def cross(a,b):return (a.conjugate()*b).imag
def project(p,a,b):return a+(b-a)*max(0,min(1,dot(p-a,b-a)/max(abs(b-a)**2,1e-9)))
def hull_contains(p,poly):
 inside=False
 for a,b in zip(poly,poly[1:]+poly[:1]):
  if (a.imag>p.imag)!=(b.imag>p.imag) and p.real<(b.real-a.real)*(p.imag-a.imag)/(b.imag-a.imag)+a.real:inside=not inside
 return inside
def lower(pt):return math.floor(pt.real/16),math.floor(pt.imag/16)
polys=[]; grid=defaultdict(set)
def add_obstacle(ps):
 corners=list(map(xy,ps));ix=len(polys);polys.append(corners)
 x0,z0=lower(complex(min(p.real for p in corners)-1,min(p.imag for p in corners)-1))
 x1,z1=lower(complex(max(p.real for p in corners)+1,max(p.imag for p in corners)+1))
 for x in range(x0,x1+1):
  for z in range(z0,z1+1):grid[x,z].add(ix)
@lru_cache(200000)
def safe(p):
 for i in grid.get(lower(p),()):
  g=polys[i]
  if len(g)>2 and hull_contains(p,g):return False
  if any(abs(p-project(p,a,b))<.47 for a,b in zip(g,g[1:]+g[:1])):return False
 return True
def clear(a,b):
 n=max(1,math.ceil(abs(b-a)/.52))
 return all(safe(a+(b-a)*i/n) for i in range(n+1))
def short_path(a,b):
 if clear(a,b):return [a,b]
 # Reproducible visibility connections along a 2m grid; only property approach.
 if abs(a-b)>60:return
 step=1.65;root=(0,0); dist={root:0};back={root:None}
 work=[(abs(a-b),root)];visited=set()
 while work and len(visited)<1200:
  _,key=heapq.heappop(work)
  if key in visited:continue
  visited.add(key);p=a+complex(*key)*step
  if abs(p-b)<7.1 and clear(p,b):
   path=[b]
   while key is not None:path.append(a+complex(*key)*step);key=back[key]
   path.reverse();res=[a]; idx=0
   while idx<len(path)-1:
    end=len(path)-1
    while end>idx+1 and not clear(path[idx],path[end]):end-=1
    res.append(path[end]);idx=end
   return res
  for dx,dz in [(-1,0),(0,-1),(0,1),(1,0),(-1,-1),(-1,1),(1,-1),(1,1)]:
   nxt=(key[0]+dx,key[1]+dz);q=a+complex(*nxt)*step
   cost=dist[key]+abs(q-p)
   if cost>=dist.get(nxt,1e5) or cost+abs(q-b)>abs(a-b)*1.55+16 or not clear(p,q):continue
   dist[nxt]=cost;back[nxt]=key;heapq.heappush(work,(cost+abs(q-b),nxt))
 return None
homes=read("world/yozgand/family_sites.json")["placements"]
civic=read(D/"civic.json")
excluded={h["source_id"] for h in homes}|{k for c in civic for k in c["removed_ids"]}
for h in homes:add_obstacle(h["lot_corners"])
for h in civic:add_obstacle(h["polygon"])
for h in read("world/dehbaland/house_sites.json")["sites"]:add_obstacle(h["corners"])
for h in read(D/"frontages.json")["borders"]:add_obstacle(h["points"])
fits={r["id"]:r["outline"] for r in read(D/"route_play_clearance.json")["shells"]}
records=[];streets={};zones=["yozgand","dehbaland","panj"]
for name,zone in zip(["yozgand","west-neighborhood","panj-quarter"],zones):
 data=read(D/(name+".json"))
 for row in data['buildings']:
  if row['id'] in excluded:continue
  points=fits.get(row['id'],row['footprint'])
  add_obstacle(points)
  if row['kind']=='dwelling':records.append((row,zone,list(map(xy,points))))
 for st in data['roads']:
  if st['kind'] not in ('residential','tertiary','unclassified','service'):continue
  pts=list(map(xy,st['points']))
  for i,(a,b) in enumerate(zip(pts,pts[1:])):
   if abs(b-a)>3.0:streets[(st['id'],i)]=(zone,a,b,st['width_m']*.5+.85)
# Use authored door placement (exterior_kit::_one: longest facade, seeded bay).
candidates=[]
fronts=[]
for row,zone,ps in records:
 edges=list(zip(ps,ps[1:]+ps[:1]));a,b=max(edges,key=lambda ab:abs(ab[1]-ab[0]))
 length=abs(b-a);t=(b-a)/length
 sign=1 if sum(cross(v,w) for v,w in edges)>0 else -1;n=t*(-1j)*sign
 bays=max(1,min(5,math.floor((length-.35)/3.15)));idx=bays//2 if row['seed']%2==0 else max(0,bays-2)
 wall=a+t*(idx+.5)*length/bays
 door=wall+n*.75;screen=wall+n*1.56
 if not safe(door) or not clear(screen-t*1.05,screen+t*1.05):continue
 if any(r==zone and abs(screen-project(screen,s,e))<width+1.4 for r,s,e,width in streets.values()):continue
 fronts.append((row,zone,door,screen,t))
for row,zone,door,screen,t in fronts:
 add_obstacle([arr(screen-t*.97),arr(screen+t*.97)])
safe.cache_clear()
for row,zone,door,screen,t in fronts:
 opts=[]
 for key,(region,s,e,width) in streets.items():
  if region!=zone:continue
  rd=(e-s)/abs(e-s);v=project(door,s,e);side=1 if cross(rd,door-v)>0 else -1
  k=dot(v-s,rd)
  if k<.7 or k>abs(e-s)-.7:continue
  verge=v+rd*1j*side*width
  if abs(door-verge)<83 and safe(verge):opts.append((abs(door-verge),key,side,k,verge))
 for _,key,side,k,verge in sorted(opts)[:2]:
  path=short_path(door,verge)
  if path:
   candidates.append(dict(id=row['id'],zone=zone,key=key,side=side,k=k,door=door,screen=screen,t=t,verge=verge,path=path))
   break
print('door links',len(candidates),Counter(h['zone'] for h in candidates),flush=True)
# Pair on the same side of one uninterrupted road segment, never cut across
# motor traffic, other shells or their enclosed lots. Either door can serve
# neighbors, so a home need not be exclusively paired with just one other.
neighbors=defaultdict(list);verges={}
for i,a in enumerate(candidates):
 for b in candidates[:i]:
  if a['key'][0]!=b['key'][0] or a['side']!=b['side'] or abs(a['key'][1]-b['key'][1])>4:continue
  start,end=a['key'][1],b['key'][1]; intermediate=[]
  for k in range(min(start,end),max(start,end)):
   if (a['key'][0],k) not in streets or (a['key'][0],k+1) not in streets:intermediate=None;break
   _,st,e,w=streets[(a['key'][0],k)];_,s2,e2,w2=streets[(a['key'][0],k+1)]
   if abs(e-s2)>.02:intermediate=None;break
   n1=((e-st)/abs(e-st))*1j*a['side'];n2=((e2-s2)/abs(e2-s2))*1j*a['side']
   if dot(n1,n2)<.27:intermediate=None;break
   intermediate.append(e+(n1+n2)/(1+dot(n1,n2))*max(w,w2))
  if intermediate is None:continue
  if start>end:intermediate.reverse()
  road=[a['verge']]+intermediate+[b['verge']]
  length=sum(abs(x-y) for x,y in zip(road,road[1:]))
  if not 1.5<length<245 or not all(clear(x,y) for x,y in zip(road,road[1:])):continue
  cost=length+sum(abs(u-v) for h in (a,b) for u,v in zip(h['path'],h['path'][1:]))
  neighbors[a['id']].append((cost,b));neighbors[b['id']].append((cost,a))
  verges[a['id'],b['id']]=intermediate;verges[b['id'],a['id']]=intermediate[::-1]
eligible=[h for h in candidates if neighbors[h['id']]]
print('eligible',len(eligible),Counter(h['zone'] for h in eligible),flush=True)
# Moderately balance regions, but never invent a dwelling to meet a quota.
chosen={}; goal=min(300,len(eligible))
i=0
while len(chosen)<goal:
 progressed=False
 for zone in zones:
  queue=sorted((h for h in eligible if h['zone']==zone and h['id'] not in chosen),key=lambda h:(min(c for c,b in neighbors[h['id']]),h['id']))
  for h in queue:
   ordered=sorted(neighbors[h['id']],key=lambda pair:(pair[1]['id'] not in chosen,pair[0],pair[1]['id']))
   ok=next(((k,b) for k,b in ordered if b['id'] in chosen or len(chosen)+2<=goal),None)
   if not ok:continue
   k,b=ok;chosen[h['id']]=h;chosen[b['id']]=b;progressed=True;break
  if len(chosen)>=goal:break
 if not progressed:break
out=[]
for id,h in sorted(chosen.items()):
 b=min(((c,n['id'],n) for c,n in neighbors[id] if n['id'] in chosen),key=lambda p:(p[0],p[1]))[2]
 out.append({'id':id,'resident_id':'household_'+id.replace(':','_'),'zone':h['zone'],'neighbor':b['id'],'street':[arr(p) for p in verges[id,b['id']]],'road':h['key'][0],'segment':h['key'][1],'side':h['side'],'verge':arr(h['verge']),'screen':arr(h['screen']),'axis':[round(h['t'].real,5),round(h['t'].imag,5)],'path':[arr(p) for p in h['path']]})
# Nearest-neighbor relation has only 2-cycles. Visit on alternating days;
# the neighbor scheduled as host never simultaneously leaves to visit you.
graph=defaultdict(set);phase={}
for h in out:
 graph[h["id"]].add(h["neighbor"]);graph[h["neighbor"]].add(h["id"])
for start in sorted(graph):
 if start in phase:continue
 phase[start]=sum(start.encode())%2;todo=[start]
 while todo:
  x=todo.pop()
  for y in sorted(graph[x]):
   if y not in phase:phase[y]=1-phase[x];todo.append(y)
   assert phase[y]!=phase[x],(x,y)
for h in out:h["visit_day"]=phase[h["id"]]
Path("game/people/facade_homes.json").write_text(json.dumps(out,ensure_ascii=False,separators=(',',':'))+"\n")
print('selected',len(out),Counter(h['zone'] for h in out))
