#!/usr/bin/env python3
"""Check LOD compatibility and sampled surface drift; never substitute this for visual review."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

from character_audit import Asset, require, sha256
from verify_motion import replay


def dot(a, b):
    return np.einsum("ij,ij->i", a, b)


def point_triangle_sq(points, triangles):
    """One point per triangle: squared distance to the face or any of its three edges."""
    a, b, c = triangles.transpose(1, 0, 2)
    ab, ac, ap = b-a, c-a, points-a
    normal = np.cross(ab, ac)
    norm2 = dot(normal, normal)
    best = np.full(len(points), np.inf)
    inside = norm2 > 1e-24
    for start, end in ((a, b), (b, c), (c, a)):
        line, offset = end-start, points-start
        u = np.clip(dot(line, offset)/np.maximum(dot(line, line), 1e-30), 0, 1)
        delta = offset - line*u[:, None]
        best = np.minimum(best, dot(delta, delta))
        inside &= dot(normal, np.cross(line, offset)) >= 0
    best[inside] = dot(normal, ap)[inside]**2 / norm2[inside]
    return best


def distances(points, target):
    """Nearest vertex upper bound + conservative triangle bounding spheres, split by size."""
    flat = target.reshape(-1, 3)
    upper = cKDTree(flat).query(points)[0]
    best = upper**2
    centers = target.mean(1)
    radius = np.linalg.norm(target-centers[:, None], axis=2).max(1)
    bins = np.ceil(np.log2(np.maximum(radius, 1e-12)))
    for k in np.unique(bins):
        ids = np.flatnonzero(bins == k)
        tree = cKDTree(centers[ids])
        bound = radius[ids].max() + 1e-10
        for begin in range(0, len(points), 1024):
            p = points[begin:begin+1024]
            neighbors = tree.query_ball_point(p, upper[begin:begin+len(p)] + bound)
            rows = np.repeat(np.arange(len(p)), [len(x) for x in neighbors])
            if not len(rows):
                continue
            cols = ids[np.fromiter((j for items in neighbors for j in items), np.int64, count=len(rows))]
            sq = point_triangle_sq(p[rows], target[cols])
            np.minimum.at(best, begin+rows, sq)
    return np.sqrt(best)


def signature(asset):
    d = asset.doc
    require(len(d["skins"]) == len(d["meshes"]) == 1, "expected single OROM skin and mesh")
    skin = d["skins"][0]
    data = {"joints": [(i, d["nodes"][i]) for i in skin["joints"]],
            "skeleton": skin.get("skeleton"), "bind": list(asset.rows(skin["inverseBindMatrices"])),
            "clips": []}
    for anim in d["animations"]:
        channels = []
        for channel in anim["channels"]:
            s = anim["samplers"][channel["sampler"]]
            channels.append((channel["target"], s.get("interpolation", "LINEAR"),
                             list(asset.rows(s["input"])), list(asset.rows(s["output"]))))
        data["clips"].append((anim["name"], channels))
    return sha256(json.dumps(data, separators=(",", ":"), sort_keys=True).encode())


def surfaces(a):
    d = a.doc
    walk = next(x for x in d["animations"] if x["name"] == "walk")
    _, matrices, _ = replay(a, walk, np.array([0., .25, 1.]))
    parts = {}
    for p in d["meshes"][0]["primitives"]:
        name = d["materials"][p["material"]]["name"]
        require(name not in parts, "repeated material name")
        if name not in ("Face Neck Hands", "Tailoring", "Shoes", "Sclera Iris"):
            continue
        attrs = p["attributes"]
        xyz, weights, indices = (np.asarray(list(a.rows(attrs[key])))
                                 for key in ("POSITION", "WEIGHTS_0", "JOINTS_0"))
        faces = np.asarray(list(a.rows(p["indices"]))).reshape(-1, 3)
        points = np.column_stack((xyz, np.ones(len(xyz))))
        rest = xyz[faces]
        posed = np.zeros_like(xyz)
        for j in range(4):
            pose = matrices[1, indices[:, j], :3]
            posed += np.einsum("vij,vj->vi", pose, points)*weights[:, j, None]
        parts[name] = {"rest": rest, "walk_25pct": posed[faces]}
    require(set(parts) == {"Face Neck Hands", "Tailoring", "Shoes", "Sclera Iris"}, "missing core surface")
    return parts


def compare(ref, candidate):
    a, b = Asset(ref), Asset(candidate)
    sig = signature(a)
    require(signature(b) == sig, "joint order, bind or motion mismatch")
    x, y = surfaces(a), surfaces(b)
    results = {}
    for part in sorted(x):
        details = {}
        results[part] = details
        for pose in x[part]:
            stats = {}
            details[pose] = stats
            for left, right, name in ((x, y, "close_to_lod"), (y, x, "lod_to_close")):
                mesh = left[part][pose]
                # A fixed, deterministic sample of triangle centers plus unique vertices.
                points = np.vstack((np.unique(mesh.reshape(-1, 3), axis=0), mesh.mean(1)))
                sample = points[np.linspace(0, len(points)-1, min(2048, len(points)), dtype=int)]
                mm = distances(sample, right[part][pose])*1000.
                stats[name] = {"samples": len(mm), "p95_mm": round(float(np.percentile(mm, 95)), 4),
                               "max_mm": round(float(mm.max()), 4)}
    return {"reference_sha256": sha256(a.files[a.path.name]),
            "lod_sha256": sha256(b.files[b.path.name]), "joint_bind_motion_signature": sig,
            "scope": "Same rig and clips; bidirectional sampled core-surface distances, not full Hausdorff, visual or runtime approval.",
            "surface_checks": results}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("models", nargs="+", type=Path)
    args = parser.parse_args()
    print(json.dumps([compare(args.reference, p) for p in args.models], sort_keys=True, indent=2))
