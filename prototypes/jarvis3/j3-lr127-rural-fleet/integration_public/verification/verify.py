#!/usr/bin/env python3
"""Run the public synthetic LR127 yard only; no old roster or remote network."""
from __future__ import annotations

import argparse
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import signal
import socket
import statistics
import subprocess
import sys
import tempfile
import time

from asset_verify import MODELS, Held, assets, digest, need, octets, pinned_file, safe

HERE=Path(__file__).resolve().parent
ENGINE="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
MODELS_ORDER=["opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120","vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"]
INSTANCE=re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,70}")
PLATE=re.compile(r"[A-Z0-9][A-Z0-9-]{2,28}")
SHA=re.compile(r"[a-f0-9]{64}")
CANDIDATE="detached_isolated_candidate"
MANIFEST="orom.lr127.integration-verification/1"
PAIRS=5

def canonical(value):
    return json.dumps(value,sort_keys=True,separators=(",",":"),allow_nan=False,ensure_ascii=True).encode()

def machine(e):
    with e.open("rb") as f:
        need(hashlib.file_digest(f,"sha256").hexdigest()==ENGINE_SHA256,"exact Linux Godot 4.6.3 executable required")
    return platform.system()+"/"+platform.machine()

def registry(rows):
    need(type(rows) is list and len(rows)==24,"exactly 24 new fictional yard IDs")
    ids=set()
    plates=set()
    models=set()
    wire=[]
    out=[]
    for number,r in enumerate(rows,1):
        need(type(r) is dict and set(r)=={"instance_id","model_key","trim_id","fictional_plate","paint","paint_rgb_hex","position_xz_m","yaw_rad","scope"},"minimum public row fields only")
        need(r["instance_id"]==f"lr127_detached_demo{number:02}" and r["fictional_plate"]==f"OROM-YARD-{number:03}" and r["scope"]=="synthetic_yard",
             "new fictional-only namespace")
        expected=[((number-1)%8-3.5)*12.0,((number-1)//8)*25.0]
        need(r["position_xz_m"]==expected and r["yaw_rad"]==0.0,"only coordinates authored in the synthetic yard")
        i,p,m=r.get("instance_id"),r.get("fictional_plate"),r.get("model_key")
        need(type(i) is str and INSTANCE.fullmatch(i) and i not in ids,"duplicate or invalid immutable instance")
        need(type(p) is str and PLATE.fullmatch(p) and p not in plates,"duplicate or invalid fictional plate")
        need(type(m) is str and INSTANCE.fullmatch(m),"invalid model key")
        ids.add(i);plates.add(p);models.add(m)
        wire.append({"instance_id":i,"fictional_plate":p,"model_key":m})
        out.append(deepcopy(r))
    need(MODELS<=models,"lack one or more of all eight exact named model keys")
    return out,wire,digest(canonical(wire))

def checked_manifest(path):
    raw=octets(path,2_000_000)
    m=json.loads(raw)
    need(m.get("schema")==MANIFEST and m.get("scope")==CANDIDATE,"candidate manifest schema or scope")
    need(m.get("stock_authority") is False and m.get("device_authority") is False,"explicit no stock/device authority required")
    hz=m.get("physics_hz")
    need(type(hz) is int and hz in (60,120),"current target native physics frequency")
    files={}
    roles={}
    rows=m.get("files")
    need(type(rows) is list and 3<=len(rows)<=500,"explicit bounded dependency list")
    for f in rows:
        need(type(f) is dict and set(f)=={"path","sha256","role"},"manifest file keys")
        rel=safe(f["path"])
        need(rel not in files and not rel.startswith(("addons/","game/","qa/","tests/","docs/")) and
             Path(rel).suffix.lower() in (".gd",".json",".tres",".tscn",".gltf",".obj",".res",".bin",".glb",".png",".ogg"),
             "not a detached runtime path "+rel)
        q=octets(pinned_file(path.parent,rel),24_000_000)
        need(type(f["sha256"]) is str and SHA.fullmatch(f["sha256"]) and digest(q)==f["sha256"],"immutable bytes changed "+rel)
        role=f["role"]
        need(type(role) is str and INSTANCE.fullmatch(role),"invalid artifact role "+rel)
        files[rel]=q
        roles[rel]=role
    roster=safe(m.get("registry_path"))
    adapter=safe(m.get("adapter_path"))
    art=safe(m.get("art_manifest_path"))
    need(roster in files and adapter in files and art in files and Path(adapter).suffix==".gd",
         "all roster/adapter/asset manifest paths immutable")
    need(roles[roster]=="registry" and roles[adapter]=="adapter" and roles[art]=="art_manifest","named entry role mismatch")
    for key in ("registry","adapter","art_manifest","powertrain","chassis","condition"):
        need(key in roles.values(),"missing typed integration dependency role "+key)
    return m,files,roster,adapter,art,digest(raw)

def env_at(d):
    d.mkdir(parents=True,exist_ok=True)
    return {**os.environ,"HOME":str(d),"LC_ALL":"C","GODOT_SILENCE_ROOT_WARNING":"1",
            "XDG_DATA_HOME":str(d/"data"),"XDG_CONFIG_HOME":str(d/"config"),"XDG_CACHE_HOME":str(d/"cache")}

def godot(engine,path,script,args,phase,work,fixed=None,timeout=80):
    cmd=[str(engine),"--headless","--path",str(path)]
    if fixed:
        cmd+=["--fixed-fps",str(fixed)]
    cmd+=["--script",script,"--",*args]
    start=time.monotonic_ns()
    p=subprocess.run(cmd,capture_output=True,text=True,cwd=path,env=env_at(work/phase),timeout=timeout)
    return p,round((time.monotonic_ns()-start)/1000)

def parsed(proc,prefix):
    rows=[x.removeprefix(prefix) for x in proc.stdout.splitlines() if x.startswith(prefix)]
    if proc.returncode or not (ENGINE in proc.stdout) or proc.stderr.strip() or len(rows)!=1:
        joined=(proc.stdout+"\n"+proc.stderr)[-2600:]
        raise Held("native run held: "+joined)
    x=json.loads(rows[0])
    need(x.get("engine")=="4.6.3-stable (official)","receipt engine generation")
    return x

def prepare(args,root):
    work=root/"engine"
    work.mkdir()
    m,extra,roster,adapter,art_path,manifest_sha=checked_manifest(args.manifest)
    hz=m["physics_hz"]
    backend=m.get("physics_backend")
    need(hz==60 and backend=="Jolt Physics","exact reviewed public native settings")
    for part in extra:
        need(part.startswith(("runtime/","generated/")) or part=="data/detached_registry.json",
             "public mount must not contain prior registries, maps, or source logs")
    roster_raw=extra[roster]
    a_path=args.manifest.parent/art_path
    artfiles,viz,art=assets(args.manifest.parent,a_path,digest(extra[art_path]))
    need(all(extra.get(n)==v for n,v in artfiles.items()),"all art resources must be pinned in candidate manifest")
    scope=CANDIDATE
    r=json.loads(roster_raw)
    need(r.get("schema")=="orom.lr127.public-synthetic-yard/1" and
         set(r)=={"schema","scope","stock_authority","instances"} and
         r.get("scope")=="new_fictional_flat_yard" and r.get("stock_authority") is False,"public roster schema and scope")
    rows,wire,wire_sha=registry(r["instances"])
    runtime=rows
    source=[]
    for p in sorted((HERE/"native").iterdir()):
        if not p.is_file():
            continue
        need(p.name not in extra,"candidate file shadows verifier "+p.name)
        content=octets(p,400_000)
        if p.name=="project.godot":
            content=content.replace(b"physics_ticks_per_second=60",f"physics_ticks_per_second={hz}".encode()).replace(b'3d/physics_engine="GodotPhysics3D"',f'3d/physics_engine="{backend}"'.encode())
        source.append((p.name,digest(content)))
        (work/p.name).write_bytes(content)
    for n,v in extra.items():
        p=work/n
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(v)
    available_assets={x["path"]:x["triangles"] for m in art["rows"].values() for x in m["files"].values()} if art else {}
    config={"scope":scope,"adapter":"res://"+adapter,"instances":runtime,
            "wire_rows":wire,"wire_sha256":wire_sha,"asset_files":available_assets}
    (work/"verification-config.json").write_bytes(canonical(config))
    meta={"scope":scope,"registry_sha256":digest(roster_raw),"registry_schema":r.get("schema"),"wire_sha256":wire_sha,
          "instances":len(rows),"named_model_coverage":sorted(MODELS),"all_registered_models":sorted(set(x["model_key"] for x in rows)),
          "physics_hz":hz,"requested_physics_backend":backend,"candidate_manifest_sha256":manifest_sha,"verifier_files_sha256":dict(source),
          "candidate_or_pinned_inputs_sha256":{n:digest(v) for n,v in extra.items()},
          "workload_config_sha256":digest(canonical(config))}
    return work,meta,art

def editor_import(engine,work,root,has_art):
    if not has_art:
        return {"ran":False,"reason":"no requested art package in basic standalone mode"}
    t=time.monotonic_ns()
    p=subprocess.run([str(engine),"--headless","--editor","--import","--path",str(work)],
                     env=env_at(root/"editor_import"),cwd=work,text=True,capture_output=True,timeout=90)
    elapsed=round((time.monotonic_ns()-t)/1000)
    need(not p.returncode and not p.stderr.strip() and not ("ERROR" in p.stdout or "WARNING" in p.stdout),
         "isolated import held: "+(p.stdout+"\n"+p.stderr)[-2000:])
    out,inspect_time=godot(engine,work,"res://import_assets.gd",[],"import_check",root)
    checked=parsed(out,"LR127_ASSETS ")
    return {"ran":True,"headless_editor_import_wall_us":elapsed,"independent_native_read_wall_us":inspect_time,
            "native_geometry":checked,"first_process_with_new_import_cache":True,"rendered":False}

def timed_activity(engine,work,meta,root,mode,label):
    p,proc_time=godot(engine,work,"res://exercise.gd",[mode],label,root,meta["physics_hz"])
    x=parsed(p,"LR127_NATIVE ")
    need(x["scope"]==meta["scope"] and x["physics_hz"]==meta["physics_hz"] and x["mode"]==mode and
         x["stock_device_or_reference_trim_claim"] is False and x["bodies_created"]==meta["instances"] and not x["errors"],
         "native exercise acceptance")
    if meta["requested_physics_backend"]=="Jolt Physics":
        need("Jolt" in x["native_space_class"],"requested Jolt backend not observed")
    x["candidate_process_CWD_wall_us"]=proc_time
    return x

def solo_verify(x,meta):
    rows=x["handles"]
    need(len(rows)==x["distinct_body_handles"]==meta["instances"]==len({r["id"] for r in rows}),
         "not distinct individually driven native local instances")
    need({r["model_key"] for r in rows}>=MODELS,"solo oracle did not touch all named IDs")
    return {"required_named_model_ids":sorted(MODELS),"model_specific_tuning_verified":False,
        "individual_physical_cases":len(rows),"condition_and_power_load_observed":meta["scope"]==CANDIDATE,
        "source_reference_calibration_only":"HOLD_NEED_MATCHING_TRIM_EXPECTATIONS_EACH_MODEL",**x}

def pairs(engine,work,meta,root):
    series=[]
    for i in range(PAIRS):
        order=["eager","bounded"] if i%2==0 else ["bounded","eager"]
        row={mode:timed_activity(engine,work,meta,root,mode,f"{mode}-{i}") for mode in order}
        for mode,r in row.items():
            need(r["first_active_drive"]["actual_moving_bodies"]==meta["instances"] and
                 r["first_active_drive"]["first_above_point4_sim_tick"]>0 and
                 r["first_active_drive"]["all_above_point4_sim_tick"]>0,"no physical first active drive "+mode)
            expected=(meta["instances"]+1)//2 if mode=="bounded" else 1
            need(r["batches"]==expected and len(r["main_thread_physics_signal_gaps_us"])==expected+1,"incomplete measured batches")
        need(row["bounded"]["max_per_batch"]==2 and row["eager"]["max_per_batch"]==meta["instances"],"different work count")
        series.append({"order":order,"measurements":row})
    def mode_summary(mode):
        ms=lambda field:round(statistics.median(x["measurements"][mode][field] for x in series)/1000,3)
        return {"peak_mount_batch_median_ms":ms("peak_batch_wall_us"),"highest_main_thread_tick_median_ms":ms("highest_main_thread_tick_wall_us"),
                "total_mount_work_median_ms":ms("sum_mount_wall_us"),"setup_median_ms":ms("adapter_floor_setup_wall_us"),
                "first_active_drive_after_settle_median_ms":round(statistics.median(x["measurements"][mode]["first_active_drive"]["first_drive_host_wall_us"] for x in series)/1000,3),
                "new_process_wall_median_ms":ms("candidate_process_CWD_wall_us")}
    return {"fresh_process_pairs":PAIRS,"same_roster_body_and_art_inputs":True,"warm_BLAS_GPU_or_FPS_claims":False,
            "comparison_scope":"same Linux machine, pinned engine and identical isolated candidate files; no ratio to historical Main",
            "measurements":series,"summary":{k:mode_summary(k) for k in ("eager","bounded")}}

def loopback(engine,work,meta,root,rep):
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1",0));port=s.getsockname()[1]
    def cmd(role):
        return [str(engine),"--headless","--max-fps","90","--path",str(work),"--script","res://lan_fixture.gd","--",role,str(port)]
    host_out=root/f"host-{rep}.log"
    marker="LR127_ENET_LISTENING"
    with host_out.open("w",encoding="utf-8") as log:
        host=subprocess.Popen(cmd("host"),cwd=work,env=env_at(root/f"host-{rep}"),stdout=log,stderr=subprocess.PIPE,text=True,start_new_session=True)
        try:
            start=time.monotonic()
            while marker not in host_out.read_text(errors="replace"):
                need(host.poll() is None and time.monotonic()-start<13,"loopback host unavailable: "+host_out.read_text(errors="replace")[-1000:])
                time.sleep(.02)
            client=subprocess.run(cmd("client"),capture_output=True,text=True,cwd=work,
                                  env=env_at(root/f"client-{rep}"),timeout=20)
            _,host_err=host.communicate(timeout=20)
        finally:
            if host.poll() is None:
                os.killpg(host.pid,signal.SIGTERM)
                host.communicate(timeout=5)
    h=parsed(subprocess.CompletedProcess(cmd("host"),host.returncode,host_out.read_text(),host_err),"LR127_ENET ")
    c=parsed(client,"LR127_ENET ")
    for role,x in [("host",h),("client",c)]:
        need(x["scope"]==meta["scope"] and x["role"]==role and x["ok"] is True and x["bind"]=="127.0.0.1" and
             x["briefs"]==meta["instances"] and x["holds"]==4 and x["immutable_registry_sha256"]==meta["wire_sha256"] and
             x["stock_wire_compatibility"] is False and x["live_writer_or_seat_authority"] is False and
             x["external_peer_used"] is False,"loopback binding, immutable registry, or lease guard")
    if meta["scope"]==CANDIDATE:
        need(all(x["native_live_physics_observations"]==meta["instances"] and x["minimum_transferred_forward_speed_m_s"]>.4
                 and x["drive_controls_replicated"] is False for x in (h,c)),
             "real live native host observations not transferred")
    return {"native_separate_processes":True,"host":h,"client":c,
        "meaning":"synthetic identity and live solver readback in candidate mode; no stock LAN seats/input synchronization/writer auth"}

def capture(args):
    host=machine(args.godot)
    with tempfile.TemporaryDirectory(prefix="orom-lr127-native-") as d:
        root=Path(d)
        work,meta,art=prepare(args,root)
        historical=json.loads(octets(HERE/"evidence"/"aggregate-reference.json",5_000))
        imported=editor_import(args.godot,work,root,art is not None)
        solo=solo_verify(timed_activity(args.godot,work,meta,root,"solo","solo-native"),meta)
        interaction=None
        if meta["scope"]==CANDIDATE:
            probe="runtime/stage/interaction_probe.gd"
            need(probe in meta["candidate_or_pinned_inputs_sha256"],"an explicit pinned native interaction probe")
            p,elapsed=godot(args.godot,work,"res://"+probe,[],"external_door_and_fuel",root,meta["physics_hz"])
            interaction=parsed(p,"LR127_INTERACTION ")
            need(interaction["actual_outside_door_capsule_seats"]==meta["instances"] and
                 interaction["busy_lease_negative_controls"]==meta["instances"] and
                 interaction["actual_chassis_depletion_torques_nm"]==[0,0,0,0] and
                 interaction["stock_actor_capsule_or_seat_authority"] is False,"native interactions held")
            interaction["candidate_process_wall_us"]=elapsed
        native_pairs=pairs(args.godot,work,meta,root)
        enet=[loopback(args.godot,work,meta,root,rep) for rep in range(2)]
    return {"schema":"orom.lr127.public-yard-verifier-receipt/1","historical":historical,
            "historical_full_main_optimization_acceptance":"HOLD_NOT_A_MATCHED_MAIN_WORKLOAD",
            "verified_engine":ENGINE,"engine_binary_sha256":ENGINE_SHA256,
            "same_platform_scope":host+" official 4.6.3 desktop headless; excludes A35/rendering",
            "configuration":meta,"art_budget":art,"asset_setup_import":imported,"solo":solo,"paired_mount":native_pairs,
            "lan_fixture":enet,"detached_interaction":interaction,"stock_install_or_wire_authority":False,"engine_internals_3d":False,"fps_claim":False}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--manifest",type=Path,required=True)
    p.add_argument("--receipt",type=Path)
    a=p.parse_args()
    for k in ("godot","manifest"):
        v=getattr(a,k)
        if v is not None:
            setattr(a,k,v.resolve())
    try:
        out=capture(a)
    except (Held,OSError,subprocess.SubprocessError,KeyError,IndexError,TypeError,ValueError,OverflowError,RecursionError) as e:
        print(f"HOLD: {e}",file=sys.stderr)
        return 2
    if a.receipt:
        a.receipt.write_text(json.dumps(out,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    print(json.dumps({"scope":out["configuration"]["scope"],"bodies":out["solo"]["individual_physical_cases"],
        "LAN_briefs":out["lan_fixture"][0]["client"]["briefs"],"mount":out["paired_mount"]["summary"],
        "art_models":out["art_budget"]["models"] if out["art_budget"] else None},sort_keys=True))
    return 0

if __name__=="__main__":
    raise SystemExit(main())
