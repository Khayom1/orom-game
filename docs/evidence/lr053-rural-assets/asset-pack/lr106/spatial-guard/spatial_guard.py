"""Offline LR106 cross-cut spatial HOLD gate. Never returns placement authority."""
import argparse
import collections
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
sys.path.insert(0,str(Path(__file__).absolute().parent))
from spatial_math import bounds,clip_area,hull,obb,separation,EPS
from source_layers import derive,require

PIN_SHA="dd9a29484f057e4587e8725070cd7d16ae952abdf352baeadbcac245bd7bbcdb"
SCHEMA="orom.lr106.cross-cut-spatial-hold/1"
PROBE_SCHEMA="orom.lr106.spatial-probe/1"
NAMING=re.compile(r"[a-z][a-z0-9_]{0,61}")
POSITION_EPS=.00025  # safety halo, not a claimed collision tolerance
DOMAINS=((-46.,108.,47.,202.),(-306.,744.,-193.,866.),(224.,1474.,337.,1596.))
REVIEW_REQUIRED=("exact_combined_world_topology","owner_scope_and_non_displacement",
    "real_terrain_water_and_dynamic_access","actual_collision_streaming_and_native_witness",
    "old_spawn_save_continue_positions","separate_authorized_operator_decision")


def sha(b): return hashlib.sha256(b).hexdigest()
def blob(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def canonical(v): return (json.dumps(v,ensure_ascii=False,sort_keys=True,separators=(",",":"),allow_nan=False)+"\n").encode()


def keys(pairs):
    out={}
    for k,v in pairs:
        require(k not in out,"duplicate JSON key")
        out[k]=v
    return out


def json_load(data):
    def constant(x): raise ValueError("nonfinite JSON token: "+x)
    return json.loads(data.decode("utf-8"),object_pairs_hook=keys,parse_constant=constant)


def components(text):
    p=PurePosixPath(text)
    require(not p.is_absolute() and str(p)==text and p.parts and all(
      q not in (".","..") and not q.startswith(".") and not any(ord(c)<32 or ord(c)==127 or c in "\\:" for c in q)
      for q in p.parts),"unsafe input path")
    return p.parts


def absolute_dir(p):
    p=Path(p).absolute()
    require(p.parts[0]=="/" and ".." not in p.parts,"input root is not a canonical absolute directory")
    return p


def dir_fd(p):
    fd=os.open("/",os.O_RDONLY|os.O_DIRECTORY)
    try:
        for component in absolute_dir(p).parts[1:]:
            nxt=os.open(component,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=fd)
            os.close(fd); fd=nxt
        return fd
    except BaseException:
        os.close(fd)
        raise


def read_child(root,relative,limit):
    f=dir_fd(root)
    try:
        cs=components(relative)
        for name in cs[:-1]:
            nxt=os.open(name,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=f)
            os.close(f); f=nxt
        bfd=os.open(cs[-1],os.O_RDONLY|os.O_NONBLOCK|os.O_NOFOLLOW,dir_fd=f)
        try:
            st=os.fstat(bfd)
            require(stat.S_ISREG(st.st_mode) and st.st_size<=limit,"input is not a bounded plain file")
            with os.fdopen(os.dup(bfd),"rb") as stream:
                result=stream.read(limit+1)
            after=os.fstat(bfd)
            require((st.st_dev,st.st_ino,st.st_size,st.st_mtime_ns,st.st_ctime_ns)==
              (after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns)
              and len(result)==st.st_size and len(result)<=limit,"input changed during verification")
            return result
        finally: os.close(bfd)
    finally: os.close(f)


def git(git_dir,*args):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_NOSYSTEM":"1",
         "GIT_CONFIG_GLOBAL":"/dev/null","GIT_NO_REPLACE_OBJECTS":"1",
         "GIT_TERMINAL_PROMPT":"0","GIT_NO_LAZY_FETCH":"1",
         "GIT_OPTIONAL_LOCKS":"0","GIT_CONFIG_COUNT":"1",
         "GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never"}
    result=subprocess.run(["/usr/bin/git","--git-dir="+str(git_dir),*args],env=env,capture_output=True,timeout=10,check=False)
    require(result.returncode==0,"exact stock Git object unavailable")
    return result.stdout


def load_sources(stock_git,shared,pinpath=None):
    path=Path(pinpath) if pinpath else Path(__file__).absolute().with_name("pins.json")
    frozen=read_child(path.parent,path.name,65536)
    require(sha(frozen)==PIN_SHA,"immutable spatial source pin file drift")
    p=json_load(frozen)
    stock_git=absolute_dir(stock_git)
    fd=dir_fd(stock_git/"objects"/"info")
    try:
        for link in ("alternates","http-alternates"):
            try: os.stat(link,dir_fd=fd,follow_symlinks=False)
            except FileNotFoundError: continue
            raise ValueError("stock Git alternates not allowed")
    finally: os.close(fd)
    c=p["stock_commit"]
    raw_commit=git(stock_git,"cat-file","commit",c)
    require(hashlib.sha1(b"commit "+str(len(raw_commit)).encode()+b"\0"+raw_commit).hexdigest()==c and
        raw_commit.splitlines()[0]==b"tree "+p["stock_tree"].encode(),"exact stock commit/tree drift")
    data={}
    for k,r in p["records"].items():
        if r["kind"]=="stock_git":
            git_path=c+":"+r["path"]
            require(git(stock_git,"rev-parse","--verify",git_path).decode().strip()==r["blob"],"stock source path/blob mismatch: "+k)
            v=git(stock_git,"cat-file","blob",git_path)
        else:
            v=read_child(shared,r["path"],r["bytes"])
        require(len(v)==r["bytes"] and sha(v)==r["sha256"] and ("blob" not in r or blob(v)==r["blob"]),
                "spatial source pin mismatch: "+k)
        data[k]=v
    return p,data


def measure(p,q):
    bp,bq=bounds(p["xz"],p.get("radius",0.)),bounds(q["xz"],q.get("radius",0.))
    if max(bp[0],bq[0])>min(bp[2],bq[2])+POSITION_EPS or max(bp[1],bq[1])>min(bp[3],bq[3])+POSITION_EPS:
        return None
    distance=separation(p,q)
    if distance>POSITION_EPS: return None
    area=clip_area(p["xz"],q["xz"]) if p["shape"]==q["shape"]=="polygon" else None
    y_overlap=None if p["y"] is None or q["y"] is None else min(p["y"][1],q["y"][1])-max(p["y"][0],q["y"][0])
    volume=(area*max(0.,y_overlap) if y_overlap is not None and area is not None and
       p["fidelity"]==q["fidelity"]=="exact_upright_prism" else None)
    return {"candidate_part":p["id"],"protected_part":q["id"],
       "relation":"closed_xz_contact_or_overlap" if distance<=EPS else "within_source_rounding_guard",
       "planar_area_m2":None if area is None else round(area,9),
       "xz_signed_boundary_distance_m":round(distance,9),
       "y_overlap_or_negative_gap_m":None if y_overlap is None else round(y_overlap,9),
       "exact_upright_prism_overlap_m3":None if volume is None else round(volume,9)}


def domain(parts):
    for p in parts:
        x,z,xx,zz=bounds(p["xz"],p.get("radius",0.))
        if not any(a<=x and b<=z and xx<=c and zz<=d for a,b,c,d in DOMAINS): return False
    return True


def contact_reading(query,protection,witnesses):
    # Exact descriptive dispositions only. Both remain HOLD and can't bypass other contacts.
    handoffs={
        ("bog_home_p028","bogiston_loop"):"protected_gravel_tie_in_",
        ("bog_home_p029","bogiston_loop"):"protected_gravel_tie_in_",
        ("lr106_debland_school","chashmasor_loop"):"school_existing_gravel_tie_in_",
    }
    name=handoffs.get((query["id"],protection["id"]))
    if name and all(w["candidate_part"].startswith(name) for w in witnesses):
        return "documented_source_tie_in_not_new_obstruction_still_held"
    if query.get("kind") in ("unarmed_source_surface_corridor","unarmed_shore_source_link") and protection["kind"] in (
        "existing_surveyed_road","existing_gravel_loop","existing_pickup_waypoints_not_native_track"):
        return "shared_source_surface_or_delivery_path_no_physical_obstruction_proved"
    return "cross_cut_spatial_conflict_review_required"


def report(query,inventory):
    hits=[]
    for protected in inventory:
        if query is protected or protected["class"]=="withdrawn_regression": continue
        witnesses=[]
        for p in query["parts"]:
            for q in protected["parts"]:
                m=measure(p,q)
                if m is not None:
                    witnesses.append(m)
        if witnesses:
            witnesses.sort(key=lambda w:(-(w["exact_upright_prism_overlap_m3"] or 0),-(w["planar_area_m2"] or 0),
                                         w["xz_signed_boundary_distance_m"],w["candidate_part"],w["protected_part"]))
            # Full pair count; capped detailed subset per layer, deterministic.
            hits.append({"protected_id":protected["id"],"class":protected["class"],
                "protected_kind":protected["kind"],"protected_sources":protected.get("sources",[]),
                "contact_reading":contact_reading(query,protected,witnesses),"contact_count":len(witnesses),"witnesses":witnesses[:5]})
    inside=domain(query["parts"])
    state=("HOLD_KNOWN_HORIZONTAL_CONTACTS" if hits else
       ("HOLD_NO_LISTED_CONTACT_NOT_OWNER_CLEARANCE" if inside else "HOLD_OUTSIDE_REVIEWED_ALLOCATION_DOMAIN"))
    return {"id":query["id"],"classification":query["class"],"state":state,"within_covered_allocation_windows":inside,
        "listed_contacts":hits,"required_review":REVIEW_REQUIRED,
        "may_place":False,"may_reserve":False,"may_activate":False,"may_write":False,"ownership_inferred":False}


def number(v):
    require(type(v) in (int,float) and abs(v)<=10000 and math.isfinite(v),"invalid/nonfinite positional number")
    return float(v)


def coords(v,n):
    require(type(v) is list and len(v)==n,"wrong positional ordinate tuple")
    return tuple(number(x) for x in v)


def id_(v):
    require(type(v) is str and NAMING.fullmatch(v) is not None,"invalid positional identifier")
    return v


def keys_exact(v,ks):
    require(type(v) is dict and set(v)==set(ks.split()),"unknown or missing spatial record field")


def parse_probe(b,owner,stock,digest,inventory):
    q=json_load(b)
    keys_exact(q,"schema owner_cut stock_commit inventory_sha256 probe_id parts")
    require(q["schema"]==PROBE_SCHEMA and q["owner_cut"]==owner and q["stock_commit"]==stock
       and q["inventory_sha256"]==digest,"stale/wrong position cut, tree or inventory digest")
    n=id_(q["probe_id"])
    require(n.startswith("probe_") and n not in {r["id"] for r in inventory},"no claims to existing or reserved record IDs")
    require(type(q["parts"]) is list and 1<=len(q["parts"])<=32,"probe parts bounds")
    item={"id":n,"class":"unverified_external_probe","parts":[]}
    seen=set()
    for r in q["parts"]:
        require(type(r) is dict and isinstance(r.get("shape"),str),"invalid probe part")
        k=r["shape"]
        if k=="local_aabb":
            keys_exact(r,"id shape origin_xyz yaw_degrees minimum_local_xyz maximum_local_xyz")
            o=coords(r["origin_xyz"],3); yaw=number(r["yaw_degrees"])
            lo=coords(r["minimum_local_xyz"],3); hi=coords(r["maximum_local_xyz"],3)
            require(-180.<=yaw<=180. and all(a+EPS<b for a,b in zip(lo,hi)),"box transform or bound")
            p=obb((lo[0],lo[2]),(hi[0],hi[2]),(o[0],o[2]),math.radians(yaw))
            y=(o[1]+lo[1],o[1]+hi[1]); f="exact_upright_prism"
        elif k=="convex_xz":
            keys_exact(r,"id shape points_xz y_min_max")
            v=r["points_xz"]
            require(type(v) is list and 3<=len(v)<=32,"polygon vertex count")
            pts=tuple(coords(w,2) for w in v); p=hull(pts); y=coords(r["y_min_max"],2); f="exact_upright_prism"
            require(len(pts)==len(p) and any(pts==seq[i:]+seq[:i] for seq in (p,p[::-1]) for i in range(len(p))),
                    "unordered, concave, repeated or crossing polygon")
        elif k=="capsule_xz":
            keys_exact(r,"id shape segment_xz radius y_min_max")
            v=r["segment_xz"]
            require(type(v) is list and len(v)==2,"capsule endpoint pair")
            p=tuple(coords(w,2) for w in v); y=coords(r["y_min_max"],2); f="closed_swept_capsule"
            rr=number(r["radius"])
            require(.001<=rr<=25. and math.dist(*p)>EPS,"capsule radius or degenerate segment")
        else: raise ValueError("unknown probe geometry")
        require(-20.<y[0]<y[1]<500.,"invalid/beyond project height range")
        pid=id_(r["id"])
        require(pid not in seen,"duplicate probe part ID")
        seen.add(pid)
        part={"id":pid,"shape":"capsule" if k=="capsule_xz" else "polygon","xz":p,"y":y,"fidelity":f}
        if k=="capsule_xz": part["radius"]=rr
        a,b,c,d=bounds(p,part.get("radius",0.))
        require(-768.<=a<c<768. and -24.<=b<d<2152.,"outside exact stock district bounds")
        item["parts"].append(part)
    return item


def identity(p,layers):
    return {"owner_cut":p["owner_cut"],"owner_inbox_blob":p["owner_inbox_blob"],"stock_commit":p["stock_commit"],
       "stock_tree":p["stock_tree"],"pins_sha256":PIN_SHA,"inventory_sha256":sha(canonical(layers))}


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__,allow_abbrev=False)
    parser.add_argument("--stock-git",type=Path,required=True)
    parser.add_argument("--shared",type=Path,required=True)
    cmd=parser.add_subparsers(dest="cmd",required=True)
    cmd.add_parser("inventory",allow_abbrev=False)
    cmd.add_parser("matrix",allow_abbrev=False)
    known=cmd.add_parser("known",allow_abbrev=False);known.add_argument("id")
    probe=cmd.add_parser("probe",allow_abbrev=False);probe.add_argument("path",type=Path)
    args=parser.parse_args(argv)
    try:
        p,raw=load_sources(args.stock_git,args.shared)
        layers=derive(raw)
        ident=identity(p,layers)
        out={"schema":SCHEMA,**ident,"may_place":False,"may_activate":False,"may_reserve":False,"may_write":False,
            "native_executed":False,"inventory_is_complete_world_proof":False}
        if args.cmd=="inventory":
            out.update({"reviewed_allocation_windows_xz":DOMAINS,"position_rounding_guard_m":POSITION_EPS,"sources":p["records"],
               "counts":dict(collections.Counter(r["class"] for r in layers)),"rows":layers})
        elif args.cmd=="matrix":
            out["reports"]=[report(row,layers) for row in layers if row["class"] in ("source_proposal","withdrawn_regression")]
        elif args.cmd=="known":
            wanted=id_(args.id)
            choices=[r for r in layers if r["id"]==wanted and r["class"] in ("source_proposal","withdrawn_regression")]
            require(len(choices)==1,"unknown proposal or prohibited existing-stock/historical self-exemption")
            out["report"]=report(choices[0],layers)
        else:
            path=args.path
            v=read_child(path.parent,path.name,65536)
            out["report"]=report(parse_probe(v,p["owner_cut"],p["stock_commit"],ident["inventory_sha256"],layers),layers)
        sys.stdout.buffer.write(canonical(out))
        return 0 if args.cmd in ("inventory","matrix") else 3
    except (OSError,ValueError,KeyError,TypeError,IndexError,AttributeError,OverflowError,RecursionError,subprocess.TimeoutExpired) as exc:
        print("SPATIAL_HOLD_INVALID: "+str(exc),file=sys.stderr)
        return 2


if __name__=="__main__": raise SystemExit(main())
