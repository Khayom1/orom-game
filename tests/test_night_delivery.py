"""Synthetic evidence-tampering tests; these do not render or approve game art."""
import copy
import hashlib
import importlib.util
import math
from pathlib import Path
import tempfile
import unittest

from PIL import Image

SPEC = importlib.util.spec_from_file_location("night_delivery", Path(__file__).resolve().parents[1] / "tools/assemble_delivery.py")
D = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(D)


class NightDeliveryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory(prefix="orom-night-integrity-")
        cls.root = Path(cls.temp.name)
        cls.report = {"renderer": "mobile", "resolution": [1280, 720], "files": [], "image_pairs": [], "motion_frames": [], "measurements": []}
        for stage in ("coast-night", "moon-night", "cloud-night", "day", "water-night"):
            pair = {"stage": stage}
            for side in ("before", "after"):
                level = 11 if side == "after" and stage not in ("day", "water-night") else 10
                image = Image.new("RGB", (1280, 720), (level,) * 3)
                name = f"night-sky-deband-{stage}-{side}.png"
                image.save(cls.root / name)
                pixel_sha = hashlib.sha256(image.tobytes()).hexdigest()
                path = "res://build/" + name
                pair[side] = {"path": path, "sha256": D.digest(cls.root / name), "image_size": [1280, 720],
                    "draw_calls": 2, "primitives": 20, "texture_bytes": 20, "buffer_bytes": 20,
                    "settling": {"ready": True, "minimum_draws": 24, "required_stable": 12,
                        "maximum_draws": 60, "maximum_wall_ms": 90000, "actual_draws": 24,
                        "stable_consecutive": 23, "elapsed_wall_ms": 24,
                        "observations": [{"draw": i, "pixel_sha256": pixel_sha, "wall_ms": i,
                            "unchanged": i > 1, "stable_streak": i - 1} for i in range(1, 25)]}}
                cls.report["files"].append(path)
            delta = 0 if stage in ("day", "water-night") else 1
            pair["difference"] = {"valid": True, "maximum_channel_delta": delta,
                "changed_channels": 1280 * 720 * 3 * delta, "mean_signed_rgb": [delta] * 3}
            if stage == "water-night":
                pair["water"] = {"unobstructed_lake_samples": 101, "maximum_channel_delta": 0}
            cls.report["image_pairs"].append(pair)
        for index in range(24):
            name = f"frame-{index:02d}.png"
            Image.new("RGB", (1280, 720), (10,) * 3).save(cls.root / name)
            path = "res://build/night-sky-deband-motion/" + name
            cls.report["files"].append(path)
            cls.report["motion_frames"].append({"path": path, "sha256": D.digest(cls.root / name),
                "image_size": [1280, 720], "frame": index, "elapsed_us": (index + 1) * 1000,
                "draw_interval_us": 1000, "camera_origin": [0, 2, 0],
                "yaw_radians": math.sin((index + 1) / 24 * math.tau) * math.radians(1.25)})
        for phase in ("start", "return"):
            name = f"night-sky-deband-motion-{phase}.png"
            Image.new("RGB", (1280, 720), (10,) * 3).save(cls.root / name)
            cls.report["files"].append("res://build/" + name)
        for phase in ("before", "after"):
            values = [10 + i / 1000 for i in range(60)]
            cls.report["measurements"].append({"phase": phase, "sample_frames": 60,
                "raw_frame_intervals_ms": values, "inspection": True, "simulation_frozen": True,
                "effective_frame_cap": 30, "optical": {"fixture": True}, "elapsed_seconds": 1,
                "mean_fps": 60, "frame_p50_ms": values[30], "frame_p95_ms": values[57], "frame_p99_ms": values[59]})

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def reject(self, mutate):
        report = copy.deepcopy(self.report)
        mutate(report)
        with self.assertRaises(D.Refusal):
            D.inspect_night_media(self.root, report, True)

    def test_complete_synthetic_fixture(self):
        self.assertEqual(len(D.inspect_night_media(self.root, self.report, True)["media"]), 36)

    def test_omitted_motion_image(self):
        self.reject(lambda r: r["files"].pop())

    def test_forged_pixel_stability(self):
        self.reject(lambda r: r["image_pairs"][0]["before"]["settling"]["observations"][1].update(stable_streak=9))

    def test_changed_original_deadline(self):
        self.reject(lambda r: r["image_pairs"][0]["before"]["settling"].update(maximum_wall_ms=180000))

    def test_forged_png_hash(self):
        self.reject(lambda r: r["image_pairs"][0]["after"].update(sha256="0" * 64))

    def test_forged_difference(self):
        self.reject(lambda r: r["image_pairs"][0]["difference"].update(maximum_channel_delta=0))

    def test_forged_sweep_time(self):
        self.reject(lambda r: r["motion_frames"][5].update(elapsed_us=1))

    def test_forged_performance_summary(self):
        self.reject(lambda r: r["measurements"][0].update(frame_p95_ms=1))


if __name__ == "__main__":
    unittest.main()
