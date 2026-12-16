#!/usr/bin/env python3
"""Inventory precisely the sanitised public yard packet, never copying or reading old history."""
from hashlib import sha256
from pathlib import Path
import json
import sys

PUBLIC=Path(__file__).resolve().parent
ROOT=PUBLIC.parent
PRODUCERS=(
 "lanes/art/tools/build.py","lanes/art/tools/profiles.py","lanes/art/tools/mesh.py",
 "lanes/art/evidence/vehicle-art-manifest.json",
 "lanes/art_revision/build_revision.py","lanes/art_revision/arch_probe.gd","lanes/art_revision/vehicle-art-manifest.json",
 "lanes/chassis/chassis_catalog.gd","lanes/chassis/road_chassis_3d.gd",
 "lanes/condition/runtime/condition_math.gd","lanes/condition/runtime/exterior_cue.gd","lanes/condition/runtime/vehicle_condition.gd",
 "lanes/powertrain/powertrain.gd","lanes/powertrain/powertrain_input.gd","lanes/powertrain/powertrain_output.gd",
 "lanes/powertrain/powertrain_specs.json",
)
OWNED=(
 "README.md","freeze_public.py","stage_public.py","public-registry.json","public-runtime-manifest.json",
 "public-keyboard-final.json","public-native-final.json","public-wheels-final.json","public-omission-receipt.json",
 "src/driver_demo.gd","src/driver_demo.tscn","src/interaction_probe.gd","src/project.godot","src/seat_gate.gd",
 "src/stage_adapter.gd","src/stage_vehicle.gd","src/stage_visual.gd","src/profiles/trim_profiles.gd",
 "verification/asset_check.py","verification/asset_verify.py","verification/keyboard_check.py","verification/verify.py",
 "verification/evidence/aggregate-reference.json","verification/extra/demo_input_probe.gd",
 "verification/native/exercise.gd","verification/native/import_assets.gd","verification/native/lan_fixture.gd",
 "verification/native/lan_session.gd","verification/native/project.godot","verification/tests/test_public_scope.py",
)

def check(ok,label):
    if not ok:
        raise ValueError(label)

def item(n):
    p=ROOT/n
    check(p.is_file() and not p.is_symlink(),"missing ordinary public source "+n)
    raw=p.read_bytes()
    check(0<len(raw)<=250_000,"unbounded public packet file "+n)
    return {"path":n,"bytes":len(raw),"sha256":sha256(raw).hexdigest()}

def freeze():
    owned=[item("integration_public/"+n) for n in OWNED]
    deps=[item(n) for n in PRODUCERS]
    mount=item("integration_public/public-runtime-manifest.json")["sha256"]
    registry=json.loads((PUBLIC/"public-registry.json").read_bytes())
    check(set(registry)=={"schema","scope","stock_authority","instances"} and len(registry["instances"])==24,"strict public registry scope")
    exact_fields={"instance_id","model_key","trim_id","fictional_plate","paint","paint_rgb_hex","position_xz_m","yaw_rad","scope"}
    for i,x in enumerate(registry["instances"],1):
        check(set(x)==exact_fields and x["instance_id"]==f"lr127_detached_demo{i:02}" and
              x["fictional_plate"]==f"OROM-YARD-{i:03}" and x["position_xz_m"]==[((i-1)%8-3.5)*12,((i-1)//8)*25],
              "unexpected public registry field/identity/coordinates")
    native=json.loads((PUBLIC/"public-native-final.json").read_bytes())
    keys=json.loads((PUBLIC/"public-keyboard-final.json").read_bytes())
    wheels=json.loads((PUBLIC/"public-wheels-final.json").read_bytes())
    check(native["configuration"]["candidate_manifest_sha256"]==keys["candidate_manifest_sha256"]==wheels["candidate_manifest_sha256"]==mount,
          "final receipts must bind the same clean candidate")
    check(native["solo"]["distinct_body_handles"]==native["detached_interaction"]["actual_outside_door_capsule_seats"]==24 and
          native["detached_interaction"]["actual_chassis_depletion_torques_nm"]==[0,0,0,0] and
          keys["errors"]==[] and wheels["tested_wheel_poses"]==2880 and wheels["native"]["failures"]==[],
          "public evidence incomplete")
    for x in native["lan_fixture"]:
        check(x["client"]["native_live_physics_observations"]==24 and x["client"]["drive_controls_replicated"] is False,
              "public-scope mirror no external input")
    check(not any(x["path"].startswith(("lanes/fleet/","integration/","peer_","packaging/")) for x in owned+deps),
          "private provenance route not allowed in packet")
    return {"schema":"orom.lr127.public-source-packet/1","scope":"new_fictional_detached_yard_only",
        "public_runtime_manifest_sha256":mount,"source_owned":owned,"minimum_producer_sources":deps,
        "this_allowlist":"integration_public/public-source-allowlist.json",
        "copy_the_allowlist_itself_separately":True,"historic_rows_or_private_inputs":False}

if __name__=="__main__":
    try:
        data=freeze()
    except (OSError,ValueError,KeyError,TypeError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2) from e
    print(json.dumps(data,sort_keys=True,indent=2,allow_nan=False))
