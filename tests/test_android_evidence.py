import contextlib
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock
from zipfile import ZipFile

from tools.check_apk import NOTICE_REQUIREMENTS, inspect_apk, parse_command_line
from tools.check_android_metrics import parse_sample, verify, wait_for_diagnostic


class AndroidArchiveTests(unittest.TestCase):
    def archive(self, folder, abi="arm64-v8a", machine=183, extra_abi=False,
                command_line=(), raw_command_line=None):
        path = Path(folder) / "test.apk"
        elf = bytearray(20)
        elf[:6] = b"\x7fELF\x02\x01"
        elf[18:20] = machine.to_bytes(2, "little")
        with ZipFile(path, "w") as archive:
            archive.writestr("AndroidManifest.xml", b"manifest")
            archive.writestr(f"lib/{abi}/libgodot_android.so", elf)
            archive.writestr("assets/game.pck", b"native game data")
            if command_line is not None:
                encoded = [argument.encode("utf-8") for argument in command_line]
                payload = len(encoded).to_bytes(4, "little") + b"".join(
                    len(argument).to_bytes(4, "little") + argument for argument in encoded)
                archive.writestr("assets/_cl_", payload if raw_command_line is None else raw_command_line)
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

    def test_qa_launcher_requires_trusted_packaged_user_argument(self):
        # An exported Godot4.6 launcher deliberately removes adb intent extras.
        # A valid ABI/native library alone must not accept an uninstrumented APK.
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder, abi="x86_64", machine=62,
                                command_line=("--fullscreen",))
            with self.assertRaisesRegex(ValueError, "exported launcher extras are ignored"):
                inspect_apk(path, "x86_64", require_android_test=True)
            path = self.archive(folder, abi="x86_64", machine=62,
                                command_line=("--", "--android-test", "--fullscreen"))
            report = inspect_apk(path, "x86_64", require_android_test=True)
            self.assertEqual(report["packaged_command_line"], ["--", "--android-test", "--fullscreen"])
            self.assertTrue(report["android_test_argument_required"])

    def test_qa_argument_before_separator_or_duplicate_cannot_enable_test_mode(self):
        invalid = [("--android-test",), ("--android-test", "--"),
                   ("--", "--android-test", "--android-test"),
                   ("--", "--android-test", "--")]
        for arguments in invalid:
            with self.subTest(arguments=arguments), tempfile.TemporaryDirectory() as folder:
                path = self.archive(folder, abi="x86_64", machine=62, command_line=arguments)
                with self.assertRaisesRegex(ValueError, "exact.*user arguments"):
                    inspect_apk(path, "x86_64", require_android_test=True)

    def test_delivered_arm64_must_never_embed_qa_argument(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder, command_line=("--", "--android-test"))
            with self.assertRaisesRegex(ValueError, "must not embed"):
                inspect_apk(path)
            with self.assertRaisesRegex(ValueError, "only.*x86_64"):
                inspect_apk(path, require_android_test=True)

    def test_missing_or_truncated_command_line_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, "Missing packaged"):
                inspect_apk(self.archive(folder, command_line=None))
        malformed = [b"", b"\x01\x00\x00\x00", b"\x01\x00\x00\x00\x04\x00\x00\x00a",
                     b"\x00\x00\x00\x00trailing", b"\xff\xff\xff\xff",
                     b"\x01\x00\x00\x00\x01\x00\x00\x00\xff"]
        for payload in malformed:
            with self.subTest(payload=payload), tempfile.TemporaryDirectory() as folder:
                with self.assertRaisesRegex(ValueError, "[Cc]ommand line"):
                    inspect_apk(self.archive(folder, raw_command_line=payload))

    def test_command_line_counts_utf8_bytes_not_characters(self):
        value = "тоҷикӣ".encode("utf-8")
        payload = (1).to_bytes(4, "little") + len(value).to_bytes(4, "little") + value
        self.assertEqual(parse_command_line(payload), ["тоҷикӣ"])

    def test_provenance_checks_the_actual_packaged_commit(self):
        commit = 'a' * 40
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder)
            with self.assertRaisesRegex(ValueError, 'provenance'):
                inspect_apk(path, source_commit=commit)
            with ZipFile(path, 'a') as archive:
                archive.writestr('assets/assets/build_info.json', json.dumps({
                    'source_commit': commit, 'build_kind': 'development', 'version': '0.5.0'}))
            result = inspect_apk(path, source_commit=commit)
            self.assertEqual(result['packaged_build_info']['source_commit'], commit)
            with self.assertRaisesRegex(ValueError, 'does not match'):
                inspect_apk(path, source_commit='b' * 40)

    def test_provenance_does_not_accept_an_abbreviated_commit(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, 'full lowercase Git SHA'):
                inspect_apk(self.archive(folder), source_commit='200f89d')

    def with_notices(self, path, replacement=None):
        source_root = Path(__file__).resolve().parents[1]
        with ZipFile(path, "a") as archive:
            # Header-only fixture, never described as a rendered native texture.
            archive.writestr("assets/.godot/imported/test.ctex", b"GST2" + bytes(64))
            for resource in NOTICE_REQUIREMENTS:
                content = (source_root / resource).read_bytes()
                if replacement and resource == replacement[0]:
                    content = replacement[1]
                archive.writestr("assets/" + resource, content)
        return path

    def test_packaged_texture_rejects_observed_zero_header_with_plausible_length(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.archive(folder)
            with ZipFile(path, "a") as archive:
                archive.writestr("assets/.godot/imported/head.ctex", bytes(699116))
            with self.assertRaisesRegex(ValueError, "Corrupt packaged Godot4 texture"):
                inspect_apk(path)

    def test_delivery_notice_gate_rejects_missing_shipped_notices(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, "Missing packaged license notice"):
                inspect_apk(self.archive(folder), require_notices=True)

    def test_delivery_notice_gate_reads_actual_license_text(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.with_notices(self.archive(folder))
            result = inspect_apk(path, require_notices=True)
            self.assertTrue(result["license_notice_check_required"])
            self.assertEqual(len(result["packaged_license_notices"]), 15)
            notices = {item["resource"]: item for item in result["packaged_license_notices"]}
            # These are the two deliberately added notices; a count derived
            # from NOTICE_REQUIREMENTS would also pass if one were dropped.
            self.assertIn("res://assets/audio/fauna/LICENSE.txt", notices)
            self.assertIn("res://assets/vehicles/instruments/LICENSE.txt", notices)
            self.assertEqual(notices["res://assets/audio/fauna/LICENSE.txt"]["apk_member"],
                             "assets/assets/audio/fauna/LICENSE.txt")
            self.assertEqual(notices["res://assets/vehicles/instruments/LICENSE.txt"]["apk_member"],
                             "assets/assets/vehicles/instruments/LICENSE.txt")
            self.assertTrue(all(len(item["sha256"]) == 64 for item in result["packaged_license_notices"]))

    def test_speech_license_without_noncommercial_notice_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.with_notices(self.archive(folder), (
                "assets/audio/speech.json", b"facebook/mms-tts-tgk, Meta AI, VITS synthesis"))
            with self.assertRaisesRegex(ValueError, "by-nc"):
                inspect_apk(path, require_notices=True)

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
    def samples(self, folder, distance=2.0, two_pointers=True, new_frames=True, jumps=1, max_touches=3, frame_pacing=False):
        entries = {
            "startup-first": {"position": [0, 0, 0], "yaw": 0, "physics_frames": 10},
            "before": {"position": [0, 0, 0], "yaw": 0, "physics_frames": 20, "jump_count": 0, "max_touch_count": 0},
            "multitouch": {"position": [0, 0, -0.8], "yaw": 0.2, "physics_frames": 100, "movement_finger": 0, "look_finger": 1 if two_pointers else -1},
            "moved": {"position": [0, 0, -distance], "yaw": 0.4, "movement_finger": -1, "look_finger": -1, "physics_frames": 240, "jump_count": jumps, "max_touch_count": max_touches},
            "pre-home": {"position": [0, 0, -distance], "yaw": 0.4, "movement_finger": -1, "look_finger": -1, "physics_frames": 300, "on_floor": True},
            "return": {"position": [0, 0, -distance], "yaw": 0.4, "movement_finger": -1, "look_finger": -1, "physics_frames": 360 if new_frames else 300},
        }
        for name, entry in entries.items():
            entry['android_frame_pacing'] = frame_pacing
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

    def test_injected_jump_without_physics_jump_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder, jumps=0)
            with self.assertRaises(SystemExit):
                verify(Path(folder))
            report = json.loads((Path(folder) / "android-input-report.json").read_text())
            self.assertFalse(report["checks"]["third_touch_triggers_actual_jump"])
            self.assertEqual(report["jump_count_after"], 0)

    def test_jump_without_three_simultaneous_owners_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder, max_touches=2)
            with self.assertRaises(SystemExit):
                verify(Path(folder))
            report = json.loads((Path(folder) / "android-input-report.json").read_text())
            self.assertFalse(report["checks"]["three_simultaneous_touch_owners_recorded"])
            self.assertEqual(report["max_simultaneous_touch_owners"], 2)

    def test_observed_input_evidence_is_accepted_with_limits(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder)
            verify(Path(folder))
            report = json.loads((Path(folder) / "android-input-report.json").read_text())
            self.assertTrue(report["passed"])
            self.assertFalse(report["physical_galaxy_a35_test"])
            self.assertIsNone(report["performance_claim"])
            self.assertEqual(report["jump_count_before"], 0)
            self.assertEqual(report["jump_count_after"], 1)
            self.assertEqual(report["max_simultaneous_touch_owners"], 3)
            self.assertEqual(len(report["checks"]), 11)
            self.assertIs(report["android_frame_pacing"], False)
            self.assertTrue(report["emulator_frame_pacing_override_verified"])
            self.assertEqual(len(report["frame_pacing_samples"]), 6)

    def test_real_airborne_landing_before_home_passes_but_post_baseline_drift_fails(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            self.samples(folder)
            folder = Path(folder)
            observed = {
                'moved': ([ -0.1117115840, 1.3896456957, 8.3882236481 ], 128, False),
                'pre-home': ([ -0.1117115840, 0.8308514357, 8.3882236481 ], 192, True),
                'return': ([ -0.1117115840, 0.8308514357, 8.3882236481 ], 224, True),
            }
            for name, (position, frames, on_floor) in observed.items():
                path = folder / (name + '.json')
                sample = json.loads(path.read_text())
                sample.update(position=position, physics_frames=frames, on_floor=on_floor)
                path.write_text(json.dumps(sample))
            verify(folder)
            report = json.loads((folder / 'android-input-report.json').read_text())
            self.assertTrue(report['passed'])
            self.assertEqual(report['resume_position_drift_m'], 0)
            self.assertEqual(report['resume_physics_frames'], [192, 224])
            returned = json.loads((folder / 'return.json').read_text())
            returned['position'][0] += .6
            (folder / 'return.json').write_text(json.dumps(returned))
            with self.assertRaises(SystemExit):
                verify(folder)
            report = json.loads((folder / 'android-input-report.json').read_text())
            self.assertFalse(report['checks']['resume_preserves_position'])

    def test_airborne_or_held_pointer_lifecycle_baseline_is_rejected(self):
        for changes in ({'on_floor': False}, {'movement_finger': 0}, {'physics_frames': 240}):
            with self.subTest(changes=changes), tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
                self.samples(folder)
                path = Path(folder) / 'pre-home.json'
                sample = json.loads(path.read_text())
                sample.update(changes)
                path.write_text(json.dumps(sample))
                with self.assertRaises(SystemExit):
                    verify(Path(folder))
                report = json.loads((Path(folder) / 'android-input-report.json').read_text())
                self.assertFalse(report['checks']['pre_home_baseline_is_grounded_and_released'])

    def test_emulator_frame_pacing_override_must_be_observed(self):
        for frame_pacing in (True, None):
            with self.subTest(frame_pacing=frame_pacing), tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
                self.samples(folder, frame_pacing=frame_pacing)
                with self.assertRaisesRegex(SystemExit, 'override was not observed'):
                    verify(Path(folder))
                report = json.loads((Path(folder) / "android-input-report.json").read_text())
                self.assertFalse(report["passed"])
                self.assertFalse(report["emulator_frame_pacing_override_verified"])


class AndroidStartupTests(unittest.TestCase):
    def sample(self, frames, move=-1, look=-1):
        return {"position": [0, 0, 0], "yaw": 0.0, "physics_frames": frames,
                "movement_finger": move, "look_finger": look}

    def clock(self):
        elapsed = [0.0]
        return lambda: elapsed[0], lambda seconds: elapsed.__setitem__(0, elapsed[0] + seconds)

    def test_adb_zero_exit_with_cat_error_then_stale_sample_cannot_finish_startup(self):
        clock, pause = self.clock()
        raw = ['cat: files/diagnostics.json: No such file or directory\n', '{"position":',
               json.dumps(self.sample(4)), json.dumps(self.sample(4)), json.dumps(self.sample(8))]
        responses = [subprocess.CompletedProcess(['adb'], 0, stdout=text, stderr='') for text in raw]
        with mock.patch('tools.check_android_metrics.subprocess.run', side_effect=responses) as adb:
            ready, first = wait_for_diagnostic('test.package', 5, startup=True, clock=clock, pause=pause)
        self.assertEqual(adb.call_count, 5)
        self.assertEqual(first['physics_frames'], 4)
        self.assertEqual(ready['physics_frames'], 8)

    def test_stale_physics_sample_times_out_instead_of_becoming_gameplay_evidence(self):
        clock, pause = self.clock()
        response = subprocess.CompletedProcess(['adb'], 0, stdout=json.dumps(self.sample(4)), stderr='')
        with mock.patch('tools.check_android_metrics.subprocess.run', return_value=response):
            with self.assertRaisesRegex(TimeoutError, 'physics counter has not advanced'):
                wait_for_diagnostic('test.package', 2, startup=True, clock=clock, pause=pause)
        self.assertEqual(clock(), 2)

    def test_pointer_wait_requires_live_distinct_owners_in_new_frame(self):
        clock, pause = self.clock()
        samples = [self.sample(10, 0, 1), self.sample(11, 0, -1), self.sample(12, 0, 0), self.sample(13, 0, 1)]
        responses = [subprocess.CompletedProcess(['adb'], 0, stdout=json.dumps(sample), stderr='') for sample in samples]
        with mock.patch('tools.check_android_metrics.subprocess.run', side_effect=responses) as adb:
            ready, _ = wait_for_diagnostic('test.package', 5, after=self.sample(10), two_pointers=True, clock=clock, pause=pause)
        self.assertEqual(adb.call_count, 4)
        self.assertEqual(ready['physics_frames'], 13)

    def test_valid_position_without_real_physics_counter_is_rejected(self):
        sample = self.sample(1)
        sample.pop('physics_frames')
        with self.assertRaisesRegex(ValueError, 'physics counter'):
            parse_sample(json.dumps(sample))

    def test_pre_home_wait_requires_landing_release_and_fresh_physics(self):
        clock, pause = self.clock()
        samples = [dict(self.sample(10), on_floor=True), dict(self.sample(11), on_floor=False),
                   dict(self.sample(12, 0, -1), on_floor=True), dict(self.sample(13), on_floor=True)]
        responses = [subprocess.CompletedProcess(['adb'], 0, stdout=json.dumps(sample), stderr='') for sample in samples]
        with mock.patch('tools.check_android_metrics.subprocess.run', side_effect=responses) as adb:
            ready, _ = wait_for_diagnostic('test.package', 5, after=self.sample(10), grounded_released=True, clock=clock, pause=pause)
        self.assertEqual(adb.call_count, 4)
        self.assertEqual(ready['physics_frames'], 13)

    def test_multitouch_ack_waits_for_observed_horizontal_progress(self):
        clock, pause = self.clock()
        baseline = self.sample(10)
        baseline['position'] = [10, 0.8, 8]
        samples = [dict(self.sample(11, 0, 1), position=[10.1, 1.6, 8]),
                   dict(self.sample(12, 0, 1), position=[10.3, 0.8, 8.3]),
                   dict(self.sample(13, 0, 1), position=[10.3, 0.8, 8.4])]
        responses = [subprocess.CompletedProcess(['adb'], 0, stdout=json.dumps(sample), stderr='') for sample in samples]
        with mock.patch('tools.check_android_metrics.subprocess.run', side_effect=responses) as adb:
            ready, _ = wait_for_diagnostic('test.package', 5, after=baseline, two_pointers=True,
                                           min_horizontal_progress=.5, clock=clock, pause=pause)
        self.assertEqual(adb.call_count, 3)
        self.assertEqual(ready['physics_frames'], 13)


if __name__ == "__main__":
    unittest.main()
