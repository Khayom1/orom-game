import copy
from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "tools/jarvis4/lr121-native-readiness/readiness.py"
SPEC = importlib.util.spec_from_file_location("readiness", SCRIPT)
readiness = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(readiness)


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.manifest = readiness.load_manifest(readiness.DEFAULT_MANIFEST)

    def row(self, name):
        return next(row for row in self.manifest["fixtures"] if row["fixture"] == name)

    def gate(self, name, gate):
        return self.row(name)["gates"][gate]

    def reject(self, pattern):
        with self.assertRaisesRegex(readiness.InvalidEvidence, pattern):
            readiness.check_manifest(self.manifest)

    def test_fixture_matrix_distinguishes_reported_target_from_not_run(self):
        claims = readiness.check_manifest(self.manifest)
        self.assertEqual(list(claims), list(readiness.FIXTURES))
        self.assertEqual([x["observed_headless"]["evidence"]["assertions"] for x in claims.values()],
                         [77, 84, 114, 148])
        self.assertEqual(claims["B-phone"]["target_headless"]["status"], "REPORTED_ONLY")
        self.assertEqual(claims["A-touch"]["target_headless"]["status"], "NOT_RUN")

    def test_strict_subject_head_does_not_allow_prefix_or_unreviewed_revision(self):
        for head in ["f6b0717c", "badb14e72cd83151bda7899e79ce3f5b641d9be7", "a" * 40]:
            self.row("A-touch")["head"] = head
            self.reject("changed or inexact subject head")

    def test_complete_unique_abc_set_and_fixed_schema(self):
        original = copy.deepcopy(self.manifest)
        self.manifest["fixtures"].pop()
        self.reject("every reviewed native fixture")
        self.manifest = copy.deepcopy(original)
        self.manifest["fixtures"].append(copy.deepcopy(self.manifest["fixtures"][0]))
        self.reject("unknown or duplicate fixture")
        self.manifest = copy.deepcopy(original)
        self.manifest["fixtures"][0]["fixture"] = "B-handset-change"
        self.reject("unknown or duplicate fixture")
        self.manifest = copy.deepcopy(original)
        self.manifest["schema"] = True
        self.reject("unsupported manifest schema")
        self.manifest = copy.deepcopy(original)
        self.manifest["target_engine"] = readiness.REFERENCE_ENGINE
        self.reject("exact target engine")

    def test_cannot_credit_developer_reference_engine_as_target(self):
        target = self.gate("A-touch", "target_headless")
        target.update(status="RECORDED_PASS", engine=readiness.REFERENCE_ENGINE,
                      evidence={"kind": "pinned_receipt", "assertions": 77})
        self.reject("explicit NOT_RUN")

    def test_headless_scope_cannot_impersonate_device_or_stock_scope(self):
        host = self.gate("C-workshop", "observed_headless")
        host["platform"] = "physical_galaxy_a35"
        self.reject("platform or scope mismatch")
        host["platform"] = "headless_host"
        host["scope"] = "cross_bundle_integration"
        self.reject("platform or scope mismatch")
        host["scope"] = "isolated_fixture"
        host["engine"] = "4.8"
        self.reject("exact recorded native engine")

    def test_not_run_evidence_must_be_absent(self):
        gate = self.gate("C-save-preview", "android_a35")
        gate["engine"] = readiness.TARGET_ENGINE
        self.reject("explicit NOT_RUN")
        gate["engine"] = None
        gate["evidence"] = {}
        self.reject("explicit NOT_RUN")
        gate["evidence"] = None
        gate["status"] = "PASS"
        self.reject("explicit NOT_RUN")

    def test_reported_b_capture_cannot_be_independent_or_claim_a_binary_digest(self):
        gate = self.gate("B-phone", "target_headless")
        gate["status"] = "RECORDED_PASS"
        self.reject("not independent target acceptance")
        gate["status"] = "REPORTED_ONLY"
        gate["evidence"]["binary_sha256"] = readiness.B_REPORT["reported_archive_sha256"]
        self.reject("mismatched author report")
        gate["evidence"]["binary_sha256"] = None
        gate["evidence"]["reported_exit"] = False
        self.reject("mismatched author report")

    def test_assertion_count_is_exact_integer_and_no_free_form_promotion(self):
        gate = self.gate("A-touch", "observed_headless")
        for value in [True, 77.0, 78, "77"]:
            gate["evidence"]["assertions"] = value
            self.reject("mismatched recorded assertion evidence")
        gate["evidence"]["assertions"] = 77
        self.row("A-touch")["claims"] = ["integrated"]
        self.reject("unexpected or missing fields")

    def test_duplicate_keys_and_non_json_constants_never_reach_gate_logic(self):
        for raw, reason in [(b'{"schema":1,"schema":2}', "duplicate JSON key"),
                            (b'{"nested":{"a":0,"a":1}}', "duplicate JSON key"),
                            (b'{"schema":NaN}', "non-JSON number"),
                            (b" " * 40000, "manifest is too large")]:
            with patch.object(Path, "open", return_value=io.BytesIO(raw)):
                with self.assertRaisesRegex(readiness.InvalidEvidence, reason):
                    readiness.load_manifest("pretend-input.json")

    def test_ref_drift_stops_before_reading_an_unapproved_commit(self):
        class Drift:
            def head(self, ref):
                if not ref.startswith("refs/remotes/origin/jarvis4/"):
                    raise AssertionError("wrong remote-tracking namespace")
                return "0" * 40

            def blob(self, *_):
                raise AssertionError("unexpected receipt access")

        with self.assertRaisesRegex(readiness.InvalidEvidence, "moved"):
            readiness.audit(self.manifest, Drift())

    def test_expected_head_with_tampered_bytes_still_fails(self):
        class Tamper:
            def head(self, ref):
                return readiness.FIXTURES["A-touch"][2]

            def blob(self, head, path):
                assert head == readiness.FIXTURES["A-touch"][2]
                assert path == "docs/evidence/jarvis4/lr121-a-native-touch/README.md"
                return ("headless " + readiness.REFERENCE_ENGINE + " **77** checks passed").encode()

        with self.assertRaisesRegex(readiness.InvalidEvidence, "receipt bytes differ"):
            readiness.audit(self.manifest, Tamper())

    def test_blockers_are_separate_and_requires_ready_does_not_print_a_fake_pass(self):
        claims = readiness.check_manifest(self.manifest)
        record = readiness.summarize({k: {} for k in claims}, claims)
        self.assertEqual(record["integration_readiness"], "BLOCKED")
        blockers = {b["id"]: b for b in record["blockers"]}
        self.assertEqual(set(blockers), {"TARGET_ENGINE_HEADLESS", "RENDERED_NATIVE",
                                          "PHYSICAL_ANDROID_A35", "STOCK_CROSS_BUNDLE"})
        self.assertEqual(blockers["TARGET_ENGINE_HEADLESS"]["reported_only"], ["B-phone"])
        self.assertNotIn("B-phone", blockers["TARGET_ENGINE_HEADLESS"]["not_run"])
        self.assertEqual(set(blockers["STOCK_CROSS_BUNDLE"]["not_run"]), set(claims))
        with patch.object(readiness, "LocalGit"), patch.object(readiness, "audit", return_value=record), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(readiness.main(["--repo", ".", "--require-ready"]), 2)
            self.assertEqual(json.loads(out.getvalue())["integration_readiness"], "BLOCKED")
        with patch.object(readiness, "LocalGit"), patch.object(readiness, "audit", side_effect=readiness.InvalidEvidence("moved")), redirect_stderr(io.StringIO()):
            self.assertEqual(readiness.main(["--repo", "."]), 1)

    def test_ambient_git_repo_and_config_selectors_are_not_inherited(self):
        hostile = {k: "override" for k in (
            "GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE",
            "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE",
            "GIT_DISCOVERY_ACROSS_FILESYSTEM", "GIT_CEILING_DIRECTORIES", "GIT_CONFIG",
            "GIT_CONFIG_COUNT", "GIT_CONFIG_KEY_0", "GIT_CONFIG_VALUE_0",
            "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM",
            "GIT_CONFIG_NOSYSTEM", "GIT_NO_LAZY_FETCH", "GIT_ALLOW_PROTOCOL"
        )}
        with patch.dict(os.environ, {"PATH": "/approved/bin", **hostile}, clear=True):
            cleaned = readiness.read_only_git_environment()
        self.assertEqual(cleaned, {
            "PATH": "/approved/bin", "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0",
            "GIT_OPTIONAL_LOCKS": "0", "GIT_ALLOW_PROTOCOL": "", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull,
        })

    def test_nonrepo_or_nested_wrong_path_never_uses_ambient_git_dir(self):
        wrong = ROOT / "docs" / "evidence"
        with patch.dict(os.environ, {"GIT_DIR": str(ROOT / ".git")}), patch.object(subprocess, "run") as run:
            with self.assertRaisesRegex(readiness.InvalidEvidence, "must point to a Git repository root"):
                readiness.LocalGit(wrong)
        run.assert_not_called()

    def test_real_mirror_git_dir_regression_and_stable_approved_stdout(self):
        path = os.environ.get("LR121_EVIDENCE_TEST_REPO")
        if not path:
            self.skipTest("set LR121_EVIDENCE_TEST_REPO to the approved exact local mirror")
        repo_path = Path(path).resolve(strict=True)
        repo = readiness.LocalGit(repo_path)
        repo_git_dir = os.fsdecode(repo._run("rev-parse", "--absolute-git-dir").strip())
        cmd = [sys.executable, str(SCRIPT)]
        baseline = subprocess.run(cmd + ["--repo", str(repo_path)], capture_output=True, check=False, timeout=8)
        self.assertEqual(baseline.returncode, 0, baseline.stderr)
        wrong = subprocess.run(cmd + ["--repo", str(ROOT / "docs" / "evidence")],
                               env=dict(os.environ, GIT_DIR=repo_git_dir), capture_output=True,
                               check=False, timeout=8)
        self.assertEqual(wrong.returncode, 1)
        self.assertEqual(wrong.stdout, b"")
        self.assertIn(b"must point to a Git repository root", wrong.stderr)
        noisy = subprocess.run(cmd + ["--repo", str(repo_path)],
                               env=dict(os.environ, GIT_DIR=str(ROOT / "docs"), GIT_CONFIG_COUNT="1",
                                        GIT_CONFIG_KEY_0="core.bare", GIT_CONFIG_VALUE_0="true"),
                               capture_output=True, check=False, timeout=8)
        self.assertEqual(noisy.returncode, 0, noisy.stderr)
        self.assertEqual(noisy.stdout, baseline.stdout)


if __name__ == "__main__":
    unittest.main()
