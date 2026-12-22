#!/usr/bin/env python3
"""Check local QA receipts; headless results cannot be mistaken for rendered data."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent

def validate(r, expected, spec_hash):
    errors = []
    def check(ok, label):
        if not ok:
            errors.append(label)
    check(r.get("schema") == "orom.private_visit_perf.v1", "wrong schema")
    check(r.get("passed") is True and r.get("issues") == [], "runtime checks failed")
    check(r.get("physical_handset_verified") is False and r.get("gpu_time_measured") is False, "unverified device/GPU claim")
    check(r.get("manifest_sha256") == spec_hash, "checkpoint manifest changed")
    hashes = r.get("source_sha256", {})
    check(len(hashes) >= 8 and all(re.fullmatch(r"[0-9a-f]{64}", v) for v in hashes.values()), "missing SHA-256 source stamps")
    headless = r.get("mode") == "numeric_headless"
    check(r.get("mode") in ("numeric_headless","software_render","android_runtime_unverified_device","desktop_runtime_unverified_device"), "invalid evidence category")
    check((r.get("renderer") is None and r.get("adapter") is None) if headless else bool(r.get("renderer")), "invalid rendering identity")
    if r.get("mode") == "android_runtime_unverified_device":
        check(r.get("platform") == "Android" and r.get("hash_kind") == "qa_staging_source_receipt", "Android build lacks stage provenance")
    count = r.get("expected_samples_per_checkpoint")
    check(count == (0 if headless else expected["timed_intervals"]), "unexpected frame count")
    rows = r.get("checkpoints", [])
    check([x.get("id") for x in rows] == [x["id"] for x in expected["checkpoints"]], "wrong named checkpoint sequence")
    lifecycle = r.get("lifecycle", {})
    check(lifecycle.get("main_disabled_during_visit") is True and lifecycle.get("restored_original_world") is True, "real visit entry/return not proven")
    check(lifecycle.get("main_initial_save_count") == lifecycle.get("main_final_save_count"), "save changed")
    check(abs(lifecycle.get("route_length_m", 0) - 7201.34) < 5, "wrong regional route")
    for row in rows:
        label = row.get("id", "?")
        for frame in ("camera_before","camera_after"):
            s = row.get(frame, {})
            check(all(s.get(k) is True for k in ("grounded","stock_view_active","third_person")), f"{label}: invalid camera")
            for k in ("position_m","forward","up","feet_m"):
                v = s.get(k, [])
                check(len(v) == 3 and all(isinstance(y,(int,float)) and math.isfinite(y) for y in v), f"{label}: invalid camera vector")
        check(0 <= row.get("camera_drift_m", 1) < .055 and row.get("camera_forward_dot", 0) > .999, f"{label}: unstable camera")
        sc = row.get("scene", {})
        check(sc.get("panj_gates") == (6 if label == "panj-arrival-plaza" else 0), f"{label}: wrong staged gates")
        check(sc.get("resident_nodes_by_type", {}).get("MeshInstance3D",0) > 0, f"{label}: unloaded scene")
        render = row.get("render")
        if headless:
            check(render is None, f"{label}: no renderer, but counters or timings reported")
            continue
        check(isinstance(render, dict) and render.get("not_gpu_or_display_present_timing") is True and
              render.get("warm_frames") == expected["warm_draws"], f"{label}: missing timing provenance")
        for k in ("frame_post_draw_wall_interval_ms","viewport_visible_draw_calls","viewport_visible_primitives","viewport_visible_objects"):
            s = (render or {}).get(k, {})
            q = [s.get(t,-1) for t in ("min","p50","p95","max")]
            check(s.get("n") == count and all(isinstance(a,(int,float)) and math.isfinite(a) and a>0 for a in q) and
                  q==sorted(q), f"{label}: invalid {k} statistics")
    return errors

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("receipt",type=Path)
    x=p.parse_args()
    raw=(HERE/"checkpoints.json").read_bytes()
    data=json.loads(x.receipt.read_text())
    failures=validate(data,json.loads(raw),hashlib.sha256(raw).hexdigest())
    for f in failures: print("FAIL",f,file=sys.stderr)
    if not failures:
        print(f"PASS {data['mode']}: {len(data['checkpoints'])} actual district camera checkpoints; handset unverified")
    raise SystemExit(bool(failures))

if __name__=="__main__":main()
