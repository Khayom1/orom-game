#!/usr/bin/env python3
"""Independently replay the exported OROM animation channels and skinned sole vertices."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation, Slerp

from character_audit import Asset, require, sha256


def replay(asset, anim, phases):
    d = asset.doc
    nodes = d["nodes"]
    parents = {k: j for j, node in enumerate(nodes) for k in node.get("children", [])}
    # Restrict to this specific topologically ordered, one-skin, translation + ankle rotation rest rig.
    require(len(d["skins"]) == 1, "expected one skin")
    joints = d["skins"][0]["joints"]
    n = len(joints)
    lookup = {j: i for i, j in enumerate(joints)}
    require(all("scale" not in nodes[j] and "matrix" not in nodes[j] and
                ("rotation" not in nodes[j] or nodes[j]["name"].endswith(" Foot")) for j in joints),
            "nonstandard rest transform")
    transforms = np.tile(np.eye(4), (len(phases), n, 1, 1))
    transforms[:, :, :3, 3] = [nodes[j].get("translation", [0, 0, 0]) for j in joints]
    for i, j in enumerate(joints):
        if "rotation" in nodes[j]:
            transforms[:, i, :3, :3] = Rotation.from_quat(nodes[j]["rotation"]).as_matrix()
    rest = transforms[0].copy()
    duration = None
    tracked = set()
    for channel in anim["channels"]:
        sampler, target = anim["samplers"][channel["sampler"]], channel["target"]
        require(sampler.get("interpolation", "LINEAR") == "LINEAR", "expected LINEAR channels")
        t = np.asarray(list(asset.rows(sampler["input"]))).ravel()
        if duration is None:
            duration = t[-1]
        require(t[0] == 0 and t[-1] == duration and (np.diff(t)>0).all(), "invalid key times")
        x = np.array(list(asset.rows(sampler["output"])))
        joint = lookup[target["node"]]
        times = phases*duration
        key = (joint, target["path"])
        require(key not in tracked, "duplicate channel")
        tracked.add(key)
        if target["path"] == "rotation":
            require(abs(np.linalg.norm(x, axis=1)-1).max() < 1e-5, "non-unit quaternion")
            transforms[:, joint, :3, :3] = Slerp(t, Rotation.from_quat(x))(times).as_matrix()
        elif target["path"] == "translation":
            transforms[:, joint, :3, 3] = np.stack([np.interp(times, t, y) for y in x.T], axis=1)
        else:
            raise ValueError("unexpected animation channel")
    for i, j in enumerate(joints):
        if j in parents:
            pi = lookup[parents[j]]
            require(pi < i, "non-topological rig")
            transforms[:, i] = transforms[:, pi] @ transforms[:, i]
            rest[i] = rest[pi] @ rest[i]
    require(np.max(abs(transforms[0]-transforms[-1])) < 1e-6, "nonclosing loop")
    inv = np.array(list(asset.rows(d["skins"][0]["inverseBindMatrices"]))).reshape(n, 4, 4).transpose(0, 2, 1)
    require(np.max(abs(rest @ inv - np.eye(4))) < 2e-6, "rest pose / inverse bind mismatch")
    return transforms, transforms @ inv, duration


def sole_vertices(asset):
    d = asset.doc
    primitives = [p for mesh in d["meshes"] for p in mesh["primitives"]]
    streams = []
    for p in primitives:
        a = p["attributes"]
        require("JOINTS_1" not in a and not p.get("targets"), "only four weights and no morphs supported")
        xyz = np.asarray(list(asset.rows(a["POSITION"])))
        pick = xyz[:, 1] <= .05
        if pick.any():
            idx = np.asarray(list(asset.rows(a["JOINTS_0"])))[pick]
            weight = np.asarray(list(asset.rows(a["WEIGHTS_0"])))[pick]
            streams.append((xyz[pick], idx, weight))
    require(streams, "no visible sole vertices within 5 cm of floor")
    return tuple(np.concatenate(x, axis=0) for x in zip(*streams))


def evaluate(path, samples=200):
    a = Asset(path)
    phases = np.linspace(0, 1, samples+1)
    joints = a.doc["skins"][0]["joints"]
    rig = {a.doc["nodes"][j]["name"]: idx for idx, j in enumerate(joints)}
    vertices, ids, weights = sole_vertices(a)
    points = np.column_stack((vertices, np.ones(len(vertices))))
    data = {"sha256": sha256(a.files[a.path.name]), "samples_per_loop": len(phases),
            "scope": "Exported GLB CPU skinning, not a game or device test.",
            "clips": {}, "issues": []}
    for anim in a.doc["animations"]:
        clip = anim["name"]
        if clip not in ("walk", "idle"):
            continue
        require(clip not in data["clips"], "duplicate clip")
        world, skin, duration = replay(a, anim, phases)
        feet = {}
        data["clips"][clip] = {"duration_s": round(float(duration), 6), "feet": feet}
        require(np.max(abs(world[:, rig["Bip01"]] - np.eye(4))) < 1e-6, "moving root")
        walk = clip == "walk"
        if walk:
            stride = 1.4*duration
            data["clips"][clip]["sync_m_s"] = 1.4
        for side, sign in (("L", 1), ("R", -1)):
            idx = rig[f"Bip01 {side} Foot"]
            t = (phases + (.5 if side == "R" else 0.)) % 1.0
            contact = (t <= .540001) if walk else np.ones(len(phases), dtype=bool)
            ankle = world[:, idx, :3, 3].copy()
            if walk:
                ankle[:, 2] += t * stride
            drift = np.linalg.norm(np.ptp(ankle[contact], axis=0))
            select = sign*vertices[:, 0] > 0
            require(select.any(), "missing left or right sole geometry")
            verts = points[select]
            ji, wei = ids[select], weights[select]
            # Time-blocked real LBS of the exported sole, not a kinematic proxy for it.
            lows = []
            for group in np.array_split(skin, (len(skin)+7)//8):
                y = np.zeros((len(group), len(verts)))
                for k in range(ji.shape[1]):
                    y += np.einsum("tvi,vi->tv", group[:, ji[:, k], 1], verts)*wei[:, k]
                lows.extend(y.min(axis=1))
            lows = np.asarray(lows)
            c = lows[contact]
            marker = world[:, idx] @ np.array([.100, .063, 0., 1.])
            marker_error = np.max(abs(marker[contact, 1]))
            feet[side] = {"vertices": len(verts),
                          "max_stance_marker_error_mm": round(float(marker_error)*1000, 4),
                          "stance_ankle_drift_mm": round(float(drift)*1000, 4),
                          "min_sole_mm": round(float(lows.min())*1000, 4),
                          "max_stance_gap_mm": round(float(c.max())*1000, 4),
                          "max_clearance_mm": round(float(lows.max())*1000, 4)}
            if marker_error > .002 or drift > .002 or lows.min() < -.003 or c.max() > .004 or (walk and lows.max() < .035):
                data["issues"].append(f"{clip}:{side}:contact")
    require(set(data["clips"]) == {"idle", "walk"}, "expected idle and walk")
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("--samples", type=int, default=200)
    args = parser.parse_args()
    require(50 <= args.samples <= 2000, "use 50 to 2000 sample intervals")
    result = evaluate(args.model, args.samples)
    print(json.dumps(result, sort_keys=True, indent=2))
    raise SystemExit(int(bool(result["issues"])))
