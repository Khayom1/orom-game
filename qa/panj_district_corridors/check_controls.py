#!/usr/bin/env python3
"""Run representative negative controls without changing the plan or native project."""
import argparse, copy, json, subprocess, sys, tempfile
from pathlib import Path

src=Path(__file__).resolve().parent
ap=argparse.ArgumentParser()
ap.add_argument("--game",required=True); ap.add_argument("--godot",required=True)
ap.add_argument("--survey",required=True); ap.add_argument("--out",type=Path)
a=ap.parse_args()
original=json.loads((src/"corridors.json").read_text())
checks=[]
def run(test,mutate,message):
    p=copy.deepcopy(original)
    mutate(p)
    with tempfile.TemporaryDirectory() as t:
        f=Path(t)/"control.json"; f.write_text(json.dumps(p))
        v=subprocess.run([sys.executable,str(src/"validate.py"),"--game",a.game,"--godot",a.godot,"--survey",a.survey,"--plan",str(f)],check=False,capture_output=True,text=True)
        if v.returncode == 0 or message not in v.stderr:
            raise AssertionError(f"{test}: {v.stdout}\n{v.stderr}")
    checks.append({"control":test,"result":"rejected","reason":message})

run("invent_world_gate",lambda p:p["future_gate_world_xyz"].update(yozgand=[1,2,3]),"cannot assign a village or gate yet")
run("prematurely_assign_village_to_arm",lambda p:p["village_to_arm"].update(debland="toward_decreasing_z"),"cannot assign a village or gate yet")
run("claim_unmeasured_future_terrain",lambda p:p["corridors"][0].update(tail_world_points=[[0,0],[1,1]]),"invented or unmarked terrain beyond limit")
run("skip_water_blocker",lambda p:p["corridors"][0]["unmeasured_tail_blockers"].remove("water_and_drainage"),"invented or unmarked terrain beyond limit")
run("wrong_tail_direction",lambda p:p["corridors"][0].update(tail_direction_after_current_boundary_xz=[0,1]),"wrong tail side")
run("one_sided_roads",lambda p:p.update(corridors=p["corridors"][1:]),"not opposite arms")
run("uncertain_footprint",lambda p:p["whole_village_reservations"]["yozgand"].update(expected_lots=19),"not a whole village")
run("omit_debland_school_placeholder",lambda p:p["whole_village_reservations"]["debland"].pop("planning_school_lot_wh_m"),"loss of a requested village or school placeholder")
run("overstate_approved_status",lambda p:p.update(status="approved_runtime"),"invalid planning status")
s=json.dumps({"status":"PASS","negative_controls":checks},indent=2)
print(s)
if a.out:a.out.write_text(s+"\n")
