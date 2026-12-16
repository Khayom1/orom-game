#!/usr/bin/env python3
"""Independent exact glTF/GLB pairing, engine mesh import/readback and controlled CPU metrics."""
from __future__ import annotations
from collections import defaultdict
from hashlib import sha256
from pathlib import Path
import argparse
import json
import os
import platform
import re
from statistics import median
import subprocess
import sys
import tempfile
import time

from contract import (BASE_ART_SHA, BASE_RELEASE, ENGINE_ID, ENGINE_SHA, PAIRS,
                      canon,digest,json_clean,need,package,parity,promotion_gate)

HERE=Path(__file__).resolve().parent
MARK="LR130_PHASE "
PAYLOAD="LR130_MOUNT "
REQUIRED_PHASES=("EMPTY","MOUNTED","WARM_REUSED")
MEMORY_KINDS=("Rss","Pss","Pss_Anon","Pss_File","Pss_Shmem","Private_Clean","Private_Dirty","Swap")
COUNTER_NAMES=("cold_process_first_resource_load_sum_us","cold_process_node_creation_sum_us",
               "cold_native_mesh_readback_sum_us","warm_cache_lookup_sum_us",
               "warm_resource_cache_identity_matches","warm_resource_cache_lookup_count")

def engine(path):
    with path.open("rb") as f:
        need(sha256_file(f)==ENGINE_SHA,"ENGINE_PIN","require exact official Godot 4.6.3 Linux x86_64")
    p=subprocess.run([str(path),"--version"],capture_output=True,text=True,timeout=10)
    need(p.returncode==0 and p.stdout.strip()==ENGINE_ID,"ENGINE_VERSION","incorrect observed version string")

def sha256_file(f):
    return __import__("hashlib").file_digest(f,"sha256").hexdigest()

def environment(home):
    home.mkdir(parents=True,exist_ok=True)
    return {**os.environ,"HOME":str(home),"XDG_DATA_HOME":str(home/"data"),
            "XDG_CONFIG_HOME":str(home/"config"),"XDG_CACHE_HOME":str(home/"cache"),"LC_ALL":"C",
            "GODOT_SILENCE_ROOT_WARNING":"1","PYTHONDONTWRITEBYTECODE":"1"}

def mount(dir_, raw, files):
    dir_.mkdir()
    gen=dir_/"generated"
    gen.mkdir()
    (gen/"manifest.json").write_bytes(raw)
    for v in files.values():
        p=dir_/v["path"]
        p.parent.mkdir(exist_ok=True)
        p.write_bytes(v["data"])
    for n in ("project.godot","mount_probe.gd"):
        (dir_/n).write_bytes((HERE/"native"/n).read_bytes())
    conf={"roles":{k:{"path":"res://"+f["path"],"triangles":f["metadata"]["triangles"],"surfaces":f["metadata"]["surfaces"]}
                   for k,f in sorted(files.items())}}
    (dir_/"probe.json").write_bytes(canon(conf))

def cold_import(bin_,project,home):
    need(not (project/".godot").exists(),"WARM_IMPORT_NOT_COLD","cold project cache unexpectedly exists")
    begin=time.monotonic_ns()
    p=subprocess.run([str(bin_),"--headless","--editor","--import","--path",str(project)],cwd=project,
                     capture_output=True,text=True,timeout=90,env=environment(home))
    ms=(time.monotonic_ns()-begin)//1000
    need(p.returncode==0 and not p.stderr.strip() and "ERROR" not in p.stdout and ENGINE_ID in p.stdout,
         "NATIVE_IMPORT_FAILED",(p.stdout+"\n"+p.stderr)[-1800:])
    data=project/".godot/imported"
    artifacts=[f for f in data.iterdir() if f.is_file()]
    needle=[f for f in artifacts if f.suffix==".scn"]
    need(len(needle)==40,"NATIVE_IMPORT_ROLE_COUNT","Godot did not produce exactly 40 imported scene artifacts")
    return {"cold_project_editor_import_wall_us":ms,"imported_scene_cache_files":len(needle),
            "imported_scene_cache_payload_bytes":sum(f.stat().st_size for f in needle),
            "all_imported_cache_artifact_bytes":sum(f.stat().st_size for f in artifacts),
            "isolated_project_generated_import_sidecars":sum(1 for f in (project/"generated").rglob("*.import")),
            "cold_only_for_project_import_cache_not_os_file_cache":True}

def pss(pid):
    try:
        data=Path(f"/proc/{pid}/smaps_rollup").read_text()
    except (PermissionError,FileNotFoundError,ProcessLookupError):
        return None
    values={}
    for line in data.splitlines():
        got=re.fullmatch(r"(\S+):\s+(\d+)\s+kB",line)
        if got and got[1] in MEMORY_KINDS:
            values[got[1]]=int(got[2])
    return values if "Pss" in values and "Rss" in values else None

def native_mount(bin_,project,home):
    d=home.parent
    stdout=d/"native-readback.stdout"
    stderr=d/"native-readback.stderr"
    with stdout.open("w",encoding="utf-8") as out,stderr.open("w",encoding="utf-8") as err:
        begin=time.monotonic_ns()
        argv=[str(bin_),"--headless","--path",str(project),"--script","res://mount_probe.gd"]
        p=subprocess.Popen(argv,cwd=project,env=environment(home),stdout=out,stderr=err,text=True)
        history=defaultdict(list)
        try:
            while p.poll() is None:
                need((time.monotonic_ns()-begin)/1e9<60,"NATIVE_READBACK_TIMEOUT","native mesh readback did not finish")
                phase=None
                for line in stdout.read_text(errors="replace").splitlines():
                    if line.startswith(MARK):
                        phase=line.removeprefix(MARK)
                if phase in REQUIRED_PHASES:
                    val=pss(p.pid)
                    if val is not None:
                        history[phase].append(val)
                time.sleep(.021)
        finally:
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=5)
    text=stdout.read_text(errors="replace")
    errs=stderr.read_text(errors="replace")
    vals=[s.removeprefix(PAYLOAD) for s in text.splitlines() if s.startswith(PAYLOAD)]
    need(p.returncode==0 and not errs.strip() and len(vals)==1 and ENGINE_ID in text,
         "NATIVE_ASSET_READBACK_FAILED",(text+"\n"+errs)[-1500:])
    raw=json_clean(vals[0])
    need(raw.get("display")=="headless" and raw.get("validated_roles")==40 and not raw.get("errors") and
         raw.get("native_render_mesh_data_inspected") is True and raw.get("pixel_framebuffer_measured") is False and
         raw.get("warm_resource_cache_identity_matches")==120 and raw.get("warm_resource_cache_lookup_count")==120,
         "NATIVE_ASSET_COHORT_INCOMPLETE","resource parity reads, headless renderer limitations, or warm identity evidence")
    res={}
    for stage in REQUIRED_PHASES:
        available=history[stage]
        res[stage]={"samples":len(available),
          "median_kib":{category:round(median(v[category] for v in available if category in v),3)
                        for category in MEMORY_KINDS if any(category in a for a in available)}}
    pss_full=all(res[s]["samples"]>1 and "Pss" in res[s]["median_kib"] for s in REQUIRED_PHASES)
    return raw,{"source":"child /proc/PID/smaps_rollup; median within guarded native phase",
                "interpretation":"Linux desktop CPU-process memory categories, not renderer texture allocations, GPU VRAM or game-wide RAM",
                "all_phases_supported":pss_full,"measurements":res,
                "pss_mounted_minus_empty_kib":res["MOUNTED"]["median_kib"]["Pss"]-res["EMPTY"]["median_kib"]["Pss"] if pss_full else None}

def summarize(pairs):
    keys=("cold_project_editor_import_wall_us","imported_scene_cache_payload_bytes",
        "all_imported_cache_artifact_bytes","cold_process_first_resource_load_sum_us",
        "cold_process_node_creation_sum_us","cold_native_mesh_readback_sum_us","warm_cache_lookup_sum_us",
        "os_pss_mounted_kib","os_pss_mounted_minus_empty_kib","godot_static_mounted_bytes",
        "godot_static_mounted_minus_empty_bytes")
    out={}
    for k in keys:
        series=[[x[which].get(k) for x in pairs] for which in ("before","after")]
        if any(y is None for x in series for y in x):
            out[k]={"held":True,"reason":"not available in every same-workload paired trace"}
            continue
        before,after=series
        out[k]={"before_median":round(median(before),3),"after_median":round(median(after),3),
                "paired_after_minus_before_median":round(median([b-a for a,b in zip(before,after)]),3),
                "before_min_max":[min(before),max(before)],"after_min_max":[min(after),max(after)]}
    return out

def measure(bin_,work,projects):
    paired=[]
    signature=None
    for i in range(PAIRS):
        order=("before","after") if i%2==0 else ("after","before")
        this={}
        for which in order:
            subj=work/f"run-{i+1:02}"/which
            proj=subj/"project"
            subj.mkdir(parents=True)
            fmt,raw,files=projects[which]
            mount(proj,raw,files)
            allocated=cold_import(bin_,proj,subj/"editor-home")
            native,os_memory=native_mount(bin_,proj,subj/"runtime-home")
            read=native["native_role_data"]
            if signature is None:
                signature=read
            need(read==signature,"NATIVE_ROLE_PARITY","engine mesh geometry arrays/material/readback changed in "+which)
            objects=native["categories"]
            pm=os_memory["measurements"]["MOUNTED"]["median_kib"]
            this[which]={"format":fmt,**allocated,
                         **{k:native[k] for k in COUNTER_NAMES},
                         "os_memory":os_memory,"godot_counters_by_phase":objects,
                         "os_pss_mounted_kib":pm.get("Pss"),"os_pss_mounted_minus_empty_kib":os_memory["pss_mounted_minus_empty_kib"],
                         "godot_static_mounted_bytes":objects["mounted"]["godot_static_bytes"],
                         "godot_static_mounted_minus_empty_bytes":objects["mounted"]["godot_static_bytes"]-objects["empty"]["godot_static_bytes"],
                         "native_role_digest":digest(canon(read))}
        paired.append({"order":list(order),**this})
    return paired,signature

def checked_run(args):
    engine(args.godot)
    before,bf,braw=package(args.before,"gltf",BASE_ART_SHA)
    after,af,araw=package(args.after,"glb",args.after_manifest_sha256)
    proofs=parity(before,bf,after,af)
    with tempfile.TemporaryDirectory(prefix="lr130-asset-audit-") as t:
        pairs,signature=measure(args.godot,Path(t),{"before":("gltf",braw,bf),"after":("glb",araw,af)})
    claim={"stock_installed":False,"device_a35_measured":False,"fps_measured":False,"pixel_readback":False,
       "gpu_memory_measured":False,"texture_vram_measured":False,"animation_parity_measured":False,"physical_parity_measured":False,
       "full_runtime_ram_improvement":False,"fully_lossless":False,"compatibility_gate":True,"semantic_geometry_lossless":True}
    result={"schema":"orom.lr130.independent-asset-compatibility/1","source_release":BASE_RELEASE,
            "before_format":"gltf","after_format":"glb","all_40_semantic_equal":len(proofs)==40,
            "all_40_native_readbacks_equal":len(signature)==40,"manifest_sha256":{"before":BASE_ART_SHA,"after":args.after_manifest_sha256},
            "exact_engine_sha256":ENGINE_SHA,"environment":platform.system()+"/"+platform.machine()+" official Godot desktop CPU/headless",
            "native_display_scope":"imported native mesh/surface/material/AABB/transform readback, no display server or rendered pixels",
            "before_transport_bytes_all_40":sum(len(v["data"]) for v in bf.values()),
            "after_transport_bytes_all_40":sum(len(v["data"]) for v in af.values()),
            "paired_iterations":len(pairs),
            "timing_scope":"alternating pairs; newly generated separate project with cold import cache (not cleared OS file cache), fresh runtime first loads, then same-process warm lookups; no FPS",
            "readback_geometry_triangles":sum(v["amount_triangles"] for v in signature.values()),
            "readback_geometry_surfaces":sum(v["amount_surfaces"] for v in signature.values()),
            "cohort_has_authored_texture_animation_or_collision_payload":False,
            "claims":claim,"paired_readings":pairs,"summary":summarize(pairs),"native_per_role":signature,"decoded_semantic_per_role":proofs}
    promotion_gate(claim,result)
    return result

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("godot","before","after","receipt"):
        p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--after-manifest-sha256",required=True)
    a=p.parse_args()
    for k in ("godot","before","after","receipt"):
        setattr(a,k,getattr(a,k).resolve())
    try:
        result=checked_run(a)
        a.receipt.write_text(json.dumps(result,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")
        print(json.dumps({"40_roles_native_semantic":True,"before_bytes":result["before_transport_bytes_all_40"],
                        "after_bytes":result["after_transport_bytes_all_40"],
                        "pairs":result["paired_iterations"],"summary":result["summary"]},sort_keys=True))
        return 0
    except (OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError) as e:
        print("HOLD:",getattr(e,"code","ASSET_REPLAY_ERROR"),str(e),file=sys.stderr)
        return 2

if __name__=="__main__":
    raise SystemExit(main())
