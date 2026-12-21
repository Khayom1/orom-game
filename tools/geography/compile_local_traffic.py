"""Bake small right-hand control polylines from the gameplay road graph. Stdlib only."""
import collections, heapq, itertools, json, math
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]/'game'/'yozgand'
def read(n): return json.loads((ROOT/(n+'.json')).read_text())['roads']
def edge(a,b): return tuple(sorted((a,b)))
def unit(a,b):
 d=math.dist(a,b);return ((b[0]-a[0])/d,(b[1]-a[1])/d)
def interp(a,b,f):return tuple(x+(y-x)*f for x,y in zip(a,b))
def length(path):return sum(math.dist(a,b) for a,b in zip(path,path[1:]))
# The regional driver already owns the main road, including its village
# approach. Do not allocate a second, independent queue on the same strip.
# Split intersecting local edges against a source-geometry median and junction
# buffer; preserve the connected portions on either side, not an entire way.
village=read("yozgand")
main_source=json.loads((ROOT/"route.json").read_text())["samples"]
spine=[tuple(p[:2]) for p in main_source]
approach=next(x for x in village if x["id"]=="osm:377633438:0")["points"]
spine=[tuple(p) for p in approach[5:7]] + spine
sections=list(zip(spine,spine[1:]))
def sqdist(p,a,b):
 x=b[0]-a[0];y=b[1]-a[1]
 f=max(0.,min(1.,((p[0]-a[0])*x+(p[1]-a[1])*y)/max(.00001,x*x+y*y)))
 return (p[0]-a[0]-f*x)**2+(p[1]-a[1]-f*y)**2
def split_secondary(a,b):
 nearby=[(c,d) for c,d in sections if min(a[0],b[0])-18<=max(c[0],d[0]) and max(a[0],b[0])+18>=min(c[0],d[0]) and min(a[1],b[1])-18<=max(c[1],d[1]) and max(a[1],b[1])+18>=min(c[1],d[1])]
 if not nearby:return [(a,b)]
 count=max(1,math.ceil(math.dist(a,b)/2.)); spans=[];start=None
 for i in range(count+1):
  p=a if i==0 else b if i==count else interp(a,b,i/count)
  if all(sqdist(p,c,d)>15.**2 for c,d in nearby):
   if start is None:start=p
  elif start is not None:
   if math.dist(start,prev)>.02:spans.append((start,prev))
   start=None
  prev=p
 if start is not None and math.dist(start,b)>.02:spans.append((start,b))
 return spans
def mk(zone,rows):
 graph=collections.defaultdict(dict);edges={}
 for r in rows:
  if r['width_m']<4.4 or r['kind'] in ('path','footway'):continue
  points=list(map(tuple,r['points']))
  for a,b in zip(points,points[1:]):
   if a==b:continue
   for x,y in split_secondary(a,b):
    graph[x][y]=graph[y][x]=math.dist(x,y);edges[edge(x,y)]=r
 # Closed blocks let an escort follow the very same car for repeated circuits.
 seen=set();cycles=[]
 def walk(a,path):
  seen.add(a)
  for b in sorted(graph[a]):
   if b in path[:-2]:
    cyc=path[path.index(b):]+[b]
    if length(cyc)>=75.:cycles.append(cyc)
   if b not in seen:walk(b,path+[b])
 for a in sorted(graph):
  if a not in seen:walk(a,[a])
 def shortest(src):
  q=[(0.,src)];d={src:0.};prev={}
  while q:
   dist,a=heapq.heappop(q)
   if d[a]!=dist:continue
   for b,w in graph[a].items():
    if dist+w<d.get(b,math.inf):
     d[b]=dist+w;prev[b]=a;heapq.heappush(q,(d[b],b))
  return d,prev
 endpoints=sorted(a for a,nb in graph.items() if len(nb)==1)
 jobs=[]
 for a in endpoints:
  d,previous=shortest(a)
  for b in endpoints:
   if a>=b or not 70<=d.get(b,0)<=2450:continue
   path=[b]
   while path[-1]!=a:path.append(previous[path[-1]])
   jobs.append(path[::-1])
 covered=set();result=[]
 def ad(path,isloop):
  keys=[edge(a,b) for a,b in zip(path,path[1:])]
  covered.update(keys)
  if len(result)%2==1:path=path[::-1]
  true=path[:-1] if isloop else path
  controls=[];n=len(true)
  # Offset junctions to the right with bounded mitres. Round corners inside
  # the same carriageway, never create a straight shortcut between blocks.
  for i,p in enumerate(true):
   before=true[(i-1)%n] if isloop or i>0 else None
   after=true[(i+1)%n] if isloop or i<n-1 else None
   s=unit(before,p) if before else unit(p,after)
   t=unit(p,after) if after else s
   def off(vec,side):
    w=edges[edge(p,side)]['width_m'];o=max(.97,min(1.45,w*.242))
    return (-vec[1]*o,vec[0]*o)
   l=off(s,before or after);r=off(t,after or before)
   m=((l[0]+r[0])*.5,(l[1]+r[1])*.5)
   if before and after:
    trim=min(2.6,math.dist(before,p)*.20,math.dist(p,after)*.20)
    a=(p[0]-s[0]*trim+l[0],p[1]-s[1]*trim+l[1])
    c=(p[0]+t[0]*trim+r[0],p[1]+t[1]*trim+r[1])
    b=(p[0]+m[0],p[1]+m[1]);controls.extend([a,interp(interp(a,b,.5),interp(b,c,.5),.5),c])
   else:controls.append((p[0]+m[0],p[1]+m[1]))
  if isloop:controls.append(controls[0])
  result.append(dict(zone=zone,loop=isloop,roads=sorted({edges[k]['id'] for k in keys}),points=[[round(x,2),round(z,2)] for x,z in controls]))
 for c in sorted(cycles,key=lambda p:(length(p),p)):
  if any(edge(a,b) not in covered for a,b in zip(c,c[1:])):ad(c,True)
 def gain(p):return sum(math.dist(a,b) for a,b in zip(p,p[1:]) if edge(a,b) not in covered)
 while jobs:
  p=max(jobs,key=lambda p:(gain(p),-length(p),p));g=gain(p)
  if g<10.:break
  ad(p,False);jobs.remove(p)
 print(zone,len(result),'tracks',len(covered),'of',len(edges),'edges,',round(sum(math.dist(*k) for k in covered)),'m')
 return result
tracks=mk('village',read('west-neighborhood')+read('yozgand'))+mk('panj',read('panj-quarter'))
(ROOT/'local_traffic_paths.json').write_text(json.dumps({'schema':1,'tracks':tracks},ensure_ascii=False,separators=(',',':'))+'\n')
