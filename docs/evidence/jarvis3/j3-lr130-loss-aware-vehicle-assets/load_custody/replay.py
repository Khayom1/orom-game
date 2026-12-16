#!/usr/bin/env python3
"""Isolated LR-130 native loading A/B; verify exact public artifacts before engine import."""
from __future__ import annotations

import argparse
import base64
from collections import Counter
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import statistics
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = "b6a011458cda6d88faa7b4540b2dc9a8e040f846"
TREE = "6e980ce8ddffe1af5834007324ec9c9740115ccf"
BASE = "prototypes/jarvis3/j3-lr127-rural-fleet/integration_public/"
MOUNT_HASH = "239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5"
REG_HASH = "b701e2f2a49eb12e5bb0023a671a288176a81964971a181376c015595d2ee0f7"
ART_HASH = "221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
VIS_HASH = "3b22874b24712a6cd5fd0d199665896d672de9242db12ceec1b899a22384320d"
ENGINE = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
MODELS = frozenset(("opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120",
                    "vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"))
ROLES = frozenset(("body_near","body_far","interior_near","wheel_near","wheel_far"))
ROWS = frozenset(("instance_id","model_key","trim_id","fictional_plate","paint","paint_rgb_hex","position_xz_m","yaw_rad","scope"))
TRANSPORT = {"transport_revision":"orom.lr130.glb-lossless/1","source_art_manifest_sha256":ART_HASH,
             "source_public_mount_sha256":MOUNT_HASH,"source_public_commit":SOURCE}
MAX_FILE = 700_000
SETTINGS = b"""config_version=5
[application]
config/name="LR-130 Detached Visual Custody"
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
"""


class Reject(ValueError):
    pass


def require(ok, why):
    if not ok:
        raise Reject(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def js(raw):
    def reject_duplicate(seq):
        out={}
        for k,v in seq:
            require(k not in out,f"duplicate field {k}")
            out[k]=v
        return out
    def reject_special(token):
        raise Reject(f"non-finite token {token}")
    require(0<len(raw)<=MAX_FILE,"bounded serialized input")
    return json.loads(raw.decode("utf-8"),object_pairs_hook=reject_duplicate,parse_constant=reject_special)


def serialized(data):
    return json.dumps(data,sort_keys=True,ensure_ascii=True,allow_nan=False,separators=(",",":")).encode("ascii")


def read(root, rel, max_file=MAX_FILE):
    parts = Path(rel).parts
    require(parts and not Path(rel).is_absolute() and all(p not in (".","..") for p in parts),"unsafe local relative path")
    root=Path(root)
    require(not root.is_symlink(),"linked staging root")
    target=root
    for part in parts:
        target=target/part
        require(not target.is_symlink(),f"staging symlink not allowed: {rel}")
    require(target.is_file(),f"missing staged file: {rel}")
    with target.open("rb") as f:
        data=f.read(max_file+1)
    require(0<len(data)<=max_file,f"unbounded staged file: {rel}")
    return data


def git(git_dir):
    def call(*args):
        return subprocess.run(("git","--no-replace-objects","--git-dir",str(git_dir),*args),
                              capture_output=True,check=True,timeout=15).stdout
    commit=call("cat-file","commit",SOURCE)
    require(hashlib.sha1(b"commit "+str(len(commit)).encode()+b"\0"+commit).hexdigest()==SOURCE
            and commit.splitlines()[0]==("tree "+TREE).encode(),"wrong Git commit/tree")
    info={}
    for p,d in (("public-runtime-manifest.json",MOUNT_HASH),("public-registry.json",REG_HASH),("src/stage_visual.gd",VIS_HASH)):
        raw=call("cat-file","blob",SOURCE+":"+BASE+p)
        require(sha(raw)==d,f"original public file digest mismatch: {p}")
        info[p]=raw
    return info


def registry(raw):
    data=js(raw)
    require(data.get("schema")=="orom.lr127.public-synthetic-yard/1" and data.get("stock_authority") is False
            and set(data)=={"instances","schema","scope","stock_authority"} and len(data["instances"])==24,
            "synthetic registry boundary")
    for i,row in enumerate(data["instances"],1):
        require(set(row)==ROWS and row["scope"]=="synthetic_yard" and row["instance_id"]==f"lr127_detached_demo{i:02}"
                and row["fictional_plate"]==f"OROM-YARD-{i:03}" and row["model_key"] in MODELS, f"forbidden identity at {i}")
        require(type(row["position_xz_m"]) is list and len(row["position_xz_m"])==2 and
                all(type(x) in (int,float) and math.isfinite(x) for x in [*row["position_xz_m"],row["yaw_rad"]]),
                f"invalid synthetic transform at {i}")
    require(Counter(r["model_key"] for r in data["instances"])==dict.fromkeys(MODELS,3),"unbalanced synthetic rows")
    return data


def gltf(raw):
    doc=js(raw)
    require(set(doc)=={"accessors","asset","bufferViews","buffers","materials","meshes","nodes","scene","scenes"}
            and len(doc["buffers"])==len(doc["meshes"])==len(doc["nodes"])==len(doc["scenes"])==1,
            "unexpected glTF structure or external package references")
    buf=doc["buffers"][0]
    require(set(buf)=={"byteLength","uri"} and type(buf["uri"]) is str and
            buf["uri"].startswith("data:application/octet-stream;base64,"),"only embedded exact source buffer")
    decoded=base64.b64decode(buf.pop("uri").split(",",1)[1],validate=True)
    require(len(decoded)==buf["byteLength"] and len(decoded)>0,"bad source embedded byte length")
    return doc,decoded


def glb(raw):
    require(len(raw)>=28 and struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw)),"bad little-endian GLB header")
    n,tag=struct.unpack_from("<I4s",raw,12)
    require(tag==b"JSON" and n>0 and n%4==0 and 28+n<=len(raw),"bad GLB JSON chunk")
    pos=20+n
    m,btag=struct.unpack_from("<I4s",raw,pos)
    require(btag==b"BIN\0" and m>0 and m%4==0 and pos+8+m==len(raw),"bad GLB binary chunk")
    doc=js(raw[20:pos])
    require(len(doc.get("buffers",[]))==1 and set(doc["buffers"][0])=={"byteLength"},"GLB buffer URI or unexpected dependencies")
    logical=doc["buffers"][0]["byteLength"]
    require(type(logical) is int and 0<logical<=m and m-logical<=3 and not any(raw[pos+8+logical:]),"GLB padding or buffer length")
    return doc,raw[pos+8:pos+8+logical]


def check_folder(root, suffix):
    generated=Path(root)/"generated"
    require(generated.is_dir() and not generated.is_symlink(),"generated directory unavailable")
    require({p.name for p in generated.iterdir()}==MODELS|{"manifest.json"},"unowned generated entry")
    for m in MODELS:
        folder=generated/m
        require(folder.is_dir() and not folder.is_symlink() and
                {p.name for p in folder.iterdir()}=={f"{role}.{suffix}" for role in ROLES},
                f"unexpected assets for {m}")


def preflight(git_dir, root, replacement=None):
    archived=git(git_dir)
    raw_index=archived["public-runtime-manifest.json"]
    doc_index=js(raw_index)
    check_folder(root,"gltf")
    source_art=read(root,"generated/manifest.json")
    require(sha(source_art)==ART_HASH,"original generated manifest does not match public allowlist")
    public_registry=archived["public-registry.json"]
    frozen=registry(public_registry)
    require(read(root,"data/detached_registry.json")==public_registry,"staged registry does not match frozen public rows")
    art=js(source_art)
    require(art.get("schema")=="orom.lr127.vehicle-art/1" and len(art["models"])==8 and set(art["models"])==MODELS
            and type(art.get("external_textures")) is int and art["external_textures"]==0 and art.get("far_excludes_interior") is True,"untrusted art manifest")
    idx={i["path"]:i["sha256"] for i in doc_index["files"] if i["role"]=="art_mesh"}
    per_layout={"gltf":{"generated/manifest.json":source_art}}
    metadata={}
    docs={}
    for model in sorted(MODELS):
        roles=art["models"][model]["files"]
        require(set(roles)==ROLES,"misbounded role list")
        for role in sorted(ROLES):
            rel=f"generated/{model}/{role}.gltf"
            row=roles[role]
            raw=read(root,rel)
            require(row["path"]=="res://"+rel and len(raw)==row["bytes"] and sha(raw)==idx.get(rel)==row["sha256"],
                    f"pinned source art byte digest changed: {rel}")
            docs[model,role]=gltf(raw)
            metadata[model,role]=row
            per_layout["gltf"][rel]=raw
    require(len(idx)==len(docs)==40,"scope requires exact forty art roles")
    candidate_sha=None
    if replacement is not None:
        check_folder(replacement,"glb")
        raw_pack=read(replacement,"generated/manifest.json")
        candidate_sha=sha(raw_pack)
        pack=js(raw_pack)
        require(all(pack.get(k)==v for k,v in TRANSPORT.items()),"GLB pack does not point to the exact source")
        require({k:v for k,v in pack.items() if k not in TRANSPORT and k!="models"}==
                {k:v for k,v in art.items() if k!="models"} and set(pack["models"])==MODELS,"GLB wrong geometry revision metadata")
        per_layout["glb"]={"generated/manifest.json":raw_pack}
        for model in sorted(MODELS):
            target=pack["models"][model]
            old=art["models"][model]
            require({k:v for k,v in target.items() if k!="files"}=={k:v for k,v in old.items() if k!="files"}
                    and set(target["files"])==ROLES,f"GLB changed vehicle anchors: {model}")
            for role in sorted(ROLES):
                rel=f"generated/{model}/{role}.glb"
                old_r=metadata[model,role]
                r=target["files"][role]
                raw=read(replacement,rel)
                require(r["path"]=="res://"+rel and sha(raw)==r["sha256"] and r["bytes"]==len(raw)
                        and r["source_sha256"]==old_r["sha256"] and r["source_bytes"]==old_r["bytes"],
                        f"GLB custody failure: {rel}")
                require({k:v for k,v in r.items() if k not in {"path","sha256","bytes","source_sha256","source_bytes"}}==
                        {k:v for k,v in old_r.items() if k not in {"path","sha256","bytes"}},
                        f"GLB role metadata changed: {rel}")
                require(glb(raw)==docs[model,role],f"GLB payload changed: {rel}")
                per_layout["glb"][rel]=raw
    return per_layout,{"frozen":public_registry,"visual":archived["src/stage_visual.gd"],"pack_sha256":candidate_sha,
                       "geometry_revision":art["geometry_revision"],"ids":[r["instance_id"] for r in frozen["instances"]]}


def stage(path,files,authority):
    path.mkdir()
    for rel,payload in files.items():
        child=path/rel
        child.parent.mkdir(parents=True,exist_ok=True)
        child.write_bytes(payload)
    (path/"project.godot").write_bytes(SETTINGS)
    (path/"registry.json").write_bytes(authority["frozen"])
    (path/"source_stage_visual.gd").write_bytes(authority["visual"])
    for n in ("load_cache.gd","probe.gd"):
        (path/n).write_bytes(read(HERE,n))


def environment(path):
    return dict(os.environ,HOME=str(path/"home"),LC_ALL="C",TZ="UTC",GODOT_SILENCE_ROOT_WARNING="1",
                XDG_CACHE_HOME=str(path/"xdg-cache"),XDG_CONFIG_HOME=str(path/"xdg-config"),XDG_DATA_HOME=str(path/"xdg-data"))


def run_engine(engine,path,*args):
    return subprocess.run((str(engine),"--headless","--path",str(path),*args),cwd=path,env=environment(path),
                          timeout=80,capture_output=True)


def import_once(engine,path):
    p=run_engine(engine,path,"--editor","--import","--quit")
    require(p.returncode==0 and not p.stderr.strip(), "native import rejected: "+repr((p.stderr+p.stdout)[-1800:]))
    require(len(list((path/".godot/imported").glob("*.scn")))==40,"exact import resources do not match art scope")


def launch(engine,path,mode,suffix,*extra):
    p=run_engine(engine,path,"--max-fps","240","--script","res://probe.gd","--",mode,suffix,*extra)
    mark=b"LR130_LOAD "
    result=[line[len(mark):] for line in p.stdout.splitlines() if line.startswith(mark)]
    require(p.returncode==0 and (not p.stderr.strip() or extra==("fault",)) and len(result)==1,
            "native cold process rejected: "+repr((p.stderr+p.stdout)[-2250:]))
    result=js(result[0])
    require(not result.get("check_failures"),"native assertion failed")
    return result


def imported_bytes(path):
    return sum(x.stat().st_size for x in (path/".godot/imported").glob("*.scn"))


def compare(results,expected_ids):
    first=results[0]
    require(len(first["geometry"])==40,"native baseline certified fewer than 40 roles")
    geometry_signature=sha(serialized(first["geometry"]))
    out=[]
    for run in results:
        require(run["geometry"]==first["geometry"],"native GLTF/GLB arrays/triangles/bounds drift")
        check={"mode":run["mode"],"suffix":run["suffix"]}
        for phase in ("far","near","far_again"):
            snap=run[phase]
            require(set(snap["records"])==set(expected_ids) and snap["records"]==first[phase]["records"],
                    f"scene visual geometry/paint/anchors drifted in {phase}")
            require(snap["distinct_visible_meshes"]==(24 if phase=="near" else 16)
                    and snap["mesh_nodes_visible"]==(144 if phase=="near" else 120),"visible LOD content changed")
            require(snap["mesh_nodes_total"]==(264 if run["mode"]=="eager" else snap["mesh_nodes_visible"]),
                    "resident node budget changed unexpectedly")
            check[phase]={k:v for k,v in snap.items() if k!="records"}
            check[phase]["identity_anchor_mesh_color_sha256"]=sha(serialized(snap["records"]))
        if run["mode"]=="eager":
            require(run["far_cache"]["cached_mesh_roles"]==40 and run["far"]["distinct_linked_meshes"]==40,
                    "baseline already caches all 40 near/far roles, not per-instance duplicates")
        else:
            far=run["far_cache"]
            near=run["near_cache"]
            final=run["final_cache"]
            require(far["cached_mesh_roles"]==16==far["native_requests"]==far["native_extractions"] and
                    run["far"]["distinct_linked_meshes"]==16,"cold distant scene unexpectedly warmed near assets")
            require(near["cached_mesh_roles"]==40==near["native_requests"]==near["native_extractions"]==final["cached_mesh_roles"]==final["native_requests"],
                    "warm cache lost identity or scheduled duplicate role")
            require(not final["main_thread_violation"] and 0<final["peak_inflight"]<=2 and
                    final["peak_pending"]<=40 and final["inflight"]==final["pending"]==0,"unbounded loading")
            require(all(run[k][j]<=1 for k in ("cold","promote","retreat") for j in ("max_request_in_one_frame","max_loaded_get_in_one_frame","max_extractions_in_one_frame","max_swaps_in_one_frame"))
                    and run["retreat"]["max_request_in_one_frame"]==run["retreat"]["max_extractions_in_one_frame"]==0,
                    "cache warm retreat performed loads")
        check.update({k:run[k] for k in ("cold","promote","retreat","far_cache")})
        if run["mode"]=="staged":
            check["final_cache"]=run["final_cache"]
            pose=run["pose_custody"]
            require(len(pose)==6 and all(v is True for v in pose.values()),"detached LOD lost persistent pose nodes")
            check["pose_custody"]=pose
        out.append(check)
    return out,geometry_signature


def fault(engine,path,suffix):
    import_link=path/f"generated/opel_astra_g/body_far.{suffix}.import"
    require(import_link.is_file(),"fault injection requires exact native import remap")
    copy=import_link.read_bytes()
    import_link.unlink()
    try:
        packet=launch(engine,path,"staged",suffix,"fault")
        return {"import_remap_removed_from_disposable_project":True,**packet["cold"]}
    finally:
        import_link.write_bytes(copy)


def aggregates(runs):
    series={}
    for r in runs:
        series.setdefault(f'{r["mode"]}_{r["suffix"]}',[]).append(r["cold"])
    return {k:{m:int(statistics.median(v[m] for v in runs)) for m in
               ("max_main_step_us","p95_main_step_us","p95_active_work_us","wall_to_barrier_us","first_scene_attach_us")}
            for k,runs in series.items()}


def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",required=True,type=Path)
    p.add_argument("--godot",required=True,type=Path)
    p.add_argument("--source-project",required=True,type=Path)
    p.add_argument("--pack",type=Path)
    p.add_argument("--repeats",type=int,default=3,choices=range(1,8))
    p.add_argument("--preflight-only",action="store_true")
    p.add_argument("--fault-control",action="store_true")
    a=p.parse_args(argv)
    try:
        engine=a.godot.resolve()
        require(file_sha(engine)==ENGINE,"native engine exact version pin failed")
        layouts,authority=preflight(a.git_dir,a.source_project,a.pack)
        report={"schema":"orom.lr130.detached-loading-custody/1","baseline_commit":SOURCE,
                "public_manifest_sha256":MOUNT_HASH,"public_registry_sha256":REG_HASH,
                "original_visual_sha256":VIS_HASH,"art_manifest_sha256":ART_HASH,
                "packed_manifest_sha256":authority["pack_sha256"],"geometry_revision":authority["geometry_revision"],
                "engine_sha256":ENGINE,"exact_identity_count":len(authority["ids"]),"release_inputs_read_only":True,
                "model_role_asset_bytes":{ext:sum(len(b) for p,b in data.items() if p.endswith("."+ext)) for ext,data in layouts.items()}}
        if not a.preflight_only:
            with tempfile.TemporaryDirectory(prefix=".replay-",dir=HERE) as d:
                parent=Path(d)
                stages={}
                results=[]
                for ext,files in layouts.items():
                    q=parent/ext
                    stage(q,files,authority)
                    import_once(engine,q)
                    stages[ext]=q
                report["native_imported_scene_file_bytes"]={ext:imported_bytes(q) for ext,q in stages.items()}
                cases=[("eager","gltf"),("staged","gltf")]+([("staged","glb")] if "glb" in stages else [])
                for i in range(a.repeats):
                    offset=i%len(cases)
                    for mode,ext in cases[offset:]+cases[:offset]:
                        results.append(launch(engine,stages[ext],mode,ext))
                parity_baseline=next(i for i,r in enumerate(results) if r["mode"]=="eager")
                require(parity_baseline==0,"expected first baseline process for parity")
                runs,h=compare(results,authority["ids"])
                report.update({"runs":runs,"repeat_count_independent_process":a.repeats,"geometry_signature_sha256":h,
                               "cold_cross_process_median_us":aggregates(runs),"host":platform.system()+" "+platform.machine(),
                               "runtime_loads_editor_imported_assets":True,"filesystem_os_cache_flushed":False,
                               "non_visual_physics_scene_active":False,"no_android_or_export_claim":True})
                if a.fault_control:
                    ext="glb" if "glb" in stages else "gltf"
                    report["native_missing_import_negative"]=fault(engine,stages[ext],ext)
        print(json.dumps(report,sort_keys=True,indent=2,allow_nan=False))
        return 0
    except (OSError,ValueError,KeyError,TypeError,AttributeError,subprocess.SubprocessError) as e:
        print(f"LR130 loading refused: {e}",file=sys.stderr)
        return 2


if __name__=="__main__":
    raise SystemExit(main())
