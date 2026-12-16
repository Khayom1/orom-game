#!/usr/bin/env python3
"""LR-092: rebuild and verify a paired collision + visibility contract. Stdlib only."""
import argparse
import copy
import hashlib
import itertools
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PIN = "2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b"
PINS = {
    "placement.json": "ec260ec7d0433d90d7f27ae53566e13a96fdd55a8661a9a9896770527a16e67e",
    "public-office-near.glb": "dd31cec27246f784521ac53958a111390a291bcc421f2e80921ec538cb1d3872",
    "public-office-far.glb": "3924a2be0236b91203bf725acdd946f75e9f5abc3b3926c730acc551c52a5eb4",
}
PLAYER_BLOB = "2d4d9fcf1b2c8595a1089927ac04b037b624cadd"
# Reference dimensions from game/player.gd on PIN (not a runtime import).
RADIUS, HEIGHT, SPEED, GRAVITY = .29, 1.74, 5.7, 18.
FLOOR, EPS, GUARD = .24, 1.e-6, .0001
STATIC = (
    ("porch timber overhead", "wood", (-1.91, 2.530, 3.109), (1.91, 2.660, 4.490)),
    ("porch roof overhead", "roof", (-2.00, 2.659, 3.130), (2.00, 2.743, 4.560)),
    ("porch front fascia", "wood_light", (-2.02, 2.540, 4.440), (2.02, 2.660, 4.560)),
)
FAR_MOUTH = ("blue", (-.70, .240, 2.898), (.70, 2.229, 2.900))
WITNESSES = ((-.5, 3.92), (0., 3.92), (.5, 3.92), (0., 3.60), (0., 4.08))
RULES = {
    "activation": "all_views_and_actors_before_render_or_movement",
    "near_if_any_true_or_unknown": [
        "entrance_or_lobby_visible_or_about_to_be_visible_in_any_view",
        "entrance_or_lobby_occupied_by_any_actor_or_camera",
        "actor_or_camera_approaching_or_crossing_the_portal_or_porch",
        "streaming_or_visibility_uncertain",
    ],
    "near_if_distance_at_most_m": 22,
    "allow_far_if_distance_at_least_m": 32,
    "distance_reference": "minimum horizontal view distance to threshold; provisional",
    "band": "retain last valid visual LOD; default near",
    "override": "force near before exposure; cancel any far blend; do not show far mouth",
    "fallback": "if near required but unavailable, defer placement; never substitute closed far face",
    "collision": "one persistent 18-box plus ramp set; no mesh collision and no LOD toggles",
}


def require(ok, why):
    if not ok:
        raise ValueError(why)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def encoded(obj):
    return (json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()


def source(folder):
    raw = {}
    for f, expected in PINS.items():
        b = (folder / f).read_bytes()
        require(digest(b) == expected, "wrong input: " + f)
        raw[f] = b
    return raw


def bounds(points):
    return tuple(map(min, zip(*points))), tuple(map(max, zip(*points)))


def triangles(b):
    require(struct.unpack_from("<4sII", b) == (b"glTF", 2, len(b)), "bad GLB header")
    size, tag = struct.unpack_from("<I4s", b, 12)
    require(tag == b"JSON" and size % 4 == 0, "bad GLB JSON")
    doc = json.loads(b[20:20+size])
    length, tag = struct.unpack_from("<I4s", b, 20+size)
    buf = b[28+size:]
    require(tag == b"BIN\0" and length == len(buf), "bad GLB BIN")
    require(len(doc["meshes"]) == len(doc["nodes"]) == 1 and doc["nodes"][0]["mesh"] == 0
            and set(doc["nodes"][0]) == {"name", "mesh"}, "unexpected mesh transform")
    require(len(doc["buffers"]) == 1 and "uri" not in doc["buffers"][0], "non-local GLB")

    def read(index, fmt, typ, kind):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        end = start + a["count"] * struct.calcsize(fmt)
        require(a["componentType"] == typ and a["type"] == kind and v["buffer"] == 0
                and "byteStride" not in v and "sparse" not in a and 0 <= start < end
                and end <= v.get("byteOffset", 0) + v["byteLength"] <= len(buf), "accessor range")
        return list(struct.iter_unpack(fmt, buf[start:end]))

    faces = []
    for primitive in doc["meshes"][0]["primitives"]:
        require(primitive["mode"] == 4, "expected indexed triangles")
        mat = doc["materials"][primitive["material"]]["name"]
        points = read(primitive["attributes"]["POSITION"], "<3f", 5126, "VEC3")
        idx = [i for i, in read(primitive["indices"], "<H", 5123, "SCALAR")]
        require(len(idx) % 3 == 0 and max(idx) < len(points), "index range")
        for i in range(0, len(idx), 3):
            tri = tuple(points[j] for j in idx[i:i+3])
            require(all(math.isfinite(k) for p in tri for k in p), "non-finite vertex")
            faces.append((mat, tri))
    return faces, len(doc["meshes"][0]["primitives"])


def solid(faces, material, lo, hi):
    # Require all six actual indexed rectangles, not just an AABB or a source declaration.
    corners = set(itertools.product(*zip(lo, hi)))
    found = [tuple(tuple(round(c, 6) for c in v) for v in tri)
             for mat, tri in faces if mat == material]
    found = [t for t in found if set(t) <= corners]
    require(len(found) == 12, "missing box: " + material + str(lo))
    for axis in range(3):
        for side in (lo[axis], hi[axis]):
            pair = [set(t) for t in found if all(v[axis] == side for v in t)]
            require(len(pair) == 2 and all(len(t) == 3 for t in pair)
                    and pair[0] | pair[1] == {v for v in corners if v[axis] == side}, "box face")
            diag = pair[0] & pair[1]
            require(len(diag) == 2 and sum(a != b for a, b in zip(*diag)) == 2, "face diagonal")


def supports(faces):
    def paired(corners):
        subset = [set(tuple(round(c, 6) for c in v) for v in t) for _, t in faces]
        pair = [tri for tri in subset if tri <= corners]
        require(len(pair) == 2 and all(len(t) == 3 for t in pair) and pair[0] | pair[1] == corners,
                "missing support quad")
        common = pair[0] & pair[1]
        require(len(common) == 2 and len({p[0] for p in common}) == len({p[2] for p in common}) == 2,
                "invalid support diagonal")
    paired({(x,y,z) for x in (-.86,.86) for y,z in ((0.,7.92),(.24,4.68))})
    paired({(x,.24,z) for x in (-2.10,2.10) for z in (3.12,4.68)})
    paired({(x,.24,z) for x in (-4.36,4.36) for z in (-3.12,3.18)})


def placement(old):
    v2 = copy.deepcopy(old)
    require(len(v2["boxes"]) == 15 and v2["entry"]["finished_floor_m"] == FLOOR, "wrong stock")
    for name, _, lo, hi in STATIC:
        v2["boxes"].append({"name": name, "min": [round(v-GUARD, 5) for v in lo],
                            "max": [round(v+GUARD, 5) for v in hi]})
    v2["expected_lod"] = "Mandatory near on exposure/occupancy; see visual_lod_policy."
    v2["visual_lod_policy"] = copy.deepcopy(RULES)
    v2["collision_source"] = "LR-092: replace original placement; boxes 0-14 preserved, 15-17 fixed overhead solids"
    v2["provenance"] = {"stock_commit": PIN, "original_dir": "../public-office", "sha256": PINS,
                        "units": "metres", "added_box_outward_guard_m": GUARD,
                        "scope": "original fictional visitor asset only, no runtime or placement"}
    return v2


def lod(policy, flags, distance, previous):
    require(len(flags) == len(policy["near_if_any_true_or_unknown"]), "incomplete observations")
    if any(f is not False for f in flags) or distance is None or not math.isfinite(distance):
        return "near"
    if distance <= policy["near_if_distance_at_most_m"]:
        return "near"
    if distance >= policy["allow_far_if_distance_at_least_m"]:
        return "far"
    return "far" if previous == "far" else "near"


def distance_xz(lo, hi, a, b):
    # Exact projected disk distance to a box along an axis-aligned segment.
    require(a[0] == b[0] or a[1] == b[1], "route axis")
    return math.hypot(*(max(0., lo[k] - max(a[i], b[i]), min(a[i], b[i]) - hi[k])
                        for i, k in enumerate((0, 2))))


def route(obstacles):
    # The capsule fits inside the checked cylinder. Each triangle is conservatively
    # over-covered by its AABB. All surfaces at/below the 0.24 m deck are treated
    # as supports, not obstructions. Support itself is an explicit separate gate.
    segments = [((0, 7.92), (0, 4.68), RADIUS), ((0, 4.68), (0, 1.64), .66),
                ((0, 1.64), (0, 1.64), .75), ((0, 1.64), (1.2, 1.64), RADIUS),
                ((1.2, 1.64), (1.2, 1.05), RADIUS)]
    margins = []
    for a, b, radius in segments + [(b, a, r) for a, b, r in reversed(segments)]:
        clearance = min(distance_xz(lo, hi, a, b) - radius for lo, hi in obstacles
                        if hi[1] > FLOOR + EPS and lo[1] < FLOOR + HEIGHT + EPS)
        require(clearance > .02, "insufficient walk/turn clearance")
        margins.append(round(clearance, 6))
    return margins


def jump_limit(obstacles, p):
    # First contact for the upper hemisphere of a vertical capsule moving upward.
    hits = []
    for lo, hi in obstacles:
        d = distance_xz(lo, hi, p, p)
        if d < RADIUS and lo[1] > FLOOR + HEIGHT:
            hits.append(lo[1] + RADIUS - math.sqrt(RADIUS**2 - d**2))
    return min(hits, default=math.inf)


def validate(v2, old, all_faces):
    require(v2["visual_lod_policy"]["collision"] == RULES["collision"], "collision policy")
    boxes = [(b["min"], b["max"]) for b in v2["boxes"]]
    require(v2["boxes"][:15] == old["boxes"] and len(boxes) == 18, "replacement count")
    # Verify the entire matched cuboids are covered without a broad overhead slab.
    for (lo, hi), (_, _, source_lo, source_hi) in zip(boxes[15:], STATIC):
        require(all(.000099 < x - l < .000101 and .000099 < h - y < .000101
                    for x, l, h, y in zip(source_lo, lo, hi, source_hi)), "solid coverage")
    require(v2["ramp_top_vertices_xyz"] == [[-.86,0,7.92],[.86,0,7.92],
                                             [.86,.24,4.68],[-.86,.24,4.68]], "support profile")
    require(boxes[0][1][1] == boxes[1][1][1] == FLOOR and boxes[1][0][2] <= boxes[0][1][2]
            and boxes[1][1][2] == 4.68 and v2["entry"]["turn_center_xz_m"] == [0, 1.64], "landing")
    axis = ((0., 2.89), (0., 3.01), .1)
    report = {"lod": {}, "proxy_route_horizontal_clearance_m": route(boxes)}
    for name, (faces, draws) in all_faces.items():
        require((len(faces), draws) == ({"near": (2352,17), "far": (580,11)}[name]), "geometry budget")
        supports(faces)
        geom = [bounds(t) for _, t in faces]
        for _, mat, lo, hi in STATIC:
            solid(faces, mat, lo, hi)
        if name == "far":
            solid(faces, *FAR_MOUTH)
        d = {"triangles": len(faces), "draw_primitives": draws, "porch_box_triangles": 36, "matched_support_quads": 3}
        d["visual_mouth_blocks"] = any(lo[1] < 1.32 < hi[1] and distance_xz(lo, hi, *axis[:2]) < axis[2]
                                       for lo, hi in geom)
        require(d["visual_mouth_blocks"] == (name == "far"), "aperture disagreement")
        if name == "near":
            d["walk_horizontal_clearance_m"] = route(geom)
        hits = []
        for p in WITNESSES:
            require(jump_limit(boxes[:15], p) > 2.8825, "stock no longer reproduces")
            cap = jump_limit(boxes, p)
            # The projection is inside the complete, independently verified rectangle.
            require(-1.91 < p[0] < 1.91 and 3.109 < p[1] < 4.49, "outside timber")
            timber = jump_limit(geom, p)
            require(abs(timber - 2.53) < EPS and abs(timber-cap-GUARD) < EPS, "unprotected jump")
            require(cap - FLOOR - HEIGHT > .54 and cap < 2.8825, "walk or jump interference")
            hits.append({"xz_m": p, "mesh_underside_m": round(timber,6),
                         "v2_contact_top_m": round(cap,6), "stock_hit_to_analytic_apex": False})
        d["jump_witnesses"] = hits
        report["lod"][name] = d
    start = FLOOR + HEIGHT
    report["analytic_free_apex_m"] = round(start + SPEED**2/(2*GRAVITY), 6)
    ticks = {}
    for hz in (30, 60, 120):
        # Launch tick keeps initial velocity; subsequent ticks subtract g*dt.
        heights = [start + n*SPEED/hz - GRAVITY*n*(n-1)/(2*hz*hz) for n in range(hz)]
        first = next(i for i,y in enumerate(heights) if y >= boxes[15][0][1])
        require(0 < first and heights[first-1] < boxes[15][0][1] <= heights[first], "free trajectory")
        ticks[str(hz)] = {"free_apex_m": round(max(heights),6), "first_swept_contact_tick": first}
    report["modeled_free_flight_hz"] = ticks
    cases = 0
    for flags, previous, dist in itertools.product(itertools.product((False, True, None), repeat=4),
                                                   ("near","far",None), (0,22,27,32,80,None,float("nan"))):
        expect_far = (all(f is False for f in flags) and dist is not None and math.isfinite(dist)
                      and (dist >= 32 or (dist > 22 and previous == "far")))
        require(lod(v2["visual_lod_policy"], flags, dist, previous) == ("far" if expect_far else "near"),
                "unsafe visual LOD")
        cases += 1
    report["lod_cases"] = cases
    require(v2 == placement(old), "non-canonical placement or LOD")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT.parent / "public-office")
    parser.add_argument("--player-file", type=Path, help="optional pinned game/player.gd blob to verify")
    parser.add_argument("--emit", type=Path, help="new empty output directory, not stock or package")
    args = parser.parse_args()
    if args.player_file:
        data = args.player_file.read_bytes()
        require(hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest() == PLAYER_BLOB,
                "revalidate player assumptions on changed source")
    raw = source(args.source)
    old = json.loads(raw["placement.json"])
    meshes = {k: triangles(raw["public-office-" + k + ".glb"]) for k in ("near", "far")}
    v2 = placement(old)
    report = validate(v2, old, meshes)
    controls = []
    def reject(label, fn):
        try:
            fn()
        except ValueError:
            controls.append(label)
        else:
            raise ValueError("negative control accepted: " + label)
    reject("far-as-walkable-mesh", lambda: route([bounds(t) for _, t in meshes["far"][0]]))
    reject("overly-low-ceiling", lambda: route([([-.5,1.95,3.8],[.5,2.4,4.2])]))
    near = meshes["near"][0]
    _, mat, lo, hi = STATIC[0]
    corners = set(itertools.product(*zip(lo, hi)))
    lost = next(i for i, (m, tri) in enumerate(near) if m == mat and all(
        tuple(round(c, 6) for c in v) in corners for v in tri))
    reject("missing-timber-face", lambda: solid(near[:lost]+near[lost+1:], *STATIC[0][1:]))
    for i in range(15,18):
        bad = copy.deepcopy(v2)
        name = bad["boxes"].pop(i)["name"]
        reject("deleted-" + name, lambda: validate(bad, old, meshes))
    bad = copy.deepcopy(v2)
    bad["visual_lod_policy"]["near_if_any_true_or_unknown"].pop()
    reject("missing-occupancy-rule", lambda: validate(bad, old, meshes))
    bad = copy.deepcopy(v2)
    bad["boxes"][15]["min"][1] += .5
    reject("elevated-timber-proxy", lambda: validate(bad, old, meshes))
    report.update({"negative_controls_rejected": controls, "source_commit": PIN,
                   "player_reference_git_blob": PLAYER_BLOB, "placement_sha256": digest(encoded(v2)),
                   "stock_bytes": {k: len(v) for k,v in raw.items()}, "placement_bytes": len(encoded(v2)),
                   "scope": "offline source geometry only; native runtime, placement, device NOT RUN"})
    files = {"placement-v2.json": encoded(v2), "evidence.json": encoded(report)}
    if args.emit:
        out = args.emit.resolve()
        require(not out.is_relative_to(args.source.resolve()) and out != ROOT, "protected output")
        out.mkdir(parents=True, exist_ok=False)
        for path, data in files.items():
            with (out / path).open("xb") as f:
                f.write(data)
    else:
        for path, data in files.items():
            require((ROOT / path).read_bytes() == data, "replay mismatch: " + path)
    for name, data in files.items():
        print(digest(data), name)


if __name__ == "__main__":
    main()
