#!/usr/bin/env python3
"""Independent LR-092 grocery canopy peer replay. Python 3.10+, stdlib, read-only."""
import argparse
import collections
import copy
import hashlib
import itertools
import json
import math
import re
import struct
from pathlib import Path

DOOR = "f21a40f2d8a8445ab4b461e7dab7401870dd663a"
MOTION = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
ASSETS = {
    "grocery-near-v2.glb": "1db7f52b465f5b1b642096f93fa0eef6155a8d07",
    "grocery-far-v2.glb": "0654bf422999e5e30f78130934d0817d2159e146",
    "grocery-door-leaf-v2.glb": "7c5e1f90fe39ff6f3a8a35ec504771ac4a1c0f3f",
    "grocery-proxies-v2.json": "5319bc9a21c6e51fb7f85783938843f1b5a2a0ab",
}
PLAYER = {"project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
          "game/player.gd": "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb"}
EPS = 1e-6


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def blobs(root, pins):
    def read(path, expect):
        data = (root / path).read_bytes()
        h = hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()
        require(h == expect, "provenance mismatch: " + path)
        return data
    return {p: read(p, digest) for p, digest in pins.items()}


def decode(data):
    require(data[:4] == b'glTF' and struct.unpack_from("<II", data, 4) == (2, len(data)),
            "unexpected GLB header")
    size, chunk, tag = 12, {}, None
    while size < len(data):
        n, tag = struct.unpack_from("<I4s", data, size)
        require(n % 4 == 0 and tag not in chunk and size + 8 + n <= len(data), "bad chunk")
        chunk[tag] = data[size+8:size+8+n]
        size += 8 + n
    require(set(chunk) == {b'JSON', b'BIN\0'}, "external/unexpected chunks")
    s = json.loads(chunk[b'JSON'])
    raw = chunk[b'BIN\0']
    require(len(s['nodes']) == len(s['meshes']) == len(s['buffers']) == 1
            and "uri" not in s["buffers"][0]
            and s['nodes'][0]["mesh"] == 0
            and not (set(s['nodes'][0]) & {"translation","rotation","scale","matrix","children"}),
            "transformed fixture")
    def channels(idx, ctype, tname, fmt):
        a = s["accessors"][idx]
        v = s["bufferViews"][a["bufferView"]]
        require(a["componentType"] == ctype and a["type"] == tname
                and v["buffer"] == 0 and "sparse" not in a, "unexpected accessor")
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", struct.calcsize(fmt))
        end = start + (a["count"]-1)*step + struct.calcsize(fmt)
        require(0 <= start < end <= v.get("byteOffset", 0) + v["byteLength"] <= len(raw),
                "out of bounds accessor")
        return [struct.unpack_from(fmt, raw, start + i*step) for i in range(a["count"])]
    for p in s["meshes"][0]["primitives"]:
        require(p.get("mode", 4) == 4 and "indices" in p, "not indexed triangles")
        xyz = channels(p['attributes']['POSITION'], 5126, 'VEC3', '<3f')
        ids = channels(p["indices"], 5123, 'SCALAR', '<H')
        require(len(ids) % 3 == 0 and all(0 <= a < len(xyz) for a, in ids), "invalid index")
        for i in range(0, len(ids), 3):
            yield tuple(xyz[ids[j][0]] for j in range(i, i+3))


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def canopysolid(points, triangles):
    # Select actual indexed triangles by exact bit-decoded corner identities.
    # Then check each true face, manifold edges and right-handed winding.
    require(len(points) == len(set(points)) == 8, "not eight distinct points")
    xx = sorted({p[0] for p in points})
    zz = sorted({p[2] for p in points})
    require(len(xx) == len(zz) == 2 and xx[0] < -1.45 < xx[1], "not a finite prism")
    levels = {z: sorted({p[1] for p in points if p[2] == z}) for z in zz}
    require(all(len(v) == 2 for v in levels.values()), "cross sections not rectangular")
    require(points == {(x,y,z) for x in xx for z in zz for y in levels[z]}, "missing corners")
    lower = {z:v[0] for z,v in levels.items()}
    upper = {z:v[1] for z,v in levels.items()}
    thick = [upper[z]-lower[z] for z in zz]
    require(.060 < min(thick) <= max(thick) < .064
            and abs(thick[0]-thick[1]) < EPS and lower[zz[0]]-lower[zz[1]] > .18,
            "not the sloped skin")
    hits = [t for t in triangles if set(t) <= points]
    require(len(hits) == 12, "cannot identify 12 genuine shell triangles")
    planes = [{v for v in points if v[0] == x} for x in xx] + \
             [{v for v in points if v[2] == z} for z in zz] + \
             [{v for v in points if v[1] == depth[v[2]]} for depth in (lower,upper)]
    for face in planes:
        pair = [set(t) for t in hits if set(t) <= face]
        require(len(pair) == 2 and all(len(t) == 3 for t in pair)
                and pair[0] | pair[1] == face, "face not covered")
        diagonal = pair[0] & pair[1]
        opposed = (len(diagonal) == 2 and all(
            max(q[ax] for q in diagonal) - min(q[ax] for q in diagonal)
            == max(q[ax] for q in face) - min(q[ax] for q in face)
            for ax in (0,2)))
        # For vertical end faces the other nonconstant axis is Y.
        require(opposed and (len({v[0] for v in face}) * len({v[2] for v in face}) == 4
                    or len({p[1] for p in diagonal}) == 2), "incorrect shared diagonal")
    center = tuple(sum(p[i] for p in sorted(points))/8 for i in range(3))
    edges = collections.Counter()
    vol6 = 0.
    for a,b,c in hits:
        require(dot(cross(sub(b,a),sub(c,a)),sub(a,center)) > EPS, "inward winding")
        vol6 += dot(sub(a,center), cross(sub(b,center),sub(c,center)))
        edges.update(((a,b),(b,c),(c,a)))
    require(len(edges) == 36 and all(n == edges[b,a] == 1 for (a,b),n in edges.items()),
            "non-manifold/open mesh")
    expected_vol = (xx[1]-xx[0]) * (zz[1]-zz[0]) * sum(thick)/2
    require(abs(expected_vol-vol6/6) < EPS, "triangle volume disagrees")
    slope = (lower[zz[1]]-lower[zz[0]])/(zz[1]-zz[0])
    return {"x": xx, "z": zz, "lower": [lower[z] for z in zz], "thick": thick,
            "volume_m3": vol6/6, "slope": slope}, hits


def contract_check(d):
    s = d["shape"]
    i = d["integration"]
    require(d["required_grocery_door_package"]["commit"] == DOOR
            and d["required_grocery_door_package"]["git_blobs"] == ASSETS,
            "wrong grocery package")
    require(s["kind"] == "static_convex_hull" and s["point_space"] == "unmirrored_grocery_local_m"
            and s["shape_count"] == 1 and s["local_transform"] == {
                "origin_m":[0,0,0], "scale":[1,1,1], "yaw_degrees":0}, "unsafe shape count/transform")
    require(i["no_lod_switch_instantiation"] is True and i["keep_two_lods_shared"] is True,
            "collision is not shared persistently")
    return [tuple(pt) for pt in s["points_m"]]


def run(candidate, door, motion):
    dbytes = candidate.read_bytes()
    d = json.loads(dbytes)
    pts = contract_check(d)
    require(len(set(pts)) == len(pts) and all(len(p) == 3 and all(math.isfinite(k) for k in p)
                                                     for p in pts), "invalid point list")
    files = blobs(door, ASSETS)
    mov = blobs(motion, PLAYER)
    for name in files:
        require(d["required_grocery_door_package"]["sha256"][name] == hashlib.sha256(files[name]).hexdigest(),
                "contract SHA-256 mismatch")
    paths = {k: list(decode(files[f"grocery-{k}-v2.glb"])) for k in ("near","far")}
    near, nt = canopysolid(set(pts), paths["near"])
    far, ft = canopysolid(set(pts), paths["far"])
    require(near == far and {frozenset(t) for t in nt} == {frozenset(t) for t in ft},
            "different canopy hull across LOD")
    (xa,xb),(za,zb) = near["x"],near["z"]
    _,yb = near["lower"]
    slope = near["slope"]
    proxy = json.loads(files["grocery-proxies-v2.json"])
    player = mov["game/player.gd"].decode()
    config = mov["project.godot"].decode()
    def source_value(pattern, source=player):
        return float(re.search(pattern, source, re.M).group(1))

    h = source_value(r"^var _standing_height := ([\d.]+)")
    r = source_value(r"capsule.radius = ([\d.]+)")
    speed = source_value(r"^const JUMP_SPEED := ([\d.]+)")
    grav = source_value(r"^const GRAVITY := ([\d.]+)")
    hz = source_value(r"^common/physics_ticks_per_second=([\d.]+)", config)
    nlen = math.hypot(1,slope)
    normal = (0., -1/nlen, slope/nlen)
    ybottom = lambda z: yb + slope*(z-zb)
    boxes = proxy["collision_boxes"]
    floor = [v["max_m"][1] for v in boxes if v["name"] == "approach_landing"][0]
    require(len(boxes) == 19 and len(proxy["door"]["leaf"]["local_boxes_m"]) == 6 and floor == .12,
            "mismatched door/collision fixtures")
    xcenter = proxy['door']['opening_center_m'][0]
    strip_start,strip_end = proxy["approach"]["straight_path_xz_m"]
    width = proxy["approach"]["target_width_m"]
    require(xcenter == strip_start[0] == strip_end[0] and width == .90, "changed route")
    require(xa < xcenter-.45 < xcenter+.45 < xb and strip_end[1] < za < zb < strip_start[1],
            "unmatched walk route")
    walk = yb-floor-h
    require(walk > .49, "walking obstructed")
    # Yaw around the pinned vertical leaf axis cannot increase height; the moving
    # mesh itself and every paired box are separately bounded by that same limit.
    real_top = max(v[1] for tri in decode(files["grocery-door-leaf-v2.glb"]) for v in tri)
    paired_top = max(b["max_m"][1] for b in proxy["door"]["leaf"]["local_boxes_m"])
    hinge_y = proxy["door"]["hinge_when_closed_m"][1]
    leaf_gap = yb - (max(real_top,paired_top)+hinge_y)
    require(leaf_gap > .09, "canopy clips moving leaf")
    leftmost,_,hinge_z = proxy["door"]["hinge_when_closed_m"]
    leaf_boxes = proxy["door"]["leaf"]["local_boxes_m"]
    # -90° on Y maps local +X to world +Z and local +Z to world -X.
    open_boxes = [([leftmost-b["max_m"][2],hinge_y+b["min_m"][1],hinge_z+b["min_m"][0]],
                   [leftmost-b["min_m"][2],hinge_y+b["max_m"][1],hinge_z+b["max_m"][0]])
                  for b in leaf_boxes]
    fixed = [(v["min_m"], v["max_m"]) for v in boxes
             if v["name"] not in {"approach_landing","foundation"}]
    def dis_xz(a,b,x,z):
        return math.hypot(max(0,a[0]-x,x-b[0]),max(0,a[2]-z,z-b[2]))

    witness = []
    for x,z in ((xcenter-.18,3.05),(xcenter,3.05),(xcenter+.18,3.05),
                (xcenter,2.75),(xcenter,3.30)):
        obstacle_gap = min(dis_xz(a,b,x,z) - r for a,b in fixed + open_boxes)
        require(obstacle_gap > .045, "not geometric source isolation")
        top_clear = lambda top: dot(normal,(0.,top-r-ybottom(z),0.)) - r
        gaps = [top_clear(floor+h + j*speed/hz - grav*j*(j-1)/(2*hz**2))
                for j in range(int(hz))]
        k = next(j for j,gap in enumerate(gaps) if gap < 0)
        require(k > 0 and gaps[k-1] > 0, "discrete sweep signs")
        start = k-1+gaps[k-1]/(gaps[k-1]-gaps[k])
        sphere_y = floor+h-r + start*speed/hz - grav*(k-1)*(2*start-k)/(2*hz**2)
        touch = (x, sphere_y-r*normal[1], z-r*normal[2])
        require(xa < touch[0] < xb and za < touch[2] < zb
                and abs(touch[1]-ybottom(touch[2])) < EPS, "not finite underside face")
        witness.append({"xz_m":[x,z],"hit_xyz_m":touch,"tick_interval":[k-1,k],
                        "contact_tick_linear":start,"old_xz_gap_m":obstacle_gap,
                        "unclipped_min_signed_plane_gap_m":min(gaps)})
    control_z = 4.65
    free_distance = control_z-r-zb
    require(free_distance > .86, "off-canopy free control intersects finite hull")
    guard = []
    def rejects(label, f):
        try:
            f()
        except ValueError:
            guard.append(label)
        else:
            raise ValueError("accepted control: " + label)
    rejects("stretched-one-corner",lambda:canopysolid((set(pts)-{pts[0]})|
                                                          {tuple(v+(.001 if i==2 else 0) for i,v in enumerate(pts[0]))},paths["near"]))
    rejects("flattened-to-aabb",lambda:canopysolid(set(itertools.product(
        (xa,xb),(yb,yb+near["thick"][1]),(za,zb))),paths["far"]))
    ix = paths["far"].index(ft[0])
    rejects("real-far-triangle-missing",lambda:canopysolid(set(pts),paths["far"][:ix]+paths["far"][ix+1:]))
    rejects("far-face-inward",lambda:canopysolid(set(pts),paths["far"][:ix]+[ft[0][::-1]]+paths["far"][ix+1:]))
    for key,value in (("shape_count",2),("local_transform",{"origin_m":[0,-.05,0],"scale":[1,1,1],"yaw_degrees":0})):
        modified = copy.deepcopy(d)
        modified["shape"][key] = value
        rejects(key,lambda:contract_check(modified))
    modified = copy.deepcopy(d)
    modified["integration"]["no_lod_switch_instantiation"] = False
    rejects("switching-instantiates-second-collider",lambda:contract_check(modified))
    return {
        "contract_sha256":hashlib.sha256(dbytes).hexdigest(),
        "canonical_actual_hull":near, "outward_manifold_triangles_per_lod":len(nt),
        "matched_door_commit":DOOR, "matched_motion_commit":MOTION,
        "shell_triangles_read":{k:len(v) for k,v in paths.items()},
        "bidirectional_strip_90cm_canopy_clearance_m":walk,"full_yaw_mesh_and_proxy_vertical_gap_m":leaf_gap,
        "off_canopy_control_gap_m":free_distance, "five_contact_witnesses":witness,
        "negative_controls":guard,"scope":"Static peer replay. Native navigation, camera, motion and performance not tested."
    }


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("candidate",type=Path,help="exact grocery-canopy-contract.json")
    ap.add_argument("door_package",type=Path,help="exact Grocery door correction folder")
    ap.add_argument("motion_root",type=Path,help="folder with both pinned motion source files")
    args = ap.parse_args()
    print(json.dumps(run(args.candidate,args.door_package,args.motion_root),sort_keys=True,indent=2))
