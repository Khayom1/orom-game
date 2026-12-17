#!/usr/bin/env python3
"""Measure one actor's rest-pose LOD changes at the same skin UV coordinates.

Usage: python3 tools/face_lod.py F01M01_LOD0.glb F01M01_LOD1.glb
Requires the matching LOD0.face.json and the same UV atlas layout, metre scale
and mesh-local frame. Not a nearest-surface, animation, phone or visual test.
"""
import json
import math
from pathlib import Path
import statistics
import sys

from character_audit import Asset, at, unique_keys
from face_check import capture, skin
from identity_morphs import IDS, ZONES, digest, distance, require, signature


def surface(path):
    asset = Asset(path)
    require(asset.binary is not None and len(asset.files) == 1, "self-contained GLB required")
    actor, xyz, _ = skin(asset)
    doc = asset.doc
    parts = [p for m in doc["meshes"] for p in m["primitives"] if "material" in p
             and at(doc["materials"], p["material"]).get("name") == "Face Neck Hands"]
    require(len(parts) == 1, "ambiguous skin surface")
    part, = parts
    uv = list(asset.rows(part["attributes"]["TEXCOORD_0"]))
    require(len(uv) == len(xyz) and len(uv[0]) == 2, "expected matching uv coordinates")
    idx = [i for i, in asset.rows(part["indices"])]
    return actor, digest(asset.files[asset.path.name]), xyz, uv, list(zip(idx[::3], idx[1::3], idx[2::3]))


def project(uv, triangles, xyz, target):
    """Interpolate a coarse triangle at an exact fine-LOD UV. Reject folded/ambiguous charts."""
    matches = []
    for i, j, k in triangles:
        a, b, c = uv[i], uv[j], uv[k]
        u, v = target[0]-a[0], target[1]-a[1]
        x, y = b[0]-a[0], b[1]-a[1]
        s, t = c[0]-a[0], c[1]-a[1]
        det = x*t - y*s
        if abs(det) < 1e-12:
            continue
        p, q = (u*t - v*s)/det, (v*x - u*y)/det
        if min(1-p-q, p, q) >= -1e-7:
            matches.append(tuple((1-p-q)*a + p*b + q*c for a, b, c in zip(xyz[i], xyz[j], xyz[k])))
    require(matches and all(math.dist(m, matches[0]) < 1e-5 for m in matches),
            "marker on missing or ambiguous UV correspondence")
    return matches[0]


def measure(high, low):
    mapping = json.loads(high.with_suffix(".face.json").read_text(), object_pairs_hook=unique_keys)
    actor, reference = capture(high, mapping)
    a, sha_hi, xyz, uv, _ = surface(high)
    b, sha_lo, low_xyz, low_uv, tri = surface(low)
    require(a == b == actor and sha_hi == mapping["glb_sha256"] and sha_hi != sha_lo,
            "provide two different LOD files of the same actor")
    indices = mapping["vertices"]
    projected = [project(low_uv, tri, low_xyz, uv[i]) for i in indices]
    errors = [1000*math.dist(xyz[i], p) for i, p in zip(indices, projected)]
    worst = IDS[errors.index(max(errors))]
    return {
        "scope": "UV-corresponding static positions of one actor in a common metre-scale frame",
        "actor": actor, "lod0_sha256": sha_hi, "lod1_sha256": sha_lo, "markers": len(errors),
        "within_0.001_mm": sum(e < .001 for e in errors),
        "rms_mm": round(math.hypot(*errors)/math.sqrt(len(errors)), 6),
        "median_mm": round(statistics.median(errors), 6),
        "max_mm": round(max(errors), 6), "max_source_vertex": worst,
        "max_zone": next(k for k, ids in ZONES.items() if worst in ids),
        "normalized_shape_delta": round(distance(reference, signature(projected)), 9),
        "visual_lod_switch_approval": "not measured",
    }


if __name__ == "__main__":
    try:
        require(len(sys.argv) == 3, __doc__)
        print(json.dumps(measure(Path(sys.argv[1]), Path(sys.argv[2])), indent=2))
    except (OSError, ValueError, TypeError, KeyError, IndexError, OverflowError) as exc:
        sys.exit(f"Cannot compare LODs: {exc}")

