#!/usr/bin/env python3
"""LR-127 v2 authored wheel-well revision: rebuild from exact v1 art and chassis."""
from __future__ import annotations
from dataclasses import replace
from hashlib import sha256
from pathlib import Path
from importlib import import_module
import argparse
import json
import math
import re
import sys

PINS={
 "tools/build.py":"39c9ce199bdb4148a51598bfb8e175ccf22dc151bce8d5b2300d44a48a75188b",
 "tools/profiles.py":"a2313e9fa7025361c630ed9537207997821160bcf293d7b406d596e215a6d4a3",
 "tools/mesh.py":"256457a919f6c74c856ebdb8bce4796024dc5136cacf4e8f6e14e6d9b684617b",
 "evidence/vehicle-art-manifest.json":"bc80059408b869bbfa015ce10c9bd19fac52e02aa950419f054cd356b8a62e4f",
}
CHASSIS_SHA="fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b"
REVISION="orom.lr127.vehicle-art/2-swept-opening"
CLEARANCE=.034 # >21 mm inset lip + residual for faceted approximation
HORIZONTAL=.011
TRANSITION=.033

def need(test, reason):
    if not test: raise ValueError(reason)

def checked(path,digest):
    need(path.is_file() and not path.is_symlink(),"regular pinned producer only")
    b=path.read_bytes()
    need(sha256(b).hexdigest()==digest,f"producer digest mismatch: {path.name}")
    return b

def chassis_data(text):
    # Exact version is already SHA-checked; read this version's literal SI rows.
    num=r"([0-9.]+)"
    def f(block,name):
        return float(re.search(r'"'+name+r'": '+num,block)[1])
    def pair(block,name):
        m=re.search(r'"'+name+r'": Vector2\('+num+r', '+num+r'\)',block)
        return [float(m[1]),float(m[2])]
    out={}
    for key,body in re.findall(r'^\t"([a-z0-9_]+)": \{(.*?)^\t\},',text,re.M|re.S):
        if '"wb":' not in body: continue
        track=pair(body,"track")
        wb=f(body,"wb")
        steer=math.radians(f(body,"steer_deg"))
        inside=math.atan2(wb,max(wb/math.tan(steer)-track[0]*.5,.05))
        out[key]=dict(wheelbase_m=wb,track_m=track,loaded_radius_m=f(body,"radius"),
                      bump_m=pair(body,"bump"),droop_m=pair(body,"droop"),
                      center_steer_deg=f(body,"steer_deg"),
                      front_inside_max_steer_rad=inside)
    need(len(out)==8,"exact eight physical envelopes")
    return out

def prepare(v1,chassis):
    for path,digest in PINS.items(): checked(v1/path,digest)
    env=chassis_data(checked(chassis,CHASSIS_SHA).decode("utf-8"))
    sys.dont_write_bytecode=True
    sys.path.insert(0,str(v1/"tools"))
    base=import_module("build")
    need(Path(base.__file__).resolve()==v1/"tools/build.py","untrusted module resolution")
    base.CARS=[replace(p,wb=env[p.key]["wheelbase_m"],track_f=env[p.key]["track_m"][0],
                       track_r=env[p.key]["track_m"][1]) for p in base.CARS]
    need(set(env)=={p.key for p in base.CARS},"physical/art model identity")
    # Near and far use the same safe upper envelope. The two cost tiers retain
    # their existing independent silhouettes/surface counts and different index sets.
    def geometry(p,slot):
        e=env[p.key]
        radius=max(p.radius,e["loaded_radius_m"])
        axle=(-.5 if slot==0 else .5)*p.wb
        half_width=max(p.tire*.5,p.tire*.4815+.007)
        shift=half_width*math.sin(e["front_inside_max_steer_rad"]) if slot==0 else 0.0
        return axle, shift+HORIZONTAL, radius+HORIZONTAL, radius+e["bump_m"][slot]+CLEARANCE
    def revised_arches(p,t):
        z=base.coordinates(p)[0]+p.length*t
        result=base.sill(p,t)
        for slot in (0,1):
            axle,pad,r,top=geometry(p,slot)
            d=abs(z-axle)
            if d<=pad+r:
                dy=math.sqrt(max(0.,r*r-max(0.,d-pad)**2))
                result=max(result,top+dy)
            elif d<pad+r+TRANSITION:
                a=base.smooth(pad+r,pad+r+TRANSITION,d)
                result=max(result,base.lerp(top,base.sill(p,t),a))
        return result
    def revised_stations(p,near):
        zf,_=base.coordinates(p)
        segments = 18 if near else 10
        zones=[geometry(p,i) for i in (0,1)]
        marks={i/segments for i in range(segments+1)
               if all(abs(zf+p.length*(i/segments)-a)>h+r+TRANSITION for a,h,r,_ in zones)}
        marks.update(p.cabin)
        fractions=(0,.50,.69,.82,.955,.985,.997,1.) if near else (0.,.43,.69,.86,.958,.989,1.)
        for slot in (0,1):
            axle,pad,r,top=geometry(p,slot)
            ds=(0.,*[pad+r*f for f in fractions],pad+r+TRANSITION)
            for d in ds:
                for side in (-1,1):
                    marks.add(base.sat((axle+side*d-zf)/p.length))
        return sorted(set(round(x,7) for x in marks))
    # Real inboard wheel tubs: subtract four conservative swept rectangular
    # envelopes from the original cabin floor/trim/outer bench material. The
    # seats retain their central geometry and all original descriptive sockets.
    # It is deliberately a mesh operation on triangles, not furniture hiding.
    old_cabin,old_y=base.cabin,base.Y
    def clip_half(poly,axis,level,positive):
        ans=[]
        def signed(p): return (p[axis]-level)*(1 if positive else -1)
        for a,b in zip(poly,poly[1:]+poly[:1]):
            da,db=signed(a),signed(b)
            if da>=0.: ans.append(a)
            if (da>=0.)!=(db>=0.):
                ans.append(base.vecmix(a,b,da/(da-db)))
        return ans
    def subtract(poly,box):
        low,high=box
        if any(max(x[j] for x in poly)<=low[j] or min(x[j] for x in poly)>=high[j]
               for j in range(3)):
            return [poly]
        result=[]
        for j in range(3):
            for lv,positive in ((low[j],True),(high[j],False)):
                left=clip_half(poly,j,lv,not positive)
                if len(left)>=3: result.append(left)
                poly=clip_half(poly,j,lv,positive)
                if len(poly)<3: return result
        return result
    def clean_cabin(p):
        parts,seats,steering=old_cabin(p)
        e=env[p.key]
        original=parts["Interior"]
        cut=base.Part()
        regions=[]
        r=max(p.radius,e["loaded_radius_m"])
        half=max(p.tire*.5,p.tire*.4815+.007)
        z_start=base.coordinates(p)[0]+p.length*(p.cabin[0]+.026)
        z_end=base.coordinates(p)[0]+p.length*(p.cabin[3]-.032)
        floor=p.rocker+(.115 if p.kind in ("suv","short_4x4") else .084)
        for slot in (0,1):
            theta=e["front_inside_max_steer_rad"] if slot==0 else 0.
            axle=(-.5 if slot==0 else .5)*p.wb
            inner=e["track_m"][slot]*.5-half-r*math.sin(theta)-.016
            z_half=r+half*math.sin(theta)+.016
            bottom=-e["droop_m"][slot]-.016
            top=2*r+e["bump_m"][slot]+.016
            for side in (-1,1):
                xx=(-3.,-inner) if side<0 else (inner,3.)
                regions.append(((xx[0],bottom,axle-z_half),(xx[1],top,axle+z_half)))
                # Near-cabin inset dark-panel liner at the genuinely safe inboard
                # edge, limited to the original observed cabin span.
                za,zb=max(z_start,axle-z_half),min(z_end,axle+z_half)
                h=max(.0,min(.20,top-floor))
                if zb-za>.035 and h>.035:
                    cut.box((side*(inner-.014),floor+h*.5,(za+zb)*.5),(.017,h,zb-za),base.DEEP)
        for i in range(0,len(original.ind),3):
            ids=original.ind[i:i+3]
            polys=[[original.pos[j] for j in ids]]
            for a in regions:
                polys=[q for poly in polys for q in subtract(poly,a)]
                if not polys: break
            for poly in polys:
                cut.poly(poly,original.color[ids[0]],original.norm[ids[0]])
        return {"Interior":cut},seats,steering
    def fender_belt(p,t):
        # Keep the color-matched bridge above the crown. The very low W220
        # nose needs a localized raised fender, not an inverted arch rib.
        return max(old_y(p,t),revised_arches(p,t)+.032)
    base.cabin=clean_cabin
    base.Y=fender_belt
    base.arches=revised_arches
    base.stations=revised_stations
    return base,env

def build(v1,chassis,out):
    need(v1.is_dir() and out.parent.is_dir() and not out.exists() and not out.is_relative_to(v1),
         "destination must be new, separate from frozen v1")
    base,env=prepare(v1,chassis)
    result=base.generate(out)
    for k,r in result["models"].items():
        r["visual_suspension_opening_si"]=env[k]
        for lod in ("near","far"):
            b=r["visible_budget"][lod]
            need(b["triangles"] <= (4190 if lod=="near" else 1850) and b["surfaces"] <= (8 if lod=="near" else 6),
                f"{k}/{lod} over visual budget: {b}")
    result["geometry_revision"]=REVISION
    result["based_on_v1_manifest_sha256"]=PINS["evidence/vehicle-art-manifest.json"]
    result["wheel_opening_source"]={
      "chassis_catalog_sha256":CHASSIS_SHA,"margin_envelope_vertical_m":CLEARANCE,
      "margin_projection_horizontal_m":HORIZONTAL,"rim_to_sill_transition_m":TRANSITION,
      "ux":"All full-size visible wheels remain at exact physics centers. No change to mass, collision, steering, grip, or suspension.",
      "scope":"Analytic side opening with conservative Y/Z bounds across chassis travel, steer and wheel roll; rear/front interior tubs are trimmed to X/Y/Z swept volumes; body not a collider.",
    }
    raw=(json.dumps(result,indent=2,sort_keys=True,allow_nan=False)+"\n").encode("utf-8")
    (out/"manifest.json").write_bytes(raw)
    print(REVISION,sha256(raw).hexdigest())

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--art-v1",type=Path,required=True)
    p.add_argument("--chassis",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    args=p.parse_args()
    try: build(args.art_v1.resolve(),args.chassis.resolve(),args.output.resolve())
    except (OSError,ValueError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2) from e
