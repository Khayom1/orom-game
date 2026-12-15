"""Meaningful refusal cases for complete-day and source/privacy evidence."""
import importlib.util
import copy
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location("session_soak", Path(__file__).resolve().parents[1] / "tools/run_session_soak.py")
soak = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(soak)


class SoakAcceptanceTests(unittest.TestCase):
    def evidence(self):
        return {"source_commit": "a" * 40, "passed": True, "completed": True,
                "duration_required_seconds": 1440, "samples_written": 25,
                "last": {"elapsed_seconds": 1440.03}, "failures": {}, "checks": [{"passed": True}]}

    def heartbeats(self):
        return [{"pid": 123, "process_elapsed_seconds": float(second),
                 "utc": "2026-12-15T12:00:00+00:00", "owned_ip_sockets": [],
                 "metrics": {"VmRSS_kib": 250000, "VmHWM_kib": 250000, "VmSize_kib": 900000, "Threads": 12}}
                for second in range(0, 1441, 5)]

    def errors(self, native=None, log=None, **overrides):
        values = dict(native=native or self.evidence(), raw_log=soak.MARKER if log is None else log,
                      exit_code=0, source_stable=True, engine_stable=True,
                      heartbeat_rows=self.heartbeats(), observer_error="")
        values.update(overrides)
        return soak.acceptance_errors(**values)

    def test_complete_clean_evidence_is_accepted(self):
        self.assertEqual(self.errors(), [])

    def test_twenty_minute_partial_cannot_be_a_complete_day(self):
        value = self.evidence(); value.update(completed=False, samples_written=21)
        value["last"]["elapsed_seconds"] = 1200.003
        self.assertGreaterEqual(len(self.errors(value)), 3)

    def test_success_marker_cannot_hide_teardown_resource_error(self):
        self.assertTrue(self.errors(log=soak.MARKER + "\nERROR: 6 resources still in use at exit"))

    def test_crash_or_watchdog_cannot_pass(self):
        self.assertTrue(self.errors(exit_code=-11))
        self.assertTrue(self.errors(observer_error="minute heartbeat stopped"))

    def test_source_or_engine_change_cannot_pass(self):
        self.assertTrue(self.errors(source_stable=False))
        self.assertTrue(self.errors(engine_stable=False))

    def test_unrequested_socket_or_absent_observer_cannot_pass(self):
        self.assertTrue(self.errors(heartbeat_rows=[]))
        rows=self.heartbeats();rows[10]["owned_ip_sockets"]=[{"protocol": "udp"}]
        self.assertTrue(self.errors(heartbeat_rows=rows))

    def test_one_row_truncated_tail_and_late_start_cannot_cover_a_day(self):
        rows=self.heartbeats()
        for invalid in (rows[:1], rows[:-5], rows[4:]):
            self.assertTrue(self.errors(heartbeat_rows=invalid))

    def test_reordered_duplicate_or_missing_heartbeat_interval_is_rejected(self):
        rows=self.heartbeats()
        for invalid in (rows[::-1], rows[:10]+[rows[9]]+rows[10:], rows[:10]+rows[14:]):
            self.assertTrue(self.errors(heartbeat_rows=invalid))

    def test_missing_socket_readout_pid_change_and_nan_cannot_pass(self):
        for field,value in (("owned_ip_sockets",None),("pid",456),("process_elapsed_seconds",float("nan"))):
            rows=copy.deepcopy(self.heartbeats());rows[10][field]=value
            self.assertTrue(self.errors(heartbeat_rows=rows))

    def test_bounded_host_scheduling_jitter_is_accepted(self):
        # Drop one nominal observation: the actual ten-second gap is retained,
        # accepted and remains explicitly sampled absence, never packet capture.
        rows=self.heartbeats();del rows[10]
        self.assertEqual(self.errors(heartbeat_rows=rows),[])

    def test_failed_native_invariant_cannot_pass(self):
        value = self.evidence(); value["checks"] = [{"passed": False}]
        self.assertTrue(self.errors(value))

    def test_command_keeps_real_time_and_normal_mode(self):
        command = soak.native_command(Path("/engine/godot"), Path("/project"))
        self.assertEqual(command, ["/engine/godot", "--headless", "--verbose", "--audio-driver", "Dummy", "--path", "/project", "--script", "res://qa/session_soak.gd"])
        self.assertNotIn("--fixed-fps", command)
        self.assertNotIn("--android-test", command)
        self.assertNotIn("--smoke-test", command)

    def test_only_socket_inodes_owned_by_observed_process_are_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            proc = Path(directory); (proc / "fd").mkdir(); (proc / "net").mkdir()
            os.symlink("socket:[123]", proc / "fd/7")
            row = "0: 0100007F:6001 00000000:0000 07 00000000:00000000 00:00000000 00000000 1000 0 {inode}"
            for protocol in ("tcp", "tcp6", "udp", "udp6"):
                lines = ["sl local_address rem_address st tx_queue tr tm->when retrnsmt uid timeout inode"]
                lines.append(row.format(inode=999))
                if protocol == "udp": lines.append(row.format(inode=123))
                (proc / "net" / protocol).write_text("\n".join(lines) + "\n")
            found = soak.owned_ip_sockets(proc)
            self.assertEqual(len(found), 1)
            self.assertEqual(found[0]["inode"], "123")
            self.assertEqual(found[0]["protocol"], "udp")

    def test_exact_git_source_and_prepared_asset_mutation_are_detected(self):
        with tempfile.TemporaryDirectory() as directory:
            repo = Path(directory); (repo / "assets").mkdir()
            (repo / "source.gd").write_text("extends Node\n")
            (repo / ".gitignore").write_text("assets/prepared.bin\n")
            def git(*args):
                return subprocess.check_output(["git", *args], cwd=repo, stderr=subprocess.DEVNULL, text=True).strip()
            git("init"); git("add", ".")
            git("-c", "user.name=SoakTest", "-c", "user.email=test@example.invalid", "commit", "-m", "fixture")
            commit = git("rev-parse", "HEAD")
            prepared = repo / "assets/prepared.bin"; prepared.write_bytes(b"real prepared asset")
            first = soak.source_inventory(repo, commit)
            prepared.write_bytes(b"changed bytes")
            second = soak.source_inventory(repo, commit)
            self.assertNotEqual(first["prepared_assets"], second["prepared_assets"])
            (repo / "source.gd").write_text("extends Node3D\n")
            with self.assertRaises(ValueError): soak.source_inventory(repo, commit)
            with self.assertRaises(ValueError): soak.source_inventory(repo, "0" * 40)


if __name__ == "__main__":
    unittest.main()
