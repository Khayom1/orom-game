#!/usr/bin/env python3
"""Sanitized-only pinned Godot fuel/audio numerical experiment."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

T=Path(__file__).resolve().parent
ROOT=T.parent
E=ROOT/"evidence"
PARENT="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
PREFIX="prototypes/jarvis3/j3-lr127-rural-fleet/"
ENGINE="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PINS={
 "lanes/powertrain/powertrain.gd":"73ba7e849c821fefc4f89669d4c87a5065564df5fc4de2c570cb00311274f066",
 "lanes/powertrain/powertrain_input.gd":"37a6238f811e8a010523858e6a432b10af18affd06eea61a549ec92c460d9092",
 "lanes/powertrain/powertrain_output.gd":"6bfd2725ff5647b5acceadf0f69ccd6e8340df13bb3e6f9da4a3b905782a49ea",
 "lanes/powertrain/powertrain_specs.json":"9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f",
 "lanes/chassis/chassis_catalog.gd":"fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b",
 "lanes/condition/runtime/condition_math.gd":"1ced4934220f567978fb8852525ae4bcc2b2175df946228ef1d1fd5e38bf2380",
 "lanes/condition/runtime/vehicle_condition.gd":"2c5d8a0ad24b3fffb72bdb1f9f1b01ea7b85823f1c42347f43a65bc73ad616e0",
 "integration_public/src/profiles/trim_profiles.gd":"97e19d72b4ccc33bf50477ebb92962bb3819c041a0e75a3a89127d7d17e81032",
}


def check(test,why):
    if not test:
        raise ValueError(why)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_blobs(repo):
    env={**{k:v for k,v in os.environ.items() if not k.startswith("GIT_")},
         "GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,"GIT_OPTIONAL_LOCKS":"0"}
    data={}
    for rel,expected in PINS.items():
        got=subprocess.run(["git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(repo),
              "cat-file","blob",f"{PARENT}:{PREFIX}{rel}"],env=env,capture_output=True,check=True,timeout=15).stdout
        check(sha(got)==expected,"sanitized pin "+rel)
        section=rel.split("/")[1] if rel.startswith("lanes/") else "condition"
        data[f"runtime/{section}/{Path(rel).name}"]=got
    return data


def native(binary,blobs):
    with binary.open("rb") as fp:
        check(hashlib.file_digest(fp,"sha256").hexdigest()==ENGINE_SHA256,"unexpected engine binary")
    output=[]
    for _ in range(2):
        with tempfile.TemporaryDirectory(prefix="witness-",dir=ROOT) as s:
            folder=Path(s)
            files=blobs|{"project.godot":(T/"project.godot").read_bytes(),"probe.gd":(T/"probe.gd").read_bytes(),
                          "audio_control.gd":(ROOT/"runtime"/"audio_control.gd").read_bytes()}
            for name,raw in files.items():
                dst=folder/name
                dst.parent.mkdir(parents=True,exist_ok=True)
                dst.write_bytes(raw)
            env={"HOME":s,"LANG":"C.UTF-8","GODOT_SILENCE_ROOT_WARNING":"1",
                 **{f"XDG_{k}_HOME":str(folder/k.lower()) for k in ("DATA","CONFIG","CACHE")}}
            version=subprocess.run([str(binary),"--version"],cwd=folder,env=env,capture_output=True,
                                   timeout=15,check=True,text=True)
            check(version.stdout.strip()==ENGINE and not version.stderr,"version pin")
            r=subprocess.run([str(binary),"--headless","--path",s,"-s","res://probe.gd"],
                             cwd=folder,env=env,capture_output=True,text=True,timeout=65)
            check(r.returncode==0 and not r.stderr and "ERROR" not in r.stdout,(r.stdout+r.stderr)[-9000:])
            output.append((folder/"native.json").read_bytes())
    check(output[0]==output[1],"nonidentical native output")
    return output[0]


def load_reference():
    return json.loads((E/"references.json").read_bytes())


def compare(raw,refs):
    doc=json.loads(raw)
    check(doc["schema"]=="orom.j3.lr129.native-fuel-audio.v1" and doc["hz"]==60 and doc["checks"]>=100,"evidence scope")
    check(set(doc["models"])==set(refs["models"]) and len(doc["models"])==8,"missing exact trims")
    for name,m in doc["models"].items():
        ref=refs["models"][name]
        check(m["trim_id"]==ref["trim_id"] and m["fuel_type"]=="petrol","wrong source mapping")
        tank=ref["tank"]
        if tank["confidence"]=="exact_manufacturer":
            check(tank["litres"]*1000==m["tank_ml"],"exact documented tank should match "+name)
        idle,low,high,over=(m["scenarios"][k] for k in ("idle","cruise","loaded","coast"))
        check(idle["fuel_used_q90m_ml"]==m["toy_idle_ml_h"]*1500000 and idle["ticks"]==3600,"idle fraction/accounting")
        check(low["distance_mm"]==high["distance_mm"]==1200000 and low["ticks"]==high["ticks"]==3600
              and low["speed_mm_s"]==high["speed_mm_s"]==20000,"comparison windows")
        check(high["fuel_used_q90m_ml"]>low["fuel_used_q90m_ml"] and over["engine_braking_ticks"]>210,
              "positive work or overrun lane")
        check(m["audio_controls"]["output"]["master_bp"]==0 and m["audio_controls"]["raw_rpm_bp"]>0
              and m["audio_controls"]["wrong_trim_output"]["master_bp"]==0
              and m["audio_controls"]["calibrated_recording"] is False,"cut/mismatched trim safety")
    sources=("runtime/audio_control.gd","tests/probe.gd","tests/project.godot","tests/run.py","tests/test_evidence.py","evidence/references.json")
    return {"schema":"orom.j3.lr129.fuel-audio-receipt.v1","engine":ENGINE,"engine_sha256":ENGINE_SHA256,
        "sanitized_runtime_commit":PARENT,"pin_sha256":PINS,"native_trace_sha256":sha(raw),
        "native_fresh_processes":2,"checks":doc["checks"],"separate_modeled_vs_published_protocols":True,
        "recordings":0,"real_road_or_device_measurements":0,
        "source_sha256":{n:sha((ROOT/n).read_bytes()) for n in sources}}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--godot",type=Path)
    p.add_argument("--emit",action="store_true")
    a=p.parse_args()
    if a.emit and not a.godot:
        p.error("--emit requires native runtime")
    blobs=load_blobs(a.git_dir.resolve())
    trace,receipt=E/"native.json",E/"receipt.json"
    raw=native(a.godot.resolve(),blobs) if a.godot else trace.read_bytes()
    encoded=(json.dumps(compare(raw,load_reference()),sort_keys=True,indent=2,allow_nan=False)+"\n").encode()
    if a.emit:
        trace.write_bytes(raw)
        receipt.write_bytes(encoded)
    check(raw==trace.read_bytes() and encoded==receipt.read_bytes(),"trace/receipt mismatch")
    print("PASS",sha(raw),json.loads(raw)["checks"],"native checks")

if __name__=="__main__":
    main()
