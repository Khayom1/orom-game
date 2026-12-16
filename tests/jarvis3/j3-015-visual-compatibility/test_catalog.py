"""Real positive and fail-closed mutation tests. Set OROM_PACKAGES to seven clean exports."""
import base64
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

TEST = Path(__file__).resolve()
SLUG = "j3-015-visual-compatibility"
TOOL = TEST.parents[3]/"tools"/"jarvis3"/SLUG/"catalog.py"
sys.path.insert(0, str(TOOL.parent))
import catalog

INPUTS = Path(os.environ.get("OROM_PACKAGES", TEST.parents[4]))


class CrossPackage(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for slug in catalog.SCOPES:
            for section in ("assets", "docs/evidence"):
                src = INPUTS/slug/section/"jarvis3"/slug
                dst = self.root/slug/section/"jarvis3"/slug
                if section == "assets":
                    shutil.copytree(src, dst)
                else:
                    dst.mkdir(parents=True)
                    for filename in ("README.md", "build.py", "test_package.py"):
                        shutil.copyfile(src/filename, dst/filename)

    def assets(self, index=0):
        slug = catalog.SCOPES[index]
        return self.root/slug/"assets"/"jarvis3"/slug

    def reject(self, pattern=None, **kw):
        with self.assertRaisesRegex(ValueError, pattern or "."):
            catalog.audit(self.root, **kw)

    def mutation(self, index, fn, change):
        path = self.assets(index)/fn
        manifest = path.with_name("manifest.json")
        val = json.loads(manifest.read_text())
        original = path.read_bytes()
        new = change(original)
        self.assertNotEqual(original, new)
        path.write_bytes(new)
        val["files"][fn].update(sha256=hashlib.sha256(new).hexdigest(), bytes=len(new))
        manifest.write_text(json.dumps(val))

    def alter_manifest(self, index, change):
        path = self.assets(index)/"manifest.json"
        obj = json.loads(path.read_text())
        change(obj)
        path.write_text(json.dumps(obj))

    def test_cli_and_determinism(self):
        proc = subprocess.run([sys.executable, str(TOOL), str(self.root)],
                              capture_output=True, check=True, text=True)
        first = json.loads(proc.stdout)
        self.assertEqual(first, catalog.audit(self.root))
        self.assertEqual(first["pin_verification"], "unpinned")
        self.assertEqual(first["totals"]["resource_count"], 40)
        self.assertEqual(first["totals"]["mesh_count"], 32)
        self.assertGreater(first["totals"]["source_triangles"], 0)
        self.assertEqual(len(first["packages"]), 7)
        self.assertEqual(len(first["packages"][catalog.SCOPES[6]]["dependencies"]["pivot_rigs.tscn"]), 7)

    def test_cli_error_no_partial_inventory(self):
        (self.assets(6)/"bird_body.gltf").unlink()
        p = subprocess.run([sys.executable, str(TOOL), str(self.root)], capture_output=True)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(p.stdout, b"")
        self.assertIn(b"REJECTED", p.stderr)

    def test_missing_scope(self):
        (self.root/catalog.SCOPES[5]).rename(self.root/"absent")
        self.reject("scope missing")

    def test_raw_corruption(self):
        path = self.assets()/"blue_door_module.gltf"
        path.write_bytes(path.read_bytes()+b"\n")
        self.reject("differs from bytes")

    def test_missing_original_declaration(self):
        self.alter_manifest(0, lambda d: d.update(license="unknown"))
        self.reject("provenance")

    def test_edited_scope(self):
        self.alter_manifest(0, lambda d: d.update(scope=catalog.SCOPES[1]))
        self.reject("identity")

    def test_budget_cannot_be_raised_in_manifest(self):
        self.alter_manifest(0, lambda d: d["budget"].update(bytes=10**9))
        self.reject("budget")

    def test_boolean_budget_not_an_integer(self):
        self.alter_manifest(0, lambda d: d["budget"].update(texture_pixels=False))
        self.reject("budget")

    def test_duplicate_keys(self):
        path = self.assets()/"manifest.json"
        path.write_text('{"scope":"x",'+path.read_text()[1:])
        self.reject("duplicate key")

    def test_symlink(self):
        path = self.assets()/"window_module.gltf"
        external = self.root/"other.gltf"
        path.rename(external)
        path.symlink_to(external)
        self.reject("symlink")

    def test_unlisted_asset(self):
        (self.assets()/"unlisted.txt").write_text("unexpected")
        self.reject("unlisted")

    def test_path_escape(self):
        self.alter_manifest(0, lambda d: d["files"].update({"../window_module.gltf": {}}))
        self.reject("path")

    def test_external_uri_with_fresh_hash(self):
        def change(raw):
            d = catalog.data(raw)
            d["buffers"][0]["uri"] = "buffer.bin"
            return json.dumps(d).encode()
        self.mutation(0, "window_module.gltf", change)
        self.reject("external")

    def test_canonical_overlap(self):
        def change(raw):
            d = catalog.data(raw)
            d["meshes"][0]["name"] = "j3_008_tajik_house_exterior__blue_door_module"
            return json.dumps(d).encode()
        self.mutation(0, "window_module.gltf", change)
        self.reject("mesh identity")

    def test_nonfinite_position(self):
        def change(raw):
            d = catalog.data(raw)
            b = d["buffers"][0]
            binary = bytearray(base64.b64decode(b["uri"][len(catalog.URI):]))
            struct.pack_into("<f", binary, 0, float("nan"))
            b["uri"] = catalog.URI+base64.b64encode(binary).decode()
            return json.dumps(d).encode()
        self.mutation(0, "window_module.gltf", change)
        self.reject("nonfinite")

    def test_undeclared_texture(self):
        def change(raw):
            d = catalog.data(raw)
            d["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"] = {"index": 0}
            return json.dumps(d).encode()
        self.mutation(0, "window_module.gltf", change)
        self.reject("unsupported fields")

    def test_weight_tamper_preserves_endpoints(self):
        def change(raw):
            d = catalog.data(raw)
            b = d["buffers"][0]
            payload = bytearray(base64.b64decode(b["uri"][len(catalog.URI):]))
            struct.pack_into("<f", payload, d["bufferViews"][2]["byteOffset"]+12, .3333)
            b["uri"] = catalog.URI+base64.b64encode(payload).decode()
            return json.dumps(d).encode()
        self.mutation(2, "sage_scrub_near.gltf", change)
        self.reject("wind weight")

    def test_scene_absolute_dependency(self):
        self.mutation(5, "day.tscn", lambda raw: raw.replace(b"res://", b"res://../"))
        self.reject("unexpected Godot")

    def test_scene_dangling_instance(self):
        self.mutation(5, "night.tscn", lambda s: s.replace(b'ExtResource("1")', b'ExtResource("9")'))
        self.reject("unresolved")

    def test_unknown_godot_property(self):
        self.mutation(5, "fog.tscn", lambda raw: raw+b"\nvisibility_unknown = 1\n")
        self.reject("unexpected Godot")

    def test_oversized_roughness(self):
        self.mutation(4, "puddle.tres", lambda b: b.replace(b"roughness = ", b"roughness = 9"))
        self.reject("invalid scalar")

    def test_invalid_pin_and_repeated_pin(self):
        for value in ({}, dict.fromkeys(catalog.SCOPES, "a"*40), dict.fromkeys(catalog.SCOPES, "deadbeef")):
            with self.assertRaises(catalog.Invalid):
                catalog.pins(json.dumps(value).encode())

    def test_versioned_probe_not_target_claim(self):
        logs = self.root/"logs"
        logs.mkdir()
        for slug, counts in zip(catalog.SCOPES, catalog.EXPECTED):
            (logs/(slug+".probe")).write_text(
                "Godot Engine v4.8.stable.official.6b1d9928d - https://godotengine.org\n"
                +f"\nJ3_RESOURCES_OK {sum(counts)}\n")
        result = catalog.audit(self.root, logs=logs)
        self.assertEqual(result["packages"][catalog.SCOPES[0]]["probe"]["version"], "4.8.stable.official.6b1d9928d")
        (logs/(catalog.SCOPES[0]+".probe")).write_text("J3_RESOURCES_OK 400\n")
        self.reject("receipt", logs=logs)

    def test_git_paths_parent_and_byte_binding(self):
        repo = self.root/"scratch-git"
        repo.mkdir()
        def git(*args):
            return subprocess.run(["git", "-C", str(repo), "-c", "user.name=fixture", "-c",
                                   "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                                   "-c", "core.hooksPath=/dev/null", *args], text=True,
                                   check=True, capture_output=True).stdout.strip()
        git("init", "-q")
        git("commit", "--allow-empty", "-qm", "fixture base")
        base = git("rev-parse", "HEAD")
        (repo/"fixture").write_bytes(b"matching")
        git("add", "fixture")
        git("commit", "-qm", "fixture revision")
        revision = git("rev-parse", "HEAD")
        with patch.object(catalog, "BASE", base):
            catalog.git_check(repo, revision, {"fixture": b"matching"})
            with self.assertRaisesRegex(catalog.Invalid, "pin mismatch"):
                catalog.git_check(repo, revision, {"fixture": b"modified"})
            with self.assertRaisesRegex(catalog.Invalid, "unexpected paths"):
                catalog.git_check(repo, revision, {})
            with self.assertRaisesRegex(catalog.Invalid, "baseline child"):
                catalog.git_check(repo, base, {"fixture": b"matching"})

    def test_linear_vegetation_correction_only(self):
        repo = self.root/"fixture-correction"
        repo.mkdir()
        def git(*args):
            return subprocess.run(["git", "-C", str(repo), "-c", "user.name=fixture", "-c",
                                   "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                                   "-c", "core.hooksPath=/dev/null", *args], text=True,
                                   check=True, capture_output=True).stdout.strip()
        git("init", "-q")
        git("commit", "--allow-empty", "-qm", "fixture base")
        base = git("rev-parse", "HEAD")
        name = "assets/jarvis3/"+catalog.SCOPES[2]+"/sage_scrub_far.gltf"
        leaf = repo/name
        leaf.parent.mkdir(parents=True)
        for value in (b"draft", b"revised", b"third"):
            leaf.write_bytes(value)
            git("add", name)
            git("commit", "-qm", "fixture")
            if value == b"revised":
                with patch.object(catalog, "BASE", base):
                    catalog.git_check(repo, git("rev-parse", "HEAD"), {name:value})
        with patch.object(catalog, "BASE", base):
            with self.assertRaisesRegex(catalog.Invalid, "baseline child"):
                catalog.git_check(repo, git("rev-parse", "HEAD"), {name:b"third"})

    def test_4_6_3_receipt_binding(self):
        # Synthetic test rows are never published as observations.
        actual = catalog.audit(self.root)["packages"]
        report = {"engine": catalog.TARGET, "engine_sha256": catalog.ENGINE_SHA256,
                  "probe_sha256": "f"*64, "packages": []}
        for i, slug in enumerate(catalog.SCOPES):
            pkg = actual[slug]
            m, scene, material = catalog.EXPECTED[i]
            stats = dict(meshes=m, scene_files=scene, materials=material,
                         triangles=pkg["source_triangles"], surfaces=pkg["material_slots"],
                         wind_meshes=m if i == 2 else 0, lights=scene if i == 5 else 0,
                         part_nodes=10 if i == 6 else 0)
            report["packages"].append({"ok": True, "import": 0, "probe": 0,
                   "payload_sha256": dict(pkg["payload_sha256"]),
                   "receipt": {"scope": slug, "engine": "4.6.3-stable (official)",
                               "errors": [], "stats": stats, "manifest_sha256": pkg["manifest_sha256"]}})
        def check():
            return catalog.verify_receipt(json.dumps(report).encode(), actual)
        self.assertEqual(check()["scopes_matched"], 7)
        report["engine"] = "4.8.stable.official.6b1d9928d"
        with self.assertRaisesRegex(catalog.Invalid, "target identity"):
            check()
        report["engine"] = catalog.TARGET
        row = report["packages"][2]
        row["receipt"]["stats"]["triangles"] += 1
        with self.assertRaisesRegex(catalog.Invalid, "metric"):
            check()
        row["receipt"]["stats"]["triangles"] -= 1
        row["payload_sha256"]["sage_scrub_far.gltf"] = "0"*64
        with self.assertRaisesRegex(catalog.Invalid, "artifact"):
            check()
        row["ok"] = False
        with self.assertRaisesRegex(catalog.Invalid, "diagnostics"):
            check()

    def test_git_requires_pins(self):
        self.reject("needs --pins", repo=self.root)


if __name__ == "__main__":
    unittest.main()
