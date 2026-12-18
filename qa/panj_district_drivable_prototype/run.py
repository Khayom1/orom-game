#!/usr/bin/env python3
"""Opt-in isolated native Godot corridor integration fixture."""
import argparse, hashlib, json, os, shutil, subprocess, tempfile
from pathlib import Path
HERE=Path(__file__).resolve().parent
PIN="3865ebd288784983e529bf129bcb42704f5474de"
FILES={"rural_layout":"ed3082e00817e7a52a83321f7e6794d0f3093b1a",
       "shore":"a3f31b3894e33cc4dcda07df1443c02481444b8b",
       "village_layout":"51d23fb132b98c6f70a0fb399bcb321d4ed03a45"}
CHECKED_REGISTER="28bfc1e2553dc9ae194e325ffbba5cef596b4239"
def check(v,msg):
    if not v: raise ValueError(msg)
def blob(p):
    b=p.read_bytes();return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--game",required=True,type=Path); ap.add_argument("--godot",required=True,type=Path)
    ap.add_argument("--corridor-report",type=Path,required=True)
    ap.add_argument("--out",type=Path);ap.add_argument("--negative",choices=["omit_road_cell","omit_pad_cell","lower_road_budget"])
    a=ap.parse_args()
    report=json.loads(a.corridor_report.read_text())
    check(report["reference_pin"]==PIN and report["common_route_origin_xyz"]==[268,92,1530],"wrong source or civic origin")
    check(report["village_arm_and_gate_assignments"] is None,"unexpected world anchor")
    rows={r["id"]:r for r in report["options"]}
    names=["valley_west_turnout","ridge_fork_alternate"]
    opts=[rows[k] for k in names]
    check({r["arm"] for r in opts}=={"toward_decreasing_z","toward_increasing_z"},"not opposite sides")
    check(all(r["tail_world_coordinates"] is None for r in opts),"source contains approved geometry")
    register=a.game/"docs/model-inventory/household-40-interiors/panj-village-building-register.json"
    check(blob(register)==CHECKED_REGISTER,"reference household registry differs")
    registry=json.loads(register.read_text())
    for key,v in report["whole_village_reservations"].items():
        v["gate_offsets"]=[p["gate_local_xz_m"] for p in registry["villages"][key]["plots"]]
        check(v["lot_count"]==len(v["gate_offsets"])==20,"not a whole-village fixture")
    dat={"opts":opts,"pads":report["whole_village_reservations"],"negative":a.negative,
         "target_road_m":3000,"bounds":report["current_bounds_xz_half_open"],"civic_xyz":report["common_route_origin_xyz"],"source_pin":PIN}
    with tempfile.TemporaryDirectory() as td:
        t=Path(td);(t/"game").mkdir()
        for name,b in FILES.items():
            f=Path("game")/f"{name}.gd"
            check(blob(a.game/f)==b,f"reference source {f} differs")
            shutil.copyfile(a.game/f,t/f)
        (t/"project.godot").write_text('config_version=5\n[application]\nconfig/name="Panj bounded QA approach prototype"\n[physics]\ncommon/physics_ticks_per_second=60\n')
        (t/"fixture.json").write_text(json.dumps(dat))
        shutil.copyfile(HERE/"test_route.gd",t/"test_route.gd")
        r=subprocess.run([str(a.godot.resolve()),"--headless","--disable-render-loop","--fixed-fps","60","--path",td,"--script","res://test_route.gd"],
          capture_output=True,text=True,timeout=100,env={**os.environ,"HOME":td,**{f"XDG_{k}_HOME":str(t/k.lower()) for k in ("CONFIG","DATA","CACHE")}})
        lines=[s for s in r.stdout.splitlines() if s.startswith("PANJ_RESULT=")]
        check(len(lines)==1 and "SCRIPT ERROR" not in r.stderr,r.stdout+r.stderr)
        output=json.loads(lines[0].split("=",1)[1]); output["godot"]=r.stdout.splitlines()[0]
        s=json.dumps(output,indent=2,ensure_ascii=False);print(s)
        if a.out:a.out.write_text(s+"\n")
        if r.returncode: raise SystemExit(r.returncode)
if __name__=="__main__": main()
