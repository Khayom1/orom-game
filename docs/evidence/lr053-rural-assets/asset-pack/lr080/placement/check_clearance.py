"""Measure strict mesh-only placement evidence from byte-pinned OROM inputs."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

HERE = Path(__file__).resolve().parent
GALLERY = Path("docs/evidence/lr053-rural-assets/asset-pack/lr075")
TIERS = ("near", "far")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def own_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def load_sources(spec, roots):
    data = {}
    for group, pin in spec["sources"].items():
        data[group] = {}
        for file, sha256 in pin["files"].items():
            raw = (roots[group]/file).read_bytes()
            require(digest(raw) == sha256, f"frozen source mismatch: #{pin['pr']} {file}")
            data[group][file] = raw
    return data


def glb_geometry(raw):
    """Extract indexed float positions from the one static identity-node mesh."""
    require(len(raw) >= 28, "truncated GLB")
    magic, version, length, js, tag = struct.unpack_from("<4sIII4s", raw)
    require((magic, version, length, tag) == (b"glTF", 2, len(raw), b"JSON")
            and js % 4 == 0 and 28+js <= length, "GLB container")
    doc = json.loads(raw[20:20+js])
    n, marker = struct.unpack_from("<I4s", raw, 20+js)
    b = memoryview(raw)[28+js:]
    require(n == len(b) and marker == b"BIN\0" and len(doc["buffers"]) == 1
            and not doc["buffers"][0].get("uri")
            and 0 <= n-doc["buffers"][0]["byteLength"] <= 3, "GLB buffer")
    require(len(doc["nodes"]) == len(doc["meshes"]) == 1
            and doc["scenes"][doc.get("scene", 0)]["nodes"] == [0]
            and doc["nodes"][0].get("mesh") == 0
            and set(doc["nodes"][0]) <= {"name", "mesh"}
            and len(doc["meshes"][0]["primitives"]) == 1, "static identity node only")
    prim = doc["meshes"][0]["primitives"][0]
    require(prim.get("mode", 4) == 4 and "targets" not in prim
            and not doc.get("animations") and not doc.get("extensionsRequired"),
            "static indexed triangles only")

    def read(index, format_string, code, kind, target):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        require((a["componentType"], a["type"], v["buffer"], v.get("target"))
                == (code, kind, 0, target) and "sparse" not in a
                and not a.get("normalized") and "byteStride" not in v,
                f"unsupported packed {kind} accessor")
        off = a.get("byteOffset", 0)
        start = v.get("byteOffset", 0)+off
        size = struct.calcsize(format_string)*a["count"]
        require(off >= 0 and off+size <= v["byteLength"]
                and 0 <= start <= start+size <= doc["buffers"][0]["byteLength"],
                "out-of-bounds accessor")
        return list(struct.iter_unpack(format_string, b[start:start+size]))

    xyz = read(prim["attributes"]["POSITION"], "<3f", 5126, "VEC3", 34962)
    indices = [t[0] for t in read(prim["indices"], "<H", 5123, "SCALAR", 34963)]
    require(xyz and indices and len(indices) % 3 == 0
            and all(math.isfinite(c) for p in xyz for c in p)
            and max(indices) < len(xyz), "mesh coordinates or indices")
    return xyz, list(zip(indices[0::3], indices[1::3], indices[2::3])), doc["nodes"][0].get("name")


def clipped_points(xyz, faces, bottom, top):
    """Vertices of the clipped polygons, including new edge intersections."""
    require(math.isfinite(bottom) and math.isfinite(top) and bottom <= top, "invalid height band")
    # Read referenced vertices only: unattached helper points are not evidence.
    seen = {index for tri in faces for index in tri}
    points = [xyz[i] for i in sorted(seen) if bottom <= xyz[i][1] <= top]
    edges = {tuple(sorted((tri[j-1], tri[j]))) for tri in faces for j in range(3)}
    for i, j in sorted(edges):
        a, b = sorted((xyz[i], xyz[j]), key=lambda p: p[1])
        if b[1] <= bottom or a[1] >= top or a[1] == b[1]:
            continue
        for plane in {bottom, top}:
            if a[1] < plane < b[1]:
                t = (plane-a[1])/(b[1]-a[1])
                points.append((a[0]+t*(b[0]-a[0]), plane, a[2]+t*(b[2]-a[2])))
    return points


def summary(points, yaw):
    if not points:
        return None
    angle = math.radians(yaw)
    # Standard rotation about +Y. Y and pivot radius are yaw invariant.
    c, s = math.cos(angle), math.sin(angle)
    xs = [x*c+z*s for x, _, z in points]
    return min(xs), max(xs), max(math.hypot(x, z) for x, _, z in points)


def position_margin(offset, half_width, xyz_extent):
    require(half_width > 0 and abs(offset) > half_width, "pivot must be outside central strip")
    mn, mx, r = xyz_extent
    reach = mx if offset < 0 else -mn
    return abs(offset)-half_width-reach, abs(offset)-half_width-r


def classify(shown, any_yaw, buffer, eps):
    if shown <= eps:
        return "intersects_or_touches_at_shown_yaw"
    if any_yaw <= eps:
        return "shown_clear_any_yaw_not_clear"
    if shown+eps < buffer:
        return "clear_but_below_reference_buffer"
    if any_yaw+eps < buffer:
        return "reference_buffer_met_at_shown_yaw_only"
    return "reference_buffer_met_at_all_yaws"


def meshes(spec, data):
    answer = {}
    for key, definition in spec["variants"].items():
        files = data[definition["source"]]
        index = json.loads(files[definition["inventory"]])
        require(index["units"] == "metres" and index["up"] == "+Y", f"{key} source units")
        item = index["assets"][key]
        answer[key] = {"proxy_hint": item.get("proxy_hint"), "tiers": {}}
        for t in TIERS:
            file = definition["tiers"][t]
            b = files[file]
            info = item["lod"][t]
            xyz, faces, name = glb_geometry(b)
            require(Path(file).name == info["file"] and digest(b) == info["sha256"]
                    and len(b) == info["bytes"] and Path(file).stem == name
                    and len(faces) == info["triangles"], f"{key} {t} identity")
            answer[key]["tiers"][t] = (xyz, faces)
    return answer


def check_gallery(spec, data):
    b = data["gallery"][f"{GALLERY}/media/data.js"].decode("utf-8").strip()
    prefix = "const STUDY = "
    require(b.startswith(prefix) and b.endswith(";"), "gallery data wrapper")
    drop = json.loads(b[len(prefix):-1])
    pins = json.loads(data["gallery"][f"{GALLERY}/sources.json"])
    for alias, group in (("64", "base"), ("72", "seasonal")):
        require(pins[alias]["sha"] == spec["sources"][group]["commit"], "gallery source pin")
    views = drop["shots"]
    for label, layout in spec["layouts"].items():
        shots = [s for s in views if s["study"] == ("bank" if label.startswith("channel") else "orchard")]
        for variant in layout["variant_ids"]:
            for tier in TIERS:
                instances = [p for s in shots if s["tier"] == tier
                             for p in s["instances"] if p[0] == variant]
                require(instances and all(x == layout["center_x_m"] and y == 0 for _, x, y, _ in instances)
                        and layout["yaw_deg"] == 0, f"#88 comparator {variant}/{tier}")
    return drop["slab_0_215"]


def evaluate(models, layout, policy, grade, through_grade=None):
    height = policy["height_m"]
    offset = layout["center_x_m"]-policy["strip_center_x_m"]
    eps = policy["comparison_tolerance_m"]
    buffer = policy["reference_extra_buffer_m"]
    minimum = [math.inf, math.inf]
    max_radius = 0.
    end_grade = grade if through_grade is None else through_grade
    require(grade <= end_grade, "grade bounds reversed")
    grades = [grade, end_grade+height]
    rows = {}
    out = lambda n: round(n, 6)
    for variant in layout["variant_ids"]:
        rows[variant] = {}
        for tier in TIERS:
            xyz, faces = models[variant]["tiers"][tier]
            extent = summary(clipped_points(xyz, faces, *grades), layout["yaw_deg"])
            require(extent is not None, f"no surface in requested geometry band: {variant}/{tier}")
            shown, any_yaw = position_margin(offset, layout["strip_half_width_m"], extent)
            r = extent[2]
            max_radius = max(r, max_radius)
            minimum = [min(minimum[0], shown), min(minimum[1], any_yaw)]
            rows[variant][tier] = dict(projected_x_m=list(map(out, extent[:2])), radius_m=out(r),
                                       shown_yaw_margin_m=out(shown), any_yaw_margin_m=out(any_yaw))
    return dict(band_y_m=list(map(out, grades)), grade_range_m=[grade,end_grade],
                shown_yaw_margin_m=out(minimum[0]), any_yaw_margin_m=out(minimum[1]),
                min_pivot_setback_any_yaw_including_reference_buffer_m=
                    out(layout["strip_half_width_m"]+max_radius+buffer),
                max_radius_m=out(max_radius),
                within_reference_stem_envelope=max_radius <= policy["reference_stem_envelope_m"]+eps,
                classification=classify(*minimum, buffer, eps), variants=rows)


def exercise(spec, data):
    models = meshes(spec, data)
    legacy = check_gallery(spec, data)
    policy = spec["policy"]
    grades = policy["grade_samples_m"]
    entries = {}
    for key, layout in spec["layouts"].items():
        entries[key] = {**layout, "grades": [evaluate(models, layout, policy, g) for g in grades],
                        "continuous_grade_union": evaluate(models, layout, policy,
                                                            min(grades), max(grades))}
        for variant, tiers in entries[key]["grades"][grades.index(0)]["variants"].items():
            for tier, v in tiers.items():
                expected = legacy[variant][tier]
                require(max(abs(a-b) for a,b in zip(
                    (expected["x_min"], expected["x_max"], expected["radius"]),
                    (*v["projected_x_m"], v["radius_m"]))) <= 1e-6,
                    f"pinned gallery slab differs: {variant}/{tier}")
    controls = {}
    for key, case in spec["negative_controls"].items():
        layout = dict(spec["layouts"][case["layout"]])
        layout.update({k: v for k, v in case.items() if k in layout})
        r = evaluate(models, layout, policy, case.get("grade_m", 0.0))
        controls[key] = {**layout, **r}
        if key == "raised_path":
            require(not r["within_reference_stem_envelope"] and
                    r["max_radius_m"]-policy["reference_stem_envelope_m"] >=
                    case["min_band_stem_excess_m"],
                    "raised path should fail the nominal stem-envelope assumption")
        else:
            require(r["classification"] == "intersects_or_touches_at_shown_yaw", f"{key} went undetected")
            if key == "low_old_position":
                center_overshoot = -r["shown_yaw_margin_m"]-layout["strip_half_width_m"]
                require(center_overshoot > 0, "old canopy should cross the lane center")
                controls[key]["center_crossing_at_shown_yaw_m"] = round(center_overshoot, 6)
    return {
        "schema": "orom.j2.placement-clearance-report.v1",
        "scope": "asset_evidence_only_no_runtime_collision",
        "input_sha256": digest((HERE/"placement_inputs.json").read_bytes()),
        "sources": {key: {k:v for k,v in s.items() if k != "files"} for key,s in spec["sources"].items()},
        "units": "metres",
        "axes": "+Y up; X across strips; assume infinite strip along Z",
        "policy": policy,
        "inventory_proxy_hints_not_used_in_calculations": {k:v["proxy_hint"] for k,v in models.items()},
        "layouts": entries,
        "negative_controls": controls,
    }


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ("base", "seasonal", "gallery"):
        p.add_argument(f"--{name}", type=Path, required=True, help=f"root of pinned {name} inputs")
    p.add_argument("--write", type=Path, help="create a new report instead of checking the committed one")
    args = p.parse_args()
    spec = own_json(HERE/"placement_inputs.json")
    data = load_sources(spec, {k: getattr(args,k) for k in spec["sources"]})
    report = json.dumps(exercise(spec,data), indent=2)+"\n"
    if args.write:
        with args.write.open("x", encoding="utf-8") as target:
            target.write(report)
    else:
        require(report == (HERE/"placement_report.json").read_text(encoding="utf-8"), "report drift")
    n_files = sum(len(source) for source in data.values())
    n_assets = len(spec["variants"])
    n_grades = len(spec["policy"]["grade_samples_m"])
    n_controls = len(spec["negative_controls"])
    print(f"{n_files} source hashes, {n_assets} variants/{n_assets*len(TIERS)} meshes, "
          f"{n_grades} grades plus continuous bounds, {n_controls} negative controls verified.")


if __name__ == "__main__":
    main()
