#!/usr/bin/env python3
"""Compare two captured OROM rough-lane runs without overriding either verdict.

Usage: python3 tests/test_vehicle_rough_pair.py BEFORE.json AFTER.json
Exit 1 means either an unmatched comparison or no expected improvement in
the scoped measurements. Exit 0 only certifies the matched observations,
even if both independent native fixture verdicts remain false.
"""
import json
import math
import sys
from pathlib import Path

VEHICLES = {"SUV", "pickup", "loaded pickup"}
TREATMENT = {"game/vehicle.gd", "game/rural_pickup.gd"}


def compare(before, after):
    if before["engine"] != after["engine"] or before["tick_rate_hz"] != after["tick_rate_hz"] or after["tick_rate_hz"] != 60:
        raise ValueError("different engine or tick-rate")
    base_sources, current_sources = before["source_sha256"], after["source_sha256"]
    if set(base_sources) != set(current_sources) or {
        name for name, sha in base_sources.items() if current_sources[name] != sha
    } != TREATMENT:
        raise ValueError("sources differ beyond the two suspension treatments")
    labels = [row["test"] for row in before["checks"]]
    if labels != [row["test"] for row in after["checks"]] or len(labels) != 16:
        raise ValueError("native acceptance criteria differ")
    if set(before["scenarios"]) != VEHICLES or set(after["scenarios"]) != VEHICLES:
        raise ValueError("scenario inventory differs")

    result = {}
    for vehicle in sorted(VEHICLES):
        old_flat, old = (before["scenarios"][vehicle][case] for case in ("flat", "rough"))
        new_flat, new = (after["scenarios"][vehicle][case] for case in ("flat", "rough"))
        if not all(row["boarded"] and row["authority"] and row["complete"]
                   and row["settled_contacts"] == 4 for row in (old_flat, old, new_flat, new)):
            raise ValueError(f"{vehicle}: not a complete seated driving comparison")
        if any(row["mass_kg"] != old["mass_kg"] for row in (old_flat, new_flat, new)):
            raise ValueError(f"{vehicle}: different payload or chassis mass")
        speeds = [row["entry_speed_mps"] for row in (old_flat, old, new_flat, new)]
        if not all(map(math.isfinite, speeds)) or max(speeds) - min(speeds) > 0.01:
            raise ValueError(f"{vehicle}: treatment and control approach speeds do not match")
        peak_stroke = [row["front_climb_peak_compression_m"] for row in (old, new)]
        initial_heave = [row["initial_climb_peak_up_mps"] for row in (old, new)]
        flat_braking = [row["braking_displacement_m"] for row in (old_flat, new_flat)]
        if not all(map(math.isfinite, peak_stroke + initial_heave + flat_braking)):
            raise ValueError(f"{vehicle}: nonfinite measured value")
        if not (0 < peak_stroke[1] < peak_stroke[0] - 0.05 and initial_heave[1] > initial_heave[0] + 0.10):
            raise ValueError(f"{vehicle}: no materially earlier heave / lower peak compression")
        if new["min_contacts"] < old["min_contacts"] or abs(flat_braking[1] - flat_braking[0]) > 0.02:
            raise ValueError(f"{vehicle}: contact or flat braking regressed")
        result[vehicle] = {
            "approach_mps_flat_before_rough_before_flat_after_rough_after": speeds,
            "rough_peak_front_compression_m": peak_stroke,
            "rough_initial_heave_mps": initial_heave,
            "rough_min_contact_rays": [old["min_contacts"], new["min_contacts"]],
            "rough_min_upright": [old["min_upright"], new["min_upright"]],
            "flat_braking_distance_m": flat_braking,
        }

    return {
        "matched_observations_only": result,
        "before_native_gate_passed": before["passed"],
        "after_native_gate_passed": after["passed"],
        "before_native_failures": [row["test"] for row in before["checks"] if not row["passed"]],
        "after_native_failures": [row["test"] for row in after["checks"] if not row["passed"]],
    }


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    a, b = (json.loads(Path(name).read_text()) for name in sys.argv[1:])
    print(json.dumps(compare(a, b), indent=2, allow_nan=False))
