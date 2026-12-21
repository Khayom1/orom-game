import json, math, heapq,collections
from pathlib import Path
a=json.load(open('game/yozgand/yozgand.json'))['roads']+json.load(open('game/yozgand/west-neighborhood.json'))['roads']
g=collections.defaultdict(dict); raw={}
def key(p):return tuple(round(float(c)*2)/2 for c in p)
for r in a:
 pts=[key(p) for p in r["points"]]
 for p,q in zip(pts,pts[1:]):
  if p==q:continue
  w=math.dist(p,q);g[p][q]=w;g[q][p]=w
def closest(p):
 best=(1e30,None,None,None)
 for a,v in g.items():
  for b,m in v.items():
   if a>b:continue
   dx=b[0]-a[0];dy=b[1]-a[1];s=max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/(m*m)));v=(a[0]+s*dx,a[1]+s*dy);d=math.dist(p,v)
   if d<best[0]:best=(d,a,b,v)
 return best
base=(-185.68,352.68)
def split(p):
 _,a,b,v=closest(p);v=key(v)
 if v not in (a,b):
  for a,b in [(a,b),(b,a)]:g[a][v]=g[v][a]=math.dist(a,v)
 return v
target=split(base)
houses=json.load(open('world/yozgand/family_sites.json'))['placements']+json.load(open('world/dehbaland/house_sites.json'))['sites']
out={}
for h in houses:
 gate=h.get('road_edge_xz',h.get('road_join_xz'));source=split(gate)
 d={source:0};path={};q=[(0,source)]
 while q:
  cost,node=heapq.heappop(q)
  if node==target:break
  for v,l in g[node].items():
   n=cost+l
   if n<d.get(v,1e60):d[v]=n;path[v]=node;heapq.heappush(q,(n,v))
 if target not in d:continue
 pts=[target]
 while pts[-1]!=source:pts.append(path[pts[-1]])
 pts=pts[::-1]
 # Shoulder follows this polyline, not straight-line across private lots.
 shoulder=[]
 for i,v in enumerate(pts):
  x0,y0=pts[max(0,i-1)];x1,y1=pts[min(len(pts)-1,i+1)]
  l=math.hypot(x1-x0,y1-y0) or 1
  shoulder.append([round(v[0]-(y1-y0)/l*3.1,2),round(v[1]+(x1-x0)/l*3.1,2)])
 out[str(h['address'])]=shoulder
Path('game/yozgand/school_taxi_footways.json').write_text(json.dumps(out,separators=(',',':'))+'\n')
print(len(out),sum(len(v) for v in out.values()))
