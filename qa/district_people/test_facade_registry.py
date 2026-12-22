"""Independent read-only acceptance audit. Run from the game repo root."""
import collections, json, math, pathlib
def read(f): return json.loads(pathlib.Path(f).read_text())
def p(a): return complex(*a)
def dot(a,b):return (a*b.conjugate()).real
def dseg(q,a,b):
 t=max(0,min(1,dot(q-a,b-a)/(abs(b-a)**2 or 1)))
 return abs(q-a-t*(b-a))
def inside(q,poly):
 h=False
 for a,b in zip(poly,poly[1:]+poly[:1]):
  if (a.imag>q.imag)!=(b.imag>q.imag) and q.real<(b.real-a.real)*(q.imag-a.imag)/(b.imag-a.imag)+a.real:h=not h
 return h
def bucket(q):return math.floor(q.real/16),math.floor(q.imag/16)
obstacles=[];cells=collections.defaultdict(set)
def add(poly):
 k=len(obstacles);obstacles.append(poly)
 for x in range(math.floor((min(a.real for a in poly)-1)/16),1+math.floor((max(a.real for a in poly)+1)/16)):
  for z in range(math.floor((min(a.imag for a in poly)-1)/16),1+math.floor((max(a.imag for a in poly)+1)/16)):cells[x,z].add(k)
f=read("world/yozgand/family_sites.json")["placements"];c=read("game/yozgand/civic.json")
ex={h["source_id"] for h in f}|{tag for a in c for tag in a["removed_ids"]}
for h in f:add(list(map(p,h["lot_corners"])))
for h in c:add(list(map(p,h["polygon"])))
for h in read("world/dehbaland/house_sites.json")["sites"]:add(list(map(p,h["corners"])))
fits={r['id']:r['outline'] for r in read("game/yozgand/route_play_clearance.json")['shells']}
for x in read("game/yozgand/frontages.json")['borders']:add(list(map(p,x['points'])))
roads={};blds={}
for fn in ['yozgand','west-neighborhood','panj-quarter']:
 data=read("game/yozgand/"+fn+".json")
 for r in data['roads']+data.get('game_access',[]):roads[r['id']]=(r['width_m']/2,list(map(p,r['points'])))
 for b in data['buildings']:
  if b['id'] in ex:continue
  blds[b['id']]=b
  add(list(map(p,fits.get(b['id'],b['footprint']))))
j=read("game/people/facade_homes.json");byid={h['id']:h for h in j}
assert len(j)==len(byid)==len({h['resident_id'] for h in j})==300
for h in j:
 s=p(h['screen']);t=p(h['axis']);add([s-t*.975,s+t*.975])
dist=float('inf');clear=float('inf');samples=0;fail=[]
for h in j:
 assert h['id'] not in ex and blds[h['id']]['kind']=='dwelling'
 neighbor=byid[h['neighbor']]
 assert h['id']!=neighbor['id'] and h['visit_day']!=neighbor['visit_day'] and h['road']==neighbor['road'] and h['zone']==neighbor['zone'] and h['side']==neighbor['side']
 assert h['path'][-1]==h['verge']
 screen=p(h['screen'])
 for w,path in roads.values():
  for a,b in zip(path,path[1:]):dist=min(dist,dseg(screen,a,b)-w)
 path=list(map(p,h['path']+h['street']+neighbor['path'][::-1]));assert len(path)>=4
 for a,b in zip(path,path[1:]):
  n=max(1,math.ceil(abs(a-b)/.3))
  for i in range(n+1):
   q=a+(b-a)*i/n;samples+=1
   for ix in cells[bucket(q)]:
    poly=obstacles[ix];separation=min(dseg(q,u,v) for u,v in zip(poly,poly[1:]+poly[:1]))
    if len(poly)>2 and inside(q,poly):separation=-1
    clear=min(clear,separation)
    if separation<.30:fail.append((h['id'],separation));break
assert not fail,fail[:10]
assert dist>2.0,dist
print(f'{len(j)} unique occupied gameplay exteriors / {len(roads)} source road lines; {samples} route samples; min edge-to-center clearance {clear:.3f}m (body radius .285); screen center min road-edge gap {dist:.3f}m; valid alternate visit days. Regions: {dict(collections.Counter(h["zone"] for h in j))}.')
