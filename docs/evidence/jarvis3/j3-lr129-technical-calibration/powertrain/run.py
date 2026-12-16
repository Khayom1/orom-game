#!/usr/bin/env python3
"""Launch Godot 4.6.3 on copies of the exact LR127 powertrain/chassis bytes."""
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

BASE = Path(__file__).resolve().parent
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PINS = {
    "chassis/chassis_catalog.gd":"fad2e30c558a4c5ba9c8f93bba2b97f21b463feeb156c097504b8db7db79644b",
    "chassis/road_chassis_3d.gd":"f20fa35b986d1af21b9a2465f464e3fda7986d35f90895985d7f319746075bcf",
    "powertrain/powertrain.gd":"73ba7e849c821fefc4f89669d4c87a5065564df5fc4de2c570cb00311274f066",
    "powertrain/powertrain_input.gd":"37a6238f811e8a010523858e6a432b10af18affd06eea61a549ec92c460d9092",
    "powertrain/powertrain_output.gd":"6bfd2725ff5647b5acceadf0f69ccd6e8340df13bb3e6f9da4a3b905782a49ea",
    "powertrain/powertrain_specs.json":"9369998b28a6bca2a8fb8d2a2fbb7035af93878aa5019e24db34ff866bfcb64f",
}
TRIMS = {
    "opel_astra_g":"astra_g_classic2_2007_pl_z16xep_mt5",
    "mercedes_s_class_1999":"s320_w220_065_1999_de_m112_at5",
    "lada_niva_4x4":"niva_21214_2019_ru_mt5_h4",
    "toyota_prado_120":"prado120_lc5_2006_uk_1grfe_at5_h4",
    "vaz_2107":"vaz21074_30_2010_ru_21067_20_mt5",
    "vaz_2110":"vaz21103_2004_ru_2112_mt5",
    "vaz_2106":"vaz2106_1985_su_2106_mt4",
    "daewoo_nexia":"nexia_n100_1996_eu_g15mf_mt5",
}
FAIL = {
    "duplicate_torque":"single signed wheel torque delivery",
    "wheel_feedback":"actual wheel and shaft RPM linkage",
}
PLAN_SHA = "a0686e5e23205f7262f62b822fef4d4edd02f4fc685dd5d945845bb43c6b2477"


def need(ok, msg):
    if not ok:
        raise RuntimeError(msg)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def jsonbytes(obj):
    return (json.dumps(obj, sort_keys=True, ensure_ascii=False, allow_nan=False,
                       separators=(",",":")) + "\n").encode("utf-8")


def perform(engine, lanes, only_hz=None, only_control=None):
    need(digest(engine)==ENGINE_SHA,"official Linux executable pin")
    need(digest(BASE/"plan.json")==PLAN_SHA,"the sealed pre-measurement plan changed")
    for name, sha in PINS.items():
        need(digest(lanes/name)==sha,"pinned published producer changed: "+name)
    with tempfile.TemporaryDirectory(prefix="lr129-native-powertrain-") as tmp:
        home = Path(tmp)
        dev = home/"fixture"
        dev.mkdir()
        for f in ("bench.gd","plan.json","project.godot"):
            shutil.copyfile(BASE/f,dev/f)
        for name, sha in PINS.items():
            dest = dev/"lanes"/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(lanes/name,dest)
            need(digest(dest)==sha,"staged producer bytes changed: "+name)
        env = dict(os.environ,HOME=tmp,XDG_CACHE_HOME=str(home/"cache"),
                   XDG_DATA_HOME=str(home/"data"),XDG_CONFIG_HOME=str(home/"config"),
                   GODOT_SILENCE_ROOT_WARNING="1")
        version = subprocess.check_output([str(engine),"--version"],cwd=dev,env=env,text=True).strip()
        need(version==ENGINE,"Godot version")
        def probe(hz, control=""):
            res = subprocess.run([str(engine),"--headless","--fixed-fps",str(hz),"--path",str(dev),
                                  "--script","res://bench.gd","--",str(hz),control],cwd=dev,env=env,
                                 capture_output=True,text=True,timeout=180)
            combined = res.stderr + "\n" + res.stdout
            need(res.returncode==(2 if control else 0),f"native exit {res.returncode}: {combined[:3500]}")
            need(not re.search(r"ERROR:|WARNING:|Parse Error|FATAL:",combined),combined[:3500])
            out = [json.loads(x[12:]) for x in res.stdout.splitlines() if x.startswith("LR129_SPEED ")]
            need(len(out)==1,"one native row: "+combined[:3500])
            row, = out
            need(row["backend"]=="JoltPhysicsDirectSpaceState3D" and row["hz"]==hz,"clock/backend mismatch")
            need(row["failures"]==([FAIL[control]] if control else []),"wrong native gate: "+str(row["failures"]))
            return row
        if only_control:
            return probe(60,only_control)
        if only_hz:
            return probe(only_hz)
        controls = {c:probe(60,c)["failures"][0] for c in FAIL}
        first = {str(hz):probe(hz) for hz in (60,120)}
        second = {str(hz):probe(hz) for hz in (60,120)}
        need(first==second,"non-deterministic complete paired replay")
    r = {"schema":"orom.lr129.detached_powertrain_receipt/1",
         "owner_request":"2fe6f01aeb0547c88a7c6fa5addbfb45d123aa56",
         "engine":ENGINE,"engine_sha256":ENGINE_SHA,"input_sha256":PINS,
         "harness_sha256":{n:digest(BASE/n) for n in ("plan.json","bench.gd","project.godot","run.py")},
         "native_backend":"JoltPhysicsDirectSpaceState3D","negative_controls":controls,
         "same_result_native_replays":2,"observations":{},"diagnostics":first["60"]["diagnostics"]}
    for (model,trim) in TRIMS.items():
        data = {hz:first[hz]["observations"][model] for hz in first}
        for hz, row in data.items():
            p, b = row["native_powertrain"], row["bench"]
            need(row["trim_id"]==trim and b["frames"]==240*int(hz)+1,model+" exact run/trim")
            need(len(p["gear_ratios"])==(4 if model=="vaz_2106" else 5) and b["zero_100_s"]>0.0,model+" gear or acceleration")
            need(b["top_kmh"] is None or b["top_samples"]==20*int(hz),model+" speed window")
            need(b["max_shaft_error_rpm"]<=0.0001 and b["stall_frames"]==0,model+" shaft/stall")
        need(data["60"]["native_powertrain"]==data["120"]["native_powertrain"],model+" same map")
        r["observations"][model] = {"trim_id":trim,"native_powertrain":data["60"]["native_powertrain"],
                                    "at_hz":{hz:row["bench"] for hz,row in data.items()}}
    return r


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",required=True,type=Path)
    cli.add_argument("--lanes",required=True,type=Path,help="read-only producer root containing chassis/ and powertrain/")
    out = cli.add_mutually_exclusive_group()
    out.add_argument("--capture",type=Path)
    out.add_argument("--inspect-hz",choices=(60,120),type=int)
    out.add_argument("--inspect-control",choices=FAIL)
    arg = cli.parse_args()
    r = perform(arg.godot.resolve(),arg.lanes.resolve(),arg.inspect_hz,arg.inspect_control)
    b = jsonbytes(r)
    if arg.inspect_hz or arg.inspect_control:
        print(b.decode().rstrip())
        return
    if arg.capture:
        with arg.capture.open("xb") as f:
            f.write(b)
    else:
        need(b==(BASE/"native_receipt.json").read_bytes(),"frozen native receipt does not match")
    print("PASS",len(r["observations"]),"exact trims, paired 60/120 Hz repeats,",
          len(r["negative_controls"]),"native negative controls; SHA256",hashlib.sha256(b).hexdigest())


if __name__ == "__main__":
    main()
