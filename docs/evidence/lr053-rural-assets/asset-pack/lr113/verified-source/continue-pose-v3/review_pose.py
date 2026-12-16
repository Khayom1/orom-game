#!/usr/bin/env python3
"""Replay only in-memory, synthetic Continue projections against fixed public preimages."""
import argparse
import ast
import copy
import hashlib
import json
import math
from pathlib import Path
import stat
import struct
import sys
from types import ModuleType

HERE = Path(__file__).absolute().parent
SHARED = HERE.parent
AUTHOR = SHARED / "orom-lr106-continue-pose-guard"
STAGE = SHARED / "orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project"
OLD_LOCK = {
    "pose_guard.py": "da74c0b56973cff6f22afe46613f424c262c1d6a5ef4049a46dea7dfbbdad900",
    "source_pins.py": "5e71ac284c84a50a4dc28c0516d20d381c70b8125ffcfc7849de12efae4b6c64",
    "verify_pose_guard.py": "64bf5b6326c24943c18c33926a22345a0b222a9da52b0dee7a00e622550903a2",
    "README.md": "3f9dcf03a663eb7ddccc7b7394351c44c6ba3b7cdb6a0319dd50e4d94dbf40ef",
    "handoff/evidence.json": "25af9de98a4ea03a4426d96b921e5ce894f67a810d1ac1e4b0b12fbe6116dcd5",
    "handoff/source-version.json": "794eb6a3354420d9705a58838a0f7a88a0c1dbe50c5ceff467c73be03a78adf7",
}
NEW_LOCK = {
    "pose_guard.py": "31353d0c8409f29cc3d5893dbc05aad0f55dc0b4165bb73360b0cdcd9808ace5",
    "source_pins.py": OLD_LOCK["source_pins.py"],
}
OLD_SCHEMA = "orom.lr106.synthetic-checkpoint-pose-projection/1"
NEW_SCHEMA = "orom.lr116.synthetic-checkpoint-pose-projection/3"
FIT, HOLD = "source_fit_only_native_hold", "keep_existing_world_hold"
UNPROVED = "unresolved_old_vehicle_support_or_panel_pose"
CARGO = "unresolved_old_vehicle_cargo"
WALL = "legacy_player_capsule_blocked_by_fixed_proposed_geometry"
VEHICLE_HIT = "legacy_vehicle_envelope_meets_proposed_geometry"
WRONG_RECORD = "wrong_scene_gravity_radius_or_missing_housing_volume"
WRONG_SCHEMA = "unsupported_intent_no_continue"
HOME_IDS = ("sar_home_p011", "sar_home_p013", "bog_home_p028", "bog_home_p029", "cha_home_p033", "cha_home_p034")
CAR_IDS = ("beach", "family_01_car", "family_03_car", "bogiston_pickup")
YO = [-8.75, 6.5, 154]


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def wire(v):
    return json.dumps(v, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("ascii")


def report_bytes(v):
    return (json.dumps(v, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False) + "\n").encode()


def pinned(path, expected):
    check(path.is_absolute() and path.is_relative_to(SHARED) and ".." not in path.parts, "outside fixed roots")
    check(not any(p.is_symlink() for p in (*path.parents, path)), "symlink: " + path.name)
    st = path.stat()
    check(stat.S_ISREG(st.st_mode) and 0 < st.st_size < 2**20, "not a bounded file: " + path.name)
    raw = path.read_bytes()
    check(sha(raw) == expected, "wrong preimage: " + path.name)
    return raw


def module(name, path, raw):
    # Only called on already SHA-256-locked code. No package search path changes.
    obj = ModuleType(name)
    sys.modules[name] = obj
    obj.__file__ = str(path)
    exec(compile(raw, str(path), "exec"), vars(obj))
    return obj


def inputs():
    original = {p: pinned(AUTHOR / p, h) for p, h in OLD_LOCK.items()}
    successor = {p: pinned(HERE / p, h) for p, h in NEW_LOCK.items()}
    check(original["source_pins.py"] == successor["source_pins.py"], "pin drift")
    pins = module("source_pins", HERE / "source_pins.py", successor["source_pins.py"])
    old = module("_author_pose", AUTHOR / "pose_guard.py", original["pose_guard.py"])
    new = module("_successor_pose", HERE / "pose_guard.py", successor["pose_guard.py"])
    stock = {k: pinned(STAGE / k, h) for k, (_, h) in pins.STOCK.items()}
    for k, b in stock.items():
        check(hashlib.sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest() == pins.STOCK[k][0], k)
    refs = {k: pinned(SHARED / p, h) for k, (p, h) in pins.REFERENCE.items()}
    check((len(stock), len(refs)) == (19, 17), "incomplete public sources")
    return original, pins, old, new, stock, refs


def author_cases(original, pins, guard, directory, stock, refs, bound):
    # Reuse the four unchanged test function bodies, not the author's CLI or
    # loader. Both guards receive exactly the same dictionaries of staged bytes.
    selected = {"make_projection", "require", "no_effects_check", "replay"}
    tree = ast.parse(original["verify_pose_guard.py"])
    funcs = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in selected]
    check(len(funcs) == 4 and {f.name for f in funcs} == selected, "author tests changed")
    env = dict(guard=guard, HERE=directory, ast=ast, copy=copy, json=json, math=math, STOCK=pins.STOCK,
               REFERENCE=pins.REFERENCE, WORLD_HEAD=pins.WORLD_HEAD, WORLD_TREE=pins.WORLD_TREE)
    exec(compile(ast.Module(body=funcs, type_ignores=[]), "<frozen author tests>", "exec"), env)
    return env["replay"](stock, refs, bound)


def source_anchors(stock):
    anchors = {
        "world_save": {
            79: '"transform":car.global_transform', 81: 'if car.has_method("cargo_manifest"):row.cargo=car.cargo_manifest()',
            119: 'if row.has("cargo"):', 223: 'if value.has("ridge_revision"):return true',
            272: 'game.player.global_position=value.player.position+Vector3.UP*.06',
            278: 'car.global_transform=value.cars[i].transform;', 280: 'car.freeze=true;',
            282: 'if value.cars[i].has("cargo"):car.restore_cargo_manifest(value.cars[i].cargo)',
        },
        "rural_pickup": {
            197: 'func cargo_manifest()', 203: 'func _decode_cargo(items: Variant)',
            236: 'func restore_cargo_manifest(items: Array)', 239: '_apply_cargo(decoded.items)',
            244: '_cargo.assign(items.duplicate(true))', 271: '_cargo_colliders.append(collision)',
        },
        "product_world": {962: 'func prepare_world_restore()', 968: 'car.reset_controls()'},
        "vehicle": {382: 'func reset_controls()', 383: 'set_drive_input(0,0,1)'},
    }
    for name, lines in anchors.items():
        src = stock["game/" + name + ".gd"].decode().splitlines()
        for number, phrase in lines.items():
            check(phrase in src[number - 1], name + ":" + str(number))
    return {k: sorted(v) for k, v in anchors.items()}


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def adjacent(x, sign):
    word = struct.unpack("<I", struct.pack("<f", x))[0]
    if word & 0x7fffffff == 0:
        word = 1 if sign > 0 else 0x80000001
    else:
        word += sign if word < 0x80000000 else -sign
    y = struct.unpack("<f", struct.pack("<I", word))[0]
    check((y - f32(x)) * sign > 0, "not adjacent")
    return y


def basis(yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    return [[c, 0., -s], [0., 1., 0.], [s, 0., c]]


def transform_words(t):
    return b"".join(struct.pack("<f", v) for col in [t["origin"], *t["basis_columns"]] for v in col)


def fixture(author):
    cars = [{"id": v["id"], "transform": {"origin": v["xyz_m"][:], "basis_columns": basis(v["yaw_rad"])},
             "doors": [False] * 6, "access": False} for v in author["nominal_source_vehicle_origin_and_yaw"]]
    check(tuple(v["id"] for v in cars) == CAR_IDS, "fleet order")
    cars[-1]["cargo"] = []
    return {"magic": "OROMWORLD2", "version": 2, "ridge_revision": 1, "time": 0,
            "player": {"position": YO[:], "yaw": 0, "first_person": False}, "cars": cars}


def wall_witnesses(refs):
    # Independent of guard volume construction, rotation_aabb, capsule_gap and
    # expanded margins: inverse map the centerline into local authored boxes.
    witnesses = {}
    for site, keys in (("yo", ("no_read_actual_saves_analytical_old_pose_in_wall_m",)),
                       ("che", ("future_ordinary_continue_hold", "stock_legal_ground_m")),
                       ("deb", ("modeled_stock_existing_save_pose_counterexample", "candidate_stock_ground_pose_xyz_m"))):
        homes = json.loads(refs[site + "_housing"])["plots"]
        geo = json.loads(refs[site + "_geometry"])["plots"]
        evidence = json.loads(refs[site + "_evidence"])["plots"]
        for home in homes:
            key = home["home_id"]
            check(key not in witnesses and home["yaw_degrees"] in (90, -90), key)
            pos = evidence[key]
            for field in keys:
                pos = pos[field]
            x, y, z = map(f32, pos)
            restored = f32(y + f32(.06))
            cx, cy, cz = home["center_m"]
            sign = home["yaw_degrees"] / 90
            lx, lz = -sign * (z - cz), sign * (x - cx)
            base = restored - cy
            hits = []
            for i, box in enumerate(geo[key]["fixed_boxes"]):
                if box["kind"] not in ("yard_wall", "wall"):
                    continue
                a, b, c = box["minimum"]
                d, e, f = box["maximum"]
                lateral = min(lx - a, d - lx, lz - c, f - lz)
                axis = min(base + 1.74 - .29, e) - max(base + .29, b)
                if min(lateral, axis) > 0:
                    hits.append({"key": "fixed/%02d/%s" % (i, box["kind"]),
                                 "min_xz_inside_m": round(lateral, 8), "axis_overlap_m": round(axis, 8)})
            check(hits, "no centerline inside actual wall: " + key)
            witnesses[key] = {"source_xyz_m": pos, "binary32_player_y_after_lift": restored, "local_box_hits": hits}
    check(set(witnesses) == set(HOME_IDS), "six-house scope changed")
    return witnesses


def assess_pair(old, new, stock, refs, before, after, evidence):
    base = fixture(evidence)
    fleet = {c["id"]: transform_words(c["transform"]) for c in base["cars"]}
    check({k: sha(b) for k, b in fleet.items()} == after["nominal_vehicle_f32le_sha256_by_id"], "nominal words")
    check(after["explicit_empty_cargo_vehicle"] == CAR_IDS[-1], "cargo vehicle")
    check(after["vehicle_transform_abi"] == "binary32le_origin_then_basis_columns_bit_exact", "wrong comparison ABI")
    check(after["policy"] == "orom.lr116.continue-pose-delta/3" and before["policy"] != after["policy"], "policy drift")
    check(all(after[k] == v for k, v in before.items() if k != "policy"), "unexpected geometry/authority change")
    calls = [0, 0]
    trace = hashlib.sha256()

    def packet(i, checkpoint, decl=None, schema=None):
        return wire({"schema": (OLD_SCHEMA, NEW_SCHEMA)[i] if schema is None else schema,
                     "source_version": (before, after)[i] if decl is None else decl,
                     "intent": "offline_solo_continue_synthetic", "checkpoint": checkpoint})

    def test(i, label, raw, expected, car=None):
        calls[i] += 1
        ans = (old, new)[i].assess_synthetic_projection(stock, refs, raw)
        check(ans.get("native_adoption_authorized") is False and not set(ans) & {
            "position", "transform", "writer", "mount", "teleport"}, label + ": unexpected authority or relocation")
        check(ans["disposition"] == (FIT if expected == FIT else HOLD), label + ": " + str(ans))
        if expected != FIT:
            check(ans["reason"] == expected, label + ": " + str(ans))
        if car is not None:
            check(ans["vehicle"] == CAR_IDS[car], label + ": wrong fleet row")
        trace.update(wire([i, label, sha(raw), ans]) + b"\n")
        return ans

    def compare(label, c, old_want, new_want, car=None):
        return (test(0, label, packet(0, c), old_want), test(1, label, packet(1, c), new_want, car))

    good = {}
    for key, row in evidence["positive_source_fixtures_not_native_passes"].items():
        obj = copy.deepcopy(base)
        obj["player"]["position"] = row["source_derived_synthetic_feet_m"]
        a, b = compare(key, obj, FIT, FIT)
        check(a == b and wire(b) == wire(row["candidate_classification"]), key + ": fit changed")
        good[key] = {"feet_m": obj["player"]["position"], "disposition": b["disposition"],
                     "drop_m": b["modeled_gravity_settle_m"], "gravity_ticks": b["gravity_only_ticks_without_earlier_floor_snap"]}
    check(len(good) == 5, "positive fixtures")

    walls = wall_witnesses(refs)
    for key, row in walls.items():
        c = copy.deepcopy(base)
        c["player"]["position"] = row["source_xyz_m"]
        a, b = compare(key, c, WALL, WALL)
        check(a == b and wire(b) == wire(evidence["source_confirmed_old_ground_fixtures_in_proposed_walls"][key]["decision"]), key)
        check(all((key, hit["key"]) in b["hits"] for hit in row["local_box_hits"]), key + ": wall not reported")
        del c["cars"][-1]["cargo"]
        check(compare(key + "/missing-cargo", c, WALL, WALL) == (a, b), key + ": geometry masked by omitted cargo")
        row["diagnostic"] = b["reason"]

    mutations = {}
    for label, val, expected in (("x_one_ulp", 12.000000953674316, FIT), ("x_12_001", 12.001, FIT),
                                 ("x_12_0025", 12.0025, UNPROVED), ("yaw_plus_0_00009", -.5*math.pi + .00009, FIT),
                                 ("shear_0_00001", .00001, FIT), ("x_same_f32", 12.00000000001, FIT)):
        c = copy.deepcopy(base)
        t = c["cars"][0]["transform"]
        if label.startswith("yaw"):
            t["basis_columns"] = basis(val)
        elif label.startswith("shear"):
            t["basis_columns"][0][1] = val
        else:
            t["origin"][0] = val
        changed = transform_words(t) != fleet["beach"]
        check(changed == (label != "x_same_f32"), label + ": wrong fixture")
        a, b = compare(label, c, expected, UNPROVED if changed else FIT, 0 if changed else None)
        mutations[label] = {"value": val, "transform_f32le_hex": transform_words(t).hex(),
                            "old": a["disposition"], "new": b["disposition"], "new_reason": b["reason"]}

    count = {"one_ulp_old_fit_new_hold": 0, "same_words_both_fit": 0, "signed_zero_old_fit_new_hold": 0}
    per_car = {}
    for i, cid in enumerate(CAR_IDS):
        per_car[cid] = {"nominal_f32le_hex": fleet[cid].hex(), "adjacent_rejections": 0}
        for index in range(12):
            offset = index % 3
            def changed(value=None):
                c = copy.deepcopy(base)
                t = c["cars"][i]["transform"]
                col = t["origin"] if index < 3 else t["basis_columns"][index // 3 - 1]
                if value is None:
                    return col[offset]
                col[offset] = value
                return c, transform_words(t)
            q = f32(changed())
            for step in (-1, 1):
                c, words = changed(adjacent(q, step))
                check(words != fleet[cid], "missing adjacent mutation")
                compare(f"{cid}/word{index}/ulp{step}", c, FIT, UNPROVED, i)
                count["one_ulp_old_fit_new_hold"] += 1
                per_car[cid]["adjacent_rejections"] += 1
            same = math.nextafter(q, math.copysign(math.inf, q))
            c, words = changed(same)
            check(q != same and words == fleet[cid], "not a same-f32 alias")
            compare(f"{cid}/word{index}/same", c, FIT, FIT)
            count["same_words_both_fit"] += 1
            if q == 0.0:
                c, words = changed(-q)
                check(words != fleet[cid], "missing zero sign change")
                compare(f"{cid}/word{index}/zero-sign", c, FIT, UNPROVED, i)
                count["signed_zero_old_fit_new_hold"] += 1
    check(count["one_ulp_old_fit_new_hold"] == 96 and count["same_words_both_fit"] == 48 and
          count["signed_zero_old_fit_new_hold"] == 18, "partial f32 sweep")

    others = {}
    def held(label, c, expect, previous=None):
        a, b = compare(label, c, expect if previous is None else previous, expect)
        others[label] = [a["disposition"], b["reason"]]
        return b

    no_manifest = copy.deepcopy(base)
    del no_manifest["cars"][-1]["cargo"]
    hold = held("pickup_absent", no_manifest, CARGO, FIT)
    check(hold["vehicle"] == CAR_IDS[-1], "wrong missing manifest")
    for label, val in (("null", None), ("false", False), ("zero", 0), ("text", "[]"), ("object", {}),
                       ("loaded", [{"slot": 0, "item_id": "fixture", "mass_kg": 1.}])):
        c = copy.deepcopy(base)
        c["cars"][-1]["cargo"] = val
        held("pickup_" + label, c, CARGO)
    for i in range(3):
        c = copy.deepcopy(base)
        c["cars"][i]["cargo"] = []
        held("cargo_wrong_row_" + CAR_IDS[i], c, CARGO)
    for i in (0, 1):
        raw = packet(i, base)
        check(raw.count(b'"cargo":[]') == 1, "manifest count")
        test(i, "duplicate-cargo", raw.replace(b'"cargo":[]', b'"cargo":[],"cargo":[]'), "duplicate_json_field")
    for i in range(4):
        c = copy.deepcopy(base)
        t = c["cars"][i]["transform"]
        t["origin"][1] = f32(f32(t["origin"][1]) + f32(.06))
        held("no_vehicle_lift_" + CAR_IDS[i], c, UNPROVED)
    for label, val in (("overflow", 1e300), ("boolean", True), ("null", None)):
        c = copy.deepcopy(base)
        c["cars"][0]["transform"]["origin"][0] = val
        held("origin_" + label, c, "invalid_vector")
    for label, yaw, reason in (("short_axis", 0., UNPROVED), ("long_axis", math.pi/2, VEHICLE_HIT)):
        c = copy.deepcopy(no_manifest)
        c["cars"][0]["transform"] = {"origin": [265., 92.68, 1570.], "basis_columns": basis(yaw)}
        ans = held("yaw_diagnostic_" + label, c, reason)
        if reason == VEHICLE_HIT:
            check(ans["hits"] and ans["vehicle"] == "beach", "masked overlap")
    mixed = {}
    for i in (1, 2, 3):
        for missing in (False, True):
            c = copy.deepcopy(no_manifest if missing else base)
            c["cars"][0]["transform"]["origin"][0] = adjacent(12., 1)
            c["cars"][i]["transform"]["origin"] = [250.09, 92.68, 1570.]
            name = CAR_IDS[i] + ("_without_manifest" if missing else "_with_manifest")
            a, b = compare(name, c, VEHICLE_HIT, VEHICLE_HIT, i)
            check(a == b and b["hits"], "earlier 1-ULP drift masked a later overlap: " + name)
            mixed[name] = {"collision_reported_on": b["vehicle"], "unchanged_hit_count": len(b["hits"])}
    c = copy.deepcopy(base)
    c["cars"][0]["transform"]["origin"][0] = adjacent(12., 1)
    c["cars"][1]["transform"]["basis_columns"][0][1] = .00001
    compare("multiple_drifts_no_collision_first_row_held", c, FIT, UNPROVED, 0)
    for label, raw, reason in (
        ("v1_schema", packet(1, base, schema=OLD_SCHEMA), WRONG_SCHEMA),
        ("v1_record", packet(1, base, decl=before), WRONG_RECORD),
        ("whole_v1", packet(0, base), WRONG_SCHEMA),
        ("spoof_fleet", packet(1, base, decl=after | {"nominal_vehicle_f32le_sha256_by_id": {}}), WRONG_RECORD),
        ("spoof_abi", packet(1, base, decl=after | {"vehicle_transform_abi": "approximate"}), WRONG_RECORD),
        ("spoof_cargo", packet(1, base, decl=after | {"explicit_empty_cargo_vehicle": None}), WRONG_RECORD),
    ):
        ans = test(1, label, raw, reason)
        others[label] = [None, ans["reason"]]
    return {"direct_projection_calls_by_revision": calls, "direct_input_and_decision_trace_sha256": trace.hexdigest(),
            "controls": others, "duplicate_manifest_keys_held_both": True, "vehicle_words": per_car,
            "later_overlap_after_first_row_drift": mixed,
            "word_sweep": count, "beach_transform_controls": mutations, "six_old_wall_centerlines": walls,
            "dry_source_fit_only": good, "unlifted_vehicles_checked": 4, "all_native_authority_false": True}



V2_DIR = SHARED / "orom-lr116-continue-pose"
V2_PEER = SHARED / "orom-lr116-continue-pose-peer"
V2_SUMS = "682948543d4851e2bd7448bb25685f29d8299880417cba9760221d71fc1a37ae"
V2_PEER_SUMS = "84b0ce82fff3dc242546bb1a5fadee4766f9eb03f39717ca7acf3717ff6de90d"
V2_PEER_EVIDENCE = "b34bd88435239de8bb8eaa46c7efc002dead111c9789a517c0ba7ec3732d32ce"
ZERO_ABI = "preserve_signed_json_integer_zero_only_on_projection"


def locked_tree(folder, sums, count):
    manifest = pinned(folder / "SHA256SUMS", sums)
    records = {}
    for line in manifest.decode("ascii").splitlines():
        digest, path = line.split("  ",1)
        check(path not in records and not Path(path).is_absolute() and ".." not in Path(path).parts, "bad locked row")
        records[path] = pinned(folder / path, digest)
    check(len(records) == count, "incomplete predecessor")
    return records


def signed_zero_cases(guard, stock, refs, original, declaration):
    # The independent peer supplies an immutable record of the old failures,
    # not executable test code. Re-run those exact raw spellings ourselves.
    prev = locked_tree(V2_DIR, V2_SUMS, 6)
    peer = locked_tree(V2_PEER, V2_PEER_SUMS, 3)
    check(sha(peer["independent-evidence.json"]) == V2_PEER_EVIDENCE, "peer drift")
    diagnosis = json.loads(peer["independent-evidence.json"])
    check(diagnosis["author_freeze"]["source_sums"] == V2_SUMS and
          diagnosis["review_disposition"] == "HOLD_WIRE_SIGNED_ZERO_RULE__OTHER_SOURCE_CHECKS_PASS" and
          diagnosis["native_adoption_authorized"] is False, "peer scope")
    check(prev["source_pins.py"] == original["source_pins.py"], "predecessor pins differ")
    v2 = module("_frozen_v2_pose", V2_DIR / "pose_guard.py", prev["pose_guard.py"])
    old = json.loads(prev["handoff/source-version.json"])
    check(v2.build_source(stock, refs).declaration + b"\n" == prev["handoff/source-version.json"], "prior declaration")
    check(declaration["vehicle_zero_wire_abi"] == ZERO_ABI and
          declaration.keys() == old.keys() | {"vehicle_zero_wire_abi"} and
          all(declaration[k] == v for k,v in old.items() if k != "policy"), "not a narrow change")
    # Source and reference decoding retain the standard integer representation.
    baseline = guard.read_json(b"[-0,0,1,2]", 16)
    check(all(type(x) is int for x in baseline) and baseline == [0,0,1,2], "source parser changed")
    base = fixture(json.loads(original["handoff/evidence.json"]))
    controllers = {2:v2, 3:guard}
    trace = hashlib.sha256()
    counts = {2:0, 3:0}

    def packet(c, rev, override=None, schema=None):
        d = (old if rev==2 else declaration) if override is None else override
        return wire({"schema":schema or controllers[rev].SCHEMA, "intent":"offline_solo_continue_synthetic",
                     "source_version":d,"checkpoint":c})

    def raw_token(rev, i, index, literal):
        c = copy.deepcopy(base)
        t = c["cars"][i]["transform"]
        [t["origin"], *t["basis_columns"]][index//3][index%3] = "__single_number__"
        b = packet(c,rev)
        needle = b'"__single_number__"'
        check(b.count(needle) == 1, "not a unique injection")
        return b.replace(needle,literal.encode("ascii"))

    def expect(rev, b, wanted, vehicle=None):
        counts[rev] += 1
        result = controllers[rev].assess_synthetic_projection(stock,refs,b)
        check(result["disposition"] == (FIT if wanted == FIT else HOLD)
              and (wanted == FIT or result["reason"] == wanted)
              and result["native_adoption_authorized"] is False
              and not set(result) & {"write","mount","relocation","position","transform"}, str(result))
        if vehicle is not None:
            check(result["vehicle"] == vehicle, "wrong row")
        trace.update(wire([rev,sha(b),result]) + b"\n")
        return result["disposition"]

    rows = []
    peer_rows = {(r["id"],r["word_index"]):r for r in diagnosis["wire_signed_zero_differences"]}
    spellings = ("-0","-0.0","-0e0","0","0.0","0e0","-0.000E+42","0.000E-42","-1e-50","1e-50")
    false_fit = false_hold = 0
    for i,cid in enumerate(CAR_IDS):
        nominal = transform_words(base["cars"][i]["transform"])
        check(nominal.hex()==diagnosis["nominal_words_le_hex_per_stock_car"][cid], "different witness")
        for index, expected in enumerate(struct.unpack("<12I",nominal)):
            if expected not in (0,0x80000000):
                continue
            old_row = peer_rows[cid,index]
            check(old_row["expected_word"] == expected, "peer word")
            generated, retained = [], []
            for literal in spellings:
                sign = 0x80000000 if literal.startswith("-") else 0
                check(struct.unpack("<I",struct.pack("<f",float(literal)))[0] == sign, "not signed zero")
                if literal in spellings[:4]:
                    old_fit = (0 if literal=="-0" else sign) == expected
                    observed = expect(2,raw_token(2,i,index,literal),FIT if old_fit else UNPROVED,
                                      None if old_fit else cid)
                    generated.append([literal,sign,observed])
                    if literal == "-0":
                        false_fit += int(old_fit)
                        false_hold += int(not old_fit)
                correct = sign == expected
                now = expect(3,raw_token(3,i,index,literal),FIT if correct else UNPROVED,None if correct else cid)
                if now == FIT:
                    retained.append(literal)
            check(generated == old_row["tokens_word_and_disposition"], "predecessor counterexample changed")
            rows.append(dict(id=cid,word_index=index,expected_word=expected,
                             v2_minus_zero=generated[0][2],v3_fit_only_tokens=retained))
    check(len(rows) == len(peer_rows) == 18 and (false_fit,false_hold)==(17,1), "sign coverage")
    nominal = packet(base,3)
    expect(3,nominal,FIT)
    negative = {
        "float_checkpoint_version": (nominal.replace(b'"version":2',b'"version":2.0'),"unsupported_checkpoint_version"),
        "minus_zero_checkpoint_version": (nominal.replace(b'"version":2',b'"version":-0'),"unsupported_checkpoint_version"),
        "minus_zero_ridge": (nominal.replace(b'"ridge_revision":1',b'"ridge_revision":-0',1),
                             "unresolved_ridge_migration_or_version"),
        "duplicate_cargo": (nominal.replace(b'"cargo":[]',b'"cargo":[],"cargo":[]'),"duplicate_json_field"),
        "v2_whole": (packet(base,2),WRONG_SCHEMA),
        "v2_schema": (packet(base,3,schema=v2.SCHEMA),WRONG_SCHEMA),
        "v2_declaration": (packet(base,3,override=old),WRONG_RECORD),
        "old_zero_collapse": (packet(base,3,override=declaration|{"vehicle_zero_wire_abi":"collapse"}),WRONG_RECORD),
        "missing_zero_abi": (packet(base,3,override={k:v for k,v in declaration.items() if k!="vehicle_zero_wire_abi"}),WRONG_RECORD),
    }
    for token in ("+0","-00","-0.","-.0","-0e","--0","- 0","00"):
        negative["malformed_"+token] = (raw_token(3,0,4,token),"invalid_json")
    for token in ("NaN","Infinity","-Infinity","1e9999","-1e9999"):
        negative["nonfinite_"+token] = (raw_token(3,0,4,token),"nonfinite_json")
    for token in ('"-0"',"true","false","null"):
        negative["nonnumeric_"+token] = (raw_token(3,0,4,token),"invalid_vector")
    for label,(payload,reason) in negative.items():
        check(payload!=nominal,label)
        expect(3,payload,reason)
    for case in diagnosis["double_rounding_is_distinct_but_expected_for_documented_parse_to_binary64_then32"]:
        status = case["disposition"]
        expect(3,raw_token(3,0,0,case["decimal_token"]),FIT if status == FIT else UNPROVED)
    check(locked_tree(V2_DIR,V2_SUMS,6)==prev and locked_tree(V2_PEER,V2_PEER_SUMS,3)==peer, "prior bytes changed")
    return {"predecessor_manifest_sha256":V2_SUMS,"peer_manifest_sha256":V2_PEER_SUMS,
            "peer_hold_sha256":V2_PEER_EVIDENCE,"prior_wire_rows_exact":len(rows),
            "v2_false_fit_minus_zero":false_fit,"v2_false_hold_minus_zero":false_hold,
            "all_v3_spellings":spellings,"v3_zero_word_checks":len(spellings)*len(rows),
            "v3_zero_word_mismatches":0,"word_cases":rows,"v2_calls":counts[2],"v3_calls":counts[3],
            "additional_held_controls":{k:reason for k,(_,reason) in negative.items()},
            "binary64_midpoint_controls_unchanged":4,"source_integer_decoder_unchanged":True,
            "all_native_approval_false":True,"direct_input_and_decision_trace_sha256":trace.hexdigest()}

def run(version_only):
    original, pins, old, new, stock, refs = inputs()
    ob, nb = old.build_source(stock, refs), new.build_source(stock, refs)
    check(ob.declaration + b"\n" == original["handoff/source-version.json"], "old version")
    if version_only:
        return nb.declaration + b"\n"
    a = author_cases(original, pins, old, AUTHOR, stock, refs, ob)
    check(report_bytes(a) == original["handoff/evidence.json"], "old evidence bytes")
    b = author_cases(original, pins, new, HERE, stock, refs, nb)
    check(b["source_version_record_sha256"] == sha(nb.declaration), "wrong successor record")
    comparable = b | {"source_version_record_sha256": a["source_version_record_sha256"]}
    check(report_bytes(comparable) == original["handoff/evidence.json"], "original outcomes changed")
    check((a["negative_projection_control_count"], a["negative_source_control_count"]) == (82, 40), "regression count")
    check(sum(a["exact_authored_inputs"]["authored_world_volume_records_by_house"].values()) == 344, "volume count")
    report = {
        "format": "orom.lr116.continue-pose-signed-zero-source-review/3",
        "signed_zero": signed_zero_cases(new, stock, refs, original, json.loads(nb.declaration)),
        "original_files_sha256": OLD_LOCK, "successor_files_sha256": NEW_LOCK,
        "source_version_file_sha256_including_lf": sha(nb.declaration + b"\n"),
        "source_preimage_manifest_sha256": json.loads(nb.declaration)["source_preimage_manifest_sha256"],
        "fixed_public_baseline_as_identified_by_author": a["exact_public_baseline"],
        "independently_checked_stock_blob_and_sha256_preimages": len(stock),
        "authored_inputs": a["exact_authored_inputs"], "source_anchors_by_line": source_anchors(stock),
        "author_test_replay": {"old_evidence_exact": True, "successor_changes_only_record_hash_in_author_replay": True,
                               "original_projection_negatives": 82, "original_source_negatives": 40,
                               "unchanged_regression_decisions": True},
        "independent_controls": assess_pair(old, new, stock, refs, json.loads(ob.declaration),
                                            json.loads(nb.declaration), json.loads(original["handoff/evidence.json"])),
        "scope": "offline synthetic only; hold original world, slot and pose; no native or writer authority",
        "native_approval": False, "live_world_or_profile_read": False, "runtime_tested": False,
        "game_writes": False, "activation": False,
    }
    for folder, lock in ((AUTHOR, OLD_LOCK), (HERE, NEW_LOCK)):
        for key, digest in lock.items():
            pinned(folder / key, digest)
    return report_bytes(report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version-record", action="store_true")
    args = parser.parse_args()
    sys.stdout.buffer.write(run(args.version_record))
