#!/usr/bin/env python3
"""LR-097 Suman clinic: exact paired source, swept route and canopy proxy fix."""
import argparse
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
from itertools import product
import json
import math
from pathlib import Path
import re
from struct import calcsize,unpack_from

HERE=Path(__file__).resolve().parent
PIN="8e6b7fefacc2710a685c742ac873347f978f840e"
PINS={"clinic.json":"0b6e3c78acd96fe6075564fa647e27e101308d3b",
      "suman_near.glb":"d94e91827ba48ada3b057d30407c560b3ddd0db8",
      "suman_far.glb":"7cb6652730ded69db92c6fb92db1df0293fbf9af",
      "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
      "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
BOXES=(("porch soffit",(-2.21,2.99,3.25),(2.21,3.125,5.61)),
       ("porch top slab",(-2.26,3.125,3.20),(2.26,3.216,5.66)),
       ("porch front fascia",(-1.735,2.506,5.4875),(1.735,2.99,5.5725)))
RADIUS=.29
HEIGHT=1.74
GUARD=.0001
EPS=8e-7
CFG="clinic-proxies-v2.json"
REPORT="clinic-route-evidence.json"


def need(ok,msg):
    if not ok: raise ValueError(msg)


def bytes_json(d):return (json.dumps(d,sort_keys=True,indent=2,allow_nan=False,ensure_ascii=False)+"\n").encode()
def hashb(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def hash2(b):return sha256(b).hexdigest()
def d(a,b):return tuple(x-y for x,y in zip(a,b))
def vdot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def aabb(p):return tuple(map(min,zip(*p))),tuple(map(max,zip(*p)))


def bin_mesh(raw):
    stamp,ver,size,n,tag=unpack_from("<4sIII4s",raw)
    need((stamp,ver,size,tag)==(b"glTF",2,len(raw),b"JSON") and n%4==0,"GLB container")
    doc=json.loads(raw[20:20+n])
    m,tag=unpack_from("<I4s",raw,20+n)
    need(tag==b"BIN\0" and m+28+n==len(raw) and doc["buffers"]==[{"byteLength":m}],"BIN chunk")
    need(len(doc["nodes"])==len(doc["meshes"])==1 and set(doc["nodes"][0])=={"name","mesh"}
         and doc["nodes"][0]["mesh"]==0,"root transform")
    base=28+n
    def unpack(i,fmt,typ):
        a=doc["accessors"][i]; b=doc["bufferViews"][a["bufferView"]]
        size_=calcsize(fmt)
        stride=b.get("byteStride",size_)
        start=b.get("byteOffset",0)+a.get("byteOffset",0)
        need(a["componentType"]==typ and b["buffer"]==0 and
             start+(a["count"]-1)*stride+size_<=m,"shape of accessor")
        return [unpack_from(fmt,raw,base+start+i*stride) for i in range(a["count"])]
    triangles=[]
    prims=doc["meshes"][0]["primitives"]
    for p in prims:
        need(p.get("mode",4)==4,"topology")
        v=unpack(p["attributes"]["POSITION"],"<fff",5126)
        normals=unpack(p["attributes"]["NORMAL"],"<fff",5126)
        ids=[b for (b,) in unpack(p["indices"],"<H",5123)]
        need(len(v)==len(normals) and len(ids)%3==0 and max(ids)<len(v)
             and all(math.isfinite(c) for x in v for c in x),"triangles")
        for j in range(0,len(ids),3):
            ixs=ids[j:j+3]
            t=tuple(v[k] for k in ixs)
            nr=cross(d(t[1],t[0]),d(t[2],t[0]))
            need(math.hypot(*nr)>1e-9 and all(vdot(nr,normals[k])>0 for k in ixs),"winding")
            triangles.append(t)
    need(len(doc["images"])==1 and len(doc["materials"])==2 and "uri" not in doc["images"][0],
         "expected embedded paint and glyph atlas")
    png=doc["bufferViews"][doc["images"][0]["bufferView"]]
    pic=raw[base+png["byteOffset"]:base+png["byteOffset"]+png["byteLength"]]
    need(pic[:8]==b"\x89PNG\r\n\x1a\n" and unpack_from(">II",pic,16)==(512,128),"glyph PNG")
    return triangles,len(prims),hash2(pic)


def tri_key(t):return tuple(sorted(tuple(round(c,6) for c in q) for q in t))


def solid(faces,lo,hi):
    verts=set(product(*zip(lo,hi)))
    selected=[]
    for n,t in enumerate(faces):
        if set(tri_key(t))<=verts:selected.append((n,t))
    need(len(selected)==12,"missing source cuboid "+str(lo))
    oriented=Counter()
    for _,t in selected:
        q=tuple(tuple(round(c,6) for c in v) for v in t)
        oriented.update((p,z) for p,z in zip(q,q[1:]+q[:1]))
    need(len(oriented)==36 and set(oriented.values())=={1} and
         all((b,a) in oriented for a,b in oriented),"open or duplicated solid")
    for i in range(3):
        for val,expect in zip((lo[i],hi[i]),(-1,1)):
            bank=[t for n,t in selected if all(abs(q[i]-val)<EPS for q in t)]
            need(len(bank)==2 and all(cross(d(t[1],t[0]),d(t[2],t[0]))[i]*expect>EPS
                 for t in bank),"outward face pair")
    return tuple(sorted(tri_key(t) for _,t in selected)), {n for n,t in selected}


def ramp_support_ids(faces):
    ramp={(-1.08,0,5.4),(1.08,0,5.4),(-1.08,.22,5.4),(1.08,.22,5.4),
          (-1.08,0,8.7),(1.08,0,8.7)}
    top=set(v for v in ramp if v[2]==8.7 or v[1]==.22)
    ix={i for i,t in enumerate(faces) if set(tri_key(t))<=ramp}
    seats=[t for i,t in enumerate(faces) if i in ix and set(tri_key(t))<=top]
    need(len(ix)==8 and len(seats)==2 and {q for t in seats for q in tri_key(t)}==top and
         all(cross(d(t[1],t[0]),d(t[2],t[0]))[1]>0 for t in seats),"walkable exact ramp")
    return ix


def ray_y(x,z,tri):
    a,b,c=tri
    aa,bb=d(a,c),d(b,c)
    det=aa[0]*bb[2]-aa[2]*bb[0]
    if abs(det)<1e-12:return None
    k,l=x-c[0],z-c[2]
    u,v=(k*bb[2]-l*bb[0])/det,(aa[0]*l-aa[2]*k)/det
    if min(u,v,1-u-v)>-EPS:return c[1]+aa[1]*u+bb[1]*v
    return None


def design_foot(z):
    return min(.22,max(0,(8.7-z)/15))


def continuity(route,bounds):
    expected={"hall":(-5.4,5.4,-3.2,3.2),"porch":(-2.3,2.3,3.2,5.4),
              "ramp":(-1.08,1.08,5.4,8.7)}
    wanted=[(-5.4,0,-3.2,5.4,.22,3.2),(-2.3,0,3.2,2.3,.22,5.4)]
    need(bounds["level_boxes_min_max"]==[list(x) for x in wanted] and
         bounds["ramp_top"]==[[-1.08,.22,5.4],[1.08,.22,5.4],[1.08,0,8.7],[-1.08,0,8.7]],
         "walkable support contract")
    reserves=[]
    for a,b in zip(route,route[1:]):
        xlo,xhi=sorted((a[0],b[0])); zlo,zhi=sorted((a[1],b[1]))
        z0,z1=zlo-RADIUS,zhi+RADIUS
        need(-3.2<z0<=z1<8.7,"disc exits sourced support")
        for x0,x1,edge0,edge1 in expected.values():
            if max(z0,edge0)>min(z1,edge1):continue
            lateral=min(xlo-RADIUS-x0,x1-xhi-RADIUS)
            need(lateral>.01,"whole swept disc leaves walkable width")
            reserves.append(lateral)
    need(abs(design_foot(5.4)-.22)<EPS and abs(design_foot(8.7))<EPS,
         "non-flush ramp transition")
    return {"minimum_lateral_support_reserve_m":round(min(reserves),7),
            "toe_before_only_matched_support_m":.02,
            "ramp_to_porch_seam_height_m":0.0,
            "support_partitions_xz":expected,"external_site_y_at_toe_m":0.0}


def north_support(faces,exclude,zpoints):
    candidate=[t for i,t in enumerate(faces) if i in exclude and
               cross(d(t[1],t[0]),d(t[2],t[0]))[1]>0 and max(p[1] for p in t)<.222]
    n=0
    for x,z in product((-.29,0,.29),zpoints):
        h=max((hit for t in candidate if (hit:=ray_y(x,z,t)) is not None),default=-1)
        need(abs(h-design_foot(z))<.001002,"missing actual support at "+str((x,z)))
        n+=1
    return n


def rectspan(p,q):return tuple(sorted((p,q)))
def axis_gap(a,b):return max(0,a[0]-b[1],b[0]-a[1])


def corridor(p,q,obstacles,radius=RADIUS):
    require_axes=(p[0]==q[0] or p[1]==q[1])
    need(require_axes,"path not cardinal within clinic local")
    x,z=rectspan(p[0],q[0]),rectspan(p[1],q[1])
    up=design_foot(z[0])+HEIGHT+.001
    base=design_foot(z[1])
    gaps=[]
    for tag,lo,hi in obstacles:
        if hi[1]<=base+EPS or lo[1]>=up+EPS:continue
        gaps.append((math.hypot(axis_gap(x,(lo[0],hi[0])),axis_gap(z,(lo[2],hi[2])))-radius,tag))
    return min(gaps,default=(100,"none"))


def whole_path(path,obs,guard=.03):
    margins=[corridor(p,q,obs) for p,q in zip(path,path[1:])]
    need(min(margins)[0]>guard,"route refused; limiting witness: "+repr(min(margins)))
    return {"segments":len(margins),"min_margin_m":round(min(margins)[0],7),
            "limiting_set":min(margins)[1]}


def jump_contact(p,obstacles):
    span=tuple((x,x) for x in p)
    stand=design_foot(p[1])+HEIGHT
    found=[]
    for tag,lo,hi in obstacles:
        if lo[1]<=stand+EPS:continue
        x=axis_gap(span[0],(lo[0],hi[0]))
        z=axis_gap(span[1],(lo[2],hi[2]))
        u=math.hypot(x,z)
        if u<RADIUS:
            found.append((lo[1]+RADIUS-math.sqrt(RADIUS**2-u*u),tag))
    return min(found,default=(math.inf,"none"))


def ray_stride_z(x,y,tri):
    a,b,c=tri
    e,f=d(a,c),d(b,c)
    det=e[0]*f[1]-e[1]*f[0]
    if abs(det)<1e-12:return None
    k,l=x-c[0],y-c[1]
    u,v=(k*f[1]-l*f[0])/det,(e[0]*l-e[1]*k)/det
    if min(u,v,1-u-v)>-EPS:return c[2]+e[2]*u+f[2]*v
    return None


def aperture_read(mesh):
    for x,y in product((-.62,0,.62),(.45,1.20,2.20)):
        need(not any(hit is not None and 2.87<hit<3.48 for t in mesh if
                     (hit:=ray_stride_z(x,y,t)) is not None),"blocked real portal")
    return 9


def source_constants(player,prj):
    s=player.decode()
    a=re.search(r"capsule\.radius = ([0-9.]+)",s)
    b=re.search(r"_standing_height := ([0-9.]+)",s)
    v=re.search(r"const JUMP_SPEED := ([0-9.]+)",s)
    g=re.search(r"const GRAVITY := ([0-9.]+)",s)
    hz=re.search(r"common/physics_ticks_per_second=([0-9]+)",prj.decode())
    need(all((a,b,v,g,hz)) and float(a[1])==RADIUS and float(b[1])==HEIGHT and
         "collision_shape.position.y = _standing_height * 0.5" in s,"pinned feet origin")
    return float(v[1]),float(g[1]),int(hz[1])


def ballistic(foot,v,g,hz):
    result=[foot+HEIGHT]
    for n in range(hz):
        result.append(result[-1]+(v-g*n/hz)/hz)
    return result


def operation(stock):
    z=deepcopy(stock)
    need(len(z["proxies"])==19 and sum(p["tag"]=="porch roof" for p in z["proxies"])==1,
         "Unexpected stock collision set")
    at=next(i for i,p in enumerate(z["proxies"]) if p["tag"]=="porch roof")
    z["proxies"][at:at+1]=[{"tag":name,
                            "min":[round(n-GUARD,6) for n in lo],
                            "max":[round(n+GUARD,6) for n in hi]}
                           for name,lo,hi in BOXES]
    z["revision"]={"schema":"orom.lr097.clinic-porch/1","base_commit":PIN,
                   "source_git_blobs":PINS,"fixed_box_count":21,
                   "replace":"replace clinic.json once, not 19+21 or coexistence",
                   "source_overhead_guard_m":GUARD,
                   "scope":"porch shape revision only; no native runtime or terrain claim",
                   "visual_lod":"Keep near for waiting-room occupancy, immediate approach, room/door/seat visibility in any view or uncertain state. If required near is unavailable, defer placement. No collision changes at LOD transitions.",
                   "rollback":"defer this clinic slice and restore approved world baseline; never enable the superseded broad roof proxy at this active site."}
    return z


def verified(source,motion):
    raw={path:((motion if path in ("game/player.gd","project.godot") else source)/path).read_bytes() for path in PINS}
    need({k:hashb(v) for k,v in raw.items()}==PINS,"not immutable clinic/character source")
    old=json.loads(raw["clinic.json"])
    new=operation(old)
    need([t for t in new["proxies"] if t["tag"] not in {q[0] for q in BOXES}]==
         [t for t in old["proxies"] if t["tag"]!="porch roof"],"Non-porch shapes changed")
    layouts={}
    poly={}
    supports={}
    recheck={}
    for name in ("near","far"):
        key="suman_"+name+".glb"
        data=raw[key]
        mesh,n,atlas=bin_mesh(data)
        source_hdr=old[name]
        need(len(mesh)==source_hdr["triangles"] and n==source_hdr["primitives"]==2 and
             hash2(data)==source_hdr["sha256"],"unchanged asset")
        layouts[name]={"triangles":len(mesh),"draw_primitives":n,"texture_sha256":atlas,"sha256":hash2(data)}
        poly[name]=mesh
        support=ramp_support_ids(mesh)
        for aa,bb in (((-5.4,0,-3.2),(5.4,.22,3.2)),((-2.3,0,3.2),(2.3,.22,5.4))):
            _,ids=solid(mesh,aa,bb)
            support |= ids
        if name=="near":support |= solid(mesh,(-5.21,.22,-3.01),(5.21,.221,3.01))[1]
        supports[name]=support
        recheck[name]={"porch":{k:solid(mesh,o,h)[0] for k,o,h in BOXES},
                       "lintel":solid(mesh,(-.92,2.49,3.01),(.92,2.56,3.25))[0]}
    need(recheck["near"]==recheck["far"] and layouts["near"]["texture_sha256"]==
         layouts["far"]["texture_sha256"],"shared geometry and texture parity")
    proxies=lambda cfg:[(p["tag"],p["min"],p["max"]) for p in cfg["proxies"]]
    installed=proxies(new)
    before=proxies(old)
    geom={k:[("tri:"+str(i),*aabb(t)) for i,t in enumerate(val) if i not in supports[k]] for k,val in poly.items()}
    route=[(0,8.39),(0,5.4),(0,3.11),(0,.65),(2.55,.65),(2.55,-.40),
           (2.12,-.40),(2.12,.65),(2.55,.65),(0,.65),(0,-.85),
           (0,.65),(0,3.11),(0,5.4),(0,8.39)]
    widened=[(0.,8.39),(0.,5.4),(0.,3.11),(0.,.65)]
    zpoints=(8.39,8.1,7.05,6.0,5.4,5.22,4.42,3.11,.65,-.4,-.85)
    routes={}
    footprint=continuity(route,new["walkable"])
    for k,obs in (("fixed",installed),*geom.items()):
        r=whole_path(route,obs)
        extra=min(corridor(p,q,obs,.74)[0] for p,q in zip(widened,widened[1:]))
        need(extra>.08,"corridor no longer allows ±0.45 shifted center movement")
        r["offset_axis_extra_m"]=round(extra,7)
        if k!="fixed":
            r["support_probes"]=north_support(poly[k],supports[k],zpoints)
            r["clear_aperture_rays"]=aperture_read(poly[k])
        routes[k]=r
    need(.29+8.39<8.7 and 2.55+.29<5.4 and .29<1.08,"swept body entirely on support footprints")
    # Discrete jump witnesses only. Full walk proof above uses all segments.
    speed,gravity,hz=source_constants(raw["game/player.gd"],raw["project.godot"])
    jumper={}
    for label,position,want in (("porch_center",(0,4.40),False),("porch_fascia",(0,5.52),True),
                                ("entrance_lintel",(0,3.11),True),("public_waiting",(2.55,.65),False)):
        true={k:jump_contact(position,obs) for k,obs in geom.items()}
        old_y,old_tag=jump_contact(position,before)
        new_y,new_tag=jump_contact(position,installed)
        path=ballistic(design_foot(position[1]),speed,gravity,hz)
        max_y=max(path)
        need((new_y<max_y)==want and all((a<max_y)==want for a,k in true.values()),"head witness disagrees")
        if label=="porch_center":
            need(old_tag=="porch roof" and old_y<max_y and old_y<new_y-.48,"stock false ceiling not reproduced")
        if want:
            need(all(abs(a-new_y)<.001 for a,k in true.values()),"real hit distance")
        jumper[label]={"xz_m":position,"stock_proxy":old_tag,"stock_top_contact_m":round(old_y,7),
            "v2_proxy":new_tag,"v2_top_contact_m":round(new_y,7),"free_top_m":round(max_y,7),
            "v2_modeled_contact_tick":next((j for j,y in enumerate(path) if y>=new_y),None),
            "exact_mesh_contact_top_m":{k:round(y,7) for k,(y,n) in true.items()}}
    failed=[]
    def reject(name,action):
        try: action()
        except ValueError: failed.append(name)
        else:raise ValueError("negative control accepted: "+name)
    def expected_pair(c):
        need(c==operation(old),"stale, doubled or substituted fixed contract")
    reject("stock_broad_canopy",lambda:expected_pair(old))
    for name,lo,hi in BOXES:
        bad=deepcopy(new)
        bad["proxies"]=[x for x in new["proxies"] if x["tag"]!=name]
        reject("missing_"+name,lambda:expected_pair(bad))
    dup=deepcopy(new);dup["proxies"].insert(3,old["proxies"][3])
    reject("old_and_new_canopies_installed",lambda:expected_pair(dup))
    reject("placeholder_wrong_aperture",lambda:aperture_read(poly["near"]+[
        ((-.8,.23,3.14),(.8,.23,3.14),(.8,2.4,3.14)),
        ((-.8,.23,3.14),(.8,2.4,3.14),(-.8,2.4,3.14))]))
    reject("low_blocker_in_waiting_path",lambda:whole_path(route,installed+[
        ("intrusion",(2.24,.24,.15),(2.80,1.1,.44))]))
    reject("reception_counter_intrusion",lambda:whole_path([(0,.65),(0,-1.2)],installed))

    false_ramp=[tuple((x,y-.008 if abs(y-.22)<EPS and abs(z-5.4)<EPS else y,z)
                     for x,y,z in t) if i in supports["far"] else t
                for i,t in enumerate(poly["far"])]
    reject("altered_ramp_high_edge",lambda:ramp_support_ids(false_ramp))
    reject("approach_beyond_pinned_toe",lambda:continuity([(0,8.7),(0,8.39)],new["walkable"]))
    return new,{"source_commit":PIN,"input_git_blobs":PINS,"contract_sha256":hash2(bytes_json(new)),
                "lod_budgets":layouts,"route_xz_m":route,"routes":routes,"continuous_support":footprint,
                "jump_model":{"stock_radius_m":RADIUS,"stock_height_m":HEIGHT,"tick_hz":hz,
                              "speed_m_s":speed,"gravity_m_s2":gravity,"witnesses":jumper},
                "negative_controls":failed,"scope":"source geometry only; native collision, terrain, people, performance, release and APK not tested"}


def main():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--stock",type=Path,default=HERE.parent/"clinic")
    a.add_argument("--motion",type=Path,required=True)
    a.add_argument("--emit",type=Path)
    q=a.parse_args()
    asset,receipt=verified(q.stock,q.motion)
    data={CFG:bytes_json(asset),REPORT:bytes_json(receipt)}
    if q.emit:
        need(not q.emit.resolve().is_relative_to(q.stock.resolve()),"immutable stock")
        q.emit.mkdir(parents=True,exist_ok=False)
        for name,blob in data.items():
            with (q.emit/name).open("xb") as stream:stream.write(blob)
    else:
        for name,blob in data.items():need((HERE/name).read_bytes()==blob,"replay mismatch: "+name)
    print(data[REPORT].decode(),end="")


if __name__=="__main__":
    main()
