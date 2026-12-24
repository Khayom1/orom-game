#!/usr/bin/env python3
"""Dense clusters along safe unsealed verges; source is existing map geometry.
Uses the deterministic conservative exclusions and raw route helper of relief bake.
The runtime solves exact shoulder triangles and rejects cable/pole envelopes.
"""
from pathlib import Path
import numpy as np, json,random
# Existing script bakes the independent relief manifest deterministically.
# Reuse its route projection and masks, not copy/paste divergent coordinates.
import bake_corridor_relief as relief
rng=random.Random(355023)
rows=[]
def accept(s,offset,kind):
    p=relief.pose(s,offset); station,gap,_=relief.nearest(p)
    if abs(s-station)>9 or max(np.abs(p))<1010: return False
    if min(abs(station-j) for j in relief.known_junctions)<18:return False
    if relief.box_gap(p,relief.build)<(3.6 if kind else 1.7):return False
    if relief.box_gap(p,relief.damp)<4.3:return False
    return gap>5.45 if kind==0 else gap>13.0
for side in [-1,1]:
 s=1160.
 while s<6620:
    s+=rng.uniform(7,15)
    if rng.random()<.16:continue
    patch_offset=rng.uniform(5.75,6.35)
    # Dense clusters, irregular grass mat margins; open spaces between patches.
    for _ in range(rng.randrange(6,14)):
      t=s+rng.uniform(-2.9,2.9);offset=side*(patch_offset+rng.uniform(-.11,.34))
      if accept(t,offset,0):rows.append([round(t,2),round(offset,3),0,rng.randrange(628),round(rng.uniform(.72,1.48),3),rng.randrange(3)])
    if rng.random()<.40:
      for _ in range(rng.randrange(2,5)):
        t=s+rng.uniform(-4,4);offset=side*rng.uniform(13.6,18.0)
        if accept(t,offset,1):rows.append([round(t,2),round(offset,3),1,rng.randrange(628),round(rng.uniform(.84,1.62),3),rng.randrange(3)])
dest=relief.BASE/'country-meadow.json'
dest.write_text(json.dumps({"classification":"Illustrative dry and green grass clusters and woody-looking low shrubs (no stems solid). Actual road clearance checked in native scene.","version":1,"rows":sorted(rows)},separators=(",",":"))+"\n")
print(dest.name,len(rows),"grass",sum(x[2]==0 for x in rows),"shrubs",sum(x[2]==1 for x in rows))
