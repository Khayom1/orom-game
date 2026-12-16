#!/usr/bin/env python3
"""Exact protected bytes and active Godot invariance across public LR-130 yard editions."""
from __future__ import annotations

import argparse
from collections import Counter
import gzip
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
NATIVE = "4.6.3-stable (official)"
MODES = ("visual_collider", "shape_edit", "seat_pose", "no_tire_support", "no_motion")
STAGING_TOP = ("generated", "runtime", "packed", "packed_assets")
EXCLUDE = {".godot", ".git", ".runs", "__pycache__"}
ALLOWED_SUFFIX = {".gd", ".uid", ".tscn", ".tres", ".res", ".scn", ".json", ".gltf", ".glb", ".bin",
                  ".png", ".jpg", ".jpeg", ".webp", ".ktx", ".ktx2", ".svg", ".gdshader", ".gdshaderinc",
                  ".import", ".cfg", ".md", ".txt", ".material"}
ids = [f"lr127_detached_demo{i:02d}" for i in range(1,25)]


def canonical(value: object, small: bool = False) -> bytes:
    return (json.dumps(value, indent=None if small else 2, sort_keys=True,
                       separators=(",",":") if small else None, allow_nan=False) + "\n").encode()


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def json_read(path: Path) -> dict:
    return json.loads(path.read_bytes())


def section(src: str, name: str) -> dict[str, str]:
    current = ""
    result = {}
    for line in src.splitlines():
        line = line.strip()
        if not line or line.startswith(";"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
        elif current == name and "=" in line:
            key, value = line.split("=",1)
            if key.strip() in result:
                raise ValueError(f"duplicate project key {name}/{key}")
            result[key.strip()] = value.strip()
    return result


def pin_source(src: Path, pins: dict, baseline: bool) -> tuple[dict, dict]:
    registry_path = src/"data/detached_registry.json"
    checked = {}
    for rel, expected in pins["protected_runtime"].items():
        path = src/rel
        if path.is_symlink() or not path.resolve(strict=True).is_relative_to(src):
            raise ValueError(f"protected runtime path not confined to edition: {rel}")
        actual = sha(path.read_bytes())
        if actual != expected:
            raise ValueError(f"protected runtime SHA changed: {rel}")
        checked[rel]=actual
    meta = json_read(registry_path)
    if meta.get("stock_authority") is not False or meta.get("schema") != "orom.lr127.public-synthetic-yard/1":
        raise ValueError("not the verified public synthetic fixture scope")
    if [r["instance_id"] for r in meta.get("instances",[])] != ids:
        raise ValueError("missing/reordered verified synthetic 24")
    project=(src/"project.godot").read_text()
    if section(project,"physics") != pins["physics_project_settings"]:
        raise ValueError("protected project physics keys differ")
    if section(project,"application").get("run/main_scene") != json.dumps(pins["main_scene"]):
        raise ValueError("unrecognized main scene entry point")
    if baseline:
        if (sha((src/"integration-manifest.json").read_bytes()) != pins["baseline_manifest_sha256"]
                or sha(project.encode()) != pins["baseline_godot_project_sha256"]):
            raise ValueError("the baseline is not exact published public yard manifest/project")
        old = json_read(src/"integration-manifest.json")
        for entry in old["files"]:
            q=src/entry["path"]
            if not q.resolve(strict=True).is_relative_to(src) or q.is_symlink() or sha(q.read_bytes()) != entry["sha256"]:
                raise ValueError("changed exact baseline manifest input: "+entry["path"])
    return checked, meta


def prepare(src: Path, pins: dict, baseline: bool) -> tuple[Path,dict,str,dict]:
    checked, _=pin_source(src,pins,baseline)
    allowed = ["project.godot","data/detached_registry.json"]
    if (src/"integration-manifest.json").is_file():
        allowed.append("integration-manifest.json")
    all_assets={}
    for top in STAGING_TOP:
        base=src/top
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*")):
            if path.is_file() and not (EXCLUDE & set(path.relative_to(src).parts)):
                if path.suffix.lower() not in ALLOWED_SUFFIX:
                    raise ValueError(f"unrecognized explicit runtime/visual packaging file: {path.relative_to(src)}")
                allowed.append(path.relative_to(src).as_posix())
    tmp=ROOT/".runs"
    tmp.mkdir(exist_ok=True)
    dest=Path(tempfile.mkdtemp(prefix="exact-", dir=tmp))
    for rel in sorted(set(allowed)):
        source=src/rel
        if source.is_symlink() or not source.resolve(strict=True).is_relative_to(src):
            raise ValueError(f"unconfined selected source file: {rel}")
        data=source.read_bytes()
        new=dest/rel
        new.parent.mkdir(parents=True,exist_ok=True)
        new.write_bytes(data)
        all_assets[rel]=sha(data)
        if rel in checked and all_assets[rel] != checked[rel]:
            raise ValueError(f"source changed during staging: {rel}")
    (dest/"native_guard.gd").write_bytes((ROOT/"native_guard.gd").read_bytes())
    env=os.environ.copy()
    for n in ("XDG_DATA_HOME","XDG_CACHE_HOME","XDG_CONFIG_HOME"):
        v=dest/n
        v.mkdir()
        env[n]=str(v)
    return dest,env,sha(canonical(all_assets,True)),all_assets


def engine_check(godot: Path, env: dict, pins: dict) -> None:
    v=subprocess.check_output([godot,"--version"],env=env,text=True,timeout=15).strip()
    if v != pins["exact_godot_engine"]:
        raise ValueError("incorrect executable: "+v)


def editor_import(godot: Path, dest: Path,env: dict) -> None:
    p=subprocess.run([godot,"--headless","--editor","--import","--path",dest],
        env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90)
    (dest/"import_result.log").write_text(p.stdout)
    if p.returncode or "ERROR:" in p.stdout:
        raise ValueError(f"candidate native importing failed ({dest.name}): " +
            "; ".join(l for l in p.stdout.splitlines() if "ERROR:" in l)[-750:])


def capture(godot: Path,dest: Path,env: dict, pins: dict, negative: str = "") -> dict:
    cmd=[godot,"--headless","--disable-render-loop","--fixed-fps","120","--path",dest,
        "--script","native_guard.gd"]
    if negative:
        cmd+=["--",f"--negative={negative}"]
    proc=subprocess.run(cmd,env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
    log=dest/f"guard_{negative or 'clean'}.log"
    log.write_text(proc.stdout)
    marker="LR130_PHYSICAL_BEGIN\n"
    if proc.stdout.count(marker)!=1 or "ERROR:" in proc.stdout or "WARNING:" in proc.stdout:
        errors=[l for l in proc.stdout.splitlines() if "ERROR:" in l or "WARNING:" in l]
        raise ValueError(f"native failed before clear receipt ({log}): " + "; ".join(errors)[-1000:])
    receipt=json.loads(proc.stdout.split(marker,1)[1])
    if receipt["schema"]!="orom.lr130.native-physical-invariance/1" or receipt["engine"]!=NATIVE or         receipt["native_backend"]!=pins["native_backend"] or receipt["physics_hz"]!=60:
        raise ValueError("runtime did not use official engine and live Jolt 60 Hz")
    if receipt.get("injected_test_only") != negative or [r["id"] for r in receipt["rows"]] != ids or         [r["id"] for r in receipt["main_stage_live_physics"]["all_cars"]] != ids:
        raise ValueError("native evidence did not cover both real main stage and controlled exact 24-row course")
    if not negative and (proc.returncode or receipt["faults"] or receipt["checks"]<770):
        raise ValueError(f"native clean evidence failed ({log}): "+ "; ".join(receipt["faults"]))
    if negative and proc.returncode not in [0,1]:
        raise ValueError("negative did not reach normal native assertions")
    return receipt


def physics_only(receipt: dict) -> dict:
    return {k: ([{rk:rv for rk,rv in r.items() if not rk.startswith("viz_")} for r in v] if k=="rows" else v)
            for k,v in receipt.items() if k not in {"faults","injected_test_only"}}


def compare(base: dict, trial: dict, pins: dict) -> dict:
    toler=pins["tolerance"]
    changes: list[dict] = []
    maxima: dict[str,float] = {}
    visited=Counter()
    n_diffs=0

    def mark(path: str, left, right, why: str, extra: dict|None = None) -> None:
        nonlocal n_diffs
        n_diffs+=1
        if len(changes)<70:
            simple=lambda x: (f"<{type(x).__name__} size {len(x)}>" if isinstance(x,(dict,list)) else x)
            changes.append(dict(path=path,baseline=simple(left),candidate=simple(right),reason=why,**(extra or {})))

    def numerical_class(at: tuple) -> str:
        k="/".join(map(str,at))
        if any(a in k for a in ("roof_hit_local_m","/shape_nodes/","/native_shape_types/","/center_of_mass_local","/one_road/")):
            return "geometry_m"
        if "seat" in k or "corridor_m" in k:
            return "seat_m"
        if "rpm" in k:
            return "rpm"
        if any(a in k for a in ("output_total_torque","proposed_total_torque","native_applied_slots","peak_abs_applied_nm")):
            return "wheel_torque_nm"
        if any(a in k for a in ("tire_f_long","tire_f_side","/load")) and "engine_load" not in k and "audio_load" not in k and "/condition/" not in k:
            return "load_or_force_n"
        if any(a in k for a in ("wheel_spin","/omega")):
            return "wheel_angular_rad_s"
        if any(a in k for a in ("/basis/","/angular/","yaw_rad","roof_hit_normal","/steer")):
            return "angular_or_basis"
        if any(a in k for a in ("/position/","/origin_m/","/center/","deflection","ground_y","road_y_m")):
            return "position_m"
        if "mps" in k or "/velocity/" in k:
            return "velocity_mps"
        return "dimensionless"

    def walk(a,b,at: tuple=()) -> None:
        path="/"+"/".join(map(str,at))
        if type(a) is not type(b):
            mark(path,a,b,"type differed")
        elif isinstance(a,dict):
            if set(a)!=set(b):
                mark(path,sorted(a),sorted(b),"field set differed")
            for key in sorted(set(a)&set(b)):
                walk(a[key],b[key],(*at,key))
        elif isinstance(a,list):
            if len(a)!=len(b):
                mark(path,a,b,"length differed")
            for i,(v,w) in enumerate(zip(a,b)):
                walk(v,w,(*at,i))
        elif isinstance(a,float):
            family=numerical_class(at)
            err=abs(a-b)
            visited[family]+=1
            maxima[family]=max(maxima.get(family,0),err)
            if not math.isfinite(err) or err>toler[family]:
                mark(path,a,b,f"float tolerance {family}",{"abs_difference":err,"limit":toler[family]})
        else:
            visited["exact_fields"]+=1
            if a!=b:
                mark(path,a,b,"required exact equality")
    walk(physics_only(base),physics_only(trial))
    return {"tested_numerical_or_exact_counts":dict(visited),"maximum_abs_by_numeric_class":maxima,
        "difference_beyond_tolerance_count":n_diffs,"specific_differences":changes}


def detected(mode: str, native: dict, comparison: dict) -> bool:
    errors="\n".join(native["faults"])
    differences=comparison["specific_differences"]
    if mode=="visual_collider":
        return ("no visual collision objects" in errors) and any("extra_collision_objects" in d["path"] for d in differences)
    if mode=="shape_edit":
        return any("/shape/shape_nodes/0/size_m/0" in d["path"] and d.get("abs_difference",0)>.10 for d in differences)
    if mode=="seat_pose":
        return ("external door capsule" in errors) and any("seat" in d["path"] for d in differences)
    if mode=="no_tire_support":
        return "actual grounded tire supports" in errors
    if mode=="no_motion":
        return "real input -> PT" in errors
    return False


def bind_visual_manifest(stage: Path, assets: dict, expected_sha: str, pins: dict) -> tuple[dict, set[str]]:
    if not re.fullmatch(r"[a-f0-9]{64}", expected_sha):
        raise ValueError("packed requires the authorized 64-hex generated manifest pin")
    if assets.get("generated/manifest.json") != expected_sha:
        raise ValueError("wrong authorized packed generated manifest")
    m=json_read(stage/"generated/manifest.json")
    if m.get("source_public_commit") != pins["published_curb_predecessor_commit"] or             m.get("schema")!="orom.lr127.vehicle-art/1":
        raise ValueError("wrong packed visual predecessor or manifest schema")
    files=set()
    models=m.get("models",{})
    roles={"body_near","body_far","interior_near","wheel_near","wheel_far"}
    if len(models)!=8:
        raise ValueError("packed manifest does not state eight exact model bundles")
    for model,row in models.items():
        if set(row.get("files",{})) != roles:
            raise ValueError("packed manifest missing named geometry role: "+model)
        for role,file in row["files"].items():
            rel=f"generated/{model}/{role}.glb"
            if file["path"]!="res://"+rel or assets.get(rel)!=file["sha256"] or (stage/rel).stat().st_size!=file["bytes"]:
                raise ValueError("wrong exact packed source role bytes or resource name: "+model+"/"+role)
            files.add("res://"+rel)
    if len(files)!=40:
        raise ValueError("not 40 exact independent GLB source objects")
    return m,files


def visible_packed_bindings(packed: dict, art: dict, expected_files: set[str]) -> dict:
    used=set()
    by_id={}
    for row in packed["rows"]:
        model=row["model_id"]
        roles=art["models"][model]["files"]
        state_seen={}
        for mode,want in [("near",["body_near","interior_near","wheel_near"]),("far",["body_far","wheel_far"])]:
            seen={x.split("::",1)[0] for x in row["viz_"+mode+"_diagnostic"]["visible_mesh_resources"]}
            expected={roles[k]["path"] for k in want}
            if seen != expected:
                raise ValueError(f"native packed visual resources were not actually attached for {row['id']}/{mode}: {sorted(seen)}")
            used.update(seen)
            state_seen[mode]=sorted(seen)
        by_id[row["id"]]=state_seen
    if used!=expected_files:
        raise ValueError("not all 40 manifest-pinned GLBs were actually observed on the test fleet")
    return {"exact_live_unique_packed_glb_resources":len(used),"actual_near_far_sources_by_instance":by_id}


def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--baseline",type=Path,required=True)
    parser.add_argument("--packed",type=Path)
    parser.add_argument("--packed-manifest-sha256",help="authorized generated/manifest.json hash; required with --packed")
    parser.add_argument("--negative-controls",action="store_true")
    parser.add_argument("--out",type=Path,help="new subdirectory of this guard's .runs directory, with full gzip receipts")
    args=parser.parse_args()
    try:
        pins=json_read(ROOT/"pins.json")
        if pins["schema"]!="orom.lr130.physical-guard-pins/1" or len(pins["protected_runtime"])!=14:
            raise ValueError("bad protected file allowlist")
        godot=args.godot.resolve(strict=True)
        d,e,digest,asset_base=prepare(args.baseline.resolve(strict=True),pins,True)
        packed_stage=None
        packed_art=None
        if bool(args.packed)!=bool(args.packed_manifest_sha256):
            raise ValueError("packed root and exact authorized visual manifest pin must be given together")
        if args.packed:
            packed_stage=prepare(args.packed.resolve(strict=True),pins,False)
            packed_art=bind_visual_manifest(packed_stage[0],packed_stage[3],args.packed_manifest_sha256,pins)
            if not any(k.startswith(("generated/","packed/","packed_assets/")) and v!=asset_base.get(k)
                    for k,v in packed_stage[3].items()):
                raise ValueError("candidate has no demonstrably distinct visual input bytes")
        engine_check(godot,e,pins)
        editor_import(godot,d,e)
        base=capture(godot,d,e,pins)
        summary={
            "schema":"orom.lr130.physical-invariance-receipt/1","inputs":pins,
            "baseline":{"assets_and_runtime_sha256":digest,"checks":base["checks"],"public_stage_models":len(base["main_stage_live_physics"]["all_cars"])},
            "same_24_packed_invariance":"NOT_RUN_NO_PACKED_EXACT_HANDOFF",
            "out_of_scope":["native renderer pixel comparability","GPU/device/FPS","stock actors or seats","production merge"],
            "negative_controls":{},
        }
        if args.negative_controls:
            for mode in MODES:
                obs=capture(godot,d,e,pins,mode)
                diff=compare(base,obs,pins)
                control={"genuine_native_faults":obs["faults"],"difference_beyond_tolerance_count":diff["difference_beyond_tolerance_count"],
                         "first_specific_differences":diff["specific_differences"][:4], "detected":detected(mode,obs,diff)}
                if not control["detected"]:
                    raise ValueError("expected physical change went undetected: "+mode)
                summary["negative_controls"][mode]=control
        packed=None
        if packed_stage:
            pd,pe,ph,_=packed_stage
            editor_import(godot,pd,pe)
            packed=capture(godot,pd,pe,pins)
            comparison=compare(base,packed,pins)
            bindings=visible_packed_bindings(packed,*packed_art)
            summary["packed"]={"assets_and_runtime_sha256":ph,"checks":packed["checks"],
                "authorized_visual_manifest_sha256":args.packed_manifest_sha256,
                "source_presence_and_actual_native_visual_bindings":bindings,"candidate_comparison":comparison}
            summary["same_24_packed_invariance"]="PASS" if comparison["difference_beyond_tolerance_count"]==0 else "FAIL"
        if args.out:
            dest=args.out.resolve()
            if not dest.is_relative_to(ROOT/".runs"):
                raise ValueError("evidence output must be inside the guard's .runs directory")
            dest.mkdir(parents=True,exist_ok=False)
            for name, obj in (("baseline",base),("packed",packed)):
                if obj is not None:
                    (dest/f"{name}.native.json.gz").write_bytes(gzip.compress(canonical(obj,True),mtime=0))
            (dest/"summary.json").write_bytes(canonical(summary))
        sys.stdout.buffer.write(canonical(summary))
        return int(summary["same_24_packed_invariance"]=="FAIL")
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as exc:
        print("REFUSED: "+str(exc),file=sys.stderr)
        return 2


if __name__=="__main__":
    raise SystemExit(main())
