"""Rebuild fictional verge feeder siting against OROM maps. Python 3, stdlib only."""
import bisect, json, math
from pathlib import Path
from collections import defaultdict

ROOT=Path(__file__).resolve().parents[2]
BASE=ROOT/'game/yozgand'
def load(name): return json.loads((BASE/name).read_text())
road=load('route.json')['samples']
xy=[complex(x,z) for x,z,h in road]
chain=[0.]
for a,b in zip(xy,xy[1:]):chain.append(chain[-1]+abs(b-a))
def at(s):
    i=max(0,min(len(xy)-2,bisect.bisect_right(chain,s)-1))
    return xy[i]+(xy[i+1]-xy[i])*(s-chain[i])/(chain[i+1]-chain[i])

def loc(s,offset):
    t=at(s+.2)-at(s-.2)
    return at(s)+1j*t/abs(t)*offset

def segdist(p,a,b):
    u=b-a
    if abs(u)<1e-8:return abs(p-a)
    t=min(1,max(0,((p-a)*u.conjugate()).real/(abs(u)**2)))
    return abs(p-(a+t*u))
def point_in(p,poly):
    c=False
    for a,b in zip(poly,poly[1:]+poly[:1]):
        if (a.imag>p.imag)!=(b.imag>p.imag) and p.real<(b.real-a.real)*(p.imag-a.imag)/(b.imag-a.imag)+a.real:c=not c
    return c
bins=defaultdict(list)
def add(coords,pad,kind,poly=False):
    pts=[complex(*p[:2]) for p in coords]
    if not pts:return
    key=(pts,pad,kind,poly)
    for i in range(math.floor((min(p.real for p in pts)-pad)/50),math.floor((max(p.real for p in pts)+pad)/50)+1):
        for j in range(math.floor((min(p.imag for p in pts)-pad)/50),math.floor((max(p.imag for p in pts)+pad)/50)+1):
            bins[i,j].append(key)
def clear(p,wire=False):
    for pts,pad,k,poly in bins[int(p.real//50),int(p.imag//50)]:
        if wire and k in ('side-road','ground'):continue # side street crossing is overhead, no post on lane
        if poly and point_in(p,pts):return False
        q=pts+[pts[0]] if poly or len(pts)==1 else pts
        if any(segdist(p,a,b)<pad for a,b in zip(q,q[1:])):return False
    return True
for a,b in zip(xy,xy[1:]):add([(a.real,a.imag),(b.real,b.imag)],5.9,'main-lane')
for n in ('yozgand.json','west-neighborhood.json','panj-quarter.json'):
    j=load(n)
    for r in j['roads']+j.get('game_access',[]):
        for a,b in zip(r['points'],r['points'][1:]):add([a,b],float(r.get('width_m',5))/2+1.35,'side-road')
    for r in j['buildings']:add(r['footprint'],2.6,'building',True)
    if 'protected_civic_polygon' in j:add(j['protected_civic_polygon'],2.8,'building',True)
for row in load('corridor-context.json')['building_candidates']:add(row['footprint'],2.6,'building',True)
for row in load('route_play_clearance.json')['shells']:add(row['outline'],2.6,'building',True)
for row in load('civic.json'):
    add(row['polygon'],2.6,'building',True)
    add([row['gate'],row['join']],2,'ground')
for row in json.loads((ROOT/'world/yozgand/family_sites.json').read_text())['placements']:add(row['lot_corners'],2,'building',True)
for row in json.loads((ROOT/'world/dehbaland/house_sites.json').read_text())['sites']:add(row['corners'],2,'building',True)
for r in load('roadside_hydrology.json'):
    pts=r['coordinates']
    for a,b in zip(pts,pts[1:]):add([a,b],4.,'ground')
for r in json.loads((ROOT/'assets/yozgand_real/rural_sites.json').read_text())['pole_runs']:
    for a,b in zip(r,r[1:]):add([a,b],4.0,'existing-line')
for r in load('frontages.json')['borders']+load('frontages.json')['gate_aprons']:
    add(r['points'],1.8,'ground')
for row in load('corridor_landscape.json')['records']:
    if row[0] in (0,1):add([[row[1],row[2]]],2.8,'tree')
for row in load('roadside_props.json')['signs']:
    p=loc(row['station_m'],row['offset_m']*row['direction']);add([[p.real,p.imag]],2.2,'ground')

def span_clear(a,b):
    if abs(b-a)>64 or abs(b-a)<15:return False
    for j in range(1,math.ceil(abs(b-a)/.9)):
        p=a+(b-a)*j/math.ceil(abs(b-a)/.9)
        if not clear(p,True): return False
    return True

# Select a continuous path, not a random scatter. The beam solver favours
# connected spans over a larger number of disconnected isolated supports.
options=[]; s=27.;k=0
while s<chain[-1]-15:
    row=[]
    for ds in (0,-5,5,-10,10):
        for sign in (1,-1):
            for width in (9.6,11.4,8.1):
                o=sign*width;p=loc(s+ds,o)
                if clear(p):row.append((round(s+ds,2),o,p))
    if row:options.append(row)
    k+=1;s+=43.5+3.3*math.sin(k*1.131)+1.6*math.sin(k*.381)
best=[(0.,None,[])]
for row in options:
    current=[]
    for s,o,p in row:
        cand=[]
        for score,last,path in best:
            yes=bool(last and o*last[1]>0 and s-last[0]<=65 and span_clear(last[2],p))
            cand.append((score+(110 if yes else 0)-.15*abs(abs(o)-9.6)-(.7*abs(o-last[1]) if last else 0),path,yes))
        cost,path,linked=max(cand,key=lambda v:v[0]);current.append((cost,(s,o,p),path+[(s,o,linked)]))
    best=sorted(current,key=lambda v:v[0],reverse=True)[:5]
raw=best[0][2]
out=[]
for i,(s,o,linked) in enumerate(raw):
    if linked or (i+1<len(raw) and raw[i+1][2]):
        out.append([s,o,int(linked)])
j={'version':1,'purpose':'Fictional OROM distribution line; NOT a survey of electrical assets. Station + signed verge offset (m), connected to previous pole. Span rejection uses game roads/structures.','length_m':round(chain[-1],3),'poles':out}
file=BASE/'route_utility_siting.json';file.write_text(json.dumps(j,ensure_ascii=False,indent=None)+'\n')
print(len(out),'supports /',sum(v[2] for v in out),'spans. Range',out[0][0],out[-1][0],'; max unsupported gap',round(max(b[0]-a[0] for a,b in zip(out,out[1:])),1))
