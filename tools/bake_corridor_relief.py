#!/usr/bin/env python3
"""Bake illustrative, low-amplitude off-carriageway relief and roadside dressing.
No external data: use existing repository route, DEM footprint, exclusion masks.
Requires numpy. Output is versioned, deterministic game content.
"""
import json
from pathlib import Path
import math
import random
from collections import Counter
import numpy as np

BASE=Path(__file__).resolve().parents[1]/"game/yozgand"
def read(k): return json.loads((BASE/(k+".json")).read_text())
route=read("route")
points=np.array(route["samples"])[:,:2]
a=points[:-1]; d=points[1:]-a
ds=(d*d).sum(axis=1); length=np.sqrt(ds)
station=np.r_[0,np.cumsum(length)]
L=float(station[-1])
context=read("corridor-context")
recipe=read("corridor_landscape")
rng=random.Random(3264208)
hydro=read("roadside_hydrology")

def smooth(a,b,x):
    t=max(0., min(1.,(x-a)/(b-a)))
    return t*t*(3.-2.*t)
def nearest(p):
    v=np.asarray(p)-a
    t=np.clip((v*d).sum(axis=1)/ds,0,1)
    q=v-t[:,None]*d
    dr=(q*q).sum(axis=1)
    i=int(np.argmin(dr))
    side=1 if d[i,0]*q[i,1]-d[i,1]*q[i,0]>=0 else -1
    return float(station[i]+length[i]*t[i]), float(math.sqrt(dr[i])), side
def pose(s,offset):
    i=min(len(a)-1,max(0,np.searchsorted(station,s)-1))
    u=(s-station[i])/length[i]
    center=a[i]+d[i]*u
    tangent=d[i]/length[i]
    return center+np.array([-tangent[1],tangent[0]])*offset
def extent(poly):
    p=np.asarray(poly)
    return np.r_[p.min(axis=0),p.max(axis=0)]
build=np.array([extent(x["footprint"]) for x in context["building_candidates"]])
damp=np.array([extent(x["coordinates"]) for x in hydro])
fields=[np.array(r) for f in context["polygon_features"] if f["kind"]=="farmland" for r in f["rings"]]
fb=np.array([extent(r) for r in fields])
grove=[np.array(r) for f in context["polygon_features"] if "tree" in f["kind"] for r in f["rings"]]
gb=np.array([extent(r) for r in grove])
old_p=np.array([row[1:3] for row in recipe["records"]])
known_junctions=[x["junction_m"] for x in read("roadside_props")["signs"]]
old_windows=recipe["tree_windows"]
def box_gap(p,boxes):
    if not len(boxes): return math.inf
    q=np.maximum(np.maximum(boxes[:,:2]-p,p-boxes[:,2:]),0.)
    return float(np.sqrt((q*q).sum(axis=1).min()))
def contains(p,poly):
    x,z=p
    j=poly[-1]
    inside=False
    for i in poly:
        if (i[1]>z)!=(j[1]>z) and x < (j[0]-i[0])*(z-i[1])/(j[1]-i[1])+i[0]:
            inside=not inside
        j=i
    return inside
def in_polys(p,box,polys):
    for i in np.flatnonzero(((p>=box[:,:2])&(p<=box[:,2:])).all(axis=1)):
        if contains(p,polys[i]): return True
    return False

# Preserve all road ring samples (outermost extent <= 19.8m at acute bends),
# all grid interpolation neighbors of carriageway/support, native tile join,
# named hydrology, field planes, building foundations, and the Panj arrival.
# Distinct broad earth profiles on each side of the historic DEM route.
grid=[]
for ix in range(math.floor((min(points[:,0])-175)/15),math.ceil((max(points[:,0])+175)/15)+1):
  for iz in range(math.floor((min(points[:,1])-175)/15),math.ceil((max(points[:,1])+175)/15)+1):
    p=np.array([ix*15.,iz*15.]);x,z=p
    if max(abs(x),abs(z))<995:continue
    s,gap,side=nearest(p)
    if not 1120<s<6630 or not 38<gap<160:continue
    # Protect terrain underneath all already authored geometry, even if its
    # polygon is simplified. Box guards are intentionally conservative.
    g=min(smooth(22,45,box_gap(p,build)),smooth(28,60,box_gap(p,damp)),smooth(25,45,box_gap(p,fb)))
    g*=smooth(995,1080,max(abs(x),abs(z)))*smooth(1120,1250,s)*(1-smooth(6500,6630,s))
    g*=smooth(38,66,gap)*(1-smooth(130,160,gap))
    if g<=1e-6:continue
    phase=s*.0097+side*1.89
    # Low levees, softly rounded dried earth shelves, and shallow swales.
    # The agricultural valley is not a mountain range; no invented cliffs.
    crest=math.exp(-((gap-(70+18*math.sin(s*.004+side))) / 32)**2)
    wave=.4+.6*math.sin(phase)*math.sin(s*.0023 + .7*side)
    relief=(3.15*crest*wave-.85*math.sin(s*.0061-gap*.047+side*1.14))*g
    delta=round(relief*100)
    if delta: grid.append([ix,iz,delta])

def near_old(p,gap):return float(np.min(np.linalg.norm(old_p-p,axis=1)))<gap
def accept(p,s,tree,small=False):
    if max(np.abs(p))<990 or not 1100<s<6670:return False
    sr,gap,side=nearest(p)
    if not 12.95<=gap<=83.5 or abs(sr-s)>22.0:return False
    if min(abs(sr-j) for j in known_junctions)<23.0:return False
    if any(lo-14<sr<hi+14 for lo,hi in old_windows):return False
    if box_gap(p,build)<(7.5 if tree else 2.7):return False
    if box_gap(p,damp)<(7.0 if tree else 3.5):return False
    if tree and (gap<16.0 or in_polys(p,gb,grove) or in_polys(p,fb,fields)):return False
    if not tree and gap>27 and in_polys(p,fb,fields):return False
    return not near_old(p,5.0 if tree else .65)

rows=[];tree_positions=[];rocks=[]
def row(kind,p,size):
    return [kind,round(float(p[0]),2),round(float(p[1]),2),int(round(size*100)),rng.randrange(629),rng.randrange(17),0,0]

# Irregular tree clumps: varying tall river poplars and spreading orchard
# silhouettes rather than avenue marching. No planted claims at coordinates.
s=1120.0
while s<6650:
    s+=rng.uniform(21,62)
    side=rng.choice((-1,1))
    for j in range(rng.randrange(1,5)):
        t=s+rng.uniform(-16,16);q=pose(t,side*rng.uniform(16.9,63.0))
        if not accept(q,t,True):continue
        if any(np.linalg.norm(q-p)<6.5 for p in tree_positions):continue
        tree_positions.append(q)
        rows.append(row(rng.choice([0,0,1]),q,rng.uniform(.69,1.12)))
# Dense clusters of dry tufted grasses and green forbs against exposed soil;
# preserve intentional quiet gaps, setbacks and farm boundaries.
for side in (-1,1):
    s=1105.0
    while s<6670:
        s+=rng.uniform(8,17)
        if rng.random()<.13:continue
        edge=rng.uniform(13.5,19.5)
        for i in range(rng.randrange(4,10)):
            t=s+rng.uniform(-3.5,3.5);q=pose(t,side*(edge+rng.uniform(-.3,6.8)))
            if not accept(q,t,False):continue
            rows.append(row(rng.choices([2,3,4],[4,4,3])[0],q,rng.uniform(.65,1.34)))
        if rng.random()<.35:
            t=s+rng.uniform(-2,2); q=pose(t,side*rng.uniform(13.6,22))
            if accept(q,t,False):
                rocks.append([round(float(q[0]),2),round(float(q[1]),2),round(rng.uniform(.7,1.8),2),rng.randrange(629),rng.randrange(3)])
# Additional orchard margins and narrow shelterbelt groups. These are illustrative
# planting choices, not a survey of real trees. Prefer the spaces beside actual
# mapped house clusters or cultivated boundaries; retain long clear field views.
# Mature rows tuck behind gardens rather than following the verge like lampposts.
garden_rng=random.Random(382027)
stems=[np.array(r[1:3]) for r in recipe["records"]+rows if r[0]<2]
gardens=[]
def garden_tree(p,t,kind,scale):
    if max(np.abs(p))<1080 or not 1250<t<6550:return False
    sr,gap,_side=nearest(p)
    if abs(t-sr)>18 or not 18.0<=gap<=79.0:return False
    if min(abs(sr-j) for j in known_junctions)<32:return False
    # Nearby existing canopy includes both authored stems and protected stock
    # woodland masks. No new trees in water, yards/buildings, roads or crops.
    canopy=(3.1 if kind==0 else 1.55)*scale
    if box_gap(p,build)<canopy+2. or box_gap(p,damp)<canopy+5.:return False
    if in_polys(p,fb,fields) or in_polys(p,gb,grove):return False
    if any(np.linalg.norm(q-p)<5.+canopy*.5 for q in stems):return False
    if box_gap(p,build)>58. and box_gap(p,fb)>60.:return False
    p=np.round(p,2);stems.append(p)
    gardens.append([kind,float(p[0]),float(p[1]),round(scale*100),
                    garden_rng.randrange(629),garden_rng.randrange(17),1,0])
    return True

for side in (-1,1):
    s=1270.+garden_rng.uniform(0,52)
    while s<6510:
        s+=garden_rng.uniform(58,136)
        if garden_rng.random()<.13:continue
        # Alternating taller poplars and spreading orchard crowns, never the
        # repetitive single-file arrangement of trees sampled on a road line.
        kind=1 if garden_rng.random()<.30 else 0
        lateral=garden_rng.uniform(20.,57.)
        tilt=garden_rng.uniform(-.50,.50)
        count=garden_rng.randrange(3,7)
        spacing=garden_rng.uniform(7.2,10.8)
        for j in range(count):
            t=s+(j-count*.5)*spacing+garden_rng.uniform(-1.6,1.6)
            q=pose(t,side*(lateral+(t-s)*tilt+garden_rng.uniform(-2.0,2.0)))
            sc=garden_rng.uniform(.88,1.25) if kind==1 else garden_rng.uniform(1.12,1.51)
            garden_tree(q,t,kind,sc)
# Where the model already draws actual building footprints, place fruit trees
# in side gardens, not on roofs or in the road. Preserve an unobstructed front
# entrance on the road-facing wall. Group by street interval before choosing
# the plausible yard so an urban cluster is not mechanically planted per house.
plots={}
for bld in context["building_candidates"]:
    centre=np.array(bld["center"]);s,gap,side=nearest(centre)
    if 1300<s<6500 and 14<gap<73. and bld["area_m2"]>45.:
        plots.setdefault((int(s//64),side),[]).append((s,centre,bld))
for key in sorted(plots):
    if garden_rng.random()<.18:continue
    options=plots[key]; garden_rng.shuffle(options)
    count=0
    for s,centre,bld in options:
        poly=np.array(bld["footprint"]); edge=poly[:-1] if np.array_equal(poly[0],poly[-1]) else poly
        order=list(range(len(edge)));garden_rng.shuffle(order)
        for j in order:
            a0,a1=edge[j],edge[(j+1)%len(edge)]
            mid=(a0+a1)*.5;v=mid-centre
            if np.linalg.norm(v)<1.:continue
            q=mid+v/np.linalg.norm(v)*garden_rng.uniform(7.8,10.2)
            t,road_gap,side=nearest(q)
            if road_gap+2.0<nearest(centre)[1]:continue
            sc=garden_rng.uniform(1.18,1.63)
            if garden_tree(q,t,0,sc):count+=1
            if count>=2:break
        if count:break
rows.extend(gardens)
manifest=dict(version=1,classification="Illustrative roadside artistic terrain and vegetation, not additional geographic survey. No road profile changes.",route_length_m=round(L,3),grid_m=15,
              offset_units="centimetres",relief_grid=grid,
              verges=dict(tree_windows=[],windows=[dict(id="supplementary_verges",begin=1100,end=6670),dict(id="garden_shelterbelts",begin=1250,end=6550)],types=recipe["types"],records=rows),
              stone_groups=rocks)
target=BASE/"corridor-relief.json"
target.write_text(json.dumps(manifest,separators=(",",":"))+"\n")
print(f"{target.name}: {len(grid)} grid samples, offsets {min([0]+[x[-1] for x in grid])}..{max([0]+[x[-1] for x in grid])} cm; {dict(Counter(r[0] for r in rows))}; {len(rocks)} rocky groups")
