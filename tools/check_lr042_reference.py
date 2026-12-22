#!/usr/bin/env python3
"""Offline LR-042 guard. Preserves source16; never approves a playable release."""
from __future__ import annotations

import argparse
import ast
import configparser
from hashlib import sha256
import json
import math
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from assemble_delivery import (APKSIG_SHA256, Refusal, digest, git, require,
                               verify_apk_version_code, verify_signature)

REPO = Path(__file__).resolve().parents[1]
SOURCE = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
ARCHIVE = "2427cf210f631a6aaf849857d2b82194cc6ca8be101bd0771206aad5dc36576e"
APK = "6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f"
CERT = "f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162"
BAKED = "assets/rural/baked/"
MODELS = ("rural_vehicle/rural_pickup.glb", "vehicles/sarband_4x4.glb",
          "rural_fauna/goat.glb", "wildlife/sparrow.glb", "wildlife/sparrow_sparrow.png")


def blob(commit, name):
    return git(REPO, "show", f"{commit}:{name}")


def bakes(commit, manifest, read):
    data = json.loads(manifest)
    require(set(data["generators"]) == {"game/model.gd", "game/rural_layout.gd", "game/settlement.gd"},
            "Unexpected generator inventory")
    for name, expected in data["generators"].items():
        require(sha256(blob(commit, name)).hexdigest() == expected, f"Wrong bake input: {name}")
    result = {}
    for item in data["files"]:
        name = item["file"]
        require(re.fullmatch(BAKED + r"[a-z0-9_]+\.res", name) and name not in result,
                "Unexpected or duplicate bake path")
        raw = read(name)
        require(len(raw) == item["bytes"] and sha256(raw).hexdigest() == item["sha256"],
                f"Stale bake: {name}")
        result[name] = item
    return result


def reference(archive, jar):
    require(digest(archive) == ARCHIVE, "Not the original GitHub artifact 16883639785")
    with TemporaryDirectory() as folder, ZipFile(archive) as bundle:
        apk = Path(bundle.extract("build/orom-debug.apk", folder))
        signer = Path(bundle.extract("build/signature.txt", folder))
        require(digest(apk) == APK and bundle.read("build/SHA256SUMS").decode().split() ==
                [APK, "build/orom-debug.apk"], "Reference APK checksum mismatch")
        proof = verify_signature(apk, jar, APKSIG_SHA256, CERT, signer)
        require(proof["v2"] and proof["v3"], "Expected both original Android signature schemes")
        require(bundle.read("build/SOURCE_COMMIT").decode().strip() == SOURCE, "Wrong run commit")
        badging = bundle.read("build/badging.txt").decode().splitlines()
        require(badging[0].startswith("package: name='com.orom.stillwaters' versionCode='16' versionName='0.5.0'")
                and {"minSdkVersion:'24'", "targetSdkVersion:'36'", "native-code: 'arm64-v8a'"} <= set(badging),
                "Wrong archived Android badging")
        verify_apk_version_code(REPO, SOURCE, "16")
        with ZipFile(apk) as z:
            require(z.testzip() is None, "APK CRC failure")
            for name in ("assets/build_info.json", BAKED + "manifest.json", "assets/vehicles/manifest.json",
                         "assets/rural_vehicle/manifest.json"):
                require(bundle.read(name) == z.read("assets/" + name), f"Receipt mismatch: {name}")
            info = json.loads(z.read("assets/assets/build_info.json"))
            require(info["source_commit"] == SOURCE and info["build_kind"] == "development",
                    "Embedded build mismatch")
            inventory = bakes(SOURCE, bundle.read(BAKED + "manifest.json"), lambda p: z.read("assets/" + p))
            require(len(inventory) == 48, "Incomplete signed reference")
            for script in ("main", "rural_layout", "world_stream", "rural_fauna", "rural_goat",
                           "bird", "living_world", "vehicle", "village_vehicle", "product_world"):
                require(z.getinfo(f"assets/game/{script}.gdc").file_size > 0, f"Missing {script}")
            remaps = {}
            for model in MODELS:
                path = z.read(f"assets/assets/{model}.import").decode()
                match = re.search(r'(?m)^path(?:\.etc2)?="res://([^"]+)"', path)
                require(match and z.getinfo("assets/" + match[1]).file_size > 0, f"Missing import: {model}")
                remaps[model] = z.getinfo("assets/" + match[1]).file_size
            return {"artifact_id": 16883639785, "run_id": 49544759209, "archive_sha256": ARCHIVE,
                    "apk_bytes": apk.stat().st_size, "apk_crc_members": len(z.infolist()),
                    "embedded": info, "archive_badging_sdk_min_target": [24, 36],
                    "signature": proof, "android_import_bytes": remaps,
                    "pass_wagon_compiled": "assets/game/pass_wagon.gdc" in z.namelist()}, inventory


def value(source, name):
    match = re.search(r"(?m)^const\s+" + re.escape(name) + r"\s*:=\s*(.+)$", source)
    require(match, f"Missing literal: {name}")
    if match[1].strip() == "[":
        return source[match.start(1):source.index("\n]", match.start(1)) + 2]
    return match[1].strip()


def records(source, key):
    expr = value(source, key)
    if not expr.startswith("["):
        require(re.fullmatch(r"[A-Z_]+(?:\s*\+\s*[A-Z_]+)*", expr), f"Unsupported composition: {key}")
        return [row for part in expr.split("+") for row in literal_rows(value(source, part.strip()))]
    return literal_rows(expr)


def literal_rows(expr):
    # Read only the project's literal vectors/records; never execute a candidate script.
    require(expr.startswith("[") and expr.endswith("]"), "Expected a literal list")
    expr = re.sub(r"\b(?:Vector[23]|Rect2i)(?=\()", "", expr)
    expr = re.sub(r"\bBRIDGE_CENTER\b|BRIDGES\[\d+\]\.center", lambda m: repr(m[0]), expr)
    return ast.literal_eval(expr)


def geometry(source):
    bounds = value(source, "BOUNDS")
    require(bounds.startswith("Rect2("), "Expected rectangular district")
    x, z, w, h = ast.literal_eval(bounds[5:])
    require(w > 0 and h > 0 and all(math.isfinite(v) for v in (x, z, x+w, z+h)), "Invalid extent")
    district = {"bounds_xz_min_max_m": [x, z, x+w, z+h], "envelope_m2": w*h,
                "diagonal_m": round(math.hypot(w, h), 3)}
    routes = records(source, "ROADS")
    ids = set()
    lengths = {}
    totals = [0.0, 0.0]
    connected = set()
    pending = []
    for road in routes:
        points, name = road["points"], road["id"]
        require(name not in ids and len(points) >= 2 and road["width"] > 0, "Invalid road record")
        ids.add(name)
        require(all(x <= a < x+w and z <= c < z+h and math.isfinite(b) for a, b, c in points),
                f"Road outside district: {name}")
        pending.append(set(points))
        lengths[name] = []
        for i, line in enumerate(([p[::2] for p in points], points)):
            length = sum(math.dist(a, b) for a, b in zip(line, line[1:]))
            require(math.isfinite(length) and length > 0, "Invalid path length")
            lengths[name].append(round(length, 3))
            totals[i] += length
    # Shared surveyed vertices indicate connectivity, not passable terrain.
    while pending:
        link = next((p for p in pending if not connected or connected.intersection(p)), None)
        require(link is not None, "Disconnected road vertices")
        connected.update(link)
        pending.remove(link)
    district.update(roads_xz_xyz_m=lengths, totals_xz_xyz_m=[round(n, 3) for n in totals])
    return district


def compare(old, new, strict=False):
    was, now = geometry(old), geometry(new)
    left, top, right, bottom = was["bounds_xz_min_max_m"]
    a, b, c, d = now["bounds_xz_min_max_m"]
    require(a <= left and b <= top and c >= right and d >= bottom, "Lost a baseline edge")
    require(value(old, "BRIDGE_CENTER") == value(new, "BRIDGE_CENTER"), "Moved bridge")
    for key in ("ROADS", "VILLAGES", "BRIDGES", "LANDMARKS"):
        rows = records(new, key)
        require(len({row["id"] for row in rows}) == len(rows), f"Duplicate {key}")
        require(all(row in rows for row in records(old, key)), f"Changed or missing baseline {key}")
    expanded = now["envelope_m2"] > was["envelope_m2"]
    outside = any(not (left <= x < right and top <= z < bottom)
                  for road in records(new, "ROADS") for x, _, z in road["points"])
    if strict:
        require(expanded and outside, "No larger envelope with a connected road reaching beyond source16")
    return {"reference": was, "candidate": now, "larger_envelope": expanded,
            "connected_road_vertex_beyond_reference": outside, "playable_area_verified": False}


def settings(commit):
    preset = blob(commit, "export_presets.cfg")
    cfg = configparser.ConfigParser(interpolation=None)
    cfg.read_string(preset.decode())
    opts = cfg["preset.0.options"]
    require(cfg["preset.0"]["name"] == '"Android"' and opts["package/unique_name"] == '"com.orom.stillwaters"'
            and opts.getboolean("package/signed") and
            [k for k in opts if k.startswith("architectures/") and opts.getboolean(k)] == ["architectures/arm64-v8a"],
            "Unexpected Android export")
    radii = {}
    for script, keys in (("world_stream", ("CELL_SIZE", "PHYSICS_RADIUS", "MIDDLE_RADIUS", "VIEW_RADIUS")),
                         ("rural_world", ("SITE_LOAD", "SITE_UNLOAD", "DECOR_LOAD", "DECOR_UNLOAD"))):
        src = blob(commit, "game/" + script + ".gd").decode()
        radii.update({key: float(value(src, key)) for key in keys})
    for script, camera in (("player", "camera"), ("product_world", "car_camera")):
        src = blob(commit, "game/" + script + ".gd").decode()
        match = re.search(r"(?m)^\s*" + camera + r"\.far\s*=\s*([0-9.]+)\s*$", src)
        require(match, f"Unknown far plane: {camera}")
        radii[camera + "_far"] = float(match[1])
    return {"commit": commit, "export_presets_sha256": sha256(preset).hexdigest(),
            "package": opts["package/unique_name"].strip('"'), "abi": "arm64-v8a",
            "version": opts["version/name"].strip('"'), "version_code": opts.getint("version/code"),
            "radii_and_far_planes_m": radii,
            "pass_wagon_script_present": bool(git(REPO, "ls-tree", commit, "--", "game/pass_wagon.gd")),
            "vehicle_glb_bytes": {p: len(blob(commit, "assets/" + p)) for p in MODELS[:2]}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("apksig", type=Path)
    parser.add_argument("candidate", help="Exact Git commit SHA, not a branch")
    parser.add_argument("--baked-dir", required=True, type=Path)
    parser.add_argument("--require-expansion", action="store_true")
    args = parser.parse_args()
    ref = args.candidate
    require(re.fullmatch("[0-9a-f]{40}", ref) and git(REPO, "cat-file", "-t", ref).strip() == b"commit",
            "Candidate must be a full commit SHA")
    old, new = (blob(c, "game/rural_layout.gd").decode() for c in (SOURCE, ref))
    world = compare(old, new, args.require_expansion)
    require(blob(SOURCE, "game/village_layout.gd") == blob(ref, "game/village_layout.gd"),
            "Sarband layout changed; review separately")
    signed, before = reference(args.archive, args.apksig)
    after = bakes(ref, (args.baked_dir / "manifest.json").read_bytes(),
                  lambda p: (args.baked_dir / Path(p).name).read_bytes())
    require(before.keys() <= after.keys(), "Missing settlement resource")
    changed = {p: after[p]["bytes"] - row["bytes"] for p, row in before.items() if after[p] != row}
    print(json.dumps({"signed_reference": signed, "world": world, "source16": settings(SOURCE),
                      "candidate_source_only": settings(ref), "bakes": {"signed": len(before),
                      "candidate": len(after), "identical": len(before)-len(changed),
                      "changed_byte_deltas": changed}}, indent=2, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except Refusal as exc:
        sys.exit(f"REFUSED: {exc}")
