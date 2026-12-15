"""Adversarial checks for publishing only bounded, unchanged recovery previews."""
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("publisher", ROOT / "tools/publish_recovery_preview.py")
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)
HEAD = "c" * 40
RUN = 12345


class PreviewTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.data = b"original image bytes are copied without transformation"
        (self.root / "view.png").write_bytes(self.data)
        self.manifest = {
            "source_commit": publisher.SOURCE, "run_id": publisher.SOURCE_RUN,
            "controller_commit": HEAD, "recovery_workflow_run_id": RUN,
            "review_status": "pending",
            "files": [{
                "path": "view.png", "bytes": len(self.data), "sha256": publisher.sha256(self.data),
                "kind": "image", "artifact": "orom-native-product-evidence", "artifact_id": 12,
                "archive_sha256": "a" * 64, "member": "build/gameplay-shore.png",
                "source_commit": publisher.SOURCE, "run_id": publisher.SOURCE_RUN,
            }],
        }

    def tearDown(self):
        self.tmp.cleanup()

    def write_manifest(self):
        raw = json.dumps(self.manifest).encode()
        (self.root / "PREVIEW_MANIFEST.json").write_bytes(raw)
        return publisher.sha256(raw)

    def verify(self):
        return publisher.validate_preview(self.root, self.write_manifest(), "technical", HEAD, RUN)

    def test_original_bytes_and_path_mapping(self):
        files, receipt = self.verify()
        self.assertEqual(files["verification/source16/technical/view.png"], self.data)
        self.assertEqual(receipt["review_status"], "pending")

    def test_wrong_source_run_and_controller_rejected(self):
        for key, value in [("source_commit", "b" * 40), ("run_id", 1),
                           ("controller_commit", "d" * 40), ("recovery_workflow_run_id", 2)]:
            with self.subTest(key=key):
                old = self.manifest[key]
                self.manifest[key] = value
                with self.assertRaises(ValueError):
                    self.verify()
                self.manifest[key] = old

    def test_claimed_visual_acceptance_rejected(self):
        self.manifest["review_status"] = "accepted"
        with self.assertRaises(ValueError):
            self.verify()

    def test_manifest_tamper_rejected_before_parsing(self):
        expected = self.write_manifest()
        with (self.root / "PREVIEW_MANIFEST.json").open("ab") as stream:
            stream.write(b" ")
        with self.assertRaises(ValueError):
            publisher.validate_preview(self.root, expected, "technical", HEAD, RUN)

    def test_member_tamper_and_size_change_rejected(self):
        for replacement in [b"x" * len(self.data), b"too short"]:
            (self.root / "view.png").write_bytes(replacement)
            with self.assertRaises(ValueError):
                self.verify()

    def test_traversal_absolute_hidden_and_script_paths_rejected(self):
        for path in ["../game/main.gd", "/tmp/view.png", "C:/view.png", "a/../view.png",
                     "a//view.png", ".git/config.json", "view.py", "signing/key.json",
                     "view\\name.png"]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                publisher.safe_path(path)

    def test_unrecorded_file_and_symlink_rejected(self):
        extra = self.root / "extra.json"
        extra.write_text("{}")
        with self.assertRaises(ValueError):
            self.verify()
        extra.unlink()
        (self.root / "extra").symlink_to(self.root / "view.png")
        with self.assertRaises(ValueError):
            self.verify()

    def test_duplicate_member_and_json_key_rejected(self):
        self.manifest["files"].append(dict(self.manifest["files"][0]))
        with self.assertRaises(ValueError):
            self.verify()
        with self.assertRaises(ValueError):
            publisher.load_json(b'{"files": [], "files": []}')

    def test_image_without_provider_member_identity_rejected(self):
        for key in ["artifact_id", "archive_sha256", "member", "source_commit"]:
            row = self.manifest["files"][0]
            original = row.pop(key)
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify()
            row[key] = original

    def test_oversized_declared_member_rejected_without_large_allocation(self):
        self.manifest["files"][0]["bytes"] = publisher.MAX_FILE + 1
        with self.assertRaises(ValueError):
            self.verify()


class FakeGitHub:
    def __init__(self, *, race=False):
        self.race = race
        self.refs = 0
        self.calls = []

    def api(self, method, tail, body=None):
        self.calls.append((method, tail, body))
        if method == "GET" and tail.startswith("/git/ref/"):
            self.refs += 1
            return {"object": {"sha": ("e" * 40 if self.race and self.refs > 1 else HEAD)}}
        if method == "GET" and tail.startswith("/git/commits/"):
            return {"tree": {"sha": "a" * 40}}
        if tail == "/git/blobs":
            data = base64.b64decode(body["content"], validate=True)
            return {"sha": hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()}
        if tail == "/git/trees":
            return {"sha": "b" * 40}
        if tail == "/git/commits":
            return {"sha": "d" * 40}
        if method == "PATCH":
            return {"object": {"sha": body["sha"]}}
        raise AssertionError((method, tail))


class PublicationTests(unittest.TestCase):
    def test_publication_only_updates_proof_ref_without_force(self):
        github = FakeGitHub()
        result = publisher.publish(github, {"verification/source16/technical/a.json": b"{}"}, HEAD)
        self.assertEqual(result, "d" * 40)
        mutations = [row for row in github.calls if row[0] == "PATCH"]
        self.assertEqual(mutations, [("PATCH", "/git/refs/heads/recovery/orom-16-delivery",
                                     {"sha": "d" * 40, "force": False})])

    def test_racing_branch_change_leaves_ref_untouched(self):
        github = FakeGitHub(race=True)
        with self.assertRaises(ValueError):
            publisher.publish(github, {"verification/source16/technical/a.json": b"{}"}, HEAD)
        self.assertFalse(any(row[0] == "PATCH" for row in github.calls))

    def test_publication_cannot_escape_prefix(self):
        for path in ["game/main.gd", "verification/source16/../game/main.json",
                     "verification/source16/arbitrary/a.json"]:
            github = FakeGitHub()
            with self.subTest(path=path), self.assertRaises(ValueError):
                publisher.publish(github, {path: b"{}"}, HEAD)
            self.assertFalse(any(row[0] == "PATCH" for row in github.calls))


if __name__ == "__main__":
    unittest.main()
