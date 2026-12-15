"""Actual observed EROFS cleanup failure must never hide a diagnostic failure."""
import errno
from pathlib import Path
import tempfile
import unittest
from unittest import mock

from tools.recovery_lan_service import restore_runtime


class DiagnosticRestorationTests(unittest.TestCase):
    def test_restoration_checks_the_actual_original_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "runtime.gd"
            path.write_bytes(b"temporary instrumentation")
            report = {"passed": False, "error": "native invocation failed"}
            self.assertTrue(restore_runtime(path, b"original source", report))
            self.assertEqual(path.read_bytes(), b"original source")
            self.assertFalse(report["checkout_quarantined"])
            self.assertFalse(report["passed"])
            self.assertEqual(report["error"], "native invocation failed")

    def test_readonly_disk_retains_both_failures_and_quarantines_checkout(self):
        path = mock.Mock(spec=Path)
        path.write_bytes.side_effect = OSError(errno.EROFS, "Read-only file system")
        report = {"passed": True, "error": "launcher interrupted"}
        self.assertFalse(restore_runtime(path, b"original", report))
        self.assertFalse(report["passed"])
        self.assertTrue(report["checkout_quarantined"])
        self.assertEqual(report["restoration_errno"], errno.EROFS)
        self.assertEqual(report["error"], "launcher interrupted")
        path.read_bytes.assert_not_called()

    def test_successful_write_call_with_wrong_readback_is_rejected(self):
        path = mock.Mock(spec=Path)
        path.write_bytes.return_value = 8
        path.read_bytes.return_value = bytes(8)
        report = {"passed": True}
        self.assertFalse(restore_runtime(path, b"original", report))
        self.assertFalse(report["passed"])
        self.assertTrue(report["checkout_quarantined"])


if __name__ == "__main__":
    unittest.main()
