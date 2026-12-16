#!/usr/bin/env python3
"""Continuous rigid-swing and route preflight for the OROM LR-092 grocery."""
from itertools import product
import json
import math
import struct
import xml.etree.ElementTree as ET
from build_grocery import (
    CONTRACT, FAR, HERE, LEAF, NEAR, build, digest, pinned_inputs, read_glb, require,
)

# The stored source is metre-scale float32. Reserve a further 2 µm against
# rounding of the decimal proxies and the analytical interval endpoints.
NUMERIC_PAD = 0.000002
MIN_SEPARATION = 0.005
SWEEP = ((0, 45), (45, 75), (75, 90))


def vecsub(a, b):
    return tuple(x-y for x, y in zip(a, b))


def decode(blob, triangles):
    doc, binary = read_glb(blob)
    require(doc["nodes"] == [{"mesh": 0, "name": doc["nodes"][0]["name"]}], "Node transform")
    require(len(doc["meshes"]) == len(doc["materials"]) == 1, "Material budget")
    require(not ({"images", "textures", "animations", "skins"} & doc.keys()), "External or animated data")
    primitive, = doc["meshes"][0]["primitives"]
    require(primitive == {"attributes": {"COLOR_0": 2, "NORMAL": 1, "POSITION": 0},
                          "indices": 3, "material": 0, "mode": 4}, "Primitive layout")
    pos, norm, col, idx = doc["accessors"]
    count = pos["count"]
    require(count == norm["count"] == col["count"] and idx["count"] == triangles*3, "Budget or count")
    vb, ib = doc["bufferViews"]
    require(vb["byteStride"] == 28 and vb["byteOffset"] == 0 and
            vb["byteLength"] == 28*count == ib["byteOffset"] and
            ib["byteLength"] == 6*triangles and len(binary) == doc["buffers"][0]["byteLength"],
            "Interleaved layout")
    indices = struct.unpack_from(f"<{triangles*3}H", binary, ib["byteOffset"])
    require(min(indices) == 0 and max(indices) < count, "Index out of bounds")
    points = [struct.unpack_from("<3f", binary, k*28) for k in range(count)]
    normals = [struct.unpack_from("<3f", binary, k*28+12) for k in range(count)]
    for bound, fn in (("min", min), ("max", max)):
        for vals, target in zip(zip(*points), pos[bound]):
            require(abs(fn(vals)-target) < NUMERIC_PAD, "Position bound")
    faces = []
    for i in range(0, len(indices), 3):
        ids = indices[i:i+3]
        a, b, c = (points[j] for j in ids)
        u, v = vecsub(b, a), vecsub(c, a)
        cross = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
        require(math.hypot(*cross) > 1e-8, "Degenerate triangle")
        for j in ids:
            require(abs(math.hypot(*normals[j])-1) < NUMERIC_PAD and
                    sum(x*y for x, y in zip(cross, normals[j])) > 0, "Winding or normal")
        faces.append((a, b, c))
    return faces


def bounds(points):
    cols = tuple(zip(*points))
    return tuple(map(min, cols)), tuple(map(max, cols))


def leaf_solids(faces):
    """Every triangle belongs to a proven six-plane cuboid, not a broad leaf box."""
    solids = []
    for start in range(0, 72, 12):
        group = faces[start:start+12]
        points = {p for face in group for p in face}
        lo, hi = bounds(points)
        require(points == set(product(*zip(lo, hi))), "Leaf is not a cuboid")
        for axis in range(3):
            for plane in (lo[axis], hi[axis]):
                side = [f for f in group if all(v[axis] == plane for v in f)]
                require(len(side) == 2 and len({pt for f in side for pt in f}) == 4, "Leaf plane")
        solids.append((lo, hi))
    return solids


def trig_range(a, b, start, stop):
    """Extrema of a*cos(t)+b*sin(t) at endpoints and any interior turning point."""
    lo, hi = math.radians(start), math.radians(stop)
    ts = [lo, hi]
    peak = math.atan2(b, a)
    ts.extend(peak+k*math.pi for k in (-1, 0, 1) if lo < peak+k*math.pi < hi)
    values = [a*math.cos(t) + b*math.sin(t) for t in ts]
    return min(values), max(values)


def swept_box(solid, hinge, span):
    # Magnitude t of negative Y yaw: (x', z')=(u cos t-v sin t, u sin t+v cos t).
    lo, hi = solid
    hx, hy, hz = hinge
    corners = tuple(product((lo[0], hi[0]), (lo[2], hi[2])))
    xs = [trig_range(u, -v, *span) for u, v in corners]
    zs = [trig_range(v, u, *span) for u, v in corners]
    return ((hx+min(x[0] for x in xs), hy+lo[1], hz+min(z[0] for z in zs)),
            (hx+max(x[1] for x in xs), hy+hi[1], hz+max(z[1] for z in zs)))


def gap(a, b):
    """Largest separating-axis gap. Positive is sufficient, not necessary."""
    return max(max(alo-bhi, blo-ahi)
               for alo, ahi, blo, bhi in zip(a[0], a[1], b[0], b[1]))


def proxy_bounds(record):
    return [(box["min_m"], box["max_m"]) for box in record["collision_boxes"]]


def swing_gate(solids, hinge, blockers):
    # Conservative support intervals include all mesh positions throughout
    # each span. Never accept a negative broad-phase test as a collision proof.
    sweeps = [swept_box(s, hinge, span) for s in solids for span in SWEEP]
    clearance = min(gap(a, b) for a in sweeps for b in blockers)
    require(clearance - NUMERIC_PAD >= MIN_SEPARATION, "Clearance not certified")
    return clearance


def open_path(record, solids, static_bounds, span):
    q = record["approach"]
    (cx, front), (cx2, rear) = q["straight_path_xz_m"]
    require(cx == cx2 and front > rear and q["target_width_m"] == 0.90, "Stock route")
    strip = ((cx-0.45, 0.12, rear), (cx+0.45, 2.12, front))
    x0, z0, x1, z1 = q["interior_turn_xz_m"]
    turn = ((x0, 0.12, z0), (x1, 2.12, z1))
    # Floor/landing/ramp contact is deliberate. This tests the obstacle
    # band over nominal floor level, not a prediction of foot support.
    obstructions = [a for a in static_bounds if a[1][1] > 0.12+NUMERIC_PAD]
    hinge = record["door"]["hinge_when_closed_m"]
    leaves = [swept_box(s, hinge, span) for s in solids]
    extra = min(gap(body, b) for body in (strip, turn) for b in leaves+obstructions)
    require(extra-NUMERIC_PAD >= 0.025, "Straight route or turn witness refused")
    return extra


def expect_refusal(action, description):
    try:
        action()
    except ValueError:
        return
    raise ValueError("Negative control unexpectedly passed: " + description)


def on_jamb(faces, point):
    """A witness on an actual decoded jamb triangle at fixed x."""
    x, y, z = point

    def determinant(a, b):
        return a[0]*b[1] - a[1]*b[0]

    for a, b, c in faces:
        if not all(abs(p[0]-x) < NUMERIC_PAD for p in (a,b,c)):
            continue
        u, v, q = [(p[1]-a[1], p[2]-a[2]) for p in (b,c,point)]
        det = determinant(u,v)
        if abs(det) > 1e-12:
            s, t = determinant(q,v)/det, determinant(u,q)/det
            if min(s,t,1-s-t) > 1e-5:
                return
    raise ValueError("Fixed-jamb triangle witness not found")


def centered_strip_extra(record, solids, span):
    """Hinge-side margin of the moving leaf only, for comparison of geometry."""
    center = record["approach"]["straight_path_xz_m"][0][0]
    leaf_x_max = max(swept_box(s, record["door"]["hinge_when_closed_m"], span)[1][0]
                     for s in solids)
    return center-0.45-leaf_x_max


def verify():
    source = pinned_inputs()
    expected = build()
    for path, payload in expected.items():
        require((HERE/path).read_bytes() == payload, "Rebuild mismatch: " + path)
    plate = ET.fromstring(expected["grocery-swing.svg"])
    require(plate.tag.endswith("svg") and len(plate.findall(".//{*}polygon")) == 36,
            "Plan diagram replay")
    rec = json.loads(expected[CONTRACT])
    stock = json.loads(source["shop-proxies.json"])["grocery"]
    door = rec["door"]
    hinge = door["hinge_when_closed_m"]
    require(hinge == [-2.029, 0.12, 2.22] and door["open_pose_degrees_y"] == -90, "Pivot")
    require(all(rec[k] == v for k, v in stock.items() if k not in ("door", "collision_boxes")),
            "Outer footprint, grade, sign, approach or placement drift")
    require(all(door[k] == v for k, v in stock["door"].items()
                if k not in ("hinge_when_closed_m","clear_w_h_m")), "Door center or yaw drift")
    require(door["clear_w_h_m"] == [1.20, 2.16], "Widened shell contract")
    fixed = {b["name"]: b for b in rec["collision_boxes"]}
    original_fixed = {b["name"]: b for b in stock["collision_boxes"]}
    require(fixed.keys() == original_fixed.keys() and len(fixed) == 19, "Fixed proxy layout")
    altered_fixed = {name for name in fixed if fixed[name] != original_fixed[name]}
    require(altered_fixed == {"front-door-left", "front-window-left", "door-header"},
            "Unrelated collision changes")
    require(digest(expected[LEAF]) == door["leaf"]["sha256"] and len(expected[LEAF]) <= 5600,
            "Leaf digest or mobile budget")
    solids = leaf_solids(decode(expected[LEAF], 72))
    original = leaf_solids(decode(source["grocery-door-leaf.glb"], 72))
    proxy_solids = [(b["min_m"], b["max_m"]) for b in door["leaf"]["local_boxes_m"]]
    require(len(proxy_solids) == len(solids) == 6, "Moving proxy count")
    for solid, proxy in zip(solids, proxy_solids):
        require(all(math.dist(a, b) < NUMERIC_PAD for a, b in zip(solid, proxy)), "Local proxy")
    old_hinge = stock["door"]["hinge_when_closed_m"]
    revised_closed = swept_box(solids[0], hinge, (0, 0))
    stock_closed = swept_box(original[0], old_hinge, (0, 0))
    require(all(abs(a[2]-b[2]) < NUMERIC_PAD for a,b in zip(revised_closed,stock_closed)),
            "Main panel moved in depth at rest")
    old_jamb = original_fixed["front-door-left"]["max_m"][0]
    new_jamb = fixed["front-door-left"]["max_m"][0]
    old_door_at_stop = swept_box(original[0], old_hinge, (90, 90))
    old_gap = old_door_at_stop[0][0]-old_jamb
    new_gap = swept_box(solids[0], hinge, (0, 90))[0][0]-new_jamb
    require(abs(old_gap + 0.003) < NUMERIC_PAD and abs(new_gap - 0.012) < NUMERIC_PAD, "Jamb control")
    witness = (old_jamb, 1.35, 2.235)
    require(all(a+NUMERIC_PAD < v < b-NUMERIC_PAD for a,b,v in zip(*old_door_at_stop,witness)),
            "Expected witness inside stock leaf panel")
    stock_route = centered_strip_extra(stock, original, (90,90))
    require(abs(stock_route-0.009) < NUMERIC_PAD, "Stock route witness")
    result = {"stock_panel_jamb_m": round(old_gap, 6), "v2_panel_jamb_m": round(new_gap, 6),
              "stock_route_extra_90_m": round(stock_route, 6),
              "stock_intersection_witness_xyz_m": witness,
              "leaf_sha256": digest(expected[LEAF]), "contract_sha256": digest(expected[CONTRACT]),
              "swing_magnitude_intervals_deg": SWEEP, "tolerance_floor_m": MIN_SEPARATION,
              "numeric_pad_m": NUMERIC_PAD, "lod": {}}
    fixed_boxes = proxy_bounds(rec)
    for lod, name, count in (("near", NEAR, 1476), ("far", FAR, 720)):
        old_shell = decode(source[f"grocery-{lod}.glb"], count)
        shell = decode(expected[name], count)
        on_jamb(old_shell, witness)
        old_extent = bounds(p for t in old_shell for p in t)
        new_extent = bounds(p for t in shell for p in t)
        require(old_extent == new_extent, "Shell exterior bounds changed")
        index = rec["shells"][lod]
        require(index["file"] == name and index["sha256"] == digest(expected[name])
                and index["triangles"] == count and index["draw_primitives"] == 1
                and len(expected[name]) == index["bytes"]
                and len(expected[name])-len(source[f"grocery-{lod}.glb"]) <= 64,
                "Shell budget or digest")
        stock_bounds = [bounds(f) for f in old_shell]
        shell_bounds = [bounds(f) for f in shell]
        blockers = shell_bounds + fixed_boxes
        untrimmed = [tuple((s[p][0]-(.078 if p == 0 and i in (1,2,3) else 0), *s[p][1:])
                            for p in (0,1)) for i,s in enumerate(solids)]
        merged = [bounds(p for s in solids for p in s)]
        expect_refusal(lambda: swing_gate(original, old_hinge, stock_bounds), "stock jam")
        expect_refusal(lambda: open_path(stock, original, stock_bounds, (90,90)), "stock route")
        expect_refusal(lambda: swing_gate(solids, hinge, stock_bounds), "old shell with new leaf")
        expect_refusal(lambda: swing_gate(original, hinge, shell_bounds), "old leaf with new hinge")
        expect_refusal(lambda: swing_gate(untrimmed, hinge, shell_bounds), "trim relief omitted")
        expect_refusal(lambda: swing_gate(merged, hinge, shell_bounds), "over-broad moving proxy")
        expect_refusal(lambda: open_path(rec, solids, blockers, (0,0)), "closed route")
        expect_refusal(lambda: open_path(rec, solids, blockers, (87,90)), "premature route")
        raised_floor = ((-3.2,.10,-2.3), (3.2,.126,2.49))
        expect_refusal(lambda: swing_gate(proxy_solids, hinge, fixed_boxes + [raised_floor]),
                       "raised threshold eats tolerance")
        # Open path is held to at least 25 mm beyond the centered 900 mm
        # footprint inside the pinned obstacle band. Report both endpoints.
        metrics = {"shell_triangles": count, "leaf_triangles": 72, "negative_controls": 9,
                   "static_boxes": len(fixed_boxes),
                   "shell_sha256": index["sha256"],
                   "mesh_sweep_bound_m": round(swing_gate(solids, hinge, shell_bounds), 6),
                   "proxy_sweep_bound_m": round(swing_gate(proxy_solids, hinge, fixed_boxes), 6),
                   "route_extra_88_to_90_m": round(open_path(rec, solids, blockers, (88,90)), 6),
                   "route_extra_90_m": round(open_path(rec, solids, blockers, (90,90)), 6)}
        result["lod"][lod] = metrics
    return result


if __name__ == "__main__":
    print(json.dumps(verify(), indent=2, sort_keys=True))
