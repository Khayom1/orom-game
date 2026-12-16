#!/usr/bin/env python3
"""Offline LR-114 audit. Parse, never import or launch, the seven producer packages."""
from __future__ import annotations

import argparse
import base64
import binascii
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys

SCOPES = (
    "j3-008-tajik-house-exterior", "j3-009-farm-props",
    "j3-010-native-vegetation", "j3-011-mountain-erosion",
    "j3-012-wet-dry-ground", "j3-013-lighting-references",
    "j3-014-animal-prototypes",
)
BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
LIMITS = {"bytes": 512*1024, "materials_per_mesh": 2,
          "texture_pixels": 0, "triangles_per_mesh": 600}
ORIGINAL = "Original project contribution; no third-party payload"
URI = "data:application/octet-stream;base64,"
NAMES = re.compile(r"[a-z][a-z0-9_]*\.(?:gltf|tscn|tres)")
EXPECTED = (
    (4, 0, 0), (5, 0, 0), (6, 0, 0), (6, 0, 0),
    (3, 0, 3), (1, 4, 0), (7, 1, 0),
)


class Invalid(ValueError):
    pass


def require(cond, why):
    if not cond:
        raise Invalid(why)


def pairs(entries):
    result = {}
    for key, value in entries:
        require(key not in result, f"duplicate key: {key}")
        result[key] = value
    return result


def data(raw):
    return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs,
                      parse_constant=lambda s: (_ for _ in ()).throw(Invalid(s)))


def digest(b):
    return hashlib.sha256(b).hexdigest()


def file_bytes(root, *parts, limit=LIMITS["bytes"]):
    path = root
    for part in parts:
        path = path / part
        require(not path.is_symlink(), f"symlink: {path.name}")
    require(path.is_file() and 0 < path.stat().st_size <= limit, f"size or missing: {path.name}")
    return path.read_bytes()


def number(x):
    return type(x) in (float, int) and math.isfinite(x)


def shape(obj, keys):
    require(isinstance(obj, dict) and set(obj) == set(keys.split()), f"unsupported fields: {keys}")


def mesh(raw, canonical):
    """Strict, untextured glTF 2.0 subset; compute geometry metrics from binary."""
    d = data(raw)
    shape(d, "asset scene scenes nodes meshes materials buffers bufferViews accessors")
    require(d["asset"] == {"version": "2.0", "generator": "OROM J3 original mesh recipes"}
            and d["scene"] == 0 and d["scenes"] == [{"nodes": [0]}]
            and d["nodes"] == [{"mesh": 0, "name": canonical}], "glTF identity")
    require(len(d["buffers"]) == len(d["meshes"]) == 1, "buffer or mesh count")
    buf = d["buffers"][0]
    shape(buf, "uri byteLength")
    require(buf["uri"].startswith(URI), "external or unsupported buffer")
    binary = base64.b64decode(buf["uri"][len(URI):], validate=True)
    require(len(binary) == buf["byteLength"], "buffer length")
    m = d["meshes"][0]
    shape(m, "name primitives")
    require(m["name"] == canonical, "mesh identity")
    mats = d["materials"]
    require(0 < len(mats) == len(m["primitives"]) <= LIMITS["materials_per_mesh"], "draw budget")
    require(len(d["bufferViews"]) == len(d["accessors"]) == 3*len(mats), "unused or absent view")
    cursor, count = 0, 0
    coords, weights = [], []
    for mi, (mat, prim) in enumerate(zip(mats, m["primitives"])):
        shape(mat, "alphaMode name pbrMetallicRoughness")
        pbr = mat["pbrMetallicRoughness"]
        shape(pbr, "roughnessFactor metallicFactor")
        require(mat["alphaMode"] == "OPAQUE" and pbr["metallicFactor"] == 0
                and number(pbr["roughnessFactor"]) and 0 <= pbr["roughnessFactor"] <= 1,
                "non-opaque or invalid material")
        require(prim == {"mode": 4, "material": mi, "attributes": {
            "POSITION": 3*mi, "NORMAL": 3*mi+1, "COLOR_0": 3*mi+2}}, "primitive layout")
        arrays = []
        for j, k in enumerate((3, 3, 4)):
            i = mi*3+j
            a, v = d["accessors"][i], d["bufferViews"][i]
            shape(a, "bufferView componentType count type" + (" min max" if j == 0 else ""))
            n = a["count"]
            require(type(n) is int and 0 < n <= 3*LIMITS["triangles_per_mesh"] and n % 3 == 0,
                    "triangle count")
            require(a["componentType"] == 5126 and a["type"] == f"VEC{k}" and a["bufferView"] == i,
                    "unsupported accessor")
            span = n*4*k
            require(v == {"byteOffset": cursor, "byteLength": span, "buffer": 0, "target": 34962}
                    and cursor+span <= len(binary), "view bounds")
            rows = list(struct.iter_unpack("<"+"f"*k, binary[cursor:cursor+span]))
            cursor += span
            require(all(math.isfinite(x) for row in rows for x in row), "nonfinite geometry")
            if not j:
                for key, op in (("min", min), ("max", max)):
                    require(len(a[key]) == 3 and all(number(x) and abs(x-op(c)) < 1e-5
                            for x, c in zip(a[key], zip(*rows))), "accessor bounds")
            arrays.append(rows)
        points, normals, colors = arrays
        require(len(points) == len(normals) == len(colors), "attribute lengths")
        require(all(0 <= x <= 1 for c in colors for x in c), "palette outside range")
        for i in range(0, len(points), 3):
            a, b, c = points[i:i+3]
            x, y, z = [v-u for u, v in zip(a, b)]
            l, h, t = [v-u for u, v in zip(a, c)]
            cross = y*t-z*h, z*l-x*t, x*h-y*l
            mag = math.hypot(*cross)
            require(mag > 1e-9 and all(abs(math.hypot(*n)-1) < .001 and
                    sum(u*v for u, v in zip(n, cross)) > mag*.999
                    for n in normals[i:i+3]), "degenerate face or normal")
        count += len(points)//3
        coords.extend(points)
        weights.extend(c[-1] for c in colors)
    require(cursor == len(binary) and count <= LIMITS["triangles_per_mesh"], "mesh budget or tail bytes")
    bounds = [[round(f(c), 4) for c in zip(*coords)] for f in (min, max)]
    if canonical.startswith("j3_010_"):
        lo, hi = min(p[1] for p in coords), max(p[1] for p in coords)
        require(hi > lo and all(abs(w-(p[1]-lo)/(hi-lo)) <= 1e-5
                                for w, p in zip(weights, coords)), "wind weight")
    else:
        require(min(weights) == max(weights) == 1, "unexpected alpha")
    return {"canonical": canonical, "bounds": bounds, "triangles": count,
            "materials": len(mats), "weight_range": [min(weights), max(weights)]}


EXT = re.compile(r'\[ext_resource type="PackedScene" path="res://([a-z0-9_]+\.gltf)" id="([1-9][0-9]*)"\]')
NODE = re.compile(r'\[node name="([A-Za-z0-9_]+)" (?:type="(?:Node3D|WorldEnvironment|Camera3D|DirectionalLight3D)"(?: parent="\.")?|parent="([A-Za-z0-9_]+|\.)" instance=ExtResource\("([1-9][0-9]*)"\))\]')
FLOAT = r"-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?"
SCALAR = re.compile(rf"(background_mode|ambient_light_source|ambient_light_energy|fog_density|light_energy|roughness) = ({FLOAT})")
COLOR = re.compile(rf"(?:background_color|ambient_light_color|fog_light_color|albedo_color) = Color\(({FLOAT}), ({FLOAT}), ({FLOAT}), ({FLOAT})\)")
VECTOR = re.compile(rf"(?:position|rotation_degrees) = Vector3\(({FLOAT}), ({FLOAT}), ({FLOAT})\)")


def resource(raw, name, names):
    """Closed grammar for these generated scenes, not a general Godot parser."""
    lines = [x.strip() for x in raw.decode("utf-8").splitlines() if x.strip()]
    refs, used, nodes = {}, set(), set()
    if name.endswith(".tres"):
        require(len(lines) == 4 and lines[:2] == ['[gd_resource type="StandardMaterial3D" format=3]',
                '[resource]'] and lines[2].startswith("albedo_color = ") and lines[3].startswith("roughness = "),
                "material shape")
        lines = lines[2:]
    else:
        require(re.fullmatch(r"\[gd_scene load_steps=[0-9]+ format=3\]", lines.pop(0)), "scene header")
    for line in lines:
        ext, node = EXT.fullmatch(line), NODE.fullmatch(line)
        num, color = SCALAR.fullmatch(line), COLOR.fullmatch(line)
        if ext:
            file, key = ext.groups()
            require(file in names and key not in refs and file not in refs.values(), "invalid scene dependency")
            refs[key] = file
        elif node:
            ident, parent, reference = node.groups()
            require(ident not in nodes and (parent in (None, ".") or parent in nodes), "invalid node parent/name")
            nodes.add(ident)
            if reference:
                used.add(reference)
        elif num:
            v = float(num[2])
            require(math.isfinite(v) and v >= 0 and (num[1] != "roughness" or v <= 1), "invalid scalar")
        elif color:
            require(all(0 <= float(x) <= 1 for x in color.groups()), "color range")
        elif VECTOR.fullmatch(line):
            require(all(math.isfinite(float(x)) for x in VECTOR.fullmatch(line).groups()), "vector range")
        else:
            require(line in {'[sub_resource type="Environment" id="Env"]',
                    'environment = SubResource("Env")', 'shadow_enabled = false', 'fog_enabled = true',
                    'fog_enabled = false', 'current = true'}, "unexpected Godot syntax or dependency")
    if name.endswith(".tscn"):
        require(used and used == set(refs) and set(refs.values()) == {k for k in names if k.endswith(".gltf")},
                "unresolved/unused scene dependency")
    return sorted(refs.values())


def pins(raw):
    obj = data(raw)
    require(isinstance(obj, dict) and set(obj) == set(SCOPES) and all(isinstance(x, str) and
            re.fullmatch("[0-9a-f]{40}", x) and x != "0"*40 for x in obj.values())
            and len(set(obj.values())) == len(SCOPES), "seven distinct exact commit IDs required")
    return obj


def git_check(repo, commit, files):
    """Read object data using git without checking out or executing producer code."""
    def git(*args):
        return subprocess.run(["git", "--no-replace-objects", "-C", str(repo), *args], check=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout
    # One isolated additive commit, or one follow-up correction on the same scope.
    revision = commit
    for step in range(2):
        parents = [line[7:].decode() for line in git("cat-file", "commit", revision).split(b"\n\n", 1)[0].splitlines()
                   if line.startswith(b"parent ")]
        require(len(parents) == 1 and re.fullmatch("[0-9a-f]{40}", parents[0]),
                "expected linear baseline child")
        changed = git("diff-tree", "-r", "--no-renames", "--no-commit-id", "--name-status",
                      "-z", BASE, revision).split(b"\0")[:-1]
        require(len(changed) == 2*len(files) and set(changed[::2]) == {b"A"}
                and {p.decode() for p in changed[1::2]} == set(files), "unexpected paths, edits or missing files")
        if parents == [BASE]:
            break
        require(step == 0 and all(path.startswith(("assets/jarvis3/" + SCOPES[2] + "/",
                "docs/evidence/jarvis3/" + SCOPES[2] + "/")) for path in files),
                "expected baseline child or scoped vegetation correction")
        revision = parents[0]
    for path, raw in files.items():
        oid = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        require(git("ls-tree", "-z", commit, "--", path) ==
                f"100644 blob {oid}\t{path}\0".encode(), f"pin mismatch: {path}")


TARGET = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"


def verify_receipt(raw, packages):
    """Cross-check target headless observations and bind every measured file."""
    report = data(raw)
    require(report["engine"] == TARGET and report["engine_sha256"] == ENGINE_SHA256
            and len(report["packages"]) == len(SCOPES)
            and re.fullmatch("[0-9a-f]{64}", report["probe_sha256"]), "target identity")
    seen = set()
    totals = {}
    for record in report["packages"]:
        require(set(record) == {"ok", "import", "probe", "receipt", "payload_sha256"}
                and record["ok"] is True and type(record["import"]) is int
                and type(record["probe"]) is int and record["import"] == record["probe"] == 0,
                "target diagnostics or failed probe")
        item = record["receipt"]
        slug = item["scope"]
        require(slug in packages and slug not in seen, "target scope mismatch")
        seen.add(slug)
        pkg = packages[slug]
        require(not item["errors"] and item["engine"] == "4.6.3-stable (official)"
                and item["manifest_sha256"] == pkg["manifest_sha256"]
                and record["payload_sha256"] == pkg["payload_sha256"], "target artifact mismatch")
        i = SCOPES.index(slug)
        meshes, scenes, materials = EXPECTED[i]
        counts = {"meshes": meshes, "scene_files": scenes, "materials": materials,
                  "triangles": pkg["source_triangles"], "surfaces": pkg["material_slots"],
                  "wind_meshes": meshes if i == 2 else 0, "lights": scenes if i == 5 else 0,
                  "part_nodes": 10 if i == 6 else 0}
        require(item["stats"] == counts and all(type(n) is int for n in item["stats"].values()),
                "target metric mismatch")
        for key, count in counts.items():
            totals[key] = totals.get(key, 0) + count
        totals["payloads"] = totals.get("payloads", 0) + pkg["resource_count"]
    require("totals" not in report or report["totals"] == totals, "target total mismatch")
    return {"receipt_sha256": digest(raw), "engine": TARGET, "engine_sha256": ENGINE_SHA256,
            "probe_sha256": report["probe_sha256"], "scopes_matched": len(seen),
            "scope": "Headless desktop import/load only. No stock game, rendering, device or FPS acceptance."}


def audit(root, pin_map=None, logs=None, repo=None, target=None):
    require(repo is None or pin_map is not None, "git verification needs --pins")
    packages = {}
    ids = set()
    for i, slug in enumerate(SCOPES):
        base = root / slug
        require(base.is_dir() and not base.is_symlink(), f"scope missing: {slug}")
        a = ("assets", "jarvis3", slug)
        e = ("docs", "evidence", "jarvis3", slug)
        manifest = file_bytes(base, *a, "manifest.json")
        readme = file_bytes(base, *e, "README.md")
        source = file_bytes(base, *e, "build.py")
        test_source = file_bytes(base, *e, "test_package.py")
        require(b"Original" in readme and b"OROM" in readme, "missing original work note")
        d = data(manifest)
        shape(d, "scope license files budget")
        require(d["scope"] == slug and d["license"] == ORIGINAL, "identity or provenance")
        require(d["budget"] == LIMITS and all(type(n) is int for n in d["budget"].values()), "altered budget")
        files = d["files"]
        require(isinstance(files, dict) and all(NAMES.fullmatch(f) for f in files), "invalid path")
        require(set(x.name for x in base.joinpath(*a).iterdir()) == set(files) | {"manifest.json"}, "unlisted asset")
        require(tuple(sum(n.endswith(x) for n in files) for x in (".gltf", ".tscn", ".tres")) == EXPECTED[i],
                "incomplete package")
        blobs = {"/".join(a+("manifest.json",)): manifest, "/".join(e+("README.md",)): readme,
                 "/".join(e+("build.py",)): source,
                 "/".join(e+("test_package.py",)): test_source}
        deps, size, tris, slots = {}, 0, 0, 0
        for name, desc in sorted(files.items()):
            raw = file_bytes(base, *a, name)
            blobs["/".join(a+(name,))] = raw
            expected = {"bytes": len(raw), "sha256": digest(raw)}
            size += len(raw)
            if name.endswith(".gltf"):
                canonical = slug.replace("-", "_")+"__"+name[:-5]
                require(canonical not in ids, "duplicate mesh ID")
                ids.add(canonical)
                info = mesh(raw, canonical)
                expected.update(info)
                tris += info["triangles"]
                slots += info["materials"]
            else:
                deps[name] = resource(raw, name, set(files))
            require(desc == expected and all(type(desc[k]) is int
                    for k in ("bytes", "triangles", "materials") if k in desc),
                    f"reported metadata differs from bytes: {name}")
        require(0 < size <= LIMITS["bytes"], "scope byte budget")
        if i in (2, 3):
            names = {x.removesuffix("_near.gltf") for x in files if x.endswith("_near.gltf")}
            require(len(names) == 3 and all(n+"_far.gltf" in files and
                    files[n+"_near.gltf"]["triangles"] > files[n+"_far.gltf"]["triangles"]
                    for n in names), "LOD pair or reduction")
        entry = {"commit": pin_map[slug] if pin_map else None,
                 "manifest_sha256": digest(manifest), "source_sha256": digest(source),
                 "producer_tests_sha256": digest(test_source),
                 "payload_sha256": {k: v["sha256"] for k, v in files.items()},
                 "readme_sha256": digest(readme), "declaration": d["license"],
                 "payload_bytes": size, "resource_count": len(files), "mesh_count": EXPECTED[i][0],
                 "source_triangles": tris, "material_slots": slots, "dependencies": deps,
                 "mesh_ids": sorted(v["canonical"] for v in files.values() if "canonical" in v)}
        if repo:
            git_check(repo, pin_map[slug], blobs)
        if logs:
            log = file_bytes(logs, slug+".probe", limit=8192)
            match = re.fullmatch(rb"Godot Engine v([0-9.]+\.stable\.official\.[a-f0-9]+) - https://godotengine.org\s+J3_RESOURCES_OK (\d+)\s*", log)
            require(match and int(match[2]) == len(files), "incomplete import/load receipt")
            entry["probe"] = {"version": match[1].decode(), "resources": len(files), "sha256": digest(log)}
        packages[slug] = entry
    totals = {k: sum(x[k] for x in packages.values()) for k in
              ("payload_bytes", "resource_count", "mesh_count", "source_triangles", "material_slots")}
    result = {"schema": "orom.j3.lr114.v1", "baseline": BASE, "limits_per_scope": LIMITS,
            "pin_verification": "local_git_content" if repo else "provided_only" if pin_map else "unpinned",
            "mount": "One fresh isolated project root per payload. Not a shared-world mount.",
            "scope": "Offline file audit. Supplied probe logs are versioned observations, not target-engine, GPU or device acceptance.",
            "packages": packages, "totals": totals}
    if target:
        result["target_load_evidence"] = verify_receipt(target.read_bytes(), packages)
    return result


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root", type=Path, help="parent of seven <slug>/assets and <slug>/docs trees")
    cli.add_argument("--pins", type=Path, help="JSON object of seven slug: full commit SHA entries")
    cli.add_argument("--git-dir", type=Path, help="local Git repo with those commits, for blob checks")
    cli.add_argument("--logs", type=Path, help="directory of optional <slug>.probe text receipts")
    cli.add_argument("--target-receipt", type=Path, help="optional exact Godot 4.6.3 headless JSON receipt")
    args = cli.parse_args(argv)
    try:
        inventory = audit(args.root, pins(args.pins.read_bytes()) if args.pins else None,
                          args.logs, args.git_dir, args.target_receipt)
        print(json.dumps(inventory, indent=2, sort_keys=True, allow_nan=False))
    except (ValueError, OSError, TypeError, LookupError, AttributeError, OverflowError,
            binascii.Error, subprocess.CalledProcessError, RecursionError) as exc:
        print(f"J3-015 REJECTED: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
