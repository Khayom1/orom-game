#!/usr/bin/env python3
"""Check that omissions/local incorrect engineering are detected by native Godot."""
import argparse, concurrent.futures, json, subprocess, sys
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument("--game",required=True);p.add_argument("--godot",required=True)
p.add_argument("--corridor-report",required=True);p.add_argument("--out",type=Path)
a=p.parse_args()
here=Path(__file__).resolve().parent
controls={"omit_road_cell":("road_stream","support_missing"),
          "omit_pad_cell":("pad_grid_or_house_gate","support_missing"),
          "lower_road_budget":("3km","wrong_path_length")}
def run(name):
    r=subprocess.run([sys.executable,str(here/"run.py"),"--game",a.game,"--godot",a.godot,
      "--corridor-report",a.corridor_report,"--negative",name],capture_output=True,text=True,timeout=105)
    if r.returncode!=3:raise RuntimeError(r.stdout+r.stderr)
    data=json.loads(r.stdout)
    obs={(d["label"],d["reason"]) for d in data["errors"]}
    if controls[name] not in obs:raise ValueError(f"{name}: wrong failure {obs}")
    return {"case":name,"detected":True,"expected_failure":list(controls[name]),"first_failures":data["errors"][:3]}
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as executor:
    results=list(executor.map(run,controls))
out=json.dumps({"status":"PASS_ALL_THREE_NEGATIVE_CONTROLS","controls":results},indent=2)
print(out)
if a.out:a.out.write_text(out+"\n")
