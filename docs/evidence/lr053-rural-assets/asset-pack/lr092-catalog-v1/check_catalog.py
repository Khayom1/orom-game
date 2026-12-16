#!/usr/bin/env python3
"""Verify the J2 offline asset union, never change a checkout or authorize a build."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import stat
import struct
import subprocess
import sys

HERE = Path(__file__).resolve().parent
LOCK_SHA = "528ce0c776fd5c7254eda1e65042856f6e2b911809f7abfc381cccd37d299b50"
R = "docs/evidence/lr053-rural-assets/asset-pack/"
KIT = R + "lr087/"
OLD = R + "lr084-quality-gates/"
LEGACY_LOCK_SHA = "5b8fc5e68126a1409be6bc048ecc4545af34be12b34c62c973233806eb9da5c6"
BASE = "bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
ORIGINAL = {"legacy", "houses", "shop", "visit", "clinic", "school", "hinge"}
PR_SET = {49, 64, 69, 76, 79, 80, 82, 88, 92, 93, 94}


class Refusal(ValueError):
    """Explicit failure, including under python -O."""


def require(ok, message):
    if not ok:
        raise Refusal(message)


def no_duplicates(pairs):
    ans = {}
    for k, v in pairs:
        require(k not in ans, "duplicate JSON key: " + k)
        ans[k] = v
    return ans


def bad_number(text):
    raise Refusal("nonfinite JSON number: " + text)


def parse(b):
    return json.loads(b.decode("utf-8"), object_pairs_hook=no_duplicates,
                      parse_constant=bad_number)


def encode(d):
    return json.dumps(d, sort_keys=True, ensure_ascii=False, indent=2,
                      allow_nan=False).encode("utf-8") + b"\n"


def digest(b):
    return hashlib.sha256(b).hexdigest()


def git_oid(b):
    return hashlib.sha1(b"blob " + str(len(b)).encode() + b"\x00" + b).hexdigest()


def is_oid(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{40}", value) is not None


def valid_path(name):
    p = PurePosixPath(name)
    return (not p.is_absolute() and p.as_posix() == name and p.parts
            and (p.parts[0] in {"assets", "docs"}
            or re.fullmatch(r"references/[0-9a-f]{40}/(game/player\.gd|project\.godot)", name)) and ".." not in p.parts
            and not any(c in name for c in ("\x00", "\\", "\n", "\r", ":")))


def source_lock():
    b = (HERE / "sources.lock.json").read_bytes()
    require(digest(b) == LOCK_SHA, "unreviewed source lock")
    lock = parse(b)
    require(lock["schema"] == "orom.j2.release-source-lock.v1"
            and lock["repository"] == "Khayom1/orom-game"
            and lock["request"] == "66254af2ff18edba3b141b2e550b456fe7c66871",
            "wrong source identity")
    pk = lock["packages"]
    require(set(pk) == ORIGINAL | set(EXTENSIONS), "missing or extra review package")
    for key, data in pk.items():
        require(all(is_oid(data[f]) for f in ("commit", "parent", "tree")),
                "invalid Git lineage")
        if key in ORIGINAL:
            anchor = pk["shop"]["commit"] if key == "hinge" else BASE
            require(data["parent"] == anchor, "incorrect parent: " + key)
        else:
            require(data["commit"] == EXTENSIONS[key]["commit"] and data["parent"]
                    == pk[EXTENSIONS[key]["parent"]]["commit"], "unreviewed correction")
    return lock


def verified(name, item, data):
    mode, oid, size, *sha = item
    require(mode == "100644" and is_oid(oid) and type(size) is int
            and 0 <= size < 32_000_000 and len(sha) <= 1,
            "invalid mode, ID, size or digest: " + name)
    require(len(data) == size and git_oid(data) == oid,
            "unexpected file bytes: " + name)
    if sha:
        require(sha[0] == digest(data), "review digest mismatch: " + name)


def bundle_files(folder):
    """The input must be a stable, private snapshot; not a live checkout."""
    folder = Path(folder)
    require(not folder.is_symlink() and folder.is_dir(), "bundle is not a real directory")
    found = set()
    def visit(directory):
        for p in directory.iterdir():
            m = p.lstat().st_mode
            if stat.S_ISDIR(m):
                visit(p)
            else:
                require(stat.S_ISREG(m) and not (m & 0o111),
                        "nonregular or executable file: " + p.name)
                found.add(p.relative_to(folder).as_posix())
    visit(folder)
    return found


def read_git(repo, specs):
    """Local Git batch, exact valid blob IDs only. No checkout, lazy fetch or hooks."""
    oids = [item[1] for item in specs.values()]
    require(all(is_oid(x) for x in oids), "invalid blob request")
    env = {"PATH": os.environ["PATH"], "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_NO_LAZY_FETCH": "1",
           "GIT_ALLOW_PROTOCOL": "", "GIT_TERMINAL_PROMPT": "0"}
    cp = subprocess.run(["git", "--no-replace-objects", "-C", str(repo),
                         "-c", "protocol.allow=never", "cat-file", "--batch"],
                        input=b"".join(o.encode() + b"\n" for o in oids),
                        stdout=subprocess.PIPE, env=env, check=True)
    off, files = 0, {}
    for name, item in specs.items():
        _, oid, size, *_ = item
        header = f"{oid} blob {size}\n".encode()
        require(cp.stdout.startswith(header, off), "local blob missing/wrong: " + name)
        off += len(header)
        files[name] = cp.stdout[off:off + size]
        off += size
        require(cp.stdout[off:off + 1] == b"\n", "bad Git framing")
        off += 1
    require(len(cp.stdout) == off, "extra Git output")
    return files


def collect(lock, *, bundle=None, git=None):
    require((bundle is None) != (git is None), "choose one source")
    files, origin = {}, {}
    paths = bundle_files(bundle) if bundle is not None else None

    def obtain(specs):
        for name in specs:
            require(valid_path(name) and name not in files, "unsafe or overlapping path")
        if paths is None:
            current = read_git(git, specs)
        else:
            missing = set(specs) - paths
            require(not missing, "missing file: " + str(min(missing, default="")))
            current = {}
            for name, item in specs.items():
                p = Path(bundle) / name
                require(p.stat().st_size == item[2], "wrong size: " + name)
                current[name] = p.read_bytes()
        for name, data in current.items():
            verified(name, specs[name], data)
        files.update(current)

    specs = {}
    for key, p in lock["packages"].items():
        for name, item in p["files"].items():
            require(name not in specs and len(item) == 4, "duplicate source path")
            specs[name] = item
            origin[name] = key
    for name, item in lock["motion_references"].items():
        require(name.startswith("references/") and name not in specs and len(item) == 4,
                "unsafe motion source label")
        specs[name] = item
        origin[name] = "historical-motion-input"
    obtain(specs)
    old_data = files[OLD + "assets.lock.json"]
    require(digest(old_data) == LEGACY_LOCK_SHA, "superseded legacy lock")
    old = parse(old_data)
    require(old["schema"] == "orom.j2.review-lock.v1"
            and len(old["packages"]) == len(PR_SET)
            and {p["pr"] for p in old["packages"]} == PR_SET,
            "missing or extra legacy slice")
    specs = {}
    for p in old["packages"]:
        require(is_oid(p["base"]) and is_oid(p["head"]), "legacy lineage malformed")
        for name, item in p["files"].items():
            require(name not in specs and len(item) == 3, "legacy overlap")
            specs[name] = item
            origin[name] = "pr-" + str(p["pr"])
    require(len(specs) == 358 and sum(v[2] for v in specs.values()) == 17_102_715,
            "legacy size or count mismatch")
    obtain(specs)
    if paths is not None:
        require(paths == set(files), "unregistered file(s) in bundle")
    return files, origin, old


def decode_mesh(data):
    """Actual binary positions and topology for the locked source formats only."""
    require(struct.unpack_from("<4sII", data) == (b"glTF", 2, len(data)),
            "GLB header")
    n, t = struct.unpack_from("<I4s", data, 12)
    require(n % 4 == 0 and t == b"JSON", "GLB JSON")
    doc = parse(data[20:20+n])
    m, t = struct.unpack_from("<I4s", data, 20+n)
    require(m % 4 == 0 and t == b"BIN\x00" and len(data) == 28+n+m,
            "GLB binary")
    buf = data[28+n:]
    require(len(doc["buffers"]) == 1 and "uri" not in doc["buffers"][0]
            and doc["buffers"][0]["byteLength"] <= m
            and all("uri" not in img and "bufferView" in img for img in doc.get("images", [])),
            "external or invalid GLB dependency")
    require(len(doc["scenes"]) == 1 and doc.get("scene", 0) == 0
            and sorted(doc["scenes"][0]["nodes"]) == list(range(len(doc["nodes"])))
            and sorted(node["mesh"] for node in doc["nodes"]) == list(range(len(doc["meshes"]))),
            "unaccounted mesh instances")
    low = [math.inf] * 3
    high = [-math.inf] * 3
    triangles = primitives = 0

    def stream(index, expected):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        fmt = {5121: "B", 5123: "H", 5125: "I", 5126: "3f"}[a["componentType"]]
        require((expected == "VEC3") == (fmt == "3f") and a["type"] == expected
                and "sparse" not in a and view.get("buffer", 0) == 0, "unsupported accessor")
        unit = struct.calcsize("<" + fmt)
        step = view.get("byteStride", unit)
        count = a["count"]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        require(0 < count <= 500_000 and unit <= step <= 252 and start >= 0
                and start + (count-1)*step + unit <= view.get("byteOffset", 0) +
                view["byteLength"] <= len(buf), "accessor bounds")
        return [struct.unpack_from("<" + fmt, buf, start+i*step) for i in range(count)]

    for node in doc["nodes"]:
        require(set(node) <= {"mesh", "name", "translation"}, "unsupported node transform")
        shift = node.get("translation", [0, 0, 0])
        for part in doc["meshes"][node["mesh"]]["primitives"]:
            require(part.get("mode", 4) == 4, "non-triangular geometry")
            vertices = stream(part["attributes"]["POSITION"], "VEC3")
            if "indices" in part:
                idx = stream(part["indices"], "SCALAR")
                require(max(i for i, in idx) < len(vertices), "index range")
                size = len(idx)
            else:
                size = len(vertices)
            require(size % 3 == 0, "broken triangle")
            triangles += size // 3
            primitives += 1
            for i, axis in enumerate(zip(*vertices)):
                require(all(math.isfinite(v) for v in axis), "nonfinite position")
                low[i] = min(low[i], min(axis)+shift[i])
                high[i] = max(high[i], max(axis)+shift[i])
    return {"bytes": len(data), "triangles": triangles, "primitives": primitives,
            "materials": len(doc["materials"]), "images": len(doc.get("images", [])),
            "bounds_m": [[round(v, 5) for v in edge] for edge in (low, high)]}


def check_boxes(boxes, count, *, kind="ordinary"):
    require(len(boxes) == count, "proxy count")
    for box in boxes:
        if kind == "school":
            lo, hi = [0] * 3, box["size_m"]
            require(len(box["center_m"]) == 3, "proxy center")
        elif kind == "shop":
            lo, hi = box["min_m"], box["max_m"]
        else:
            lo, hi = box["min"], box["max"]
        require(len(lo) == len(hi) == 3 and all(math.isfinite(a) and math.isfinite(b)
                and a < b for a, b in zip(lo, hi)), "proxy dimensions")


# An extension is opt-in only in a new reviewed catalog revision, never from CLI,
# directory discovery, a mutable branch or an unverified candidate receipt.
EXTENSIONS = {
    "grocery_canopy": {"commit": "393eb88c3b331f4ab58d6d3ed0d6518a7d6dd584", "parent": "grocery_door"},
    "office_overhead": {"commit": "6795574d086892e801b4d0bfdc3fd733708ef99a", "parent": "visit"},
    "grocery_door": {"commit": "f21a40f2d8a8445ab4b461e7dab7401870dd663a", "parent": "shop"},
    "general_canopy": {"commit": "c0a2f7cdf5b6a4c32f77b7037d0700b348e315a7", "parent": "hinge"},
}


def close_enough(a, b, tol=0.00011):
    return (len(a) == len(b) == 2 and all(len(s) == len(t) == 3 and
            all(abs(v-w) <= tol for v, w in zip(s, t)) for s, t in zip(a, b)))


def build(lock, contents, origin, old):
    pk = lock["packages"]
    def info(path):
        k = origin[path]
        return {"path": path, "commit": pk[k]["commit"],
                "sha256": digest(contents[path]), "bytes": len(contents[path])}

    def asset(name):
        return info(KIT + name)

    def source_json(name):
        return parse(contents[KIT + name])

    def model(name, claim=None):
        ref = asset(name)
        actual = decode_mesh(contents[ref["path"]])
        if claim:
            for expected, measured in (("bytes", "bytes"), ("sha256", "sha256"),
                                       ("triangles", "triangles"), ("primitives", "primitives"),
                                       ("draw_primitives", "primitives"),
                                       ("primitive_count", "primitives"),
                                       ("material_count", "materials"), ("materials", "materials")):
                if expected in claim:
                    require(claim[expected] == (ref | actual)[measured],
                            name + ": metadata mismatch " + expected)
            for field in ("bounds_m", "aabb_m"):
                if field in claim:
                    require(close_enough(actual["bounds_m"], claim[field]), name + ": wrong bounds")
        return ref | actual

    records = {}
    def pair(key, folder, label, near, far, proxy, selector, proxy_count,
             entry, constraints, hold=None):
        require(key not in records and near["triangles"] > far["triangles"] > 0,
                "unknown or duplicate LOD pair")
        require(close_enough(near["bounds_m"], far["bounds_m"], 0.060001),
                key + ": mismatched tier footprint")
        records[key] = {
            "label": label, "near": near, "far": far,
            "provenance": asset(folder + "/README.md"),
            "source_rights": ("CC0-1.0; see houses/LICENSE.txt" if folder == "houses"
                              else "Original OROM package; no new public licence inferred"),
            "proxy_contract": asset(proxy), "json_pointer": selector, "base_box_count": proxy_count,
            "entry": entry, "constraints": constraints,
            "source_hold": hold, "native": "UNVERIFIED", "placement_authorized": False,
        }
        return records[key]

    homes = source_json("houses/inventory.json")
    require(homes["base"] == BASE and homes["unit"] == "metre" and homes["y_up"] is True
            and homes["main_front"] == "+Z", "house coordinate frame")
    require(homes["license"] == "CC0-1.0" and b"CC0-1.0" in contents[KIT + "houses/LICENSE.txt"],
            "missing house attribution")
    for k, count in (("gil_i_safed", 26), ("havlii_bogh", 42), ("du_hujra", 46)):
        h = homes["compounds"][k]
        check_boxes(h["proxy_boxes"], count)
        require(h["entrances"][0]["threshold_y_m"] == -0.07
                and all(e["threshold_y_m"] == 0 for e in h["entrances"][1:]),
                "unverified yard datum")
        def home_tier(t):
            claim = h[t]
            claim_bounds = list(map(list, zip(*h[t + "_aabb_m"])))
            return model("houses/" + claim["file"], claim | {"bounds_m": claim_bounds})
        pair(k, "houses", h["label_tg"], home_tier("near"), home_tier("far"),
             "houses/inventory.json", "/compounds/" + k, count,
             {"gate_width_m": 1.66, "room_width_height_m": [1.04, 2.16],
              "yard_y_m": -0.07, "indoor_y_m": 0,
              "buildings": len(h["buildings"]), "entries": len(h["entrances"])},
             ["70 mm level change; not step-free.", "Only shown-open, stationary leaf poses.",
              "Use compound-local transform; no new household identities or world expansion.",
              "Native threshold, camera, approach, overhead and moving-leaf tests still required."])

    clinic = source_json("clinic/clinic.json")
    check_boxes(clinic["proxies"], 19)
    require(clinic["entrance"]["x"] == [-0.88, 0.88]
            and clinic["entrance"]["y"] == [0.22, 2.49], "clinic aperture")
    pair("clinic", "clinic", "Суман", model("clinic/suman_near.glb", clinic["near"]),
         model("clinic/suman_far.glb", clinic["far"]), "clinic/clinic.json", "", 19,
         {"aperture_m": [1.76, 2.27], "floor_m": 0.22, "ramp_rise_run_m": [0.22, 3.3]},
         ["Keep the common ramp wedge, walkable planes and 19 solids across LOD changes.",
          "Parked-open doors; preserve +Z apron. No native turn or access certification.",
          "PNG glyph atlas shared across tiers if supported; profile actual memory before use."])
    school = source_json("school/school.json")
    check_boxes(school["proxies"], 23, kind="school")
    require(school["verified_axis_clear_m"] == [1.56, 2.245]
            and school["turning_square_m"]["side_m"] == 1.58, "school aperture")
    pair("school", "school", school["signage"],
         model("school/school_near.glb", school["tiers"]["near"]),
         model("school/school_far.glb", school["tiers"]["far"]),
         "school/school.json", "", 23,
         {"axis_clear_m": school["verified_axis_clear_m"], "turn_square_m": 1.58,
          "door_center_m": school["door_center_m"]},
         ["1.58 m turn square is a measured static space, not a swept capsule route.",
          "No floor tilt. Preserve parked-leaf anchors, clear the approach and verify forecourt."])

    data = source_json("public-office/placement.json")
    vis = source_json("public-office/validation.json")
    check_boxes(data["boxes"], 15)
    require(data["entry"]["minimum_clear_width_m"] == 1.387, "office width")
    pair("visitor-office", "public-office", "Қабулгоҳ",
         model("public-office/public-office-near.glb", vis["near"]),
         model("public-office/public-office-far.glb", vis["far"]),
         "public-office/placement.json", "", 15,
         {"static_width_height_m": [1.387, 1.99], "floor_m": 0.24, "grade_percent": 7.4074},
         ["Fictional public visitor space only; no real site or layout.",
          "Near whenever occupied or visible through the entrance; far visually closes the mouth.",
          "The 17 / 11 primitive counts require actual mobile profiling."],
         "MISSING_REVIEWED_OFFICE_CEILING_AND_LOD_CONTRACT")

    shop = source_json("shops/shop-proxies.json")
    inventory = source_json("shops/shop-inventory.json")["outputs"]
    def stock_model(n):
        return model("shops/" + n, inventory[n])
    for k, count, hold in (("grocery", 19, "MISSING_REVIEWED_GROCERY_ENTRANCE"),
                           ("general", 20, "MISSING_REVIEWED_GENERAL_CANOPY")):
        v = shop[k]
        check_boxes(v["collision_boxes"], count, kind="shop")
        item = pair(k, "shops", v["sign_tg"], stock_model(k + "-near.glb"),
                    stock_model(k + "-far.glb"), "shops/shop-proxies.json", "/" + k, count,
                    {"static_width_height_m": v["door"]["clear_w_h_m"],
                     "required_route_width_m": v["approach"]["target_width_m"],
                     "floor_m": v["ramp"]["rise_m"]},
                    ["Treat the door mesh, leaf boxes, pivot and motion contract as one unit.",
                     "Do not let ordinary walk or the jump envelope bypass an overhead surface.",
                     "Test native obstruction response, approach, ramp and camera before placement."],
                    hold)
        item["stock_leaf_reference_only"] = stock_model(k + "-door-leaf.glb")
        item["leaf"] = None  # No implicit fallback to the uncorrected stock leaf.
        if k == "grocery":
            item["constraints"].append("Stock open margin is only 9 mm. Never infer corrected clearance.")
    v2 = source_json("general-hinge-v2/general-proxies-v2.json")
    for name, h in v2["stock_inputs"]["sha256"].items():
        require(digest(contents[KIT + "shops/" + name]) == h, "v2 base mismatch: " + name)
    require(v2["stock_inputs"]["commit"] == pk["shop"]["commit"]
            and v2["collision_boxes"] == shop["general"]["collision_boxes"],
            "v2 does not preserve the reviewed base")
    leaf = v2["door"]["leaf"]
    check_boxes(leaf["local_boxes_m"], 6, kind="shop")
    require(v2["door"]["hinge_when_closed_m"] == [1.131, 0.12, 2.72]
            and v2["door"]["yaw_range_degrees_y"] == [-90.0, 0.0],
            "unreviewed pivot or overshoot")
    records["general"].update({
        "leaf": model("general-hinge-v2/" + leaf["file"], leaf),
        "proxy_contract": asset("general-hinge-v2/general-proxies-v2.json"),
        "json_pointer": "", "leaf_boxes": 6, "hinge_m": [1.131, 0.12, 2.72],
        "yaw_deg_y": [-90, 0], "hinge_evidence": asset("general-hinge-v2/independent-result.json"),
    })
    records["general"]["constraints"].append(
        "Never mix stock pivot or leaf with v2. Same 20 base proxies plus reviewed canopy required.")
    updates = apply_corrections(records, pk, contents, asset, source_json, model)
    require(len(records) == 8, "not all eight building pairs present")
    tri = {tier: sum(r[tier]["triangles"] for r in records.values()) for tier in ("near", "far")}
    require(tri == {"near": 20654, "far": 5688}, "stock shell costs changed")
    expected = parse(contents[OLD + "expected.json"])
    require(expected["locked_files"] == 358 and expected["triangles"]["pairs"] == 87
            and expected["handoff"]["low_apricot_at_4m_any_yaw"] == "HOLD"
            and expected["apk_authorized"] is False, "legacy guard mismatch")
    holds = {k: v["source_hold"] for k, v in records.items() if v["source_hold"]}
    return {
        "schema": "orom.j2.integration-catalog.v1",
        "request": lock["request"], "lock_sha256": LOCK_SHA,
        "verified_files": len(contents), "verified_bytes": sum(map(len, contents.values())),
        "package_pins": {k: {"commit": p["commit"], "parent": p["parent"],
                             "tree": p["tree"], "file_count": len(p["files"])}
                         for k, p in pk.items()},
        "lineage_lr084": {
            "lock": info(OLD + "assets.lock.json"),
            "receipt": info(OLD + "expected.json"),
            "source_sets": [{"pr": p["pr"], "head": p["head"], "base": p["base"],
                             "files": len(p["files"])} for p in old["packages"]],
            "legacy_files_rehashed": 358,
            "legacy_bytes_rehashed": 17_102_715,
            "restrictions": [
                "Low apricot at unrestricted yaw and 4 m is HOLD; require independent fit evidence.",
                "Use the #94 placement bounds. No bank willow in the tested irrigation layout.",
                "Keep alternatives exclusive: #69 comparisons, seasonal states and #93 far swaps.",
                "Keep #92 long-repeat maps optional; do not stack triplets or enable globally.",
                "Gallery and quality fixtures are evidence only, not playable assets."
            ],
        },
        "historical_motion_inputs": {
            "files": {name: {"blob": v[1], "bytes": v[2], "sha256": v[3]}
                      for name, v in lock["motion_references"].items()},
            "scope": "Evidence only. Two player revisions differ. Never combine them as runtime files.",
            "candidate_requirement": "Repeat both doors and all overhead collisions against one J1 candidate SHA.",
        },
        "buildings": records, "shell_triangle_sum_excluding_leaves": tri,
        "reviewed_corrections": updates, "blocking_source_holds": holds,
        "integration_owner": "JARVIS 1", "static_sources_verified": True,
        "paired_source_preflight": "HOLD" if holds else "SOURCE_ONLY",
        "native_acceptance": "UNVERIFIED", "device_acceptance": "UNVERIFIED",
        "placement_authorized": False, "apk_authorized": False,
        "rules": [
            "Use metres, +Y up and +Z frontage; retain per-kit origin, transforms and paired proxy data.",
            "Select one visual tier only. Keep near while occupied, approaching or viewing the interior.",
            "Do not replace collision, nav or occupancy state with a visual tier.",
            "Require native integration, traversal, LOD, placement, persistence and performance checks.",
            "Source catalog only; file and triangle totals are not scene cost, usage or FPS.",
        ],
    }


def apply_corrections(records, pk, contents, asset, source_json, model):
    def check_dependencies(data, name, folder):
        require(data["commit"] == pk[name]["commit"] and data["relative_dir"] == "../" + folder,
                "wrong core source: " + folder)
        for filename, expected in data["sha256"].items():
            require(digest(contents[KIT + folder + "/" + filename]) == expected,
                    "bad retained source: " + filename)

    d = "grocery-door-v2/"
    rec = records["grocery"]
    cfg = source_json(d + "grocery-proxies-v2.json")
    independent = source_json(d + "independent-grocery-result.json")
    check_dependencies(cfg["stock_inputs"], "shop", "shops")
    require(independent["stock_commit"] == pk["shop"]["commit"], "wrong grocery proof base")
    for name, expected in independent["artifacts_sha256"].items():
        require(digest(contents[KIT + d + name]) == expected, "grocery evidence mismatch")
    require(len(independent["artifacts_sha256"]) == 4
            and set(independent["lod"]) == {"near", "far"}
            and all(x["v2_route_extra_90_mm"] >= 68.99 and x["v2_route_extra_88_90_mm"] > 30
                    and all(x["controls_refused"].values()) for x in independent["lod"].values()),
            "grocery peer proof insufficient")
    door = cfg["door"]
    check_boxes(cfg["collision_boxes"], 19, kind="shop")
    check_boxes(door["leaf"]["local_boxes_m"], 6, kind="shop")
    require(door["hinge_when_closed_m"] == [-2.029, 0.12, 2.22]
            and door["yaw_range_degrees_y"] == [-90.0, 0.0]
            and door["clear_w_h_m"] == [1.2, 2.16], "grocery door mismatch")
    rec["replaced_shells_reference_only"] = {t: rec[t] for t in ("near", "far")}
    for tier in ("near", "far"):
        claim = cfg["shells"][tier]
        rec[tier] = model(d + claim["file"], claim)
        require(rec[tier]["bounds_m"] == rec["replaced_shells_reference_only"][tier]["bounds_m"],
                "grocery shell footprint change")
    rec["entry"]["static_width_height_m"] = door["clear_w_h_m"]
    rec["constraints"].append("Use both v2 shells, v2 leaf, v2 pivot and v2 contract as a unit.")
    rec.update({"leaf": model(d + door["leaf"]["file"], door["leaf"]),
                "proxy_contract": asset(d + "grocery-proxies-v2.json"), "json_pointer": "",
                "leaf_boxes": 6, "hinge_m": door["hinge_when_closed_m"], "yaw_deg_y": [-90, 0],
                "hinge_evidence": asset(d + "independent-grocery-result.json"),
                "source_hold": "MISSING_REVIEWED_GROCERY_CANOPY"})

    d = "general-canopy-v1/"
    cfg = source_json(d + "canopy-contract.json")
    proof = source_json(d + "independent-evidence.json")
    check_dependencies(cfg["base_shop"], "shop", "shops")
    check_dependencies(cfg["required_door_pair"], "hinge", "general-hinge-v2")
    hull = cfg["shape"]
    require(hull["kind"] == "static_convex_hull" and hull["shape_count"] == 1
            and len(set(map(tuple, hull["points_m"]))) == 8
            and cfg["integration"]["keep_two_lods_shared"] is True
            and cfg["integration"]["no_lod_switch_instantiation"] is True
            and proof["native_claim"] is False and proof["contract_sha256"] ==
            digest(contents[KIT + d + "canopy-contract.json"]), "general canopy mismatch")
    records["general"].update({
        "overhead": asset(d + "canopy-contract.json"),
        "overhead_evidence": asset(d + "independent-evidence.json"),
        "extra_static_shapes": 1, "source_hold": None,
    })
    records["general"]["constraints"].append(
        "Append one shared shop-local sloped convex hull. No AABB, duplicate or locomotion change.")
    d = "grocery-canopy-v1/"
    cfg = source_json(d + "grocery-canopy-contract.json")
    proof = source_json(d + "independent-grocery-canopy-result.json")
    door_pin = cfg["required_grocery_door_package"]
    check_dependencies(door_pin, "grocery_door", "grocery-door-v2")
    require(set(door_pin["git_blobs"]) == set(door_pin["sha256"])
            and len(door_pin["git_blobs"]) == 4
            and cfg["original_grocery_commit"] == pk["shop"]["commit"],
            "grocery canopy dependencies missing")
    for name, oid in door_pin["git_blobs"].items():
        require(git_oid(contents[KIT + "grocery-door-v2/" + name]) == oid,
                "incorrect grocery v2 blob")
    hull = cfg["shape"]
    require(hull["kind"] == "static_convex_hull" and hull["shape_count"] == 1
            and len(set(map(tuple, hull["points_m"]))) == 8
            and cfg["integration"]["keep_two_lods_shared"] is True
            and cfg["integration"]["no_lod_switch_instantiation"] is True
            and proof["contract_sha256"] == digest(contents[KIT + d + "grocery-canopy-contract.json"])
            and proof["matched_door_commit"] == pk["grocery_door"]["commit"]
            and proof["full_yaw_mesh_and_proxy_vertical_gap_m"] > 0.09
            and proof["bidirectional_strip_90cm_canopy_clearance_m"] > 0.49,
            "grocery canopy mismatch")
    records["grocery"].update({
        "overhead": asset(d + "grocery-canopy-contract.json"),
        "overhead_evidence": asset(d + "independent-grocery-canopy-result.json"),
        "extra_static_shapes": 1, "source_hold": None,
    })
    records["grocery"]["constraints"].append(
        "Append one shared grocery-local sloped convex hull to the 19 v2 fixed shell shapes.")
    for name in ("general", "grocery"):
        data = source_json(name + "-canopy-v1/static-evidence.json")["input"]
        motion = data["source_motion_commit"]
        require(set(data["source_motion_blobs"]) == {"game/player.gd", "project.godot"}
                and motion == "1cefb799ad4b6519b02ead0aded31d546c5cdf31",
                "wrong shop movement evidence")
        for file, oid in data["source_motion_blobs"].items():
            require(git_oid(contents["references/" + motion + "/" + file]) == oid,
                    "mismatched shop movement input")
        records[name]["historical_motion_commit"] = motion

    d = "visitor-overhead-v2/"
    cfg = source_json(d + "placement-v2.json")
    proof = source_json(d + "independent-evidence.json")
    stock = source_json("public-office/placement.json")
    prev = cfg["provenance"]
    check_dependencies({"commit": prev["stock_commit"], "relative_dir": prev["original_dir"],
                        "sha256": prev["sha256"]}, "visit", "public-office")
    check_boxes(cfg["boxes"], 18)
    policy = cfg["visual_lod_policy"]
    require(cfg["boxes"][:15] == stock["boxes"]
            and proof["both_lod_overhead_names"] == [x["name"] for x in cfg["boxes"][15:]]
            and cfg["ramp_top_vertices_xyz"] == stock["ramp_top_vertices_xyz"]
            and cfg["anchors"] == stock["anchors"]
            and cfg["entry"] == stock["entry"]
            and proof["contract_sha256"] == digest(contents[KIT + d + "placement-v2.json"])
            and proof["input_git_blobs"]["game/player.gd"] == git_oid(
                contents["references/" + pk["visit"]["commit"] + "/game/player.gd"])
            and len(policy["near_if_any_true_or_unknown"]) == 4
            and policy["near_if_distance_at_most_m"] == 22
            and policy["allow_far_if_distance_at_least_m"] == 32
            and "defer placement" in policy["fallback"], "visitor replacement mismatch")
    office = records["visitor-office"]
    office.update({"superseded_reference_only": office["proxy_contract"],
                   "proxy_contract": asset(d + "placement-v2.json"),
                   "overhead_evidence": asset(d + "independent-evidence.json"),
                   "base_box_count": 18, "source_hold": None,
                   "historical_motion_commit": pk["visit"]["commit"],
                   "lod_contract_pointer": "/visual_lod_policy"})
    office["constraints"].append(
        "Replace the old 15 boxes with 18, not 15+18. Near on unknown visibility; defer if unavailable.")
    for key in ("gil_i_safed", "havlii_bogh", "du_hujra"):
        records[key]["source_hold"] = "HOUSE_ENTRANCE_AND_OVERHEAD_REVIEW_REQUIRED"
        records[key]["constraints"].append(
            "Original compound on hold pending reviewed porch, plinth and inward-vector reconciliation.")
    return {key: pk[key]["commit"] for key in EXTENSIONS}


def compare(actual, proposed):
    # Do not accept Python's equality of false and 0 or a partial subset.
    require(encode(proposed) == encode(actual), "catalog proposal differs from the exact verified plan")


def check(*, bundle=None, git=None):
    lock = source_lock()
    contents, origin, old = collect(lock, bundle=bundle, git=git)
    return build(lock, contents, origin, old)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--bundle", type=Path, help="flat exact union, no extra files")
    src.add_argument("--git", type=Path, help="trusted local Git store with every pinned blob already present")
    parser.add_argument("--compare", type=Path, help="also compare a proposed complete intake catalog")
    parser.add_argument("--print-catalog", action="store_true", help="write the verified full plan to stdout")
    parser.add_argument("--intake", action="store_true", help="exit 2 if any building source correction is held")
    options = parser.parse_args(argv)
    try:
        out = check(bundle=options.bundle, git=options.git)
        compare(out, parse((HERE / "catalog.json").read_bytes()))
        if options.compare is not None:
            compare(out, parse(options.compare.read_bytes()))
        if options.print_catalog:
            sys.stdout.buffer.write(encode(out))
        else:
            print(json.dumps({k: out[k] for k in (
                "verified_files", "verified_bytes", "static_sources_verified",
                "blocking_source_holds", "paired_source_preflight", "native_acceptance",
                "device_acceptance", "placement_authorized", "apk_authorized")}, sort_keys=True))
        return 2 if options.intake and out["blocking_source_holds"] else 0
    except (ValueError, OSError, KeyError, IndexError, TypeError, struct.error,
            subprocess.SubprocessError) as exc:
        print("SOURCE_REFUSED:", exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
