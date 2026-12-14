import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from tools.check_apk import NOTICE_REQUIREMENTS, inspect_apk
from tools.check_android_metrics import verify


class AndroidArchiveTests(unittest.TestCase):
    def archive(self, folder, abi="arm64-v8a", machine=183, extra_abi=False):
        path = Path(folder) / "test.apk"
        elf = bytearray(20)
        elf[:6] = b"\x7fELF\x02\x01"
        elf[18:20] = machine.to_bytes(2, "little")
        with ZipFile(path, "w") as archive:
            archive.writestr("AndroidManifest.xml", b"manifest")
            archive.writestr(f"lib/{abi}/libgodot_android.so", elf)
            archive.writestr("assets/game.pck", b"native game data")
            if extra_abi:
                archive.writestr("lib/x86/libgodot_android.so", elf)
        return path

    def test_delivery_requires_actual_arm64_elf(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder)
            self.assertEqual(inspect_apk(path)["abi"], "arm64-v8a")
            self.archive(folder, machine=62)
            with self.assertRaisesRegex(ValueError, "ELF"):
                inspect_apk(path)

    def test_mixed_architecture_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, "ABIs"):
                inspect_apk(self.archive(folder, extra_abi=True))

    def test_emulator_variant_requires_explicit_opt_in(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder, abi="x86_64", machine=62)
            with self.assertRaisesRegex(ValueError, "ABIs"):
                inspect_apk(path)
            result = inspect_apk(path, "x86_64")
            self.assertEqual(result["purpose"], "emulator_validation_only")
            self.assertFalse(result["device_performance_verified"])

    def with_notices(self, path, replacement=None):
        source_root = Path(__file__).resolve().parents[1]
        with ZipFile(path, "a") as archive:
            for resource in NOTICE_REQUIREMENTS:
                content = (source_root / resource).read_bytes()
                if replacement and resource == replacement[0]:
                    content = replacement[1]
                archive.writestr("assets/" + resource, content)
        return path

    def test_delivery_notice_gate_rejects_missing_shipped_notices(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, "Missing packaged license notice"):
                inspect_apk(self.archive(folder), require_notices=True)

    def test_delivery_notice_gate_reads_actual_license_text(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.with_notices(self.archive(folder))
            result = inspect_apk(path, require_notices=True)
            self.assertTrue(result["license_notice_check_required"])
            self.assertEqual(len(result["packaged_license_notices"]), 5)
            self.assertTrue(all(len(item["sha256"]) == 64 for item in result["packaged_license_notices"]))

    def test_mit_name_without_required_permission_notice_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.with_notices(self.archive(folder), (
                "assets/characters/LICENSE-MICROSOFT.md", b"MIT License\nCopyright (c) 2020 Microsoft\n"))
            with self.assertRaisesRegex(ValueError, "Incomplete packaged license/attribution"):
                inspect_apk(path, require_notices=True)

    def test_wind_license_without_author_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(__file__).resolve().parents[1] / "assets/audio/NATURE-RECORDING-LICENSES.txt"
            text = source.read_bytes().replace(b"luc de bruijn", b"unknown author")
            path = self.with_notices(self.archive(folder), ("assets/audio/NATURE-RECORDING-LICENSES.txt", text))
            with self.assertRaisesRegex(ValueError, "luc de bruijn"):
                inspect_apk(path, require_notices=True)


class AndroidInputEvidenceTests(unittest.TestCase):
    def samples(self, folder, distance=2.0, two_pointers=True, new_frames=True):
        entries = {
            "before": {"position": [0, 0, 0], "yaw": 0, "physics_frames": 20},
            "multitouch": {"position": [0, 0, -0.8], "yaw": 0.2, "movement_finger": 0, "look_finger": 1 if two_pointers else -1},
            "moved": {"position": [0, 0, -distance], "yaw": 0.4, "movement_finger": -1, "look_finger": -1, "physics_frames": 240},
            "return": {"position": [0, 0, -distance], "yaw": 0.4, "movement_finger": -1, "look_finger": -1, "physics_frames": 360 if new_frames else 240},
        }
        for name, entry in entries.items():
            (Path(folder) / (name + ".json")).write_text(json.dumps(entry))

    def test_camera_rotation_alone_does_not_prove_movement(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder, distance=0)
            with self.assertRaises(SystemExit):
                verify(Path(folder))

    def test_independent_live_pointer_owners_required(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder, two_pointers=False)
            with self.assertRaises(SystemExit):
                verify(Path(folder))

    def test_stale_resume_diagnostic_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder, new_frames=False)
            with self.assertRaises(SystemExit):
                verify(Path(folder))

    def test_observed_input_evidence_is_accepted_with_limits(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder)
            verify(Path(folder))
            report = json.loads((Path(folder) / "android-input-report.json").read_text())
            self.assertTrue(report["passed"])
            self.assertFalse(report["physical_galaxy_a35_test"])
            self.assertIsNone(report["performance_claim"])


if __name__ == "__main__":
    unittest.main()
