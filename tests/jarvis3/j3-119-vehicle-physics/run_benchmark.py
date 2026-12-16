"""Replay 26 measurements and two negative controls in an isolated, exact Godot 4.6.3 project."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

SLUG = "j3-119-vehicle-physics"
BASELINE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
VERSION = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
REFERENCE_URL = "https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable"
PROTOTYPE = Path(__file__).resolve().parents[3] / "prototypes" / "jarvis3" / SLUG
FILES = ("project.godot", "vehicle_spec.gd", "vehicle_body.gd", "benchmark.gd")
BRAKES = (
    "dry_brake", "wet_brake", "gravel_brake", "sand_brake", "wet_sand",
    "uphill", "downhill", "worn_brakes", "worn_tires", "utility_brake",
    "no_abs", "wet_no_abs", "weak_engine", "repeat_brake",
)
OTHERS = (
    "parking", "unparked", "parking_wet", "parking_weak_grip", "cross_slope_park",
    "cross_slope_unpark", "reverse", "steer", "worn_steering", "collision",
    "suspension", "rough",
)
NEGATIVE = {
    "no_contact": "invalid startup: not settled on four loaded contacts",
    "no_drive": "invalid entry: did not acquire common speed on at least three loaded contacts",
}
CASES = BRAKES + OTHERS + tuple(NEGATIVE)
RUNS = 2


class Rejected(RuntimeError):
    """The physical fixture, reference executable, or declared comparison failed."""


def need(condition: bool, label: str) -> None:
    if not condition:
        raise Rejected(label)


def digest(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def digest_json(value: object) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()).hexdigest()


def same_record(a, b, field="receipt") -> None:
    if isinstance(a, dict):
        need(isinstance(b, dict) and a.keys() == b.keys(), f"repeat fields {field}")
        for key in a:
            same_record(a[key], b[key], key)
    elif isinstance(a, list):
        need(isinstance(b, list) and len(a) == len(b), f"repeat sequence {field}")
        for x, y in zip(a, b):
            same_record(x, y, field)
    elif type(a) is float:
        tol = 0.06 if field.endswith("_n") else 2.0 if "rpm" in field else 0.004
        need(isinstance(b, (int, float)) and math.isfinite(a) and math.isfinite(b) and abs(a-b) <= tol,
             f"repeat tolerance {field}: {a!r} vs {b!r}")
    else:
        need(a == b, f"repeat mismatch {field}: {a!r} vs {b!r}")


def verify_fixtures(rows: dict) -> None:
    need(set(rows) == set(CASES), "missing or foreign case")
    for case, capture in rows.items():
        r = capture["measurement"]
        need(r["fixture"] == case and r["schema"] == 1 and r["engine"] == "4.6.3-stable (official)" and
             r["sim_ticks_per_second"] == 60, f"identity {case}")
        need(r["friction_cap_violations"] == 0 and r["invalid_load"] is False, f"friction/load invariant {case}")
        if case in NEGATIVE:
            need(capture["exit_code"] == 2 and r["failure"] == NEGATIVE[case], f"negative fixture {case}")
            need(r["min_contact_count"] == -1 and "brake_distance_m" not in r, f"negative must not report a stop {case}")
        else:
            need(capture["exit_code"] == 0 and r["failure"] == "", f"positive fixture {case}")
            need(r["startup_contacts"] == 4 and len(r["startup_loads_n"]) == 4 and
                 min(r["startup_loads_n"]) > 100 and 0.25 < r["startup_height_m"] < 0.81, f"startup contacts {case}")
            need(1 <= r["min_contact_count"] <= r["avg_contact_count"] <= 4.0, f"measured contacts {case}")
            if case != "parking_weak_grip":
                need(abs(r["startup_speed_m_s"]) <= 0.18, f"startup motion {case}")
            expected_weight = r["mass_kg"]*9.81*math.cos(math.radians(r["slope_deg"]))*math.cos(math.radians(r["cross_slope_deg"]))
            need(abs(sum(r["startup_loads_n"])/expected_weight-1) < 0.06, f"static support weight {case}")
    rr = {k: v["measurement"] for k, v in rows.items()}
    for case in BRAKES:
        r = rr[case]
        need(11.8 <= r["brake_entry_speed_m_s"] <= 12.25 and 3 <= r["entry_contact_count"] <= 4, f"brake entry {case}")
        need(r["launch_ticks"] > 0 and r["top_launch_gear"] >= 2 and r["entry_engine_rpm"] > 1000, f"drivetrain engagement {case}")
        need(5 <= r["brake_distance_m"] <= 38 and 40 <= r["brake_ticks_to_threshold"] <= 420 and
             abs(r["finish_speed_m_s"]) < .16 and abs(r["finish_lateral_m"]) < .25, f"bounded true stop {case}")
        need(r["peak_brake_wheel_load_n"] > max(r["startup_loads_n"])*1.06, f"load transfer {case}")
    dry = rr["dry_brake"]["brake_distance_m"]
    wet = rr["wet_brake"]["brake_distance_m"]
    sand = rr["sand_brake"]["brake_distance_m"]
    need(rr["uphill"]["brake_distance_m"] < dry*.94 and rr["downhill"]["brake_distance_m"] > dry*1.12,
         "braking responds to grade in both directions")
    need(rr["downhill"]["launch_ticks"] < rr["dry_brake"]["launch_ticks"] < rr["uphill"]["launch_ticks"],
         "launch grade ordering")
    need(dry*1.15 < wet < sand*.88 and rr["wet_sand"]["brake_distance_m"] > sand*1.15,
         "material/wetness brake separation")
    need(dry*1.1 < rr["gravel_brake"]["brake_distance_m"] < sand,
         "gravel brake separation")
    need(rr["worn_brakes"]["brake_distance_m"] > dry*1.5 and rr["worn_tires"]["brake_distance_m"] > wet*1.02,
         "brake and tire condition effect")
    need(rr["wet_brake"]["abs_reductions"] >= 20 and rr["wet_no_abs"]["abs_reductions"] == 0 and
         rr["wet_no_abs"]["high_slip_samples"] > rr["wet_brake"]["high_slip_samples"] + 30 and
         rr["no_abs"]["abs_reductions"] == 0, "ABS slip comparison")
    need(rr["weak_engine"]["launch_ticks"] > rr["dry_brake"]["launch_ticks"]*1.5, "engine/transmission condition effect")
    for case in ("parking", "parking_wet", "cross_slope_park"):
        need(abs(rr[case]["finish_displacement_m"]) < .18 and abs(rr[case]["finish_lateral_m"]) < .18 and
             abs(rr[case]["finish_speed_m_s"]) < .06, f"stable parked {case}")
    for case in ("unparked", "parking_weak_grip"):
        need(rr[case]["finish_displacement_m"] > 3 and rr[case]["finish_speed_m_s"] > .8, f"genuine downhill roll {case}")
    need(abs(rr["cross_slope_unpark"]["finish_lateral_m"]) > .60, "unparked cross-slope motion")
    need(rr["utility_brake"]["vehicle"]=="small_utility" and rr["utility_brake"]["mass_kg"] < rr["dry_brake"]["mass_kg"]*.8,
         "distinct practical classes")
    need(rr["reverse"]["selected_gear"]==-1 and rr["reverse"]["finish_displacement_m"] < -6 and
         rr["reverse"]["finish_speed_m_s"] < -3, "reverse physical motion")
    need(abs(rr["steer"]["yaw_delta_deg"]) > 60 and abs(rr["steer"]["lateral_displacement_m"]) > 7 and
         abs(rr["worn_steering"]["yaw_delta_deg"]) < abs(rr["steer"]["yaw_delta_deg"])*.8, "steering and condition effect")
    need(rr["collision"]["hit_tick"] >= 30 and rr["collision"]["pre_impact_peak_speed_m_s"] > 7 and
         abs(rr["collision"]["impact_exit_speed_m_s"]) < .65 and 13 < rr["collision"]["finish_displacement_m"] < 18,
         "bounded rigid body collision")
    need(rr["rough"]["finish_displacement_m"] > 17 and rr["rough"]["min_contact_count"] < 4 and
         rr["rough"]["avg_contact_count"] > 3.0 and 0.1 < rr["rough"]["max_vertical_speed_m_s"] < 2,
         "rough strip contact transitions")
    need(sum(rr["suspension"]["startup_compression_m"]) > 1.21*sum(rr["dry_brake"]["startup_compression_m"]),
         "suspension condition effect")
    need(abs(rr["repeat_brake"]["first_stop_distance_m"]-rr["repeat_brake"]["brake_distance_m"]) < .12 and
         abs(rr["repeat_brake"]["first_entry_speed_m_s"]-rr["repeat_brake"]["brake_entry_speed_m_s"]) < .03,
         "two consecutive physical stop cycles")
    need(rr["no_contact"]["startup_contacts"] == 0 and rr["no_drive"]["startup_contacts"] == 4 and
         rr["no_drive"]["brake_entry_speed_m_s"] < .03 and rr["no_drive"]["condition_factors"]["engine"] == 0.0,
         "negative fixture cause exact")


def run_case(engine: Path, work: Path, case: str, repetition: int):
    path = work / f"{case}-{repetition}"
    data = path / "xdg"
    data.mkdir(parents=True)
    for source in FILES:
        shutil.copyfile(PROTOTYPE / source, path / source)
    env = {
        **os.environ,
        "LC_ALL":"C",
        "XDG_CACHE_HOME":str(data/"cache"),
        "XDG_DATA_HOME":str(data/"data"),
        "XDG_CONFIG_HOME":str(data/"config"),
    }
    cmd = [
        str(engine), "--headless", "--fixed-fps", "60", "--path", str(path),
        "--script", "res://benchmark.gd", "--", case,
    ]
    proc = subprocess.run(cmd, env=env, cwd=path, capture_output=True, text=True, timeout=30, check=False)
    declarations = [line.removeprefix("J3_VEHICLE_RECEIPT ") for line in proc.stdout.splitlines()
                    if line.startswith("J3_VEHICLE_RECEIPT ")]
    need(not proc.stderr.strip() and len(declarations)==1 and VERSION in proc.stdout and
         not any(s in proc.stdout for s in ("ERROR:","WARNING:")), f"unexpected engine output {case}: {proc.stderr or proc.stdout}")
    return {"exit_code":proc.returncode,"measurement":json.loads(declarations[0])}


def capture(engine: Path, jobs: int) -> dict:
    need(engine.is_file() and digest(engine)==ENGINE_SHA256, "expected verified official Godot 4.6.3 Linux x86-64 binary")
    for p in map(PROTOTYPE.__truediv__, FILES):
        need(p.is_file() and not p.is_symlink(), f"expected ordinary source file: {p.name}")
    tasks = [(case,j) for j in range(RUNS) for case in CASES]
    expected_inputs = {f:digest(PROTOTYPE/f) for f in FILES}
    with tempfile.TemporaryDirectory(prefix="orom-j3-vehicle-") as temp:
        home = Path(temp)
        with ThreadPoolExecutor(max_workers=jobs) as workers:
            outputs = list(workers.map(lambda pair:run_case(engine,home,*pair),tasks))
    by_run=[{case:outputs[j*len(CASES)+i] for i, case in enumerate(CASES)} for j in range(RUNS)]
    verify_fixtures(by_run[0])
    verify_fixtures(by_run[1])
    for case in CASES:
        try:
            same_record(by_run[0][case],by_run[1][case])
        except Rejected as err:
            raise Rejected(f"{case}: {err}") from err
    need(expected_inputs == {f:digest(PROTOTYPE/f) for f in FILES}, "source changed during replay")
    return {
        "schema":1, "baseline":BASELINE, "engine_version":VERSION, "engine_sha256":ENGINE_SHA256,
        "engine_source":REFERENCE_URL, "scenario_count":len(CASES)-len(NEGATIVE), "negative_count":len(NEGATIVE),
        "fresh_process_repetitions":RUNS, "comparison":"Exact counts, statuses and discrete settings; numerical tolerance 0.004, loads 0.06 N, RPM 2",
        "source_sha256":expected_inputs, "runner_sha256":digest(Path(__file__)),
        "results":by_run[0], "repeat_result_sha256":digest_json(by_run[1]),
        "limits":"Standalone Linux GodotPhysics3D 60 Hz headless; not stock, APK, real vehicle, performance or device evidence",
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--receipt", type=Path)
    parser.add_argument("--jobs", type=int, choices=(1,2,3), default=2)
    args = parser.parse_args()
    receipt = capture(args.godot.resolve(),args.jobs)
    if args.receipt is not None:
        args.receipt.write_text(json.dumps(receipt,allow_nan=False,indent=2,sort_keys=True)+"\n",encoding="utf-8")
    print(f'{receipt["scenario_count"]} measured scenarios and {receipt["negative_count"]} negative controls x {RUNS} fresh process repetitions passed.')
