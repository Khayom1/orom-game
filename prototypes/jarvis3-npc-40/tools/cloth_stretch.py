#!/usr/bin/env python3
"""Measure clothing-edge stretch in the exported walk, independent of engine IK."""
import argparse
import json
from pathlib import Path

import numpy as np

from character_audit import Asset, require, sha256
from verify_motion import replay


def measure(path):
    a = Asset(path)
    doc = a.doc
    anim = next(x for x in doc["animations"] if x["name"] == "walk")
    phases = np.linspace(0, 1, 51)
    _, transforms, _ = replay(a, anim, phases)
    prim = next(p for p in doc["meshes"][0]["primitives"] if doc["materials"][p["material"]]["name"] == "Tailoring")
    attrs = prim["attributes"]
    require("JOINTS_1" not in attrs and not prim.get("targets"), "expected the four-influence cloth")
    xyz, weights, indices = (np.asarray(list(a.rows(attrs[key])))
                             for key in ("POSITION", "WEIGHTS_0", "JOINTS_0"))
    faces = np.asarray(list(a.rows(prim["indices"]))).reshape(-1, 3)
    points = np.column_stack((xyz, np.ones(len(xyz))))
    pairs = np.stack((faces, np.roll(faces, 1, axis=1)), axis=2).reshape(-1, 2)
    # Keep the asset's UV-split topology. These are indexed edges, not a count of visible defects.
    edges = np.unique(np.sort(pairs, axis=1), axis=0)
    length = np.linalg.norm(xyz[edges[:, 0]]-xyz[edges[:, 1]], axis=1)
    valid = length > .003
    start, end = edges[valid].T
    require(len(start), "no sampled long edges")
    lengths = []
    for matrix in transforms:
        posed = np.zeros_like(xyz)
        for k in range(4):
            posed += np.einsum("vij,vj->vi", matrix[indices[:, k], :3], points)*weights[:, k, None]
        lengths.append(np.linalg.norm(posed[start]-posed[end], axis=1))
    lengths = np.array(lengths)
    ratio = lengths/length[valid][None, :]
    peak = ratio.max(0)
    mid = (xyz[start]+xyz[end])/2

    def summarize(selection):
        ids = np.flatnonzero(selection)
        if not len(ids):
            return None
        j = ids[np.argmax(peak[ids])]
        frame = int(np.argmax(ratio[:, j]))
        return {"edges_considered": len(ids), "edges_over_2x": int((peak[ids] > 2).sum()),
                "peak_ratio": round(float(peak[j]), 5), "peak_edge": [int(start[j]), int(end[j])],
                "peak_midpoint_rest_m": np.round(mid[j], 6).tolist(),
                "peak_phase": round(float(phases[frame]), 4),
                "rest_length_mm": round(float(length[valid][j])*1000, 4),
                "posed_length_mm": round(float(lengths[frame, j])*1000, 4)}

    return {"asset": a.path.name, "sha256": sha256(a.files[a.path.name]),
            "scope": "CPU linear blend skinning, 51 walk phases (including loop endpoint). Indexed Tailoring edges longer than 3 mm at rest, with UV splits. Not a count of visually distinct defects.",
            "all": summarize(np.ones(len(start), dtype=bool)),
            "knee_band_y_0.40_0.55_m": summarize((mid[:, 1] >= .40) & (mid[:, 1] <= .55)),
            "trouser_center_band_y_0.75_0.90_abs_x_below_0.08_m":
                summarize((mid[:, 1] >= .75) & (mid[:, 1] <= .90) & (np.abs(mid[:, 0]) < .08)),
            "sleeve_band_y_1.15_1.35_abs_x_above_0.15_m":
                summarize((mid[:, 1] >= 1.15) & (mid[:, 1] <= 1.35) & (np.abs(mid[:, 0]) > .15)),
            "review": "HOLD: inspect and refine clothing skin weights" if peak.max() > 2 else "No >2x sample; visual review still required"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("models", nargs="+", type=Path)
    print(json.dumps([measure(path) for path in parser.parse_args().models], indent=2, sort_keys=True))

