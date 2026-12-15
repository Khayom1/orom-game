#!/usr/bin/env python3
"""No-network fixtures for the source16 materialized-file collector."""
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
import urllib.error
import zipfile

SCRIPT = Path(__file__).resolve().parents[1] / "tools/recovery_artifact_ref.py"
SPEC = importlib.util.spec_from_file_location("collector", SCRIPT)
C = importlib.util.module_from_spec(SPEC); SPEC.loader.exec_module(C)
HELPER = C.load_helper(C.default_helper())
TOKEN = "FIXTURE_TOKEN_MUST_NEVER_BE_RETAINED"
URL = "https://files.oaiusercontent.com/file?token=" + TOKEN
NAME = "orom-offline-soak"


def zip_bytes(items):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w", compression=zipfile.ZIP_STORED) as archive:
        for name, contents in items:
            archive.writestr(name, contents)
    return data.getvalue()


def payload(data):
    return {"artifact": {"id": 9, "name": NAME, "expired": False,
            "size_in_bytes": len(data), "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
            "archive_download_url": HELPER.API_ROOT + "/actions/artifacts/9/zip",
            "workflow_run": {"id": C.RUN_ID, "head_sha": C.SOURCE_COMMIT,
                "repository_id": HELPER.REPOSITORY_ID, "head_repository_id": HELPER.REPOSITORY_ID}},
            "download_url": URL}


def writer(data):
    def download(url, path, row):
        assert url == URL
        path.write_bytes(data)
        return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    return download


class Reply(io.BytesIO):
    def __init__(self, data, *, headers=None, status=200):
        super().__init__(data); self.headers = headers or {}; self.status = status
    def getcode(self):
        return self.status


class CollectorTests(unittest.TestCase):
    def collect(self, data, root, value=None):
        return C.collect(value or payload(data), root, NAME, HELPER, downloader=writer(data))

    def test_valid_archive_preserves_source_bytes_crc_and_safe_receipt(self):
        raw = zip_bytes([("SOURCE_COMMIT", C.SOURCE_COMMIT), ("soak/record.json", "{}")])
        value = payload(raw); value["artifact"]["workflow_run"]["untrusted_url"] = URL
        with tempfile.TemporaryDirectory() as directory:
            result = self.collect(raw, directory, value)
            receipt = json.loads(Path(result["receipt"]).read_text())
            self.assertEqual(receipt["files"], 2)
            self.assertTrue(receipt["crc_verified"])
            self.assertEqual(receipt["source_commit"], C.SOURCE_COMMIT)
            self.assertEqual(receipt["workflow_run"]["id"], C.RUN_ID)
            self.assertEqual((Path(directory) / (NAME + ".zip")).read_bytes(), raw)
            for path in Path(directory).rglob("*"):
                if path.is_file(): self.assertNotIn(TOKEN.encode(), path.read_bytes())

    def test_wrong_provider_digest_never_publishes_receipt(self):
        raw = zip_bytes([("record.json", "{}")]); value = payload(raw)
        value["artifact"]["digest"] = "sha256:" + "0" * 64
        with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
            self.collect(raw, directory, value)
        self.assertFalse(Path(directory).exists())

    def test_wrong_source_run_repository_or_endpoint_rejected_before_download(self):
        raw = zip_bytes([("record.json", "{}")])
        edits = [lambda row: row["workflow_run"].update(head_sha="a" * 40),
                 lambda row: row["workflow_run"].update(id=1),
                 lambda row: row["workflow_run"].update(repository_id=1),
                 lambda row: row.update(archive_download_url="https://api.github.com/wrong"),
                 lambda row: row.update(expired=True)]
        for edit in edits:
            value = payload(raw); edit(value["artifact"])
            with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
                C.collect(value, directory, NAME, HELPER, downloader=lambda *_: self.fail("download must not start"))

    def test_archive_traversal_is_refused(self):
        for name in ("../outside", "/outside", "x/../outside", "C:/outside", "x\\outside"):
            raw = zip_bytes([(name, "not trusted")])
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                with self.assertRaises(HELPER.Refusal): self.collect(raw, directory)
                self.assertEqual(list(Path(directory).iterdir()), [])

    def test_symlink_and_special_members_are_refused(self):
        for kind in (stat.S_IFLNK, stat.S_IFIFO):
            item = zipfile.ZipInfo("link"); item.create_system = 3; item.external_attr = (kind | 0o777) << 16
            raw = zip_bytes([(item, "outside")])
            with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
                self.collect(raw, directory)

    def test_crc_failure_does_not_publish_original_or_receipt(self):
        raw = bytearray(zip_bytes([("record.json", "unique-crc-fixture")]))
        raw[raw.index(b"unique-crc-fixture")] ^= 1
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(zipfile.BadZipFile): self.collect(raw, directory)
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_duplicate_and_file_directory_collision_are_refused(self):
        for items in ([('a', '1'), ('A', '2')], [('a', '1'), ('a/b', '2')]):
            with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
                self.collect(zip_bytes(items), directory)

    def test_private_key_is_refused(self):
        with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
            self.collect(zip_bytes([("debug.keystore", "private")]), directory)

    def test_existing_evidence_and_symlink_root_are_not_replaced(self):
        raw = zip_bytes([("record.json", "{}")])
        with tempfile.TemporaryDirectory() as directory:
            self.collect(raw, directory)
            with self.assertRaises(C.Refusal): self.collect(raw, directory)
            outside = Path(directory) / "other"; outside.mkdir()
            alias = Path(directory) / "alias"; alias.symlink_to(outside, target_is_directory=True)
            with self.assertRaises(C.Refusal): self.collect(raw, alias)

    def test_transport_enforces_size_hash_and_no_auth_headers(self):
        raw = zip_bytes([("record.json", "{}")]); seen = []
        class Opener:
            def open(self, request, timeout):
                seen.append(request)
                return Reply(raw, headers={"Content-Length": str(len(raw))})
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "out.zip"
            observed = C.stream_download(URL, path, payload(raw)["artifact"], opener=Opener())
            self.assertEqual(observed["sha256"], hashlib.sha256(raw).hexdigest())
            self.assertNotIn("authorization", {k.lower() for k in seen[0].headers})
            self.assertNotIn("cookie", {k.lower() for k in seen[0].headers})
            row = payload(raw)["artifact"]; row["size_in_bytes"] += 1
            with self.assertRaises(C.Refusal):
                C.stream_download(URL, Path(directory) / "bad.zip", row, opener=Opener())

    def test_url_credentials_and_redirect_escape_are_refused(self):
        for url in ("http://files.oaiusercontent.com/x", "https://user:pass@files.oaiusercontent.com/x",
                    "https://127.0.0.1/x", "https://files.oaiusercontent.com.evil.test/x",
                    "https://api.github.com/x", "https://files.oaiusercontent.com:22/x"):
            with self.subTest(url=url), self.assertRaises(C.Refusal): C.content_url(url)
        class Redirect:
            def open(self, request, timeout):
                return Reply(b"", headers={"Location": "https://evil.test/?secret=" + TOKEN}, status=302)
        with tempfile.TemporaryDirectory() as directory, self.assertRaises(C.Refusal):
            C.stream_download(URL, Path(directory) / "x", payload(b"x")["artifact"], opener=Redirect())

    def test_transport_errors_and_cli_never_echo_input_token(self):
        class Broken:
            def open(self, request, timeout):
                raise urllib.error.URLError(URL)
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(C.Refusal) as caught:
                C.stream_download(URL, Path(directory) / "x", payload(b"x")["artifact"], opener=Broken())
            self.assertNotIn(TOKEN, str(caught.exception))
            row = payload(b"x"); row["artifact"]["workflow_run"]["head_sha"] = "0" * 40
            run = subprocess.run([sys.executable, str(SCRIPT), "--destination", directory, "--name", NAME],
                                 input=json.dumps(row)+"\n", text=True, capture_output=True, timeout=10)
            self.assertNotEqual(run.returncode, 0)
            self.assertNotIn(TOKEN, run.stdout + run.stderr)
            self.assertNotIn("https://", run.stdout + run.stderr)

    def test_byte_and_wall_limits_and_helper_pin_fail_closed(self):
        raw = zip_bytes([("record.json", "{}")]); row = payload(raw)
        row["artifact"]["size_in_bytes"] = C.MAX_BYTES + 1
        with tempfile.TemporaryDirectory() as directory, self.assertRaises(HELPER.Refusal):
            self.collect(raw, directory, row)
        with self.assertRaises(C.Refusal): C.budget(0, lambda: 241)
        with tempfile.TemporaryDirectory() as directory:
            helper = Path(directory) / "fake.py"; helper.write_text('raise RuntimeError("must not execute")')
            with self.assertRaises(C.Refusal): C.load_helper(helper)

    def test_duplicate_json_fields_are_refused(self):
        with self.assertRaises(C.Refusal):
            json.loads('{"artifact":1,"artifact":2}', object_pairs_hook=C.unique_object)


if __name__ == "__main__":
    unittest.main(verbosity=2)
