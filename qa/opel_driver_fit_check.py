"""Check the playable Opel's actual source trim and animated weighted driver mesh.

Generate the inputs with OROM_SEAT_DUMP=/absolute/path and
godot --headless --script qa/playable_cabin_geometry_dump.gd, then run
python qa/opel_driver_fit_check.py /absolute/path. Requires NumPy.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from playable_cabin_geometry_check import grid, near_candidates, ray_values, reverse_segments_hit, seg_hit


def original_pad(trim):
    # This is one disconnected upholstery component of the original mesh,
    # not every surface within a cuboid. Bounds distinguish the driver side.
    triangles = trim[np.all((trim >= [-.491, 1.001, .117]) &
                            (trim <= [-.232, 1.161, .257]), axis=(1, 2))]
    if len(triangles) < 80:
        raise ValueError("original driver's headrest not found")
    return triangles


def clearances(points, tris, axis, nearest):
    lo, hi = tris.min(1), tris.max(1)
    a, b = [n for n in range(3) if n != axis]
    gaps = []
    for p in points:
        mask = (lo[:, a] <= p[a]) & (hi[:, a] >= p[a]) & (lo[:, b] <= p[b]) & (hi[:, b] >= p[b])
        hits = ray_values(tris[mask], p, axis)
        if len(hits):
            gaps.append(float((hits.min() if nearest else hits.max()) - p[axis]))
    return gaps


def crossed_skin_faces(vertices, labels, faces, obstacles):
    buckets, lo, hi = grid(obstacles)
    count = 0
    for triangle in vertices[faces[np.isin(labels[faces], [3, 4]).any(1)]]:
        cand = near_candidates(obstacles, buckets, lo, hi, triangle)
        if not cand.size:
            continue
        near = obstacles[cand]
        a, b, c = triangle
        if (seg_hit(a, b, near) | seg_hit(b, c, near) | seg_hit(c, a, near)
                | reverse_segments_hit(near, triangle)).any():
            count += 1
    return count


def check(directory):
    dump = json.loads((directory / "native-dump.json").read_text())
    key = "opel_astra_g"
    model = next(m for m in dump["models"] if m["id"] == key)
    datum = np.array(model["datum"])
    shell = np.fromfile(directory / (key + "-shell.f32"), "<f4").reshape(-1, 3, 3) - datum
    trim, wheel = [], []
    for g in model["groups"]:
        i = g["offset_floats"] // 9
        tri = shell[i:i + g["triangles"]]
        if g["group"].endswith("/CabinTrim") and not g["source_material"]:
            trim.append(tri)
        if g["group"].endswith(("/WheelAndHorn", "/InstrumentCluster")):
            wheel.append(tri)
    pad = original_pad(np.concatenate(trim))
    obstacles = np.concatenate(wheel)
    roof = shell[shell.max(1)[:, 1] > 1.05]
    result = []
    for pose in dump["cases"]:
        case = pose["case"]
        if not case.startswith(key + "-seat0-"):
            continue
        data = np.fromfile(directory / (case + ".f32"), "<f4").reshape(-1, 4)
        vertices, labels = data[:, :3] - datum, data[:, 3].astype(int)
        faces = np.fromfile(directory / (case + ".i32"), "<i4").reshape(-1, 3)
        head = vertices[labels == 1]  # includes weighted neck & hair
        front = clearances(head, pad, 2, True)
        crown = head[head[:, 1] > head[:, 1].max() - .09]
        ceiling = clearances(crown, roof, 1, False)
        intersections = crossed_skin_faces(vertices, labels, faces, obstacles)
        ok = (len(front) >= 20 and len(ceiling) >= 20 and min(front) >= .012
              and min(ceiling) >= .014 and intersections == 0)
        result.append(dict(case=case, passed=ok, headrest_gap_m=min(front, default=None),
                           roof_gap_m=min(ceiling, default=None), lower_body_crossings=intersections))
    if len(result) != 3 or {r["case"].rsplit("-", 1)[1] for r in result} != {"center", "left", "right"}:
        raise ValueError("all three authored driving poses are required")
    print(json.dumps(result, indent=2))
    return all(row["passed"] for row in result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dump", type=Path)
    raise SystemExit(0 if check(parser.parse_args().dump) else 1)
