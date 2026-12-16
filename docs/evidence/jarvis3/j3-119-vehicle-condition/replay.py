"""Rebuild the machine-readable source-only LR-119 condition receipt."""
import hashlib
import json
import sys
from pathlib import Path

SCOPE = "j3-119-vehicle-condition"
ROOT = Path(__file__).resolve().parents[4]
MODULE_DIR = ROOT / "prototypes" / "jarvis3" / SCOPE
sys.path.insert(0, str(MODULE_DIR))
import vehicle_condition as condition


def verify(on, reason):
    if not on:
        raise ValueError(reason)


def snapshot(record, step=None):
    result = dict(odo_m=record["odometer_m"], fuel_ml=record["fuel_ml"],
                  condition_bp=record["components"],
                  projection=condition.inspect_state(record),
                  factors=condition.physics_factors(record))
    if step is not None:
        result.update(rolling_friction_and_exposure_loss_bp=step["wear_loss"],
                      impact_loss_bp=step["impact_loss"], fuel_burned_ml=step["fuel_burned_ml"])
    return result


def run():
    level = dict(sample_id=1, duration_s=1800, distance_m=25_000, powered_distance_m=25_000,
                 engine_on_s=1800, load_bp=3500)
    s = condition.new_state("prototype:pickup", "farm_pickup")
    normal = condition.advance(s, level)
    harsh = condition.advance(s, {**level, "load_bp": 15_000, "roughness_bp": 9000,
                                  "coolant_deci_c": 1370, "hard_brake_m": 14_000,
                                  "overrev_s": 700, "starts": 8})
    verify(normal["state"]["odometer_m"] == harsh["state"]["odometer_m"] == 25_000, "unmatched trip")
    verify(harsh["fuel_burned_ml"] > normal["fuel_burned_ml"], "stress fuel comparison")
    verify(all(harsh["wear_loss"][k] > normal["wear_loss"][k] for k in
               ("tires", "brakes", "suspension", "steering", "engine", "cooling", "transmission")), "stress wear comparison")

    crash = condition.advance(harsh["state"], dict(sample_id=2, duration_s=1,
                                                   impact_delta_v_mm_s=12_000, impact_zone="front"))
    post = crash["state"]
    verify(crash["severe_impact"] and crash["projection"]["drive_permission"] == "tow_only", "crash gate")
    persisted = condition.load_state(condition.dump_state(post))
    verify(persisted == post, "lossy reload")
    verify(condition.dump_state(persisted) == condition.dump_state(post), "non-canonical reload")
    rejected = False
    try:
        condition.advance(persisted, {**level, "sample_id": 3})
    except condition.ConditionError as exc:
        rejected = "requires tow" in str(exc)
    verify(rejected, "unsafe powered telemetry accepted")
    tour_tow = condition.advance(persisted, dict(sample_id=3, duration_s=120, distance_m=900, towed=True))
    towed = tour_tow["state"]
    verify(towed["fuel_ml"] == post["fuel_ml"] and tour_tow["fuel_burned_ml"] == 0, "towing fuel leak")
    # Models a compatible detached workshop handoff: change only exact relevant
    # components, not the separate branch's actual workflow, authority or cost.
    repaired_fixture = condition.validate_state({**towed,
                "components": {**towed["components"], "body": 8500, "cooling": 8000}})
    verify(repaired_fixture["odometer_m"] == 25_900 and repaired_fixture["fuel_ml"] == post["fuel_ml"], "repair changed detached data")
    verify(condition.inspect_state(repaired_fixture)["drive_permission"] == "drive", "targeted repair insufficient in fixture")

    h = condition.new_state("prototype:ordinary")
    refill_stops = 0
    for i in range(1, 101):
        h = condition.advance(h, {**level, "sample_id": i, "duration_s": 600, "engine_on_s": 600,
                                  "distance_m": 10_000, "powered_distance_m": 10_000})["state"]
        if h["fuel_ml"] <= 5000:
            h = condition.refuel(h, h["tank_ml"]-h["fuel_ml"])
            refill_stops += 1
    verify(h["odometer_m"] == 1_000_000 and h["components"]["tires"] == 9840 and h["components"]["body"] == 10_000,
           "1,000 km ordinary regression")
    return {
        "scope": SCOPE,
        "evidence_kind": "synthetic detached Python source lifecycle; not stock/native/A35",
        "sha256": {relative: hashlib.sha256((ROOT / relative).read_bytes()).hexdigest() for relative in [
            f"prototypes/jarvis3/{SCOPE}/vehicle_condition.py",
            f"tests/jarvis3/{SCOPE}/test_vehicle_condition.py",
        ]},
        "normal_25km": snapshot(normal["state"], normal),
        "stress_25km": snapshot(harsh["state"], harsh),
        "stop_after_crash": snapshot(persisted, crash),
        "recovered_900m": snapshot(towed, tour_tow),
        "compatible_repair_fixture": snapshot(repaired_fixture),
        "ordinary_1000km": {"refuel_stop_count": refill_stops, **snapshot(h)},
    }


if __name__ == "__main__":
    print(json.dumps(run(), ensure_ascii=False, sort_keys=True, indent=2))
