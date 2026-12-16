#!/usr/bin/env python3
"""Independent Godot parity on the exact released v2 art and the lossless GLB candidate."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile

BASE=Path(__file__).resolve().parent
ENGINE="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
COMMIT="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
OWNER="fa0ea686c45de4ea5f77693e38ef92ba97e20064"
MOUNT="239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5"
ART="221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
ROLES={"body_near","body_far","interior_near","wheel_near","wheel_far"}
MODELS={"opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120","vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"}
CONTROLS={"reset_roll":"lod_switch_does_not_reset_phase","far_wheel_offset":"lod_wheel_common_pose",
          "cue_variant":"condition_cue_state"}
PROJECT="""config_version=5
[application]
config/name="LR-130 Detached Native Sequence Guard"
[physics]
common/physics_ticks_per_second=60
3d/physics_engine="Jolt Physics"
[rendering]
renderer/rendering_method="gl_compatibility"
"""


def need(ok,msg):
    if not ok:
        raise RuntimeError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def hashfile(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def canonical(obj):
    return (json.dumps(obj,allow_nan=False,sort_keys=True,separators=(",",":"))+"\n").encode()


def opening(root,location,expected=None):
    p=root
    for segment in location.split("/"):
        need(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*",segment),"bounded relative artifact path "+location)
        p=p/segment
        need(not p.is_symlink(),"symlink input refused "+location)
    need(p.is_file() and 0<p.stat().st_size<2_000_000,"bounded regular input "+location)
    raw=p.read_bytes()
    need(expected is None or sha(raw)==expected,"pinned bytes mismatch "+location)
    return raw


def old_assets(base):
    m=json.loads(opening(base,"integration-manifest.json",MOUNT))
    need(m["edition"]=="public_synthetic_yard_v2_wheel_openings" and m["stock_authority"] is False
         and m["device_authority"] is False and m["physics_hz"]==60,"exact v2 detached native baseline")
    out={}
    for r in m["files"]:
        k=r["path"]
        need(k not in out and (k.startswith(("generated/","runtime/")) or k=="data/detached_registry.json"),
             "unexpected public mount member "+k)
        out[k]=opening(base,k,r["sha256"])
    m=json.loads(out["generated/manifest.json"])
    need(sha(out["generated/manifest.json"])==ART and set(m["models"])==MODELS and m["external_textures"]==0,
         "exact authored rigid v2 artwork")
    return out


def glb_bits(raw):
    magic,ver,total=struct.unpack_from("<4sII",raw)
    need(magic==b"glTF" and ver==2 and total==len(raw),"GLB header")
    ln,chunk=struct.unpack_from("<I4s",raw,12)
    need(chunk==b"JSON" and ln%4==0 and ln+28<len(raw),"GLB JSON chunk")
    j=json.loads(raw[20:20+ln])
    ld,chunk=struct.unpack_from("<I4s",raw,20+ln)
    need(chunk==b"BIN\0" and ld%4==0 and len(raw)==28+ln+ld,"GLB BIN chunk")
    b=raw[28+ln:]
    n=j["buffers"][0]["byteLength"]
    need(0<=len(b)-n<=3 and b[n:]==b"\0"*(len(b)-n),"GLB pad")
    return j,b[:n]


def candidate_assets(staged,baseline):
    old=json.loads(baseline["generated/manifest.json"])
    newraw=opening(staged,"generated/manifest.json")
    new=json.loads(newraw)
    need(new["source_art_manifest_sha256"]==ART and new["source_public_mount_sha256"]==MOUNT
         and new["source_public_commit"]==COMMIT and new["transport_revision"]=="orom.lr130.glb-lossless/1",
         "candidate art provenance")
    need(set(new["models"])==set(old["models"])==MODELS,"candidate mesh model inventory")
    out={k:v for k,v in baseline.items() if not k.startswith("generated/")}
    out["generated/manifest.json"]=newraw
    for name,a in old["models"].items():
        b=new["models"][name]
        need({k:v for k,v in a.items() if k!="files"}=={k:v for k,v in b.items() if k!="files"},"model pivots/material metadata changed")
        need(set(a["files"])==set(b["files"])==ROLES,"candidate art role inventory")
        for role in sorted(ROLES):
            g=a["files"][role]
            p=b["files"][role]
            src=f"generated/{name}/{role}.gltf"
            dst=f"generated/{name}/{role}.glb"
            need(p["path"]=="res://"+dst and p["source_sha256"]==sha(baseline[src])==g["sha256"]
                 and p["source_bytes"]==len(baseline[src]),"exact art role pair")
            raw=opening(staged,dst,p["sha256"])
            need(p["bytes"]==len(raw),"candidate content length")
            doc=json.loads(baseline[src])
            rawbin=doc["buffers"][0].pop("uri")
            need(rawbin.startswith("data:application/octet-stream;base64,"),"original embedded source declaration")
            oldbin=base64.b64decode(rawbin.split(",",1)[1],validate=True)
            newdoc,newbin=glb_bits(raw)
            need(doc==newdoc and oldbin==newbin,"GLB lossless decoded doc/bin")
            out[dst]=raw
    return out


def add_assets(root,assets):
    root.mkdir()
    for k,v in assets.items():
        p=root/k
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(v)
    (root/"project.godot").write_text(PROJECT,encoding="utf-8")
    for n in ("sequence_probe.gd","glb_lab_catalog.gd"):
        (root/n).write_bytes((BASE/n).read_bytes())


def make_env(p):
    p.mkdir()
    return dict(os.environ,HOME=str(p),XDG_CACHE_HOME=str(p/"cache"),XDG_CONFIG_HOME=str(p/"conf"),
                XDG_DATA_HOME=str(p/"data"),GODOT_SILENCE_ROOT_WARNING="1")


def native(engine,root,env,args,expect=0):
    res=subprocess.run([str(engine),"--headless","--path",str(root),*args],cwd=root,env=env,
                       text=True,capture_output=True,timeout=100)
    both=res.stderr+"\n"+res.stdout
    need(res.returncode==expect and not re.search(r"ERROR:|WARNING:|Parse Error|FATAL:",both),
         f"Godot exit {res.returncode}: {both[:3000]}")
    return res


def probe(engine,project,env,mode,control=""):
    r=native(engine,project,env,["--fixed-fps","60","--script","res://sequence_probe.gd","--",mode,control],
             2 if control else 0)
    out=[json.loads(z[15:]) for z in r.stdout.splitlines() if z.startswith("LR130_SEQUENCE ")]
    need(len(out)==1,"Godot produced one sequence receipt: "+r.stderr[:500])
    obj=out[0]
    need(obj["mode"]==mode and obj["control"]==control and obj["backend"]=="JoltPhysicsDirectSpaceState3D",
         "native test backend/trial")
    if control:
        need(CONTROLS[control] in obj["errors"],"falsifier did not trip its named check")
    else:
        need(obj["errors"]==[] and set(obj["models"])==MODELS and obj["scheduled_frames"]==610,"native full model sequence")
    return obj


def one_side(engine,project,env,mode):
    native(engine,project,env,["--editor","--import"])
    return probe(engine,project,env,mode)


def run(engine,source,packed=None,packer=None):
    need(hashfile(engine)==ENGINE_SHA,"exact official Linux Godot SHA")
    need(subprocess.check_output([str(engine),"--version"],text=True).strip()==ENGINE,"exact engine version")
    before=old_assets(source)
    with tempfile.TemporaryDirectory(prefix="lr130-animation-guard-") as tmp:
        p=Path(tmp)
        old=p/"released"
        add_assets(old,before)
        e1=make_env(p/"env-released")
        b=one_side(engine,old,e1,"released")
        if packed is None and packer is None:
            return b
        if packed is None:
            packed=p/"transport"
            child=subprocess.run(["python3","-B","-O",str(packer),"--source",str(source),"--output",str(packed)],
                                 capture_output=True,text=True,timeout=60)
            need(child.returncode==0,"production packer failed: "+child.stderr[-1200:])
        after=candidate_assets(packed,before)
        new=p/"packed"
        add_assets(new,after)
        e2=make_env(p/"env-packed")
        a=one_side(engine,new,e2,"packed_lab")
        need(probe(engine,old,e1,"released")==b and probe(engine,new,e2,"packed_lab")==a,"exact sides drifted on replay")
        controls={}
        for c in CONTROLS:
            neg=probe(engine,new,e2,"packed_lab",c)
            controls[c]={"detected":CONTROLS[c],"coincident_errors":neg["errors"],"native_checks":neg["checks"]}
        need({k:v for k,v in a.items() if k!="mode"}=={k:v for k,v in b.items() if k!="mode"},
             "released vs packed: pose/condition/drive/LOD trace differs")
        return {"schema":"orom.lr130.rigid_visual_sequence_receipt/1","request_commit":OWNER,"released_commit":COMMIT,
                "published_mount_sha256":MOUNT,"published_gltf_manifest_sha256":ART,
                "candidate_glb_manifest_sha256":sha(after["generated/manifest.json"]),
                "engine":ENGINE,"engine_sha256":ENGINE_SHA,"native_backend":a["backend"],
                "candidate_loader_scope":"independent lab suffix adapter; not canonical residency or stock path",
                "native_probe_source_sha256":{n:hashfile(BASE/n) for n in ("run.py","sequence_probe.gd","glb_lab_catalog.gd")},
                "fixture_project_sha256":sha(PROJECT.encode()),"native_per_side_replays":2,
                "rigid_assets_losslessly_paired":40,"identical_entire_native_rows":True,"negative_controls":controls,
                "sequence":b}


def main():
    c=argparse.ArgumentParser(description=__doc__)
    c.add_argument("--godot",type=Path,required=True)
    c.add_argument("--source",type=Path,required=True)
    group=c.add_mutually_exclusive_group()
    group.add_argument("--candidate",type=Path)
    group.add_argument("--packer",type=Path)
    c.add_argument("--capture",type=Path)
    a=c.parse_args()
    r=run(a.godot.resolve(),a.source.resolve(),a.candidate.resolve() if a.candidate else None,
          a.packer.resolve() if a.packer else None)
    raw=canonical(r)
    if a.capture:
        with a.capture.open("xb") as f:
            f.write(raw)
    if not (a.candidate or a.packer):
        print("PASS baseline",r["checks"],"checks",sha(raw))
    else:
        if not a.capture:
            need(raw==(BASE/"sequence_receipt.json").read_bytes(),"frozen released/packed receipt differs")
        print("PASS exact eight-model v2 visual/condition trace on both formats",sha(raw))


if __name__=="__main__":
    main()
