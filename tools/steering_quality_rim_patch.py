#!/usr/bin/env python3
"""Repair only the two existing steering-rim frames, without a Blender re-export.

Every prior BIN byte, position accessor, material, node, and non-rim triangle is
retained. New indices and rim normals are appended, then only their accessors
are redirected. The inverse recovers the exact instrument-patched prior GLB so
its separate, unchanged dial-removal proof remains independently verifiable.
"""
from __future__ import annotations

import argparse
import base64
import copy
import hashlib
import json
import math
import os
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
BASE_COMMIT = "0eaa863ffe32060ca7be086efd648ed705b40bf6"
PROOF = ROOT / "assets/vehicles/instruments/rim_patch.json"
MODELS = {
    "assets/vehicles/sarband_4x4.glb": {
        "sha256": "b9003570609deee6ba07519b271750e43eb48158aa8fb7d473ef1fb429f1f10b",
        "material": "Dark leather", "segments": 48, "sides": 10,
        "radius": .19, "tube_radius": .022, "generator": "tools/build_vehicle.py",
    },
    "assets/rural_vehicle/rural_pickup.glb": {
        "sha256": "33d2705ee75eec9259cbf9d9693c279f32ad262b973c1fcd41ee08b68526c085",
        "material": "Work graphite", "segments": 40, "sides": 8,
        "radius": .19, "tube_radius": .021, "generator": "tools/build_rural_pickup.py",
    },
}
SOURCES = ("tools/steering_quality_rim_patch.py", "tools/build_vehicle.py",
           "tools/build_rural_pickup.py", "tools/rural_meshlib.py")


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def unpack(raw: bytes) -> tuple[dict, bytes, bytes]:
    if len(raw) < 28 or struct.unpack_from("<4sII", raw) != (b"glTF", 2, len(raw)):
        raise ValueError("Unexpected GLB envelope")
    size, kind = struct.unpack_from("<I4s", raw, 12)
    if kind != b"JSON" or size % 4 or 28 + size > len(raw):
        raise ValueError("Unexpected GLB JSON chunk")
    original_json = raw[20:20 + size]
    binary_size, kind = struct.unpack_from("<I4s", raw, 20 + size)
    if kind != b"BIN\0" or 28 + size + binary_size != len(raw):
        raise ValueError("Unexpected GLB binary chunks")
    doc = json.loads(original_json)
    if len(doc.get("buffers", [])) != 1 or "uri" in doc["buffers"][0]:
        raise ValueError("Expected one embedded buffer")
    return doc, raw[28 + size:], original_json


def pack(json_bytes: bytes, blob: bytes) -> bytes:
    json_bytes += b" " * (-len(json_bytes) % 4)
    blob += b"\0" * (-len(blob) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 28 + len(json_bytes) + len(blob))
            + struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes
            + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def values(doc: dict, blob: bytes, index: int) -> list:
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    if a.get("sparse") or a.get("normalized") or v.get("buffer", 0) != 0:
        raise ValueError("Unexpected sparse, normalized, or external accessor")
    width = {"SCALAR": 1, "VEC3": 3}[a["type"]]
    fmt = {5126: "f", 5123: "H", 5125: "I"}[a["componentType"]]
    item_bytes = struct.calcsize("<" + fmt * width)
    stride = v.get("byteStride", item_bytes)
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    if stride < item_bytes or start < 0 or a["count"] < 1:
        raise ValueError("Invalid accessor bounds")
    stop = start + (a["count"] - 1) * stride + item_bytes
    if stop > len(blob) or stop > v.get("byteOffset", 0) + v["byteLength"]:
        raise ValueError("Accessor exceeds its actual buffer view")
    out = [struct.unpack_from("<" + fmt * width, blob, start + i * stride)
           for i in range(a["count"])]
    return [x[0] for x in out] if width == 1 else out


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0])


def canonical_point(i: int, j: int, spec: dict) -> tuple[tuple, tuple]:
    theta = math.tau * i / spec["segments"]
    phi = math.tau * j / spec["sides"]
    radial = (math.cos(theta), math.sin(theta), 0.0)
    normal = (-radial[0] * math.sin(phi), -radial[1] * math.sin(phi), -math.cos(phi))
    point = (radial[0] * spec["radius"] + normal[0] * spec["tube_radius"],
             radial[1] * spec["radius"] + normal[1] * spec["tube_radius"],
             normal[2] * spec["tube_radius"])
    return point, normal


def ring_replacement(doc: dict, blob: bytes, path: str) -> dict:
    spec = MODELS[path]
    nodes = [n for n in doc["nodes"] if n.get("name") == "Steering"]
    if len(nodes) != 1:
        raise ValueError("Expected exactly one actual Steering node")
    node = nodes[0]
    if any(abs(a - b) > 1e-6 for a, b in zip(node.get("translation", []), (-.49, .63, -.48))) or len(node.get("translation", [])) != 3:
        raise ValueError("Steering pivot differs from the unchanged original")
    if any(k in node for k in ("matrix", "rotation", "scale")):
        raise ValueError("Unexpected transformed Steering mesh")
    mesh_index = node["mesh"]
    matches = [(i, p) for i, p in enumerate(doc["meshes"][mesh_index]["primitives"])
               if doc["materials"][p["material"]].get("name") == spec["material"]]
    if len(matches) != 1:
        raise ValueError("Expected exactly one original rim material primitive")
    primitive_index, primitive = matches[0]
    if primitive.get("mode", 4) != 4 or set(primitive["attributes"]) != {"POSITION", "NORMAL"}:
        raise ValueError("Unexpected rim primitive mode/attributes")
    positions = values(doc, blob, primitive["attributes"]["POSITION"])
    normals = values(doc, blob, primitive["attributes"]["NORMAL"])
    indices = values(doc, blob, primitive["indices"])
    if len(positions) != len(normals) or len(indices) % 3:
        raise ValueError("Unexpected rim accessor sizes")
    grid = {}
    deviation = 0.0
    for vertex_index, point in enumerate(positions):
        radial = math.hypot(point[0], point[1])
        if not spec["radius"] - spec["tube_radius"] - 1e-6 <= radial <= spec["radius"] + spec["tube_radius"] + 1e-6 or abs(point[2]) > spec["tube_radius"] + 1e-6:
            continue
        i = round(math.atan2(point[1], point[0]) / math.tau * spec["segments"]) % spec["segments"]
        phi = math.atan2((spec["radius"] - radial) / spec["tube_radius"], -point[2] / spec["tube_radius"])
        j = round(phi / math.tau * spec["sides"]) % spec["sides"]
        expected, _ = canonical_point(i, j, spec)
        error = math.sqrt(dot(sub(point, expected), sub(point, expected)))
        if error > 1e-6 or (i, j) in grid:
            raise ValueError("Actual rim is not the complete unchanged authored point set")
        deviation = max(deviation, error)
        grid[i, j] = vertex_index
    if len(grid) != spec["segments"] * spec["sides"]:
        raise ValueError("Missing or extra actual rim vertices")
    rim = set(grid.values())
    slots = []
    for offset in range(0, len(indices), 3):
        count = sum(index in rim for index in indices[offset:offset + 3])
        if count not in (0, 3):
            raise ValueError("Rim is joined to an unrelated vertex")
        if count == 3:
            slots.append(offset)
    if len(slots) != 2 * len(rim):
        raise ValueError("Unexpected actual rim triangle count")
    replacement = []
    for i in range(spec["segments"]):
        k = (i + 1) % spec["segments"]
        for j in range(spec["sides"]):
            q = (j + 1) % spec["sides"]
            a, b, c, d = grid[i, j], grid[i, q], grid[k, q], grid[k, j]
            replacement += [(a, b, c), (a, c, d)]
    fixed_normals = list(normals)
    for cell, index in grid.items():
        fixed_normals[index] = canonical_point(*cell, spec)[1]
    fixed_indices = list(indices)
    for offset, triangle in zip(slots, replacement):
        fixed_indices[offset:offset + 3] = triangle
    edges = {}
    minimum_facing = 1.0
    for triangle in replacement:
        a, b, c = [positions[i] for i in triangle]
        normal = cross(sub(b, a), sub(c, a))
        magnitude = math.sqrt(dot(normal, normal))
        average = tuple(sum(fixed_normals[i][axis] for i in triangle) for axis in range(3))
        facing = dot(normal, average) / (magnitude * math.sqrt(dot(average, average))) if magnitude else -1.0
        if facing < .95:
            raise ValueError("Stable ring has a degenerate/backward/twisted face")
        minimum_facing = min(minimum_facing, facing)
        for a_index, b_index in zip(triangle, triangle[1:] + triangle[:1]):
            key = tuple(sorted((a_index, b_index)))
            edges.setdefault(key, []).append(a_index < b_index)
    if any(sorted(directions) != [False, True] for directions in edges.values()):
        raise ValueError("Stable ring is not a closed consistently wound manifold")
    for i in range(len(normals)):
        if i not in rim and fixed_normals[i] != normals[i]:
            raise ValueError("Unrelated normal changed")
    return {"mesh": mesh_index, "primitive": primitive_index,
            "old_normal_accessor": primitive["attributes"]["NORMAL"],
            "old_index_accessor": primitive["indices"], "position_accessor": primitive["attributes"]["POSITION"],
            "normals": fixed_normals, "indices": fixed_indices,
            "rim_vertices": len(rim), "rim_triangles": len(replacement),
            "retained_non_rim_vertices": len(positions) - len(rim),
            "retained_non_rim_triangles": len(indices) // 3 - len(replacement),
            "point_set_max_rounding_deviation_m": deviation,
            "minimum_outward_face_normal_cosine": minimum_facing}


def append_accessor(doc: dict, blob: bytes, old_index: int, rows: list, *, normals: bool) -> tuple[bytes, int, str]:
    accessor = copy.deepcopy(doc["accessors"][old_index])
    fmt = "f" if normals else {5123: "H", 5125: "I"}[accessor["componentType"]]
    flat = [value for row in rows for value in row] if normals else rows
    chunk = struct.pack("<" + fmt * len(flat), *flat)
    blob += b"\0" * (-len(blob) % 4)
    view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(chunk), "target": 34962 if normals else 34963}
    doc["bufferViews"].append(view)
    accessor.update({"bufferView": len(doc["bufferViews"]) - 1, "byteOffset": 0, "count": len(rows)})
    if "min" in accessor:
        accessor["min"] = [min(row[axis] for row in rows) for axis in range(3)] if normals else [min(rows)]
    if "max" in accessor:
        accessor["max"] = [max(row[axis] for row in rows) for axis in range(3)] if normals else [max(rows)]
    doc["accessors"].append(accessor)
    return blob + chunk, len(doc["accessors"]) - 1, sha(chunk)


def patch(original: bytes, path: str) -> tuple[bytes, dict]:
    if path not in MODELS or sha(original) != MODELS[path]["sha256"]:
        raise ValueError("Exact instrument-patched original asset required")
    source, old_blob, original_json = unpack(original)
    doc = copy.deepcopy(source)
    replacement = ring_replacement(source, old_blob, path)
    primitive = doc["meshes"][replacement["mesh"]]["primitives"][replacement["primitive"]]
    blob, normal_accessor, normal_sha = append_accessor(doc, old_blob, replacement["old_normal_accessor"], replacement["normals"], normals=True)
    blob, index_accessor, index_sha = append_accessor(doc, blob, replacement["old_index_accessor"], replacement["indices"], normals=False)
    primitive["attributes"]["NORMAL"] = normal_accessor
    primitive["indices"] = index_accessor
    doc["buffers"][0]["byteLength"] = len(blob)
    # Undo exactly the two redirects and appended arrays, then compare every
    # JSON field and every prior binary byte. Positions are never rewritten.
    restored = copy.deepcopy(doc)
    p = restored["meshes"][replacement["mesh"]]["primitives"][replacement["primitive"]]
    p["attributes"]["NORMAL"] = replacement["old_normal_accessor"]
    p["indices"] = replacement["old_index_accessor"]
    restored["accessors"] = restored["accessors"][:len(source["accessors"])]
    restored["bufferViews"] = restored["bufferViews"][:len(source["bufferViews"])]
    restored["buffers"] = source["buffers"]
    if restored != source or not blob.startswith(old_blob):
        raise ValueError("Rim patch escaped its strict binary/JSON scope")
    candidate = pack(json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode(), blob)
    spec = MODELS[path]
    record = {"path": path, "prior_sha256": sha(original), "candidate_sha256": sha(candidate),
              "prior_bytes": len(original), "candidate_bytes": len(candidate),
              "prior_binary_prefix_bytes": len(old_blob), "prior_binary_sha256": sha(old_blob),
              "prior_json_base64": base64.b64encode(original_json).decode(),
              "all_prior_binary_bytes_preserved": True, "all_position_accessor_bytes_unchanged": True,
              "all_non_rim_topology_normals_materials_nodes_unchanged": True,
              "radius_m": spec["radius"], "tube_radius_m": spec["tube_radius"],
              "segments": spec["segments"], "sides": spec["sides"],
              "fixed_cross_section_axis": [0, 0, -1],
              "new_normal_accessor": normal_accessor, "new_index_accessor": index_accessor,
              "new_normal_sha256": normal_sha, "new_index_sha256": index_sha,
              "recipe_sources": {p: sha((ROOT / p).read_bytes()) for p in SOURCES},
              **{k: v for k, v in replacement.items() if k not in ("normals", "indices")}}
    return candidate, record


def restore_prior(record: dict, candidate: bytes) -> bytes:
    if sha(candidate) != record["candidate_sha256"]:
        raise ValueError("Current GLB does not match its rim successor receipt")
    _, blob, _ = unpack(candidate)
    prefix = blob[:record["prior_binary_prefix_bytes"]]
    if sha(prefix) != record["prior_binary_sha256"]:
        raise ValueError("Preserved prior binary prefix was altered")
    prior = pack(base64.b64decode(record["prior_json_base64"], validate=True), prefix)
    expected, expected_record = patch(prior, record["path"])
    if candidate != expected or record != expected_record:
        raise ValueError("Exact prior reconstruction or bounded rim successor differs")
    return prior


def proof_for(records: list[dict]) -> dict:
    return {"schema": "orom-steering-rim-successor-v1", "base_commit": BASE_COMMIT,
            "method": "Original BIN/position preserving fixed planar steering ring indices and analytic normals",
            "blender_reexport_performed": False,
            "prior_instrument_proof_sha256": sha((ROOT / "assets/vehicles/instruments/model_patch.json").read_bytes()),
            "models": records}


def check_all() -> list[dict]:
    proof = json.loads(PROOF.read_text())
    if proof != proof_for(proof["models"]) or [r["path"] for r in proof["models"]] != list(MODELS):
        raise ValueError("Unexpected successor proof/source inventory")
    for record in proof["models"]:
        raw = (ROOT / record["path"]).read_bytes()
        restore_prior(record, raw)
        manifest = json.loads((ROOT / record["path"]).with_name("manifest.json").read_text())
        if manifest["sha256"] != sha(raw) or manifest["bytes"] != len(raw):
            raise ValueError("Model manifest is stale")
    return proof["models"]


def apply(original_backup: Path) -> None:
    backup = original_backup.resolve()
    if backup.is_relative_to(ROOT.resolve()):
        raise ValueError("Original backup must be outside this checkout")
    prepared = []
    for path in MODELS:
        file = ROOT / path
        if file.is_symlink():
            raise ValueError("Never write an asset through a shared import link")
        original = file.read_bytes()
        candidate, record = patch(original, path)
        destination = backup / path
        if destination.exists() and destination.read_bytes() != original:
            raise ValueError("Conflicting original backup")
        prepared.append((path, original, candidate, record, destination))
    changes = {}
    for path, original, candidate, record, destination in prepared:
        destination.parent.mkdir(parents=True, exist_ok=True)
        if not destination.exists():
            destination.write_bytes(original)
        changes[ROOT / path] = candidate
        manifest_path = (ROOT / path).with_name("manifest.json")
        manifest = json.loads(manifest_path.read_text())
        manifest.update({"bytes": len(candidate), "sha256": sha(candidate),
                         "steering_rim_refinement": "Only fixed-frame rim indices/normals appended. Exact positions, pivots, materials and non-rim geometry retained; reversible proof assets/vehicles/instruments/rim_patch.json. No Blender re-export."})
        changes[manifest_path] = (json.dumps(manifest, indent=2, ensure_ascii=False) + "\n").encode()
    proof = proof_for([row[3] for row in prepared])
    changes[PROOF] = (json.dumps(proof, indent=2) + "\n").encode()
    old = {p: p.read_bytes() if p.exists() else None for p in changes}
    try:
        for path, data in changes.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            temporary = path.with_name(path.name + ".rim-tmp")
            temporary.write_bytes(data)
            os.replace(temporary, path)
        check_all()
    except BaseException:
        for path, data in old.items():
            if data is None:
                path.unlink(missing_ok=True)
            else:
                path.write_bytes(data)
        raise


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--original-backup", type=Path)
    args = parser.parse_args()
    if args.apply:
        if args.original_backup is None:
            parser.error("--apply requires an external --original-backup")
        apply(args.original_backup)
    records = check_all()
    print("OROM_STEERING_RIM_PATCH_OK", json.dumps([{k: r[k] for k in (
        "path", "rim_vertices", "rim_triangles", "retained_non_rim_vertices",
        "retained_non_rim_triangles", "point_set_max_rounding_deviation_m",
        "minimum_outward_face_normal_cosine", "candidate_sha256")} for r in records]))


if __name__ == "__main__":
    main()
