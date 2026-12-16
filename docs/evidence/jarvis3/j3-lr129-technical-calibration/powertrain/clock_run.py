#!/usr/bin/env python3
"""Separate absolute-time manual driver control experiment, not a replacement baseline."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from partition import reconstruct
from run import BASE, ENGINE, ENGINE_SHA, PINS, digest, jsonbytes, need

MODEL_MANUALS = {"opel_astra_g","lada_niva_4x4","vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"}
RAW_BASE_SHA = "52ef871658d26fd23a7fe83581fd9224e805971ff0828a33cc8631dd79750036"


def schedule(base):
    seq={}
    for m in sorted(MODEL_MANUALS):
        seq[m]={}
        for hz in (60,120):
            rows=base["observations"][m]["at_hz"][str(hz)]["shifts"]
            need(rows[0]["gear"]==1 and [x["gear"] for x in rows]==list(range(1,len(rows)+1)),m+" manual ordered gears")
            seq[m][f"fixed_{hz}"]=[round(x["time_s"]*hz)/hz for x in rows[1:]]
    return seq


def perform(engine,lanes):
    raw=reconstruct()
    need(hashlib.sha256(raw).hexdigest()==RAW_BASE_SHA,"main raw receipt pin mismatch")
    base=json.loads(raw)
    for f in ("bench.gd","plan.json","project.godot"):
        need(digest(BASE/f)==base["harness_sha256"][f],"long-bench path changed")
    need(digest(engine)==ENGINE_SHA,"official Godot executable pin")
    for n,sha in PINS.items():
        need(digest(lanes/n)==sha,"published producer pin changed "+n)
    sched=schedule(base)
    with tempfile.TemporaryDirectory(prefix="lr129-manual-clock-") as tmp:
        p=Path(tmp)
        for f in ("bench.gd","plan.json","project.godot","clock_probe.gd"):
            shutil.copyfile(BASE/f,p/f)
        (p/"native_schedule.json").write_bytes(jsonbytes(sched))
        for key in PINS:
            out=p/"lanes"/key
            out.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(lanes/key,out)
            need(digest(out)==PINS[key],"staged copy drift")
        env=dict(os.environ,HOME=tmp,XDG_CACHE_HOME=str(p/"cache"),XDG_CONFIG_HOME=str(p/"config"),
                 XDG_DATA_HOME=str(p/"data"),GODOT_SILENCE_ROOT_WARNING="1")
        version=subprocess.check_output([str(engine),"--version"],cwd=p,env=env,text=True).strip()
        need(version==ENGINE,"Godot version")
        def one(hz):
            res=subprocess.run([str(engine),"--headless","--fixed-fps",str(hz),"--path",tmp,"--script",
                                "res://clock_probe.gd","--",str(hz)],cwd=p,env=env,text=True,
                               capture_output=True,timeout=90)
            both=res.stderr+"\n"+res.stdout
            need(res.returncode==0 and not re.search(r"ERROR:|WARNING:|Parse Error|FATAL:",both),both[-3500:])
            rows=[json.loads(s[12:]) for s in both.splitlines() if s.startswith("LR129_CLOCK ")]
            need(len(rows)==1 and rows[0]["backend"]=="JoltPhysicsDirectSpaceState3D" and rows[0]["failures"]==[],
                 "clock native gate: "+both[-3500:])
            return rows[0]
        raws={str(h):one(h) for h in (60,120)}
        need({str(h):one(h) for h in (60,120)}==raws,"clock pairs non-deterministic")
    stats={}
    for m in sorted(MODEL_MANUALS):
        all_cases=("adaptive","fixed_60","fixed_120")
        stats[m]={}
        for c in all_cases:
            vals={}
            for hz in (60,120):
                x=raws[str(hz)]["rows"][m][c]
                vals[str(hz)]=x["zero_100_s"]
                if c=="adaptive":
                    full=base["observations"][m]["at_hz"][str(hz)]["zero_100_s"]
                    need(abs(vals[str(hz)]-full)<0.002,
                         f"{m} {hz} Hz 22 s observed precondition drift: {vals[str(hz)]} vs {full}")
                else:
                    actual=x["shifts"][1:]
                    expected=[math.ceil(t*hz-1e-8)/hz for t in sched[m][c] if t<=22.0]
                    need(len(actual)==len(expected) and all(abs(y[0]-t)<1e-5 for y,t in zip(actual,expected)),m+" fixed event mismatch "+c)
            stats[m][c]={"zero_100_s_at_hz":vals,"abs_delta_s":round(abs(vals["60"]-vals["120"]),5)}
        for c in ("fixed_60","fixed_120"):
            a=raws["60"]["rows"][m][c]["transition_samples"]
            b=raws["120"]["rows"][m][c]["transition_samples"]
            # These are actual commanded throttle/clutch values at identical sample clock times.
            need(len(a)==len(b) and all(a0[0]==b0[0] and abs(a0[4]-b0[4])<1e-5 and abs(a0[5]-b0[5])<1e-5
                                        for a0,b0 in zip(a,b)),m+" common timestamp throttle/clutch "+c)
    return {"schema":"orom.lr129.fixed_clock_diagnostic/1","full_bench_receipt_raw_sha256":RAW_BASE_SHA,
            "engine":ENGINE,"engine_sha256":ENGINE_SHA,"input_sha256":PINS,"native_backend":"JoltPhysicsDirectSpaceState3D",
            "same_result_native_replays":2,"control_with_common_60hz_command_schedule":True,
            "control_with_common_120hz_command_schedule":True,"unchanged_producer":True,
            "transition_sample_columns":["time_s","body_speed_kmh","gear","engine_rpm","clutch_engagement","throttle",
                                         "driven_wheel_rad_s","driven_tread_minus_body_mps"],
            "source_sha256":{f:digest(BASE/f) for f in ("clock_probe.gd","clock_run.py","bench.gd","plan.json","project.godot")},
            "command_shift_times_s":sched,"statistics":stats,"raw":raws}


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",type=Path,required=True)
    cli.add_argument("--lanes",type=Path,required=True)
    cli.add_argument("--capture",type=Path)
    a=cli.parse_args()
    raw=jsonbytes(perform(a.godot.resolve(),a.lanes.resolve()))
    if a.capture:
        with a.capture.open("xb") as f:
            f.write(raw)
    else:
        need(raw==(BASE/"clock_receipt.json").read_bytes(),"clock diagnostic differs from frozen receipt")
    print("PASS 6 exact manuals, adaptive and 2 fixed-clock schedules, paired rates twice;",
          hashlib.sha256(raw).hexdigest())


if __name__=="__main__":
    main()
