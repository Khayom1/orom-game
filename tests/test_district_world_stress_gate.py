"""Negative evidence checks; no engine, network, or player profile needed."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
METRICS = {
    "physics_hz": 60,
    "streamed_nodes_added_while_idle": 0,
    "streamed_nodes_removed_while_idle": 0,
    "native_sign_contacts": 27,
    "native_sign_queries": 27,
    "peak_timber_compounds": 9,
    "peak_sign_compounds": 2,
    "observed_ticks": 420,
}
REPORT = "WORLD_STRESS_METRICS " + json.dumps(METRICS)
DONE = "WORLD_STRESS 9/9"
EXPECTED_WEBRTC = [
    'ERROR: Condition "!FileAccess::exists(path)" is true. Returning: ERR_FILE_NOT_FOUND',
    'ERROR: Condition "!FileAccess::exists(path)" is true. Returning: ERR_FILE_NOT_FOUND',
    "ERROR: GDExtension dynamic library not found: 'res://addons/webrtc_native/webrtc_native.gdextension'.",
    "ERROR: Error loading extension: 'res://addons/webrtc_native/webrtc_native.gdextension'.",
]


class DistrictWorldStressGate(unittest.TestCase):
    def run_fixture(self, log, expected, exit_status=0):
        with tempfile.TemporaryDirectory() as work:
            work = Path(work)
            engine = work / "fake_engine"
            engine.write_text(
                '#!/usr/bin/env bash\n'
                'test "$PWD" = "$5" && test -z "$(ls -A)" && test -d "$XDG_DATA_HOME" '
                '&& test -d "$XDG_CACHE_HOME" && test -d "$XDG_CONFIG_HOME" || exit 37\n'
                'printf "%s\\n" "$FAKE_GODOT_LOG"\n'
                'exit "$FAKE_GODOT_EXIT"\n'
            )
            engine.chmod(0o755)
            pack = work / "fixture.pck"
            pack.write_bytes(b"not a real game export")
            result = subprocess.run(
                ["bash", str(ROOT / "tools/run_district_world_stress.sh"), str(engine), str(pack)],
                text=True, capture_output=True, timeout=5, check=False, env={
                    **os.environ, "FAKE_GODOT_LOG": "\n".join(log), "FAKE_GODOT_EXIT": str(exit_status),
                },
            )
            self.assertEqual(result.returncode == 0, expected, result.stdout + result.stderr)
            if not expected and exit_status == 0:
                self.assertIn("World stress gate failed", result.stderr)

    def test_accepts_one_complete_report(self):
        self.run_fixture([REPORT, DONE], True)
        self.run_fixture([*EXPECTED_WEBRTC, REPORT, DONE], True)

    def test_invalid_completion(self):
        for log in ([], ["WORLD_STRESS 8/9"], ["WORLD_STRESS 12/11"], ["WORLD_STRESS 0/0"],
                    ["WORLD_STRESS 9/9 trailing"], ["WORLD_STRESS 09/09"],
                    [DONE, DONE], ["WORLD_STRESS disrupted", DONE],
                    ["\tWORLD_STRESS 9/9", DONE], ["WORLD_STRESS", DONE], ["WORLD_STRESS\t9/9", DONE]):
            with self.subTest(log=log):
                self.run_fixture([REPORT, *log], False)

    def test_rejects_partial_error_and_process_failure(self):
        for prefix in ("SCRIPT ERROR: oops", "Parse Error: oops",
                       "ERROR: Resource file not found: res://assets/characters/player.glb",
                       "FAIL one native test", EXPECTED_WEBRTC[0]):
            with self.subTest(prefix=prefix):
                self.run_fixture([prefix, REPORT, DONE], False)
        self.run_fixture([*EXPECTED_WEBRTC, "ERROR: unexpected failure", REPORT, DONE], False)
        self.run_fixture([REPORT, DONE], False, exit_status=3)

    def test_metrics_are_required_and_bounded(self):
        for reports in ([], [REPORT, REPORT], ["WORLD_STRESS_METRICS {invalid}"],
                        [" WORLD_STRESS_METRICS {}", REPORT], ["WORLD_STRESS_METRICS", REPORT],
                        ["WORLD_STRESS_METRICS {}"],
                        ["WORLD_STRESS_METRICS " + json.dumps(dict(METRICS, peak_timber_compounds=10))],
                        ["WORLD_STRESS_METRICS " + json.dumps(dict(METRICS, native_sign_contacts=26))]):
            with self.subTest(reports=reports):
                self.run_fixture([*reports, DONE], False)
