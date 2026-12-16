"""Offline tests: real pinned condition transition + both persisted Godot traces."""
import json
import math
from pathlib import Path
import sys
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "prototypes" / "jarvis3" / HERE.name))
import replay
import telemetry as tr

GIT_DIR = None


def dump(obj):
    return json.dumps(obj, separators=(",", ":")).encode()


class Bridge(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.good = replay.read_bounded(replay.DOCS / "trace.json")
        cls.wall = replay.read_bounded(replay.DOCS / "wall.json")
        cls.proof = replay.read_bounded(replay.DOCS / "receipt.json")
        cls.files = replay.sources(GIT_DIR)
        cls.condition = replay.condition_module(cls.files["vehicle_condition.py"])

    def modified(self, fn):
        obj = json.loads(self.good)
        fn(obj["rows"])
        return dump(obj)

    def reject(self, raw, pattern=None):
        with self.assertRaisesRegex(tr.Rejected, pattern or "."):
            tr.adapt(raw)

    def test_exact_evidence_bytes(self):
        proof = replay.receipt(self.good, self.wall, self.condition)
        self.assertEqual(replay.encoded(proof), self.proof)
        self.assertEqual(replay.sha(self.good), "98476564362f647d997631dcd96770dc37c37bb1f5f52554d6173adefb097eaa")
        self.assertEqual(replay.sha(self.wall), "3a733ad2ec8cbff672bae82a4b9a2a8ce3010442256104a9aae776b93fb1e59b")

    def test_independent_planar_distance_oracle(self):
        rows = json.loads(self.good)["rows"]
        result = tr.adapt(self.good)
        points = [(r[3][0], r[3][2]) for r in rows]
        d = [math.dist(a, b) * 1000 for a, b in zip(points, points[1:])]
        self.assertLess(abs(result["net_displacement_um"] - math.dist(points[0], points[-1])*1000), 1)
        self.assertGreater(result["path_um"], 2*result["net_displacement_um"])
        # Independent known command-change boundaries; detect including wrong-side tick.
        for name, segments in (("path_um", d), ("brake_input_um", d[156:300] + d[414:]),
                               ("hard_brake_input_um", d[180:300] + d[414:]),
                               ("throttle_input_um", d[:156] + d[300:414]),
                               ("reverse_throttle_input_um", d[300:414])):
            with self.subTest(metric=name):
                self.assertAlmostEqual(result[name], math.fsum(segments), delta=len(segments))
        self.assertEqual(result["brake_input_um"] + result["throttle_input_um"], result["path_um"])
        self.assertEqual(result["condition_sample"],
                         dict(sample_id=1, duration_s=8, powered_distance_m=20, distance_m=33,
                              hard_brake_m=9, engine_on_s=8))

    def test_actual_condition_duplicate_and_schema(self):
        model = self.condition
        original = model.new_state("lr122:bridge-01", "farm_pickup")
        sample = tr.adapt(self.good)["condition_sample"]
        applied = model.advance(original, sample)
        self.assertEqual(applied["state"]["odometer_m"], 33)
        self.assertEqual(original["last_sample_id"], 0)
        self.assertGreater(applied["state"]["wear_remainder"]["brakes"], 0)
        self.assertFalse(any(applied["impact_loss"].values()))
        with self.assertRaisesRegex(model.ConditionError, "sample_id"):
            model.advance(applied["state"], sample)
        for bad in [dict(impact_zone="front"), dict(distance_m=601), dict(sample_id=True),
                    dict(powered_distance_m=34), dict(hard_brake_m=34), dict(load_n=500)]:
            with self.subTest(bad=bad), self.assertRaises(model.ConditionError):
                model.advance(original, {**sample, **bad})
        self.assertEqual(original["odometer_m"], 0)

    def test_reject_mutated_module_before_execution(self):
        with self.assertRaisesRegex(tr.Rejected, "unverified"):
            replay.condition_module(self.files["vehicle_condition.py"] + b"\nraise RuntimeError()")

    def test_real_wall_and_masked_contacts(self):
        hits = tr.observe(self.wall)["chassis_contact_frames"]
        self.assertEqual(hits, list(range(259, 457)))
        self.reject(self.wall, "collision")
        # Even a forged all-clear contact count and scenario leave a velocity/pose jump.
        doc = json.loads(self.wall)
        doc["case"] = "return"
        for r in doc["rows"]:
            r[8] = 0
        self.reject(dump(doc), "discontinuity")

    def test_collision_even_first_or_final(self):
        for i in (0, 200, 480):
            with self.subTest(frame=i):
                self.reject(self.modified(lambda r: r[i].__setitem__(8, 1)), "collision")

    def test_late_error_never_reaches_condition(self):
        # No methods exist on this sentinel: projection must fail before invoking the model.
        bad = self.modified(lambda r: r[-1].__setitem__(1, 7_999_999))
        with self.assertRaisesRegex(tr.Rejected, "clock"):
            replay.evaluate(bad, object())

    def test_clock_and_span(self):
        for slot, val in [(0, 351), (0, 353), (0, 20), (1, 3_333_334), (2, 16_666), (2, -1)]:
            with self.subTest(slot=slot, val=val):
                self.reject(self.modified(lambda r: r[200].__setitem__(slot, val)))
        self.reject(self.modified(lambda r: r.pop(70)), "frame count")
        self.reject(self.modified(lambda r: r.append(r[-1])), "frame count")
        self.reject(self.modified(lambda r: r.insert(50, r.pop(51))), "nonmonotonic")
        self.reject(self.modified(lambda r: r.__setitem__(51, r[50])), "nonmonotonic")

    def test_midcourse_jump_and_return_same_endpoint(self):
        def jump(rows, axis, amount):
            rows[200][3][axis] += amount
        for axis in range(3):
            for amount, expected in [(35, "velocity-position"), (2500, "teleport")]:
                raw = self.modified(lambda r: jump(r, axis, amount))
                self.assertEqual(json.loads(raw)["rows"][-1], json.loads(self.good)["rows"][-1])
                self.reject(raw, expected)

    def test_velocity_spike_with_plausible_motion(self):
        def impulse(rows):
            rows[200][3][0] += 10
            rows[200][4][0] += 600
        self.reject(self.modified(impulse), "impulse")
        self.reject(self.modified(lambda r: r[200].__setitem__(4, [60_000, 40_000, 60_000])), "overspeed")

    def test_load_separation(self):
        measured = tr.adapt(self.good)
        self.assertEqual(measured["actual_tire_load"], "UNKNOWN")
        self.assertEqual(measured["model_normal_load_n_range"], [2081, 5158])
        self.assertNotIn("load_bp", measured["condition_sample"])
        changed = self.modified(lambda r: r[200][9].__setitem__(0, 1000))
        self.assertEqual(tr.adapt(changed)["condition_sample"], measured["condition_sample"])
        for n in (-1, None, False, 0, 13_101):
            with self.subTest(load=n):
                self.reject(self.modified(lambda r: r[200][9].__setitem__(0, n)))
        def unsupported(rows):
            rows[9][7] = 3
            rows[9][9][0] = 0
        self.reject(self.modified(unsupported), "missing tire support")

    def test_input_threshold_and_direction(self):
        def brake(value):
            return tr.adapt(self.modified(lambda r: r[165][5].__setitem__(1, value)))
        self.assertEqual(brake(7999)["hard_brake_input_um"], tr.adapt(self.good)["hard_brake_input_um"])
        self.assertGreater(brake(8000)["hard_brake_input_um"], brake(7999)["hard_brake_input_um"])
        self.assertEqual(brake(8000)["brake_input_um"], brake(7999)["brake_input_um"])
        for commands in ([-1, 0, 0], [2, 2, 0], [0, -1, 0], [0, 0, -10001], [0, 0]):
            self.reject(self.modified(lambda r: r[70].__setitem__(5, commands)))
        self.reject(self.modified(lambda r: r[-1].__setitem__(5, [0, 1, 0])), "terminal")

    def test_invalid_schema_and_data(self):
        for key, value in (("profile", "other"), ("sample_id", True), ("hz", 30), ("actual_tire_load", 1400),
                           ("vehicle_id", "wrong"), ("case", "wall"), ("schema", 1), ("impact_zone", "front")):
            doc = json.loads(self.good)
            doc[key] = value
            with self.subTest(key=key):
                self.reject(dump(doc))
        for col, val in ((0, True), (1, False), (2, "16667"), (3, []), (4, None),
                         (5, [0, False, 0]), (6, 0), (7, 5), (8, -1), (9, [1, 2, 3])):
            self.reject(self.modified(lambda r: r[100].__setitem__(col, val)))

    def test_wire_rejections(self):
        for raw in (b"", b"{}", b"\xff", b"["*1200, b"0"*90, self.good[:-2],
                    self.good + b" "*tr.MAX_BYTES, b'{"hz":60,' + self.good[1:],
                    b'{"hz":60.0}', b'{"hz":Infinity}', b'{"hz":NaN}', self.good.decode()):
            with self.subTest(raw_type=type(raw), length=len(raw)):
                self.reject(raw)


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "--git-dir":
        raise SystemExit("usage: test_telemetry.py --git-dir /path/to/local/git-directory")
    GIT_DIR = Path(sys.argv[2]).resolve()
    unittest.main(argv=[sys.argv[0]], verbosity=2)
