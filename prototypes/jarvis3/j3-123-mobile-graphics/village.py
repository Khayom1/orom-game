"""Deterministic local village surrogate + render budget planner."""
from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
import math
from random import Random
from typing import Iterable

SEED=1230220
CELL_M=18.0
EYE=(7.0,24.0,42.0)
CENTRE=(0,0.6,-13.0)
FAR_METRES={"mountain_juniper":49.0,"sage_scrub":42.0,"alpine_cushion":39.0,"ridgeline":63.0}
LOD_KINDS=tuple(FAR_METRES)
PLANTS=tuple(LOD_KINDS[:3])
# Exact profiles from J3-122, checked against its pinned phase.gd in source loader.
WIND={"mountain_juniper":(0.15,3.06,0.0),"sage_scrub":(0.045,0.48,0.125),
      "alpine_cushion":(0.012,0.21,0.375)}

@dataclass(frozen=True)
class Instance:
    token:int
    kind:str
    x:float
    y:float
    z:float
    scale:float=1.0

    def metres(self):
        return math.dist((self.x,self.y,self.z),EYE)
    def layer(self,detail:bool):
        if self.kind not in FAR_METRES:
            return self.kind
        return self.kind+("_near" if detail or self.metres()<FAR_METRES[self.kind] else "_far")
    def cell(self):
        return (math.floor(self.x/CELL_M),math.floor(self.z/CELL_M))
    def transform(self):
        return self.x,self.y,self.z,self.scale


def village(seed=SEED) -> tuple[Instance,...]:
    rng=Random(seed)
    result=[]
    def add(kind,x,z,scale=1.,y=0.):
        result.append(Instance(len(result),kind,round(x,4),y,round(z,4),round(scale,4)))
    add("ground",0,-20)
    for r in range(5):
        for c in range(6):
            x=-22.+c*8.8+(r%2)*.7
            z=-4.-r*10.5
            add("courtyard_facade",x,z,rng.uniform(.90,1.08))
    for r in range(18):
        for c in range(23):
            x=-30.+c*2.72+rng.uniform(-.5,.50)
            z=10.-r*3.64+rng.uniform(-.61,.61)
            # Deterministic human-scale center path; leave each threshold unchanged between A/B.
            if -2.8<x<2.8 or any(abs(x-h.x)<2.8 and abs(z-h.z)<2.15 for h in result[1:31]):
                continue
            kind=PLANTS[(r+2*c)%3]
            add(kind,x,z,rng.uniform(.72,1.17))
    for i in range(85):
        x=rng.uniform(-33,33)
        z=rng.uniform(-71,11)
        if abs(x)<3.2 or any(abs(x-h.x)<3.1 and abs(z-h.z)<2.3 for h in result[1:31]):
            continue
        add("ridgeline",x,z,rng.uniform(.15,.45))
    return tuple(result)


def plan(instances: Iterable[Instance],detail:bool,objects_only:bool=False) -> dict:
    out=defaultdict(list)
    for site in instances:
        if objects_only and site.kind=="ground":
            continue
        out[(site.layer(detail),*site.cell())].append(site)
    return dict(sorted((key,tuple(sorted(rows,key=lambda x:x.token))) for key,rows in out.items()))


def geometry_budget(groups,triangles):
    n=sum(map(len,groups.values()))
    by_key=defaultdict(int)
    for k,values in groups.items():
        by_key[k[0]]+=len(values)
    return {"instances":n,"submissions_solo":n,"submissions_chunked":len(groups),
            "submitted_triangles":sum(len(values)*triangles[key[0]] for key,values in groups.items()),
            "model_instance_counts":dict(sorted(by_key.items()))}


def ground_rows() -> list:
    # Original neutral non-textured benchmark ground only. Not real terrain/placement.
    def v(p):
        return (*p,0.,1.,0.,.26,.20,.12,1.)
    a,b,c,d=((-42.,-.045,-64.),(42.,-.045,-64.),(42.,-.045,42.),(-42.,-.045,42.))
    return [v(q) for q in (a,d,c,a,c,b)]
