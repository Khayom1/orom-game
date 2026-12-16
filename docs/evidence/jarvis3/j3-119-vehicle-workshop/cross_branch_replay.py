"""Run with paths to the exact sibling condition.py and workshop.py files."""
import importlib.util
import json
import sys
from pathlib import Path


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def expect(ok, why):
    if not ok:
        raise ValueError(why)


c, w = module("condition_v1", Path(sys.argv[1])), module("workshop_v1", Path(sys.argv[2]))
a = c.new_state("lr119:demo-001", "farm_pickup")
a["extensions_probe"] = {"opaque": ["preserve", 27]}
neutral = c.advance(a, dict(sample_id=1, duration_s=900, distance_m=9000,
                             powered_distance_m=9000, engine_on_s=900))
s = c.load_state(c.dump_state(neutral["state"]))
expect(neutral["fuel_burned_ml"] > 0 and s["odometer_m"] == 9000, "neutral journey did not consume fuel and distance")
crash = c.advance(s, dict(sample_id=2, duration_s=1,
                         impact_delta_v_mm_s=14000, impact_zone="front"))["state"]
expect(c.inspect_state(crash)["drive_permission"] == "tow_only", "major impact should need recovery")
towed = c.advance(crash, dict(sample_id=3, duration_s=120, distance_m=900, towed=True))["state"]
shop = dict(schema_version=1,workshop_id="LAB-BAY",revision=5,open=True,staffed=True,
            stock={"panel_kit":1,"panel_fasteners":1,"coolant":1,"cooling_repair_kit":1})
diagnostic = w.diagnose(towed, shop)
expect(diagnostic["vehicle_id"] == "lr119:demo-001", "vehicle identity changed")
q = w.quote_service(towed, shop, ["repair_body"], 200)
work = w.start_service(towed, shop, q, 201)
try:
    w.complete_service(towed, shop, work, work["ready_minute"] - 1)
except w.WorkshopError as err:
    expect(err.code == "WORK_NOT_READY", "wrong early-service decision")
else:
    raise ValueError("early workshop finish accepted")
done = w.complete_service(towed, shop, work, work["ready_minute"])
fixed = c.load_state(c.dump_state(done["vehicle"]))
expect(fixed["components"]["body"] > towed["components"]["body"], "body must improve")
expect(all(fixed["components"][k] == val for k, val in towed["components"].items() if k != "body"), "unrelated components changed")
expect(all(fixed[k] == val for k, val in towed.items() if k != "components"), "portable metadata/fuel/accumulators changed")
expect(done["workshop"]["stock"]["panel_kit"] == 0 and done["workshop"]["stock"]["coolant"] == 1, "wrong inventory change")
try:
    w.complete_service(fixed, done["workshop"], work, work["ready_minute"])
except w.WorkshopError:
    pass
else:
    raise ValueError("replayed repair consumed a second part")
expect(s["fuel_ml"] == fixed["fuel_ml"], "tow and service must not burn fuel")
factors = c.physics_factors(fixed)
expect(set(factors) == {"tires","brakes","suspension","steering","engine","transmission"} and
       all(0 <= v <= 1 for v in factors.values()), "invalid normalized force adapter")
print(json.dumps({"vehicle_id": fixed["vehicle_id"], "body_pre": towed["components"]["body"],
      "body_post": fixed["components"]["body"], "fuel_unchanged_during_tow_and_service":
      s["fuel_ml"] == fixed["fuel_ml"], "distance_m": fixed["odometer_m"],
      "workshop_revision": done["workshop"]["revision"], "physics_factors": factors,
      "scope": "synthetic lifecycle across two source modules; not real save, runtime towing or gameplay"},
     sort_keys=True,indent=2))
