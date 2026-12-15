"""Synthetic adversarial metadata fixtures; no native/render evidence is created.

Binary fixtures exercise Godot's documented4.6 header/dependency format only.
They are not claimed to be loadable authored scene assets. The real published
manifest is separately checked against its pinned Git objects.
"""
import copy
import ctypes
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("integration_pair_under_test", ROOT / "tools/mobile_quality_integration_pair.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def u32(value):
    return struct.pack("<I", value)


def u64(value):
    return struct.pack("<Q", value)


def string(value):
    data = value.encode() + b"\0"
    return u32(len(data)) + data


def resource(dependencies=(), major=4, minor=6, own_uid=0xffffffffffffffff):
    payload = b"".join(u32(x) for x in (0, 0, major, minor, 6))
    payload += string("PackedScene") + u64(0) + u32(3) + u64(own_uid) + b"\0" * 44 + u32(0)
    payload += u32(len(dependencies))
    for path, uid in dependencies:
        payload += string("Texture2D") + string(path) + u64(uid)
    return b"RSRC" + payload + u32(0)


def compressed(data):
    lib = m.zstd_library()
    lib.ZSTD_compressBound.argtypes = [ctypes.c_size_t]
    lib.ZSTD_compressBound.restype = ctypes.c_size_t
    lib.ZSTD_compress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int]
    lib.ZSTD_compress.restype = ctypes.c_size_t
    payload = data[4:]
    capacity = lib.ZSTD_compressBound(len(payload))
    target, source = ctypes.create_string_buffer(capacity), ctypes.create_string_buffer(payload)
    size = lib.ZSTD_compress(target, capacity, source, len(payload), 1)
    if lib.ZSTD_isError(size):
        raise AssertionError("Cannot construct synthetic compressed fixture")
    return b"RSCC" + u32(2) + u32(4096) + u32(len(payload)) + u32(size) + target.raw[:size] + b"RSCC"


class PublishedManifest(unittest.TestCase):
    def setUp(self):
        self.raw = (ROOT / m.MANIFEST_PATH).read_bytes()
        self.value = json.loads(self.raw)

    def test_manifest_bytes_are_pinned(self):
        self.assertEqual(hashlib.sha256(self.raw).hexdigest(), m.MANIFEST_SHA256)
        self.assertEqual(len(m.validate_manifest(self.value)["changes"]), 49)

    def test_manifest_matches_actual_both_published_git_trees(self):
        m.verify_manifest_git(ROOT, self.value)

    def bad(self, change):
        value = copy.deepcopy(self.value)
        change(value)
        with self.assertRaises(m.Refusal):
            m.validate_manifest(value)

    def test_wrong_gameplay_commit_rejected(self):
        self.bad(lambda v: v["integrated"].update(commit="0" * 40))

    def test_wrong_tree_rejected(self):
        self.bad(lambda v: v["integrated"].update(tree="0" * 40))

    def test_removed_source_change_rejected(self):
        self.bad(lambda v: v["changes"].pop())

    def test_duplicate_source_path_rejected(self):
        self.bad(lambda v: v["changes"].__setitem__(1, v["changes"][0]))

    def test_missing_changed_raw_bundle_rejected(self):
        self.bad(lambda v: v["resources"].pop())

    def test_changed_resource_cannot_claim_external_dependency(self):
        self.bad(lambda v: v["resources"][0]["integrated"]["binary"].update(external_resources=[{"path": "res://other.tres"}]))

    def test_missing_uid_metadata_rejected(self):
        self.bad(lambda v: v["context"]["source16"].pop(".godot/uid_cache.bin"))

    def test_omitted_uid_metadata_rejected(self):
        self.bad(lambda v: v["context"]["integrated"].update({".godot/uid_cache.bin": None}))

    def test_resource_loader_coverage_required(self):
        self.bad(lambda v: v["direct_path_loaders"]["integrated"].pop())

    def test_empty_loader_tokens_rejected(self):
        self.bad(lambda v: v["direct_path_loaders"]["integrated"][0].update(tokens=[]))

    def test_wrong_git_blob_is_not_accepted_as_manifest(self):
        value = copy.deepcopy(self.value)
        value["changes"][0]["integrated"]["sha256"] = "1" * 64
        with self.assertRaises(m.Refusal):
            m.verify_manifest_git(ROOT, value)

    def test_old_library_is_unchanged(self):
        self.assertEqual(hashlib.sha256((ROOT / "tools/mobile_quality_profile_pair.py").read_bytes()).hexdigest(), m.PAIR_SHA256)
        self.assertEqual(m.pair.OBSERVER, m.OBSERVER)

    def test_unknown_source_is_rejected_before_io(self):
        with self.assertRaisesRegex(m.Refusal, "Wrong exact gameplay checkout"):
            m.verify_source(Path("/nonexistent-fixture"), "0" * 40)

    def test_controller_checkout_cannot_masquerade_as_game(self):
        with self.assertRaisesRegex(m.Refusal, "Wrong exact gameplay checkout"):
            m.verify_source(ROOT, m.SOURCE16)


class BinaryParser(unittest.TestCase):
    def test_bounded_uncompressed_header(self):
        info = m.binary_info(resource())
        self.assertEqual(info["type"], "PackedScene")
        self.assertEqual(info["engine"], [4, 6])
        self.assertEqual(info["external_resources"], [])

    def test_complete_compressed_blocks_are_decoded(self):
        raw = m.binary_info(resource())
        packed = m.binary_info(compressed(resource()))
        self.assertEqual({k: v for k, v in raw.items() if k != "magic"},
                         {k: v for k, v in packed.items() if k != "magic"})

    def test_wrong_engine_version_rejected(self):
        with self.assertRaises(m.Refusal):
            m.binary_info(resource(minor=5))

    def test_truncated_compressed_block_rejected(self):
        with self.assertRaises(m.Refusal):
            m.binary_info(compressed(resource())[:-8])

    def test_wrong_compression_codec_rejected(self):
        data = bytearray(compressed(resource()))
        data[4:8] = u32(1)
        with self.assertRaises(m.Refusal):
            m.binary_info(bytes(data))

    def test_external_uid_table_is_actually_read(self):
        info = m.binary_info(resource([("res://hidden.tres", 55)]))
        self.assertEqual(info["external_resources"], [{"type": "Texture2D", "path": "res://hidden.tres", "uid": 55}])

    def test_unbounded_string_is_rejected(self):
        data = bytearray(resource())
        data[24:28] = u32(1000000000)
        with self.assertRaises(m.Refusal):
            m.binary_info(bytes(data))

    def test_gst2_dimensions_are_real_header_fields(self):
        data = b"GST2" + u32(1) + u32(512) + u32(256) + b"\0" * 24
        self.assertEqual((m.binary_info(data)["width"], m.binary_info(data)["height"]), (512, 256))
        with self.assertRaises(m.Refusal):
            m.binary_info(b"GST2" + u32(1) + u32(0) + u32(256) + b"\0" * 24)

    def test_conflicting_uid_aliases_rejected(self):
        data = u32(2) + u64(3) + u32(13) + b"res://one.res" + u64(3) + u32(13) + b"res://two.res"
        with self.assertRaises(m.Refusal):
            m.uid_map(data)

    def test_trailing_uid_cache_data_rejected(self):
        with self.assertRaises(m.Refusal):
            m.uid_map(u32(0) + b"extra")


class PreparedInputs(unittest.TestCase):
    """Real synthetic files + complete narrow metadata validation, no engine."""
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.name = "assets/test.glb"
        self.payload = ".godot/imported/test.glb-a.scn"
        self.sidecar = self.name + ".import"
        self.md5 = ".godot/imported/test.glb-a.md5"
        self.put(self.name, b"SYNTHETIC RAW HEADER FIXTURE; NOT A LOADABLE MODEL")
        self.put(self.payload, resource())
        self.put(self.sidecar, ('[remap]\nimporter="scene"\ntype="PackedScene"\nuid="uid://b"\n'
                               'path="res://' + self.payload + '"\n[deps]\nsource_file="res://' + self.name + '"\n'
                               'dest_files=["res://' + self.payload + '"]\n[params]\nmeshes/create_shadow_meshes=false\n').encode())
        self.fix_md5()
        self.put(".godot/uid_cache.bin", u32(0))
        self.put(".godot/global_script_class_cache.cfg", b"list=[]\n")
        self.put("game/main.gd", b'extends Node\nconst Asset="res://assets/test.glb"\n')
        self.put("assets/common.bin", b"shared original asset")
        self.put(".godot/imported/common.cache", b"shared original cache")
        self.expected = m.binding_record(self.root, self.name)
        self.manifest = {
            "changes": [{"path": self.name}],
            "resources": [{"path": self.name, "source16": self.expected, "integrated": self.expected}],
            "context": {}, "common_inputs": {}, "direct_path_loaders": {},
        }
        for role in ("source16", "integrated"):
            self.manifest["context"][role] = self.context()
            self.manifest["direct_path_loaders"][role] = [{"asset": self.name, "source": "game/main.gd",
                  "source_sha256": m.sha_bytes((self.root / "game/main.gd").read_bytes()), "tokens": ["res://assets/test.glb"]}]
        self.refresh_common()

    def tearDown(self):
        self.temp.cleanup()

    def put(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def fix_md5(self):
        raw, cache = (self.root / self.name).read_bytes(), (self.root / self.payload).read_bytes()
        self.put(self.md5, ('source_md5="' + hashlib.md5(raw).hexdigest() + '"\ndest_md5="' + hashlib.md5(cache).hexdigest() + '"\n').encode())

    def context(self):
        return {name: m.record((self.root / name).read_bytes()) if (self.root / name).exists() else None for name in m.CONTEXT_FILES}

    def inventory(self, root):
        return {"source": {"game/main.gd": m.sha_bytes((root / "game/main.gd").read_bytes())}, "instrumentation": {},
                "assets_and_import_sidecars": {p.relative_to(root).as_posix(): m.sha_bytes(p.read_bytes()) for p in (root / "assets").rglob("*") if p.is_file()},
                "imported_cache": {p.relative_to(root).as_posix(): m.sha_bytes(p.read_bytes()) for p in (root / ".godot/imported").glob("*") if p.is_file()}}

    def refresh_common(self):
        inv = self.inventory(self.root)
        for family, exclude in m.excluded_inputs(self.manifest).items():
            self.manifest["common_inputs"][family] = m.fingerprint_map({p: h for p, h in inv[family].items() if p not in exclude})

    def invoke(self, role="integrated"):
        helper = mock.Mock()
        helper.inventory.side_effect = self.inventory
        identity = {"source": self.inventory(self.root)["source"], "observer_hashes": {"observer": "pinned"}}
        # Only Git identity is synthetic; all resource files/hash/format/UID,
        # common-map and runtime path resolution below use the real functions.
        with mock.patch.object(m, "verify_source", return_value=identity):
            return m.verify_inputs(self.root, role, self.manifest, helper)

    def test_complete_synthetic_bundle_passes(self):
        self.assertEqual(self.invoke()["bindings"][0]["binding"], self.expected)

    def test_source_md5_mismatch_rejected(self):
        self.put(self.name, b"new raw; stale import")
        with self.assertRaisesRegex(m.Refusal, "actual raw/cache bytes"):
            self.invoke()

    def test_validly_rehashed_wrong_payload_still_rejected(self):
        self.put(self.payload, resource(own_uid=1))
        self.fix_md5()
        with self.assertRaisesRegex(m.Refusal, "binding changed"):
            self.invoke()

    def test_wrong_import_parameters_rejected(self):
        text = (self.root / self.sidecar).read_text().replace("false", "true")
        self.put(self.sidecar, text.encode())
        with self.assertRaisesRegex(m.Refusal, "binding changed"):
            self.invoke()

    def test_import_source_path_mismatch_rejected(self):
        text = (self.root / self.sidecar).read_text().replace('source_file="res://assets/test.glb"', 'source_file="res://other.glb"')
        self.put(self.sidecar, text.encode())
        with self.assertRaisesRegex(m.Refusal, "Wrong raw import source"):
            self.invoke()

    def test_import_destination_escape_rejected(self):
        text = (self.root / self.sidecar).read_text().replace(self.payload, "../escape.scn")
        self.put(self.sidecar, text.encode())
        with self.assertRaises(m.Refusal):
            self.invoke()

    def test_external_resource_rejected_even_with_matching_md5(self):
        self.put(self.payload, resource([("res://unreviewed.tres", 7)]))
        self.fix_md5()
        with self.assertRaisesRegex(m.Refusal, "External resource dependencies"):
            self.invoke()

    def test_uid_collision_rejected(self):
        path = b"res://some-other.tres"
        self.put(".godot/uid_cache.bin", u32(1) + u64(1) + u32(len(path)) + path)
        self.manifest["context"]["integrated"] = self.context()
        with self.assertRaisesRegex(m.Refusal, "UID collision"):
            self.invoke()

    def test_unknown_uid_is_allowed_only_with_actual_direct_path(self):
        self.assertIsNone(self.invoke()["bindings"][0]["uid_mapping"])

    def test_unresolved_runtime_uid_reference_rejected(self):
        self.put("game/main.gd", (self.root / "game/main.gd").read_bytes() + b'const Bad="uid://b"\n')
        self.manifest["direct_path_loaders"]["integrated"][0]["source_sha256"] = m.sha_bytes((self.root / "game/main.gd").read_bytes())
        with self.assertRaisesRegex(m.Refusal, "UID reference is unresolved"):
            self.invoke()

    def test_global_uid_cache_change_rejected(self):
        self.put(".godot/uid_cache.bin", u32(0) + b"bad")
        with self.assertRaisesRegex(m.Refusal, "Native UID/class/extension context"):
            self.invoke()

    def test_extra_common_asset_not_silently_ignored(self):
        self.put("assets/extra.bin", b"unexpected")
        with self.assertRaisesRegex(m.Refusal, "Common prepared inputs"):
            self.invoke()

    def test_equal_but_wrong_common_bytes_rejected_by_reviewed_digest(self):
        self.put("assets/common.bin", b"both sides could be equally wrong")
        with self.assertRaisesRegex(m.Refusal, "Common prepared inputs"):
            self.invoke()

    def test_missing_common_imported_file_rejected(self):
        (self.root / ".godot/imported/common.cache").unlink()
        with self.assertRaisesRegex(m.Refusal, "Common prepared inputs"):
            self.invoke()

    def test_missing_changed_payload_rejected(self):
        (self.root / self.payload).unlink()
        with self.assertRaises(m.Refusal):
            self.invoke()

    def test_missing_runtime_loader_rejected(self):
        self.put("game/main.gd", b"extends Node\n")
        with self.assertRaisesRegex(m.Refusal, "Changed direct-path"):
            self.invoke()

    def test_integrated_new_raw_may_not_leak_into_baseline(self):
        self.manifest["resources"][0]["source16"] = None
        with self.assertRaisesRegex(m.Refusal, "leaked into baseline"):
            self.invoke("source16")


class PairAndRetirementIntegrity(unittest.TestCase):
    def test_common_maps_and_observer_match(self):
        value = {"common_inputs": {"assets_and_import_sidecars": {"a": "h"}, "imported_cache": {"b": "j"}},
                 "identity": {"observer_hashes": {"qa": "fixed"}}}
        m.compare_inputs(value, copy.deepcopy(value))
        changed = copy.deepcopy(value)
        changed["common_inputs"]["imported_cache"]["b"] = "other"
        with self.assertRaises(m.Refusal):
            m.compare_inputs(value, changed)

    def test_changed_observer_not_accepted_as_same_scenario(self):
        value = {"common_inputs": {"assets_and_import_sidecars": {}, "imported_cache": {}},
                 "identity": {"observer_hashes": {"qa": "fixed"}}}
        changed = copy.deepcopy(value)
        changed["identity"]["observer_hashes"]["qa"] = "relaxed"
        with self.assertRaises(m.Refusal):
            m.compare_inputs(value, changed)

    def test_late_source_change_revokes_native_pass(self):
        receipt = {"passed": True}
        m.finish_integrity(receipt, {"inputs": "before"}, {"inputs": "changed"}, m.pair.ENGINE, m.pair.ENGINE, {}, {})
        self.assertFalse(receipt["passed"])
        self.assertIn("integrity_failure", receipt)

    def test_late_engine_change_revokes_native_pass(self):
        receipt = {"passed": True}
        m.finish_integrity(receipt, {}, {}, m.pair.ENGINE, "0" * 64, {}, {})
        self.assertFalse(receipt["passed"])

    def test_late_backend_change_revokes_native_pass(self):
        receipt = {"passed": True}
        m.finish_integrity(receipt, {}, {}, m.pair.ENGINE, m.pair.ENGINE, {"driver": "pinned"}, {"driver": "other"})
        self.assertFalse(receipt["passed"])

    def test_failed_native_case_cannot_become_pass_from_matching_hashes(self):
        receipt = {"passed": False, "failure": "actual native failure"}
        m.finish_integrity(receipt, {}, {}, m.pair.ENGINE, m.pair.ENGINE, {}, {})
        self.assertFalse(receipt["passed"])
        self.assertEqual(receipt["failure"], "actual native failure")


if __name__ == "__main__":
    unittest.main()
