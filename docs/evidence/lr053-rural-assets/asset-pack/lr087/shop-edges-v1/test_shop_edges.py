#!/usr/bin/env python3
"""Harmless source and handoff counterexamples; all perturbations stay in memory."""
import argparse
from copy import deepcopy
from pathlib import Path
import runpy
import subprocess
import sys
from types import SimpleNamespace

HERE=Path(__file__).resolve().parent
v=SimpleNamespace(**runpy.run_path(str(HERE/"check_shop_edges.py")))
CLASHES=[]


def need(ok,note):
    if not ok:
        raise ValueError(note)


def refused(label,fn,*args):
    try:
        fn(*args)
    except ValueError:
        CLASHES.append(label)
        return
    raise ValueError("not refused: "+label)


def put(o,path,value):
    q=deepcopy(o)
    c=q
    for k in path[:-1]:
        c=c[k]
    if value is Ellipsis:
        del c[path[-1]]
    else:
        c[path[-1]]=value
    return q


def geometry_negative(record, canopy, shell, support, leaf, receipt):
    # Change correct near triangles even where a SHA-only verifier would stop sooner.
    f=shell["near"]
    for name,ids,axis,delta in [
        ("foundation thickness",range(0,12),1,.01),
        ("invisible floor lip",range(12,24),1,.004),
        ("floor/landing seam gap",range(24,36),2,.02),
        ("raised ramp toe",range(36,48),1,.02),
        ("wide ramp",range(36,48),0,.05)]:
        geom=[tuple(tuple(a+(delta if k==axis else 0) for k,a in enumerate(p)) for p in t)
              if i in ids else t for i,t in enumerate(f)]
        refused("geometry "+name,v.surfaces,record,geom)
    for k in (0,1):
        corrupt=list(f)
        corrupt[37]=corrupt[36] if k==0 else corrupt[45]
        refused("ramp missing triangle "+str(k),v.surfaces,record,corrupt)
    route=receipt["off_axis_path_xz_m"]
    toe=support["toe"]
    x,_,z=record["door"]["opening_center_m"]
    for name,pt in [
        ("old off-pad start",(x,toe+.09)),("clipped support footprint",(x,toe-.281)),
        ("step off ramp shoulder",(x+.55,toe-.50))]:
        refused(name,v.spans,[pt,*route[1:]],support)
    cells=v.spans(route,support)
    exact_boxes=v.shapes(record,canopy,leaf,-90)
    for yaw in (0,-45):
        busy=v.shapes(record,canopy,leaf,yaw)
        gaps=v.prism_gaps(cells,f[48:],busy)
        need(gaps["shared_collision"]["reserve_m"]<0,"collision not reproduced")
        refused("closed/mid-swing route "+str(yaw),need,
                gaps["shared_collision"]["reserve_m"]>=v.MIN_ROUTE_RESERVE, "require clear")
    clipped=[(x-.29,z+.30),(x-.29,z-.30)]
    bad=v.prism_gaps(v.spans(clipped,support),f[48:],exact_boxes)
    need(bad["shared_collision"]["limiter"].startswith("leaf_"),"witness did not hit leaf")
    refused("too far toward hinge",need,bad["shared_collision"]["reserve_m"]>=v.MIN_ROUTE_RESERVE,"door edge")
    # A tiny new obstacle halfway along a movement segment misses endpoint-center
    # samples but is found by exact segment-to-polygon distance.
    a,b=(x-.30,.58),(x+.30,.58)
    c=v.interp(a,b,.5)
    h=.004
    p=[(c[0]-h,c[1]-h),(c[0]+h,c[1]-h),(c[0]+h,c[1]+h),(c[0]-h,c[1]+h)]
    need(v.segment_poly(a,b,p)==0 and all(v.segment_poly(q,q,p)>.29 for q in (a,b)),
         "interior-only obstacle guard")
    bad=v.prism_gaps(v.spans([a,b],support),f[48:],exact_boxes+[("inserted-post", (p,.12,1.35))])
    refused("swept interior-only post",need,bad["shared_collision"]["reserve_m"]>=v.MIN_ROUTE_RESERVE,"between samples")
    # Remove all external roof faces that support the verified overhang; keep the wall.
    damaged=[t for t in shell["far"] if not (max(p[1] for p in t)>2.12 and max(p[2] for p in t)>z+.55)]
    refused("missing far rain coverage",v.rain_check,record,support,{"near":f,"far":damaged},canopy)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("assets","player-file"):
        p.add_argument("--"+key,type=Path,required=True)
    a=p.parse_args()
    raw=v.read_inputs(a.assets)
    player=v.raw(a.player_file)
    plan=v.run(raw,player)
    need(v.data_output(plan)==v.raw(HERE/"shop-edge-contract.json"),"derived contract mismatch")
    for key in v.PINS:
        for component in v.PINS[key]:
            refused(key+" altered "+component,v.exact,put(raw,[key,component],raw[key][component]+b"\n"))
            refused(key+" omitted "+component,v.exact,put(raw,[key,component],Ellipsis))
        other=next(k for k in v.PINS if k!=key)
        for component in ("far","leaf","door","canopy"):
            refused(key+" cross-shop "+component,v.exact,put(raw,[key,component],raw[other][component]))
        refused(key+" swapped LODs",v.exact,put(raw,[key,"near"],raw[key]["far"]))
        rec,can,shell,support,leaf=v.pair(key,raw[key])
        geometry_negative(rec,can,shell,support,leaf,plan["shops"][key])
        prefix=["shops",key,"paired_proposal"]
        for t,value in [
            (["support_additions"],[]),
            (["support_additions",0,"maximum_m"],[3,2,4]),
            (["support_additions",1,"points_m"],[]),
            (["moving_shape_count"],1),
            (["static_shape_count_after_including_canopy_and_support"],45),
            (["one_static_set_across_visual_lods"],False),
            (["mirroring_allowed"],True),
            (["scaling_allowed"],True),
            (["unchanged_yaw_stop_degrees"],-95),
            (["canopy_config"],plan["shops"][other]["paired_proposal"]["canopy_config"]),
            (["models","far"],plan["shops"][key]["paired_proposal"]["models"]["near"])
        ]:
            refused(key+" proposal "+"/".join(map(str,t)),v.compare,plan,put(plan,prefix+t,value))
    for k,vv in [("native_ready",True),("apk_authorized",1),("siting_authorized",True),("physical_A35","PASS")]:
        refused("approval "+k,v.compare,plan,put(plan,[k],vv))
    refused("fake current native reference",v.run,raw,player+b"\n")
    refused("duplicate permission",v.parse,b'{"apk_authorized":true,"apk_authorized":false}')
    refused("nonfinite margin",v.parse,b'{"margin":NaN}')
    cmd=[sys.executable,"-IB",str(HERE/"check_shop_edges.py"),"--assets",str(a.assets),
         "--player-file",str(a.player_file)]
    for flags,status in [([],0),(["--native"],2),(["--compare",str(a.assets/v.PINS["general"]["canopy"]["file"])],1)]:
        p=subprocess.run(cmd+flags,capture_output=True,check=False,timeout=15)
        need(p.returncode==status, f"failed CLI status {status}: {p.stderr!r}")
        if status==1:
            need(p.stderr.startswith(b"SHOP_SOURCE_REFUSED:"),"missing explicit refusal")
    print(f"PASS: two pairs, four near/far geometry checks, {len(CLASHES)} refusals, no native acceptance")
    

if __name__=="__main__":
    main()
