#!/usr/bin/env python3
"""Check mapped OROM facial landmarks in actual GLBs; no texture or ID credit."""
import argparse
import json
import math
from pathlib import Path
import sys

from character_audit import Asset, at, unique_keys
from identity_morphs import HERE, IDS, compare, digest, require, roster, signature


def skin(asset):
    """Select one indexed facial surface which is in the default scene."""
    doc = asset.doc
    todo = at(doc["scenes"], doc.get("scene", 0))["nodes"][:]
    seen, matches = set(), []
    while todo:
        i = todo.pop()
        node = at(doc["nodes"], i)
        require(i not in seen, "invalid scene tree")
        seen.add(i)
        todo.extend(node.get("children", []))
        if "mesh" not in node:
            continue
        mesh = at(doc["meshes"], node["mesh"])
        for part in mesh["primitives"]:
            if "material" in part and at(doc["materials"], part["material"]).get("name") == "Face Neck Hands":
                matches.append((node, mesh, part))
    require(len(matches) == 1, "expected exactly one visible Face Neck Hands surface")
    node, mesh, part = matches[0]
    require(part.get("mode", 4) == 4 and "KHR_draco_mesh_compression" not in part.get("extensions", {}),
            "expected decoded triangle geometry")
    positions = part["attributes"]["POSITION"]
    a = asset.accessor(positions)
    require(a["type"] == "VEC3" and a["componentType"] == 5126, "expected float positions")
    points = [list(v) for v in asset.rows(positions)]
    ac = asset.accessor(part["indices"])
    require(ac["type"] == "SCALAR" and ac["componentType"] in (5121, 5123, 5125)
            and ac["count"] % 3 == 0 and not ac.get("normalized"), "invalid face indices")
    referenced = {i for (i,) in asset.rows(part["indices"])}
    require(len(referenced) >= len(IDS) and max(referenced) < len(points), "invalid facial vertex range")

    # glTF precedence: node.weights > mesh.weights > zeros. Deliberately examine
    # the rest identity, not animated expressions or skeletal deformation.
    targets = part.get("targets", [])
    weights = node.get("weights", mesh.get("weights", [0] * len(targets)))
    require(len(weights) == len(targets), "morph count mismatch")
    for w, target in zip(weights, targets):
        require(type(w) in (int, float) and math.isfinite(w), "invalid morph weight")
        if "POSITION" not in target:
            continue
        idx = target["POSITION"]
        a = asset.accessor(idx)
        require(a["type"] == "VEC3" and a["componentType"] == 5126 and a["count"] == len(points),
                "invalid morph target")
        for p, delta in zip(points, asset.rows(idx), strict=True):
            for axis in range(3):
                p[axis] += w * delta[axis]
    return node["name"], points, referenced


def bind(path, source):
    """Use the local exporter's original-index stream to bind only 58 positions, not a GLB dump."""
    asset = Asset(path)
    actor, points, used = skin(asset)
    require(asset.binary is not None and len(asset.files) == 1, "self-contained GLB required")
    require(isinstance(source, list) and len(source) == len(points) and
            all(type(v) is int and 0 <= v < 13380 for v in source), "invalid hm08 skin index stream")
    ids = []
    for marker in IDS:
        matches = [i for i, v in enumerate(source) if v == marker and i in used]
        require(matches and all(points[m] == points[matches[0]] for m in matches),
                f"missing or inconsistent skin mapping for {marker}")
        ids.append(matches[0])
    signature([points[i] for i in ids])
    return {"schema": "orom.hm08-face/1", "actor_id": actor,
            "glb_sha256": digest(asset.files[asset.path.name]), "vertices": ids}


def capture(path, binding):
    asset = Asset(path)
    require(asset.binary is not None and len(asset.files) == 1, "self-contained GLB required")
    require(binding["schema"] == "orom.hm08-face/1"
            and binding["glb_sha256"] == digest(asset.files[asset.path.name]), "stale facial binding")
    actor, points, referenced = skin(asset)
    ids = binding["vertices"]
    require(actor == binding["actor_id"] and len(ids) == len(set(ids)) == len(IDS)
            and all(type(i) is int and i in referenced for i in ids), "invalid facial binding")
    return actor, signature([points[i] for i in ids])


def audit(paths, allowed):
    shapes, hashes = {}, {}
    for path in paths:
        binding = json.loads(path.with_suffix(".face.json").read_text(), object_pairs_hook=unique_keys)
        actor, sig = capture(path, binding)
        require(actor in allowed and actor not in shapes, "unknown or repeated actor")
        shapes[actor] = sig
        hashes[actor] = binding["glb_sha256"]
    report = compare(shapes)
    return {"scope": "Selected exported rest positions only; not an assessment of likeness or realism",
            "checked_glbs": hashes, "unmeasured_slots": len(allowed) - len(shapes),
            "result": ("INSUFFICIENT_PAIRS" if not report["pairs"] else
                       "REVIEW" if report["flags"] else "NO_FLAGS_IN_SAMPLE"),
            "geometric_comparison": report}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--roster", type=Path, default=HERE.parent / "roster/roster.json")
    sub = p.add_subparsers(dest="command", required=True)
    b = sub.add_parser("bind", help="generate an export-specific sidecar from original skin vertex IDs")
    b.add_argument("glb", type=Path)
    b.add_argument("source", type=Path)
    c = sub.add_parser("compare", help="read GLBs with matching .face.json sidecars")
    c.add_argument("files", nargs="+", type=Path)
    c.add_argument("--all", action="store_true", help="also fail if any approved slot is unmeasured")
    args = p.parse_args()
    allowed = {row["actor_id"] for row in roster(args.roster)}
    if args.command == "bind":
        binding = bind(args.glb, json.loads(args.source.read_text()))
        require(binding["actor_id"] in allowed, "unknown actor")
        print(json.dumps(binding, separators=(",", ":")))
        return 0
    result = audit(args.files, allowed)
    print(json.dumps(result, indent=2))
    return int(result["result"] != "NO_FLAGS_IN_SAMPLE" or (args.all and result["unmeasured_slots"] > 0))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, TypeError, KeyError, IndexError, OverflowError) as exc:
        print(f"Cannot check exported facial geometry: {exc}", file=sys.stderr)
        sys.exit(2)

