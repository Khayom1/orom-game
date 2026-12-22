#!/usr/bin/env python3
"""Acceptance check for one warm, on-device Unreal trace, not a simulator."""
from __future__ import annotations
import argparse, csv, json, math
from pathlib import Path

NATIVE = (2340, 1080)
TARGET_MS = 1000 / 30
MIN_DURATION_MS = 15 * 60 * 1000
REQUIRED_SCENES = {"panj_market", "panj_approach", "return_to_market"}

def quantile(samples, percentile):
    return sorted(samples)[math.ceil(percentile * len(samples)) - 1]

def read_frames(path, column):
    with path.open(encoding="utf-8-sig", newline="") as f:
        data = csv.reader(f)
        columns = next(data)
        col = columns.index(column)
        values = []
        # UE may append a metadata row, beginning [HasHeaderRow], [BuildVersion], etc.
        for row in data:
            if not row or not any(x.strip() for x in row):
                continue
            if row[0].startswith("[") and row[0].endswith("]"):
                break
            value = float(row[col])
            if not math.isfinite(value) or value <= 0:
                raise ValueError("Frame times must be finite positive milliseconds")
            values.append(value)
        if not values:
            raise ValueError("Capture has no frame samples")
        return values

def window_floors(frames):
    # Complete contiguous 5-second windows, plus the trailing partial window if >=1s.
    elapsed = 0.0
    count = 0
    out = []
    for ms in frames:
        elapsed += ms
        count += 1
        if elapsed >= 5000:
            out.append(count * 1000 / elapsed)
            count, elapsed = 0, 0.0
    if elapsed >= 1000:
        out.append(count * 1000 / elapsed)
    return out

def evaluate(data, frames):
    identity = data.get("model", "")
    native = list(NATIVE)
    errors = []
    def need(condition, reason):
        if not condition:
            errors.append(reason)
    need(data.get("source") == "physical_device" and identity.startswith("SM-A356"), "A physical Galaxy A35 capture is required")
    need(data.get("rhi") == "Vulkan" and data.get("shading_path") == "MobileForward", "Not the intended Android renderer")
    need(data.get("mode") == "single_high", "Not the intended single high-quality profile")
    need(data.get("screen_percentage") == 100 and data.get("dynamic_resolution") is False, "Render scale not locked at 100%")
    need(data.get("surface_px") == native and data.get("scene_min_px") == native and data.get("scene_max_px") == native,
         "Landscape surface and internal scene must remain 2340x1080")
    total_ms = sum(frames)
    need(total_ms >= MIN_DURATION_MS, "Need at least 15 minutes of continuous measured play, after warm-up")
    need(type(data.get("warmup_seconds")) in (int,float) and data["warmup_seconds"] >= 180,
         "Warm up for at least three minutes before capture")
    need(data.get("crashes") == 0, "A crash occurred or was not tracked")
    scenes = data.get("scenes")
    need(isinstance(scenes, list) and REQUIRED_SCENES.issubset(scenes), "The drive must cover the market, approach, and return")
    thermal = data.get("android_thermal_status")
    thermal_valid = (isinstance(thermal, list) and len(thermal) >= 15 and
                     all(type(x) is int and 0 <= x < 7 for x in thermal))
    need(thermal_valid and max(thermal) < 3, "Missing minute-by-minute Android thermal status, or status reached severe")
    p95 = quantile(frames, .95)
    p99 = quantile(frames, .99)
    average = len(frames) * 1000 / total_ms
    floors = window_floors(frames)
    need(p95 <= TARGET_MS, "95th-percentile frame exceeds the 30 FPS frame budget")
    need(p99 <= 50., "99th-percentile frame exceeds 50 ms")
    need(average > 30., "Mean FPS does not exceed 30")
    need(bool(floors) and min(floors) >= 30., "At least one warm five-second window is below 30 FPS")
    return {"accepted": not errors, "samples":len(frames),"seconds":round(total_ms/1000,2),
            "mean_fps":round(average,2),"p95_ms":round(p95,3),"p99_ms":round(p99,3),
            "slowest_window_fps":round(min(floors),2) if floors else None,"failures":errors}

def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("frame_csv",type=Path)
    cli.add_argument("evidence_json",type=Path)
    cli.add_argument("--column",default="FrameTime",help="Wall clock frame duration column, in milliseconds")
    a=cli.parse_args()
    try:
        frames=read_frames(a.frame_csv,a.column)
        data=json.loads(a.evidence_json.read_text(encoding="utf-8"))
        result=evaluate(data,frames)
    except (OSError,ValueError,IndexError,TypeError,StopIteration) as e:
        cli.exit(2,f"Unusable trace: {e}\n")
    print(json.dumps(result,indent=2))
    return 0 if result["accepted"] else 1

if __name__=="__main__":
    raise SystemExit(main())
