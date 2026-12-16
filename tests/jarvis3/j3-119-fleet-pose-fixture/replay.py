"""Replay the toy fleet pose/phase fixture; requires the exact Linux Godot executable."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

SLUG = "j3-119-fleet-pose-fixture"
ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / "prototypes" / "jarvis3" / SLUG
FILES = ("project.godot", "fixture.gd")
VERSION = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PACKET = "3d5560bd35d69cac5e694b1737969a8b5aeeff1b"
PACKET_TREE = "7718553d004df73767261a4b99226e227a96c184"
PACKET_PREFIX = "docs/evidence/lr119-j2-transport-handoff/fleet-v3.2/"
REFERENCE_SHA256 = {
    "README.md":"9b2229e8ccac536b268ee4a94718c09ecdc3446404acd41ad0fe3da63a866449",
    "native-review.NON_RUNNABLE.json":"c8c3827c3968cef9d882249704be79e2c5c9a7c5eea5c9df4f88121f0d810508",
    "game/lr116_fleet_v3_2/dry_parking_observer.gd":"f69dd09206d1f2112406ad1b9952724eb8ed7c8d96538ec33e8b2c95ab84722c",
    "qa/physics-fragment.gd.txt":"c252d065105decd2a5e016e751aa975e0050f5406bf47b37b67088eae5e91717",
}
PREFIX = "J3_FLEET_POSE_RECEIPT "
EXPECTED_CASES = {
    "after_hidden_bit_restore_gate":"MATCH",
    "after_hidden_bit_restore_ray":True,
    "after_scene_restore":"MATCH",
    "after_server_restore":"MATCH",
    "after_world_restore":"MATCH",
    "baseline_gate":"MATCH",
    "baseline_nonzero_rotation":True,
    "baseline_toy_leaf_ray":True,
    "before_hidden_bit_gate":"MATCH",
    "before_hidden_bit_ray":True,
    "callback_scene_gate":"CALLBACK:SCENE_POSE",
    "callback_world_gate":"CALLBACK:WORLD",
    "decoy_is_real_same_space":True,
    "hidden_bit_gate_hold_demonstration":"MATCH",
    "hidden_bit_node_still_enabled":True,
    "hidden_bit_read_api_missing":True,
    "hidden_bit_toy_ray_missing":True,
    "late_engine_physics_flag":True,
    "late_node_gate":"PHASE",
    "late_same_frame_number":True,
    "other_world_actually_distinct":True,
    "pure_rotation_next_frame_gate":"APPLIED_POSE",
    "queued_free_node_gate":"CALLBACK:NODE_GONE",
    "queued_next_frame_gate":"APPLIED_POSE",
    "queued_same_callback_gate":"MATCH",
    "restored_callback_adverse_midpoint_observed":True,
    "restored_inside_callback_gate":"MATCH",
    "signal_before_node_marker":True,
    "signal_engine_physics_flag":True,
    "stale_frame_gate":"STALE_FRAME",
    "wrong_rid_gate":"RID",
    "wrong_shape_local_gate":"SHAPE_REG",
}
BASE_SAMPLE = {"position_error_m":0.0,"x_axis_error":0.0,"scene_error_m":0.0,
               "shape_local_matches":True,"rid_and_world_match":True}
SAMPLES = {
    "queued_same_callback_sample":BASE_SAMPLE,
    "queued_next_frame_sample":{**BASE_SAMPLE,"position_error_m":0.25},
    "pure_rotation_sample":{**BASE_SAMPLE,"x_axis_error":1.4142},
}
SCOPE = {
    "engine":"4.6.3-stable (official)","scope":"toy synthetic poses only","failures":[],
    "j2_phase_or_seat_attested":False,"pending_target_observable_from_applied_readback":False,
    "server_hidden_bit_read":False,"sim_ticks":25,"stock_authorized":False,
}


class Rejected(RuntimeError):
    """The engine output is not the intended bounded proof."""


def require(cond, why):
    if not cond:
        raise Rejected(why)


def formatted(obj):
    return json.dumps(obj,sort_keys=True,separators=(",",":"),allow_nan=False)


def sha(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def verify(record: dict) -> None:
    require(set(record)==set(SCOPE)|{"results"},"receipt fields")
    for k, expected in SCOPE.items():
        require(formatted(record[k])==formatted(expected),f"scope field {k}")
    results=record["results"]
    expected_cases={**EXPECTED_CASES,**SAMPLES}
    require(set(results)==set(expected_cases),"case fields")
    for case, expected in expected_cases.items():
        require(formatted(results[case])==formatted(expected),f"case {case}")


def inspect_packet(repo: Path) -> dict:
    auto = {"GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","GIT_CONFIG_NOSYSTEM":"1"}
    def get(*words):
        p=subprocess.run(["git","--git-dir",str(repo),*words],capture_output=True,env={**os.environ,**auto},timeout=15)
        require(p.returncode==0,f"local packet read failed: {p.stderr!r}")
        return p.stdout
    require(get("rev-parse",PACKET+"^{tree}").decode().strip()==PACKET_TREE,"wrong packet tree")
    for name,digest in REFERENCE_SHA256.items():
        data=get("show",PACKET+":"+PACKET_PREFIX+name)
        require(hashlib.sha256(data).hexdigest()==digest,f"wrong packet source {name}")
        if name=="native-review.NON_RUNNABLE.json":
            obj=json.loads(data)
            require(obj["native_authority_receipt_sha256"] is None and obj["approved_current_seat"] is None and
                obj["current_phase_attested"] is False and obj["allowed_real_actions"]==[] and not obj["mounted"],"authority hold")
    return {"commit":PACKET,"tree":PACKET_TREE,"sha256":REFERENCE_SHA256,"native_authority_granted":False}


def run_once(engine: Path) -> dict:
    with tempfile.TemporaryDirectory(prefix="orom-j3-fleet-toy-") as t:
        p=Path(t)
        for name in FILES:
            require((SRC/name).is_file() and not (SRC/name).is_symlink(),f"source file {name}")
            shutil.copyfile(SRC/name,p/name)
        env={**os.environ,"LC_ALL":"C","XDG_CACHE_HOME":str(p/"cache"),
            "XDG_DATA_HOME":str(p/"data"),"XDG_CONFIG_HOME":str(p/"config")}
        argv=[str(engine),"--headless","--fixed-fps","60","--path",str(p),"--script","res://fixture.gd"]
        proc=subprocess.run(argv,env=env,cwd=p,text=True,capture_output=True,timeout=15)
        require(proc.returncode==0 and not proc.stderr.strip() and VERSION in proc.stdout and
            not any(x in proc.stdout for x in ("ERROR:","WARNING:")),f"engine diagnostic: {proc.stderr or proc.stdout}")
        lines=[l.removeprefix(PREFIX) for l in proc.stdout.splitlines() if l.startswith(PREFIX)]
        require(len(lines)==1,"missing or multiple results")
        record=json.loads(lines[0])
        verify(record)
        return record


def capture(engine: Path, repo: Path|None) -> dict:
    require(engine.is_file() and sha(engine)==ENGINE_SHA256,"unexpected Godot executable")
    packet = inspect_packet(repo) if repo else None
    files={name:sha(SRC/name) for name in FILES}
    records=[run_once(engine) for _ in range(5)]
    require(len({formatted(record) for record in records})==1,"replay drift")
    require(files=={name:sha(SRC/name) for name in FILES},"fixture source changed")
    return {
        "schema":1,"engine_version":VERSION,"engine_sha256":ENGINE_SHA256,
        "fresh_headless_processes":len(records),"identical_quantized_records":True,
        "observation_controls":len(EXPECTED_CASES)+len(SAMPLES),"source_sha256":files,
        "replay_sha256":sha(Path(__file__)),"packet_reference_check":packet,"result":records[0],
        "limits":["Synthetic local scene only","No stock, fleet, integration, actual tyres, device, native authority, APK or CI"],
    }


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--packet-git",type=Path,help="optional read-only exact J2 detached Git object store")
    p.add_argument("--receipt",type=Path)
    args=p.parse_args()
    ev=capture(args.godot.resolve(),args.packet_git.resolve() if args.packet_git else None)
    if args.receipt:
        args.receipt.write_text(json.dumps(ev,indent=2,sort_keys=True,allow_nan=False)+"\n",encoding="utf-8")
    print(f'{ev["fresh_headless_processes"]} byte-identical quantized Godot replays; {ev["observation_controls"]} observations/controls each')
