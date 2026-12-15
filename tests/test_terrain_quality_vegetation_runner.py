"""Real short process/receipt failure tests; these never launch a game engine."""
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import terrain_quality_vegetation_run as runner


class OwnedProcessTests(unittest.TestCase):
    def run_child(self, script, timeout=2):
        with tempfile.TemporaryDirectory(prefix="terrain-vegetation-control-") as folder:
            log = Path(folder) / "child.log"
            result = runner.run_owned([sys.executable, "-u", "-c", script], folder,
                                      os.environ.copy(), log, timeout)
            return result, log.read_text()

    def test_normal_child_is_waited_and_log_is_retained(self):
        result, log = self.run_child("print('real child completed')")
        self.assertEqual(result["exit_code"], 0)
        self.assertFalse(result["timed_out"])
        self.assertIsNone(result["wrapper_error"])
        self.assertEqual(result["remaining_owned_group"], [])
        self.assertIn("real child completed", log)

    def test_timeout_reaps_only_the_owned_group(self):
        sentinel = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(10)"], start_new_session=True)
        try:
            script = "import signal,sys,time; signal.signal(signal.SIGTERM,lambda *_:(print('child received TERM',flush=True),sys.exit(0))); print('waiting'); time.sleep(10)"
            result, log = self.run_child(script, timeout=.1)
            self.assertTrue(result["timed_out"])
            self.assertTrue(result["cleanup_signalled"])
            self.assertEqual(result["remaining_owned_group"], [])
            self.assertIn("child received TERM", log, "Child inherited a blocked termination mask")
            self.assertIsNone(sentinel.poll(), "An unrelated process group was touched")
        finally:
            sentinel.terminate()
            sentinel.wait(timeout=2)

    def test_child_descendant_cannot_outlive_successful_parent(self):
        script = "import subprocess,sys; subprocess.Popen([sys.executable,'-c','import time; time.sleep(10)']); print('parent exits')"
        result, log = self.run_child(script)
        self.assertEqual(result["exit_code"], 0)
        self.assertTrue(result["owned_group_before_cleanup"])
        self.assertIn("Owned descendants remained", result["wrapper_error"])
        self.assertTrue(result["cleanup_signalled"])
        self.assertEqual(result["remaining_owned_group"], [])
        self.assertIn("parent exits", log)

    def test_term_and_int_reap_child_and_return_failure_record(self):
        for number in (signal.SIGTERM, signal.SIGINT):
            with self.subTest(signal=number):
                script = f"import os,signal,time; print('sending owned interruption'); os.kill(os.getppid(),{int(number)}); time.sleep(10)"
                result, log = self.run_child(script)
                self.assertEqual(result["interrupted_signal"], int(number))
                self.assertIn("InterruptedError", result["wrapper_error"])
                self.assertEqual(result["remaining_owned_group"], [])
                self.assertIn("sending owned interruption", log)

    def test_late_signal_does_not_discard_completed_native_record(self):
        for number in (signal.SIGTERM, signal.SIGINT):
            @runner.retain_termination_receipt
            def late_signal():
                result, log = self.run_child("print('finished before late signal')")
                os.kill(os.getpid(), number)
                return result, log, list(runner.LATE_SIGNALS)

            result, log, seen = late_signal()
            self.assertEqual(result["exit_code"], 0)
            self.assertEqual(result["remaining_owned_group"], [])
            self.assertIn("finished before late signal", log)
            self.assertEqual(seen[0]["signal"], int(number))


class PreparedInputTests(unittest.TestCase):
    def test_changed_md5_and_unrecorded_native_cache_are_rejected(self):
        with tempfile.TemporaryDirectory(prefix="terrain-vegetation-inputs-") as folder:
            root = Path(folder)
            imported = root / ".godot/imported"
            imported.mkdir(parents=True)
            native = imported / "unit.scn"
            md5 = imported / "unit.md5"
            native.write_bytes(b"explicit controller-test fixture, not a Godot asset")
            md5.write_bytes(b"bound metadata")
            files = {str(path.relative_to(root)): {"bytes": path.stat().st_size,
                      "sha256": hashlib.sha256(path.read_bytes()).hexdigest()} for path in (native, md5)}
            receipt = root / "receipt.json"
            receipt.write_text(json.dumps({"private_checkout": str(root), "target_commit": "a" * 40,
                "no_hardlinks_or_symlinks": True, "independent_inodes": True, "files": files}))
            with patch.object(runner, "ROOT", root):
                self.assertEqual(runner.prepared_inputs(receipt, "a" * 40), files)
                md5.write_bytes(b"changed metadata")
                with self.assertRaisesRegex(ValueError, "input changed"):
                    runner.prepared_inputs(receipt, "a" * 40)
                md5.write_bytes(b"bound metadata")
                (imported / "unrecorded.scn").write_bytes(b"extra")
                with self.assertRaisesRegex(ValueError, "membership changed"):
                    runner.prepared_inputs(receipt, "a" * 40)


if __name__ == "__main__":
    unittest.main()
