"""Relax the splayed hm08 fingers before normal generation; no extra runtime joints."""
from pathlib import Path
import json

import numpy as np
from scipy.spatial.transform import Rotation


def _unit(v):
    n = np.linalg.norm(v)
    if n < 1e-8:
        raise ValueError("degenerate hand landmarks")
    return v/n


def relax(x, rig, weights_path=Path("makehuman/data/rigs/default_weights.mhw")):
    """Return adjusted hm08 xyz data in metres. All landmarks come from this fitted actor."""
    data = json.loads(Path(weights_path).read_text())
    if data["license"] != "CC0" or x.ndim != 2 or x.shape[1] != 3:
        raise ValueError("expected CC0 fitted hm08 vertices and weights")
    weights = data["weights"]
    d = rig.data
    delta = np.zeros_like(x)
    # Rest weight contributions from the palm, wrist and other non-finger bones stay put.
    total = np.zeros(len(x))
    for entries in weights.values():
        if entries:
            raw = np.asarray(entries)
            np.add.at(total, raw[:, 0].astype(int), raw[:, 1])
    for side in "LR":
        def pos(bone):
            key = d["bones"][f"{bone}.{side}"]["head"]
            return x[d["joints"][key]].mean(axis=0)

        wrist = pos("wrist")
        distal = _unit(pos("finger3-1")-wrist)
        across = pos("finger2-1")-pos("finger5-1")
        radial = _unit(across - (across @ distal)*distal)
        palm = np.cross(distal, radial)
        if (pos("finger1-2")-wrist) @ palm < 0:
            palm *= -1
        frame = np.column_stack((radial, distal, palm))
        # Digit-specific adduction and flexion, increasing toward the little finger.
        for digit, (sweep, bends) in enumerate(((14, (0, 1, 4)), (8, (5, 12, 5)), (-1, (7, 16, 7)),
                                              (-8, (9, 20, 8)), (-11, (10, 21, 9))), 1):
            basis, offset = np.eye(3), np.zeros(3)
            for segment, bend in enumerate(bends, 1):
                name = f"finger{digit}-{segment}"
                pivot = pos(name)
                rotation = Rotation.from_euler("zx", [sweep if segment == 1 else 0, bend],
                                               degrees=True).as_matrix()
                next_basis = basis @ frame @ rotation @ frame.T
                offset += (basis-next_basis) @ pivot
                basis = next_basis
                raw = np.asarray(weights[f"{name}.{side}"])
                ids = raw[:, 0].astype(int)
                w = raw[:, 1]/total[ids]
                # Suppress any thumb-root weight leaking into the wrist or sleeve.
                r = np.linalg.norm(x[ids]-wrist, axis=1)
                fade = np.clip((r-.035)/.030, 0., 1.)
                delta[ids] += (x[ids] @ basis.T + offset - x[ids]) * (w*fade)[:, None]
    if not np.isfinite(delta).all() or np.linalg.norm(delta, axis=1).max() > .075:
        raise ValueError("unsafe finger displacement")
    return x + delta
