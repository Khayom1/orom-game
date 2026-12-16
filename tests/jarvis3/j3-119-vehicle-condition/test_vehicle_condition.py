import json
import os
import random
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SLUG = "j3-119-vehicle-condition"
ROOT = Path(__file__).resolve().parents[3]
MODULE_DIR = ROOT / "prototypes" / "jarvis3" / SLUG
sys.path.insert(0, str(MODULE_DIR))
import vehicle_condition as vc


def normal(i, distance=10_000, elapsed=600, **updates):
    sample = dict(sample_id=i, duration_s=elapsed, distance_m=distance,
                  powered_distance_m=distance, engine_on_s=elapsed, load_bp=3500)
    return {**sample, **updates}


class VehicleConditionTests(unittest.TestCase):
    def test_exact_minimal_identity_and_extensions_round_trip(self):
        minimal = dict(schema_version=1, vehicle_id="orom.v2-test:17",
                       components=dict.fromkeys(vc.COMPONENTS, 9888),
                       example_extension={"meta": ["Сарбанди", 4, True, None]})
        normalized = vc.validate_state(minimal)
        wire = vc.dump_state(normalized)
        self.assertEqual(vc.dump_state(vc.load_state(wire.encode("utf-8"))), wire)
        self.assertEqual(vc.load_state(wire)["example_extension"], minimal["example_extension"])
        self.assertEqual(normalized["vehicle_id"], minimal["vehicle_id"])
        self.assertEqual(normalized["fuel_ml"], 45_000)
        self.assertEqual(normalized["odometer_m"], 0)
        normalized["example_extension"]["meta"][0] = "detached"
        self.assertEqual(minimal["example_extension"]["meta"][0], "Сарбанди")

    def test_portable_input_rejects_duplicate_and_nonfinite_json(self):
        for bad in (b'{"a": 0, "a": 1}', b'{"a": {"b": 0, "b": 1}}', b'{"a": NaN}',
                    b'{"a": 1.0}', b'[]', b'{"a": 999999999999999999}', b'{"a":"\xff"}',
                    b'[' * 1500 + b']' * 1500):
            with self.subTest(bad=bad[:40]), self.assertRaises(vc.ConditionError):
                vc.load_state(bad)

    def test_strict_contract_unknown_components_rejected(self):
        for key, value in (("schema_version", True), ("schema_version", 2), ("fuel_ml", 45_001),
                           ("odometer_m", -1), ("vehicle_id", "outside/unsafe"), ("tank_ml", 0),
                           ("profile", "unknown"), ("last_sample_id", True)):
            with self.subTest(key=key, value=value), self.assertRaises(vc.ConditionError):
                vc.validate_state({**vc.new_state("id"), key: value})
        for bad in (dict.fromkeys(vc.COMPONENTS[:-1], 10_000),
                    {**dict.fromkeys(vc.COMPONENTS, 10_000), "filter": 2},
                    {**dict.fromkeys(vc.COMPONENTS, 10_000), "steering": True},
                    {**dict.fromkeys(vc.COMPONENTS, 10_000), "tires": 10_001}):
            with self.subTest(bad=bad), self.assertRaises(vc.ConditionError):
                vc.validate_state({**vc.new_state("id"), "components": bad})

    def test_normal_trip_and_no_punitive_parked_timer(self):
        s = vc.new_state("trip")
        f = vc.advance(s, normal(1))
        self.assertEqual(f["state"]["odometer_m"], 10_000)
        self.assertEqual(f["fuel_burned_ml"], 813)
        self.assertLessEqual(max(f["wear_loss"].values()), 2)
        self.assertEqual(f["state"]["components"]["body"], 10_000)
        after = vc.advance(f["state"], {"sample_id": 2, "duration_s": 3600, "coolant_deci_c": 1600})
        self.assertEqual(after["state"]["components"], f["state"]["components"])
        self.assertEqual(after["state"]["fuel_ml"], f["state"]["fuel_ml"])
        self.assertEqual(after["state"]["wear_remainder"], f["state"]["wear_remainder"])
        self.assertEqual(after["state"]["odometer_m"], f["state"]["odometer_m"])
        self.assertFalse(after["coolant_hot"])
        self.assertEqual(vc.new_state("trip"), s)  # no mutation on success

    def test_different_fictional_profiles_and_measured_idle_fuel(self):
        values = {}
        for profile in vc.PROFILES:
            h = vc.new_state(profile, profile)
            idle = vc.advance(h, {"sample_id": 1, "duration_s": 3600, "engine_on_s": 3600, "idle_s": 3600})
            self.assertEqual(idle["fuel_burned_ml"], vc.PROFILES[profile].idle_ml_hour)
            self.assertEqual(idle["state"]["components"], h["components"])
            values[profile] = vc.advance(h, normal(1))["fuel_burned_ml"]
        self.assertLess(values["rural_hatch"], values["farm_pickup"])
        self.assertLess(values["farm_pickup"], values["district_minibus"])

    def test_constant_telemetry_split_with_save_resume_is_exact(self):
        start = vc.new_state("deterministic", "farm_pickup")
        one = vc.advance(start, normal(1, 12_000, 1200, roughness_bp=7233, load_bp=10_111,
                                      coolant_deci_c=1133, hard_brake_m=600, overrev_s=24,
                                      idle_s=120, starts=2))["state"]
        split = start
        for i in range(1, 13):
            sample = normal(i, 1000, 100, roughness_bp=7233, load_bp=10_111, coolant_deci_c=1133,
                            hard_brake_m=50, overrev_s=2, idle_s=10, starts=1 if i <= 2 else 0)
            split = vc.load_state(vc.dump_state(vc.advance(split, sample)["state"]))
        one["last_sample_id"] = split["last_sample_id"]
        self.assertEqual(vc.dump_state(one), vc.dump_state(split))

    def test_short_sampling_does_not_lose_subpoint_wear(self):
        s = vc.new_state("fractions")
        full = vc.advance(s, normal(1, 10_000, 1000))["state"]
        small = s
        for i in range(1, 201):
            small = vc.advance(small, normal(i, 50, 5))["state"]
        full["last_sample_id"] = 200
        self.assertEqual(full, small)
        self.assertLess(small["components"]["tires"], 10_000)
        self.assertEqual(small["fuel_ml"], 44_187)

    def test_load_roughness_repeated_braking_overrev_and_heat_are_not_time_penalties(self):
        s = vc.new_state("abuse", "farm_pickup")
        standard = vc.advance(s, normal(1, 25_000, 1800))
        harsh = vc.advance(s, normal(1, 25_000, 1800, load_bp=15_000, roughness_bp=9000,
                                     coolant_deci_c=1370, hard_brake_m=14_000, overrev_s=700, starts=8))
        self.assertTrue(harsh["coolant_hot"])
        for k in ("tires", "brakes", "suspension", "steering", "engine", "cooling", "transmission"):
            with self.subTest(k=k):
                self.assertGreater(harsh["wear_loss"][k], standard["wear_loss"][k])
        self.assertGreater(harsh["fuel_burned_ml"], standard["fuel_burned_ml"])
        self.assertEqual(harsh["state"]["odometer_m"], standard["state"]["odometer_m"])
        self.assertEqual(harsh["impact_loss"], dict.fromkeys(vc.COMPONENTS, 0))
        self.assertFalse(harsh["severe_impact"])
        self.assertEqual(harsh["projection"]["drive_permission"], "drive")
        self.assertGreater(harsh["projection"]["handling_bp"]["rolling_noise_added"], 0)

    def test_long_distance_wear_stays_gradual(self):
        s = vc.new_state("ordinary")
        for i in range(1, 101):
            s = vc.advance(s, normal(i, 10_000, 600))["state"]
            if s["fuel_ml"] <= 5000:
                s = vc.refuel(s, s["tank_ml"]-s["fuel_ml"])
        self.assertEqual(s["odometer_m"], 1_000_000)
        self.assertEqual(s["components"]["tires"], 9840)
        self.assertEqual(s["components"]["brakes"], 9905)
        self.assertGreater(s["components"]["engine"], 9950)
        self.assertEqual(s["components"]["body"], 10_000)
        self.assertEqual(vc.inspect_state(s)["drive_permission"], "drive")

    def test_impact_locality_and_small_bump_not_immobilizing(self):
        s = vc.new_state("impact")
        f = vc.advance(s, dict(sample_id=1, duration_s=1, impact_delta_v_mm_s=4000, impact_zone="front"))
        r = vc.advance(s, dict(sample_id=1, duration_s=1, impact_delta_v_mm_s=4000, impact_zone="rear"))
        self.assertGreater(f["impact_loss"]["cooling"], r["impact_loss"]["cooling"])
        self.assertGreater(f["impact_loss"]["steering"], r["impact_loss"]["steering"])
        self.assertEqual(f["projection"]["drive_permission"], "drive")
        self.assertEqual(r["projection"]["drive_permission"], "drive")
        self.assertFalse(f["severe_impact"])
        self.assertLess(f["state"]["components"]["body"], 10_000)

    def test_severe_collision_tow_recovery_and_targeted_repair_input(self):
        s = vc.refuel(vc.new_state("recover", fuel_ml=20_000), 2000)
        for zone in ("front", "rear", "side", "underbody"):
            with self.subTest(zone=zone):
                hit = vc.advance(s, dict(sample_id=1, duration_s=1,
                                         impact_delta_v_mm_s=12_000, impact_zone=zone))
                self.assertTrue(hit["severe_impact"])
                self.assertEqual(hit["projection"]["drive_permission"], "tow_only")
                self.assertEqual(hit["projection"]["visible_damage"], "severe")
                self.assertFalse(hit["projection"]["can_start"])
                damaged = vc.load_state(vc.dump_state(hit["state"]))
                with self.assertRaisesRegex(vc.ConditionError, "requires tow"):
                    vc.advance(damaged, normal(2, 300, 60))
                tow = vc.advance(damaged, dict(sample_id=2, duration_s=300, distance_m=1000, towed=True))
                record = tow["state"]
                self.assertEqual(record["odometer_m"], 1000)
                self.assertEqual(tow["fuel_burned_ml"], 0)
                self.assertEqual(tow["wear_loss"]["engine"], 0)
                self.assertEqual(tow["wear_loss"]["brakes"], 0)
                self.assertEqual(tow["projection"]["drive_permission"], "tow_only")
                # Simulates the public workshop contract (only two components changed).
                part, _ = vc.SEVERE_IMPACT_CAPS[zone]
                targeted = vc.validate_state({**record, "components":
                                             {**record["components"], "body": 8500, part: 8000}})
                self.assertEqual(targeted["fuel_ml"], damaged["fuel_ml"])
                self.assertEqual(targeted["vehicle_id"], damaged["vehicle_id"])
                self.assertEqual(targeted["odometer_m"], 1000)
                self.assertEqual(targeted["components"]["tires"], record["components"]["tires"])
                self.assertEqual(vc.inspect_state(targeted)["drive_permission"], "drive")
                self.assertEqual(vc.advance(targeted, normal(3, 200, 60))["state"]["odometer_m"], 1200)

    def test_empty_fuel_saturates_not_negative_and_no_autorefill(self):
        s = vc.new_state("fuel", fuel_ml=1)
        used = vc.advance(s, normal(1))
        self.assertEqual(used["fuel_burned_ml"], 1)
        self.assertEqual(used["state"]["fuel_ml"], 0)
        self.assertEqual(used["state"]["fuel_remainder"], 0)
        self.assertEqual(used["projection"]["recovery_hint"], "refuel")
        with self.assertRaisesRegex(vc.ConditionError, "empty tank"):
            vc.advance(used["state"], normal(2))
        refill = vc.refuel(used["state"], 550)
        self.assertEqual(refill["fuel_ml"], 550)
        self.assertEqual(refill["odometer_m"], used["state"]["odometer_m"])
        self.assertEqual(refill["components"], used["state"]["components"])
        self.assertEqual(vc.inspect_state(refill)["drive_permission"], "drive")
        with self.assertRaises(vc.ConditionError):
            vc.refuel(refill, refill["tank_ml"])

    def test_weak_battery_blocks_start_and_not_rolling_vehicle(self):
        s = vc.new_state("weak")
        s["components"]["battery"] = 550
        p = vc.inspect_state(s)
        self.assertFalse(p["can_start"])
        self.assertEqual(p["drive_permission"], "limp")
        with self.assertRaisesRegex(vc.ConditionError, "blocks.*start"):
            vc.advance(s, normal(1, starts=1))
        self.assertEqual(vc.advance(s, normal(1, starts=0))["projection"]["drive_permission"], "limp")

    def test_bounded_projection_and_exact_physics_boundary(self):
        s = vc.new_state("adapter")
        self.assertTrue(all(x == 1.0 for x in vc.physics_factors(s).values()))
        s["components"].update(tires=6200, engine=9000, cooling=3300, body=5500)
        factors = vc.physics_factors(s)
        self.assertEqual(set(factors), {"tires", "brakes", "suspension", "steering", "engine", "transmission"})
        self.assertEqual(factors["engine"], 0.33)
        self.assertEqual(factors["tires"], 0.62)
        info = vc.inspect_state(s)
        self.assertEqual(info["drive_permission"], "limp")
        self.assertEqual(info["visible_damage"], "moderate")
        self.assertTrue(all(0 <= x <= 10_000 for x in info["handling_bp"].values()))
        self.assertTrue(all(type(x) is float and 0 <= x <= 1 for x in factors.values()))

    def test_mutations_rejected_without_consuming_state(self):
        s = vc.new_state("frozen")
        invalid = [
            {"sample_id": True}, {"duration_s": 0}, {"duration_s": 3601}, {"load_bp": 20_001},
            {"roughness_bp": -1}, {"coolant_deci_c": 1601}, {"starts": 13},
            {"engine_on_s": 0}, {"hard_brake_m": 10_001}, {"overrev_s": 601},
            {"impact_delta_v_mm_s": 1000}, {"impact_zone": "rear"},
            {"towed": "true"}, {"towed": True}, {"unknown": 0},
            {"distance_m": 50_000}, {"powered_distance_m": 11_000},
            {"idle_s": 601}, {"duration_s": 1}, {"sample_id": 2},
        ]
        wire = vc.dump_state(s)
        for d in invalid:
            with self.subTest(d=d), self.assertRaises(vc.ConditionError):
                vc.advance(s, normal(1, **d))
            self.assertEqual(vc.dump_state(s), wire)
        r = vc.advance(s, normal(1))
        with self.assertRaisesRegex(vc.ConditionError, "immediately follow"):
            vc.advance(r["state"], normal(1))
        self.assertEqual(vc.dump_state(s), wire)

    def test_parallel_replay_is_pure_and_not_a_state_merge(self):
        s = vc.new_state("concurrency")
        # Concurrency is deterministic input replay, not exactly-once storage.
        with ThreadPoolExecutor(4) as workers:
            results = list(workers.map(lambda _: vc.advance(s, normal(1)), range(12)))
        self.assertEqual(len({vc.dump_state(x["state"]) for x in results}), 1)
        self.assertEqual(s["last_sample_id"], 0)

    def test_seeded_condition_saturation_and_flags(self):
        rng = random.Random(119)
        for i in range(120):
            s = vc.new_state(str(i))
            distance = rng.randint(100, 5000)
            sample = normal(1, distance, 600, roughness_bp=rng.randint(0, 10_000), load_bp=rng.randint(0, 20_000),
                            hard_brake_m=rng.randint(0, distance), coolant_deci_c=rng.randint(-400, 1600),
                            overrev_s=rng.randint(0, 600), impact_zone="side", impact_delta_v_mm_s=rng.randint(1, 50_000))
            a = vc.advance(s, sample)
            self.assertEqual(a, vc.advance(vc.load_state(vc.dump_state(s)), sample))
            for n in vc.COMPONENTS:
                self.assertTrue(0 <= a["state"]["components"][n] <= s["components"][n])
                self.assertEqual(s["components"][n]-a["state"]["components"][n],
                                 a["wear_loss"][n]+a["impact_loss"][n])
                self.assertTrue(0 <= a["state"]["wear_remainder"][n] < vc.WEAR_DEN)
            if a["severe_impact"]:
                self.assertEqual(a["projection"]["drive_permission"], "tow_only")

    def test_public_cli_new_step_inspect_and_factors(self):
        env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}
        args = [sys.executable, str(MODULE_DIR / "vehicle_condition.py")]
        flags = dict(capture_output=True, text=True, env=env)
        start = subprocess.run([*args, "new", "fixture:v2", "--profile", "farm_pickup"], check=True, **flags)
        with tempfile.TemporaryDirectory() as p:
            state, sample = Path(p) / "state.json", Path(p) / "telemetry.json"
            state.write_text(start.stdout)
            sample.write_text(json.dumps(normal(1)))
            out = subprocess.run([*args, "step", str(state), str(sample)], check=True, **flags)
            next_state = json.loads(out.stdout)["state"]
            self.assertEqual(next_state["odometer_m"], 10_000)
            self.assertEqual(state.read_text(), start.stdout)  # reader only
            for op, cb in (("factors", vc.physics_factors), ("inspect", vc.inspect_state)):
                result = subprocess.run([*args, op, "-"], input=vc.dump_state(next_state), check=True, **flags)
                self.assertEqual(json.loads(result.stdout), cb(next_state))
            sample.write_text('{"sample_id": 1, "duration_s": 10, "distance_m": NaN}')
            fail = subprocess.run([*args, "step", str(state), str(sample)], **flags)
            self.assertEqual(fail.returncode, 2)
            self.assertEqual(fail.stdout, "")
            self.assertIn("non-finite", fail.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
