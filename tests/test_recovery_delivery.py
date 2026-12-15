"""Adversarial offline fixtures for the source16 recovery collector.

These tests perform no API requests, builds, emulator starts, or soak reruns.
The initial cloud-authored checkpoint has not executed them; a runner must.
"""
from __future__ import annotations

import copy
import contextlib
import hashlib
import importlib.util
import io
import json
import random
from pathlib import Path
import stat
import tempfile
import unittest
import urllib.error
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED, ZIP_STORED, BadZipFile

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("recovery_delivery", ROOT / "tools/recovery_delivery.py")
MODULE = importlib.util.module_from_spec(SPEC)
# dataclasses resolves annotations through sys.modules.
import sys
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)
R = MODULE


def run_fixture():
    return {
        "id": R.RUN_ID, "head_sha": R.SOURCE_COMMIT, "status": "completed",
        "conclusion": "success", "workflow_id": R.WORKFLOW_ID,
        "path": ".github/workflows/android.yml", "event": "push",
        "head_branch": "feature/orom-sarband", "run_attempt": R.RUN_ATTEMPT,
        "repository": {"id": R.REPOSITORY_ID, "full_name": R.REPOSITORY, "private": False},
        "head_repository": {"id": R.REPOSITORY_ID},
    }


def artifact_fixture(name, number, data=b"archive"):
    return {
        "id": number, "name": name, "expired": False, "size_in_bytes": len(data),
        "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
        "archive_download_url": R.API_ROOT + "/actions/artifacts/" + str(number) + "/zip",
        "workflow_run": {
            "id": R.RUN_ID, "head_sha": R.SOURCE_COMMIT,
            "repository_id": R.REPOSITORY_ID, "head_repository_id": R.REPOSITORY_ID,
        },
    }


def artifact_index():
    rows = [artifact_fixture(name, i + 10) for i, name in enumerate(R.ARTIFACTS)]
    # The real source workflow also uploads prepared-assets. It must be ignored.
    rows.append(artifact_fixture("orom-prepared-assets", 50))
    return {"total_count": len(rows), "artifacts": rows}


def jobs_fixture():
    return {"total_count": 2, "jobs": [
        {"name": name, "id": R.JOB_IDS[name], "run_id": R.RUN_ID,
         "head_sha": R.SOURCE_COMMIT, "run_attempt": 1,
         "status": "completed", "conclusion": "success"}
        for name in R.JOBS
    ]}


class Response:
    def __init__(self, body=b"", status=200, headers=None):
        self.body = io.BytesIO(body)
        self.status = status
        self.headers = headers or {}
        self.closed = False

    def getcode(self):
        return self.status

    def read(self, size):
        return self.body.read(size)

    def close(self):
        self.closed = True
        self.body.close()


class Opener:
    def __init__(self, responses):
        self.responses = list(responses)
        self.requests = []

    def open(self, request, timeout):
        self.requests.append((request, timeout))
        response = self.responses.pop(0)
        if isinstance(response, Exception):
            raise response
        return response


class IdentityTests(unittest.TestCase):
    def test_five_allowlisted_not_six_downloads(self):
        selected = R.select_artifacts(artifact_index())
        self.assertEqual(tuple(row["name"] for row in selected), R.ARTIFACTS)
        self.assertNotIn("orom-prepared-assets", [row["name"] for row in selected])

    def test_prepared_selector_is_explicit_and_separate(self):
        before = R.ARTIFACTS
        rows = R.select_artifacts(artifact_index(), names=("orom-prepared-assets",))
        self.assertEqual([row["name"] for row in rows], ["orom-prepared-assets"])
        self.assertEqual(R.ARTIFACTS, before)
        self.assertEqual(len(R.select_artifacts(artifact_index())), 5)

    def test_wrong_source_and_fork_rejected(self):
        for key, value in (("head_sha", "f" * 40), ("repository_id", 123),
                           ("head_repository_id", 123), ("id", R.RUN_ID + 1)):
            with self.subTest(key=key):
                index = artifact_index()
                index["artifacts"][0]["workflow_run"][key] = value
                with self.assertRaises(R.Refusal):
                    R.select_artifacts(index)

    def test_missing_and_duplicate_required_names_rejected(self):
        index = artifact_index()
        index["artifacts"].pop(0)
        with self.assertRaises(R.Refusal):
            R.select_artifacts(index)
        index = artifact_index()
        index["artifacts"].append(copy.deepcopy(index["artifacts"][0]))
        with self.assertRaises(R.Refusal):
            R.select_artifacts(index)

    def test_unknown_digest_expired_and_oversize_rejected(self):
        for key, value in (("digest", None), ("digest", "sha256:" + "g" * 64),
                           ("expired", True), ("expired", None), ("size_in_bytes", True),
                           ("size_in_bytes", 2 * 1024 ** 3),
                           ("archive_download_url", "https://attacker.invalid/file")):
            with self.subTest(key=key, value=value):
                index = artifact_index()
                index["artifacts"][0][key] = value
                with self.assertRaises(R.Refusal):
                    R.select_artifacts(index)

    def test_aggregate_download_budget_rejected(self):
        with self.assertRaises(R.Refusal):
            R.select_artifacts(artifact_index(), R.Limits(total_archive_bytes=20))

    def test_only_original_completed_successful_run(self):
        self.assertEqual(R.validate_run(run_fixture())["id"], R.RUN_ID)
        for key, value in (("status", "in_progress"), ("conclusion", "failure"),
                           ("head_sha", "0" * 40), ("run_attempt", 2),
                           ("path", ".github/workflows/other.yml"),
                           ("workflow_id", 7), ("event", "pull_request")):
            with self.subTest(key=key):
                run = run_fixture()
                run[key] = value
                with self.assertRaises(R.Refusal):
                    R.validate_run(run)

    def test_pinned_job_identity_and_attempt(self):
        self.assertEqual(set(R.select_jobs(jobs_fixture(), 1)), set(R.JOBS))
        for key, value in (("id", 9), ("run_attempt", 2), ("head_sha", "f" * 40),
                           ("conclusion", "cancelled"), ("status", "in_progress")):
            with self.subTest(key=key):
                data = jobs_fixture()
                data["jobs"][0][key] = value
                with self.assertRaises(R.Refusal):
                    R.select_jobs(data, 1)

    def test_wrong_repository_run_rejected(self):
        run = run_fixture()
        run["repository"]["full_name"] = "someone/orom-game"
        with self.assertRaises(R.Refusal):
            R.validate_run(run)


class NetworkTests(unittest.TestCase):
    def test_signed_redirect_never_receives_authorization(self):
        payload = b"the exact archive bytes"
        redirect = "https://production-artifact.blob.core.windows.net/a?sig=SECRET"
        opener = Opener([
            Response(status=302, headers={"Location": redirect}),
            Response(payload, headers={"Content-Length": str(len(payload))}),
        ])
        client = R.GitHub("scoped-test-token", opener=opener)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "archive.zip"
            receipt = client.download(R.API_ROOT + "/actions/artifacts/10/zip", path, 100,
                                      expected_size=len(payload))
            self.assertEqual(path.read_bytes(), payload)
        first, second = [row[0] for row in opener.requests]
        self.assertEqual(first.get_header("Authorization"), "Bearer scoped-test-token")
        self.assertIsNone(second.get_header("Authorization"))
        self.assertIsNone(second.get_header("Cookie"))
        self.assertNotIn("SECRET", json.dumps(receipt))
        self.assertEqual(receipt["sha256"], hashlib.sha256(payload).hexdigest())

    def test_storage_http_and_unknown_hosts_rejected_before_request(self):
        for url in ("http://good.blob.core.windows.net/a?sig=SECRET",
                    "https://api.github.com.attacker.invalid/a",
                    "https://127.0.0.1/a", "https://attacker.invalid/a",
                    "https://name:password@ok.blob.core.windows.net/a"):
            with self.subTest(url=url):
                opener = Opener([Response(status=302, headers={"Location": url})])
                client = R.GitHub("token", opener=opener)
                with tempfile.TemporaryDirectory() as directory:
                    with self.assertRaises(R.Refusal) as error:
                        client.download(R.API_ROOT + "/actions/artifacts/10/zip",
                                        Path(directory) / "bad", 100)
                self.assertNotIn("SECRET", str(error.exception))
                self.assertEqual(len(opener.requests), 1)

    def test_repository_api_cannot_be_substituted(self):
        client = R.GitHub("token", opener=Opener([]))
        for url in ("http://api.github.com/repos/" + R.REPOSITORY + "/actions",
                    "https://api.github.com/repos/other/repo/actions",
                    "https://example.invalid/repos/" + R.REPOSITORY + "/actions"):
            with self.subTest(url=url), self.assertRaises(R.Refusal):
                client.json(url)

    def test_metadata_redirect_refused(self):
        opener = Opener([Response(status=302, headers={
            "Location": "https://ok.blob.core.windows.net/a?sig=SECRET"})])
        with self.assertRaises(R.Refusal):
            R.GitHub("token", opener=opener).json(R.API_ROOT + "/actions/runs/1")
        self.assertEqual(len(opener.requests), 1)

    def test_unknown_transport_diagnostic_remains_generic(self):
        error = urllib.error.HTTPError("https://ok.blob.core.windows.net/a?sig=SECRET",
                                       403, "Bearer PRIVATE", {}, None)
        diagnostic = R.failure_diagnostic(error)
        self.assertEqual(diagnostic, "HTTPError")
        self.assertNotIn("SECRET", diagnostic)
        self.assertNotIn("PRIVATE", diagnostic)

    def test_http_error_never_discloses_signed_url(self):
        error = urllib.error.HTTPError("https://ok.blob.core.windows.net/a?sig=SECRET",
                                       403, "Forbidden", {}, None)
        opener = Opener([error])
        with self.assertRaises(R.Refusal) as result:
            R.GitHub("token", opener=opener).json(R.API_ROOT + "/actions/runs/1")
        self.assertEqual(str(result.exception), "GitHub/storage HTTP status 403")

    def test_truncated_or_extra_bytes_do_not_become_valid_archive(self):
        for data, length in ((b"short", 10), (b"too much", 3)):
            with self.subTest(data=data):
                client = R.GitHub("token", opener=Opener([Response(data)]))
                with tempfile.TemporaryDirectory() as directory:
                    with self.assertRaises(R.Refusal):
                        client.download(R.API_ROOT + "/actions/artifacts/10/zip",
                                        Path(directory) / "partial", 100,
                                        expected_size=length)

    def test_content_length_bound_precedes_body_read(self):
        response = Response(b"x", headers={"Content-Length": "9999999999"})
        client = R.GitHub("token", opener=Opener([response]))
        with self.assertRaises(R.Refusal):
            client.json(R.API_ROOT + "/actions/runs/1")
        self.assertTrue(response.closed)

    def test_collection_timeout_is_enforced(self):
        clock = [0.0]
        client = R.GitHub("token", limits=R.Limits(collection_seconds=2),
                          opener=Opener([]), clock=lambda: clock[0])
        clock[0] = 3
        with self.assertRaises(R.Refusal):
            client.budget()

    def test_provider_bytes_and_digest_both_required(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "archive"
            path.write_bytes(b"exact")
            row = artifact_fixture(R.ARTIFACTS[0], 10, b"exact")
            R.check_download(path, row)
            row["digest"] = "sha256:" + "0" * 64
            with self.assertRaises(R.Refusal):
                R.check_download(path, row)
            row = artifact_fixture(R.ARTIFACTS[0], 10, b"exact")
            row["size_in_bytes"] += 1
            with self.assertRaises(R.Refusal):
                R.check_download(path, row)


class ArchiveTests(unittest.TestCase):
    def make_zip(self, directory, rows, compression=ZIP_STORED):
        path = Path(directory) / "test.zip"
        with ZipFile(path, "w", compression=compression) as bundle:
            for name, content in rows:
                bundle.writestr(name, content)
        return path

    def test_original_member_bytes_and_crc_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            rows = [("build/a.json", b'{"passed":true}\n'),
                    ("build/picture.png", b"\x89PNG\r\n\x1a\nraw")]
            path = self.make_zip(directory, rows)
            before = path.read_bytes()
            result = R.extract_archive(path, Path(directory) / "extracted")
            self.assertTrue(result["crc_verified"])
            self.assertEqual(path.read_bytes(), before)
            for name, content in rows:
                self.assertEqual((Path(directory) / "extracted" / name).read_bytes(), content)
                self.assertEqual(result["members"][name]["sha256"],
                                 hashlib.sha256(content).hexdigest())

    def test_zip_slip_absolute_windows_and_backslash_rejected(self):
        for name in ("../escape", "/absolute", "C:/root", "dir\\file", "a/../b", "./x"):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                path = self.make_zip(directory, [(name, b"x")])
                target = Path(directory) / "extracted"
                with self.assertRaises(R.Refusal):
                    R.extract_archive(path, target)
                self.assertFalse(target.exists())

    def test_private_signing_or_environment_files_rejected(self):
        for name in (".ci-test-signing/orom-debug.keystore", "a/key.jks", ".env",
                     ".env.local", "a/.ssh/id_ed25519", "certificate.p12"):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                path = self.make_zip(directory, [(name, b"PRIVATE")])
                with self.assertRaises(R.Refusal):
                    R.archive_preflight(path)

    def test_symlink_and_fifo_rejected(self):
        for mode in (stat.S_IFLNK | 0o777, stat.S_IFIFO | 0o600):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                member = ZipInfo("linked")
                member.create_system = 3
                member.external_attr = mode << 16
                path = self.make_zip(directory, [(member, b"../secret")])
                with self.assertRaises(R.Refusal):
                    R.archive_preflight(path)

    def test_duplicate_case_collision_and_file_parent_rejected(self):
        for names in (("A.json", "a.json"), ("parent", "parent/child")):
            with self.subTest(names=names), tempfile.TemporaryDirectory() as directory:
                path = self.make_zip(directory, [(name, b"x") for name in names])
                with self.assertRaises(R.Refusal):
                    R.archive_preflight(path)

    def test_member_and_expansion_bounds_before_extract(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.make_zip(directory, [("a", b"12345"), ("b", b"12345")])
            for limits in (R.Limits(member_bytes=4), R.Limits(expanded_bytes=9),
                           R.Limits(members=1)):
                with self.subTest(limits=limits), self.assertRaises(R.Refusal):
                    R.archive_preflight(path, limits)
        with tempfile.TemporaryDirectory() as directory:
            path = self.make_zip(directory, [("huge", b"0" * 100000)], ZIP_DEFLATED)
            with self.assertRaises(R.Refusal):
                R.archive_preflight(path, R.Limits(expansion_ratio=5))

    def test_existing_extraction_cannot_be_overwritten(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.make_zip(directory, [("proof", b"replacement")])
            target = Path(directory) / "extracted"
            target.mkdir()
            (target / "proof").write_bytes(b"retained")
            with self.assertRaises(R.Refusal):
                R.extract_archive(path, target)
            self.assertEqual((target / "proof").read_bytes(), b"retained")

    def test_bad_crc_refuses_completion(self):
        with tempfile.TemporaryDirectory() as directory:
            path = self.make_zip(directory, [("proof", b"UNIQUE-ORIGINAL-PAYLOAD")])
            content = bytearray(path.read_bytes())
            content[content.index(b"UNIQUE-ORIGINAL-PAYLOAD")] ^= 1
            path.write_bytes(content)
            with self.assertRaises(BadZipFile):
                R.extract_archive(path, Path(directory) / "extracted")


class OutputSafetyTests(unittest.TestCase):
    def test_existing_output_is_not_modified_even_to_record_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            original = root / "existing-proof"
            original.mkdir()
            (original / "retained.json").write_bytes(b"immutable")
            with contextlib.redirect_stderr(io.StringIO()):
                result = R.main(["--repo", str(ROOT), "--output", str(original),
                                 "--apksig-jar", str(root / "missing.jar")])
            self.assertEqual(result, 2)
            self.assertEqual(sorted(path.name for path in original.iterdir()), ["retained.json"])
            self.assertEqual((original / "retained.json").read_bytes(), b"immutable")

    def test_missing_jar_does_not_create_output(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "untouched"
            with contextlib.redirect_stderr(io.StringIO()):
                result = R.main(["--repo", str(ROOT), "--output", str(target)])
            self.assertEqual(result, 2)
            self.assertFalse(target.exists())


class PreviewTests(unittest.TestCase):
    def fixture(self, directory):
        from PIL import Image
        ci = Path(directory) / "ci"
        ci.mkdir()
        for name in R.ARTIFACTS:
            (ci / name).mkdir()
            R.fresh_json(ci / (name + "-receipt.json"), {"id": 10, "name": name})
        for name in ("verified-run.json", "artifact-provider-index.json", "workflow-job-audit.json"):
            R.fresh_json(ci / name, {"fixture": True})
        artifact = "orom-build-evidence"
        members = {}
        for seed, name in enumerate(("phone-close-after-home.png", "scene.png")):
            path = ci / artifact / name
            Image.frombytes("RGB", (140, 140), random.Random(seed).randbytes(140 * 140 * 3)).save(path)
            members[name] = {"bytes": path.stat().st_size, "sha256": R.sha256(path)}
        proof = {"apk": {"sha256": "1" * 64}, "signature": {"verified": True},
                 "packaged_notice_count": 13, "native_gate_reports": [],
                 "required_gate_proof": {"required_reports": {}},
                 "artifact_archive_proof": {artifact: {"members": members}}}
        receipts = {artifact: {"id": 10, "downloaded_zip_sha256": "2" * 64}}
        controller = {"controller_commit": "3" * 40, "recovery_workflow_run_id": 99}
        return ci, proof, receipts, controller

    def test_new_feature_original_png_prioritized_under_budget(self):
        with tempfile.TemporaryDirectory() as directory:
            ci, proof, receipts, controller = self.fixture(directory)
            output = Path(directory) / "preview"
            result = R.preview(ci, output, proof, receipts, controller, maximum=600 * 1024)
            new = "orom-build-evidence/phone-close-after-home.png"
            self.assertIn(new, [row["path"] for row in result["files"]])
            self.assertIn("orom-build-evidence/scene.png",
                          [row["path"] for row in result["omitted"]])
            self.assertEqual((output / new).read_bytes(), (ci / new).read_bytes())
            self.assertEqual(result["review_status"], "pending")
            self.assertEqual(sum(path.stat().st_size for path in output.rglob("*")
                                 if path.is_file()) <= 600 * 1024, True)
            self.assertFalse((ci / "visual-inspection.json").exists())
            actual = {str(path.relative_to(output)) for path in output.rglob("*") if path.is_file()}
            self.assertEqual(actual, {row["path"] for row in result["files"]} | {"PREVIEW_MANIFEST.json"})

    def test_image_not_matching_original_archive_inventory_refused(self):
        with tempfile.TemporaryDirectory() as directory:
            ci, proof, receipts, controller = self.fixture(directory)
            proof["artifact_archive_proof"]["orom-build-evidence"]["members"][
                "phone-close-after-home.png"]["sha256"] = "0" * 64
            with self.assertRaises(R.Refusal):
                R.preview(ci, Path(directory) / "preview", proof, receipts, controller)
            self.assertFalse((Path(directory) / "preview" / "PREVIEW_MANIFEST.json").exists())


class SourceLogAuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Actual committed verifier, not a permissive stand-in. The checkout
        # must contain the source16 Git object (fetch-depth0 or explicit fetch).
        cls.assembler, cls.identity = R.exact_assembler(ROOT)

    def make_logs(self, root, line="OROM_EXISTING_GATE_OK\n"):
        for name in R.ARTIFACTS[1:]:
            path = root / name
            path.mkdir()
            (path / "actual.log").write_text(line)
        (root / "workflow-job.log").write_text(line)
        (root / "workflow-soak-job.log").write_text(line)

    def test_exact_source16_verifier_loaded_from_git(self):
        self.assertEqual(self.identity["source_commit"], R.SOURCE_COMMIT)
        self.assertEqual(self.identity["git_blob"], "de7f75c6afbc2e4b4cfaa592027c810f76f8b4ee")
        self.assertEqual(tuple(self.assembler.ARTIFACTS), R.ARTIFACTS)

    def test_both_job_logs_scanned_before_acceptance(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.make_logs(root)
            jobs = {row["name"]: row for row in jobs_fixture()["jobs"]}
            result = R.audit_logs(self.assembler, root, jobs)
            self.assertTrue(result["raw_runtime_logs_accepted"])
            self.assertIn("build", result["audits"])
            self.assertIn("offline-session-soak", result["audits"])
            (root / "workflow-soak-job.log").write_text("ERROR: actual late teardown failure\n")
            with self.assertRaises(self.assembler.Refusal):
                R.audit_logs(self.assembler, root, jobs)

    def test_success_marker_does_not_hide_later_resource_leak(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.make_logs(root)
            (root / "orom-build-evidence" / "actual.log").write_text(
                "OROM_PRODUCT_HERD_CAPTURE_OK\nWARNING: ObjectDB instances leaked\n"
                "ERROR: 6 resources still in use at exit\n")
            with self.assertRaises(self.assembler.Refusal):
                R.audit_logs(self.assembler, root,
                             {row["name"]: row for row in jobs_fixture()["jobs"]})

    def test_actual_late_teardown_reason_survives_safe_diagnostic(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.make_logs(root)
            (root / "workflow-soak-job.log").write_text(
                "OROM_OFFLINE_SOAK_OK\nERROR: 6 resources still in use at exit\n")
            with self.assertRaises(self.assembler.Refusal) as failure:
                R.audit_logs(self.assembler, root,
                             {row["name"]: row for row in jobs_fixture()["jobs"]})
            diagnostic = R.failure_diagnostic(failure.exception)
            self.assertIn("Source16 verifier:", diagnostic)
            self.assertIn("6 resources still in use at exit", diagnostic)
            self.assertIn("workflow-soak-job.log:2", diagnostic)

    def test_known_verifier_reason_redacts_signed_urls_and_tokens(self):
        error = self.assembler.Refusal(
            "APK evidence rejected at step 7: https://example.blob.core.windows.net/a?sig=SIGNEDSECRET "
            "Authorization: Bearer TOKENVALUE access_token=BARESECRET "
            "github_pat_PRIVATEVALUE ghp_PRIVATEVALUE\n" + "x" * 3000)
        diagnostic = R.failure_diagnostic(error)
        self.assertIn("APK evidence rejected at step 7", diagnostic)
        for secret in ("SIGNEDSECRET", "TOKENVALUE", "BARESECRET", "PRIVATEVALUE",
                       "https://", "\n"):
            self.assertNotIn(secret, diagnostic)
        self.assertLessEqual(len(diagnostic), 2000)
        self.assertIn("[redacted URL]", diagnostic)

    def test_literal_error_grep_command_is_not_false_runtime_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.make_logs(root)
            (root / "workflow-job.log").write_text(
                "2026-12-15T12:00:00Z if grep -Ei 'SCRIPT ERROR|ERROR:' build/x.log; then exit 1; fi\n"
                "2026-12-15T12:00:01Z OROM_DONE_OK\n")
            result = R.audit_logs(self.assembler, root,
                                  {row["name"]: row for row in jobs_fixture()["jobs"]})
            self.assertTrue(result["raw_runtime_logs_accepted"])


if __name__ == "__main__":
    unittest.main()
