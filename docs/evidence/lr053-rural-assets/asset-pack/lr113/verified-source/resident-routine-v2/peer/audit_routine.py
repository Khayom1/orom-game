#!/usr/bin/env python3
"""Offline, immutable audit of the source-only archived v2 projection. Python 3.10+."""
import argparse
import ast
import copy
import hashlib
import itertools
import json
import math
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile


HERE = Path(__file__).absolute().parent
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER = "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_BLOB = "7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
GD = "game/lr106_routine_readonly/recommendation.gd"
LOCK = "handoff/source-lock.json"
SNAP = "handoff/source-snapshot.json"
REPLAY = "handoff/replay.json"
FROZEN = {
    "README.md": "7c79a0d6663d162a1966bba82920094dc7dd98d4cd3785441ede1bbdcad12789",
    GD: "e059c812a2c89b1a356f75ec6c74d74178ffd3e46f60051af923cc50540b4182",
    REPLAY: "6575bec0d3643ca101953f7fd92c3a03fcc040a822aee145d73a3555331fca73",
    LOCK: "3415457038a965e16121a379963d6c13b258f45acee0315d50333dca898de19d",
    SNAP: "01a4997ee639b08f62d296ec940905158df2ea5e842acfae886dc50ea46b67c9",
    "recommend_routine.py": "48d825b52ee28bba5c8a295b5795d0836c94c873f4b70d53a1c9b996cb29ae9b",
    "routine_source.py": "a566458d391858d3ef481b4f067c4e3b83287b547ef29aa6ef0da283d78c7ae6",
    "verify_routine_v2.py": "12e35dd1d0b2c2da9c0b7a473073b2c7adfd5c09349c7a111aad0b89c0db8149",
}
PEERS = {
    "strict_probe.py": "5369d073a7b418804d8c0291398d1cf8c3f5798cf8cc3d5b4443d3b571ab1399",
    "geometry_peer.py": "6a221fe96b6ea373eb3a904023664460f4bf1f29c85bff4f317e2f705ed2cc8e",
}
MODEL = {"git_blob": "9f16417b2f5b7bc8f5ccf0753ad824c9bf1b2d83",
         "sha256": "6e1f9fda918e070a8d2e5a662310bc82b5979238ae70bbe7b2c827e1cfa48dc2"}
ADULTS = ("bog_rustam", "bog_mavluda")
STUDY = ("bog_family_01_n01", "bog_family_01_n02")
WORDS = (None, "NO_ROUTINE_OVERRIDE_STOCK_PRIORITY_PRESERVED", "ADULT_STOCK_WORK_WINDOW_SOURCE_ONLY",
         "RETURN_TO_EXISTING_OWN_HOME_SOURCE_ONLY", "WEATHER_HOME_IF_ACTUAL_PATH_AND_OWN_SEAT_AVAILABLE_SOURCE_ONLY",
         "HOLD_NO_MATCHING_STOCK_BODY_OWN_BED_OR_SCHOOL")
HOLD = "HOLD_UNOBSERVED_STOCK_ROUTE_PHYSICS"


def need(ok, note):
    if not ok:
        raise ValueError(note)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_oid(kind, data):
    return hashlib.sha1((kind+" "+str(len(data))+"\0").encode()+data).hexdigest()


def dump(obj):
    return (json.dumps(obj, ensure_ascii=False, allow_nan=False, sort_keys=True, separators=(",", ":"))+"\n").encode()


def read(path, expected):
    need(path.is_absolute() and ".." not in path.parts and all(not p.is_symlink() for p in (path, *path.parents)), "linked path")
    before = path.stat()
    need(stat.S_ISREG(before.st_mode) and 0 < before.st_size <= 2500000, "not a plain bounded file")
    data = path.read_bytes()
    need(sha(data) == expected and (path.stat().st_ino, path.stat().st_size, path.stat().st_ctime_ns) == (before.st_ino, before.st_size, before.st_ctime_ns), "wrong file bytes: "+path.name)
    return data


def inspect_freeze(root):
    need({str(path.relative_to(root)) for path in root.rglob("*") if not path.is_dir()} == set(FROZEN), "v2 inventory drift")
    data = {k: read(root / k, digest) for k, digest in FROZEN.items()}
    need(sum(map(len, data.values())) == 94182, "v2 total size")
    for key, digest in PEERS.items():
        read(HERE / key, digest)
    return data


def stock_and_related(lock, shared, db):
    need(lock["stock_commit"] == STOCK and lock["stock_tree"] == TREE and
         lock["outbound_policy"] == {"path": GD, "sha256": FROZEN[GD]}, "wrong source lock")
    need(not db.is_symlink() and db.is_dir() and (db/"objects"/"info").is_dir(), "bare objects required")
    for name in ("alternates", "http-alternates"):
        marker = db / "objects" / "info" / name
        need(not marker.exists() and not marker.is_symlink(), "alternates refused")
    env = {"PATH": "/usr/bin:/bin", "LANG": "C", "GIT_NO_REPLACE_OBJECTS": "1",
           "GIT_OPTIONAL_LOCKS": "0", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
           "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0"}

    def git(kind, key):
        result = subprocess.run(["/usr/bin/git", "-c", "protocol.allow=never", "--git-dir="+str(db),
                                 "cat-file", kind, key], env=env, capture_output=True, timeout=10, check=True)
        return result.stdout

    commit = git("commit", STOCK)
    need(git_oid("commit", commit) == STOCK and commit.splitlines()[0] == b"tree "+TREE.encode() and
         git_oid("tree", git("tree", TREE)) == TREE, "incorrect commit/tree")
    stock = {}
    for key, pin in (lock["stock"] | {"game/model.gd": MODEL}).items():
        body = git("blob", STOCK+":"+key)
        need(len(body) == pin.get("bytes", len(body)) and sha(body) == pin["sha256"] and
             git_oid("blob", body) == pin["git_blob"], "unpinned stock: "+key)
        stock[Path(key).stem] = body.decode()
    raw = {}
    for name, pin in lock["related_source_inputs"].items():
        file = read(shared / pin["path"], pin["sha256"])
        need(len(file) == pin["bytes"] and ("git_blob" not in pin or git_oid("blob", file) == pin["git_blob"]), "wrong cross-cut: "+name)
        raw[name] = file
    r = lock["related_source_inputs"]["roster"]
    need(r["public_commit"] == ROSTER and r["git_blob"] == ROSTER_BLOB and
         r["sha256"] == "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298", "unbound roster")
    need(len(raw) == 11 and len(stock) == 18, "incomplete stock/cross-cut")
    return stock, raw


def source_roles(stock, raw, snap, guard, geo):
    roster = json.loads(raw["roster"])
    family, = (row for row in roster["households"] if row["id"] == "bog_family_01")
    members = {row["id"]: row for row in family["members"]}
    need(len(members) == len(family["members"]) == 4 and set(members) == set(ADULTS + STUDY) and
         family["home_binding"] == {"state": "existing_home", "home_id": "bog_home_01"} and
         family["site_id"] == "bogiston", "household mismatch")
    life = stock["rural_life"]
    geo.anchors(life, 'str(home.beds[i%2].id)', 'var profile: Dictionary=Profiles.PEOPLE[i]',
                '("_staff" if value.job in ["baker","mechanic"] else "_assistant")',
                '["sofa_a","sofa_b"] if int(profile_by_id[value.id].model)%2==0 else ["sofa_b","sofa_a"]',
                'if _goal_available(value,goal,simulation):return goal.duplicate()',
                'value.activity=="work" and bool(value.arrived) and value.goal==goal_id and value.position.distance_to(anchors[id].goals[goal_id].at)<.65',
                '"open":scheduled_open(id) and staffed', 'return rain>.08 or wind>.73 or fog>.55', 'const TRIP_ACTOR:="bog_aziz"')
    states = json.loads(geo.match(life, r"const ACTIVITIES: Array=(\[[^\n]+\])")[1])
    need(tuple(states) == guard.STATES, "stock activity set changed")
    hours = geo.match(life, r'return hour>=([\d.]+) and hour<([\d.]+) if sites\[id\].service=="bakery"')
    shop = [int(float(a)*60) for a in hours.groups()]
    need(shop == [390, 990], "wrong service hours")
    subjects = [json.loads(re.sub(r'(:)\.(\d)', r'\g<1>0.\2', line.strip().rstrip(",")))
                for line in stock["rural_profiles"].splitlines() if line.lstrip().startswith('{"id":')]
    need(len(subjects) == 12 and [v["id"] for v in subjects if v["home"] == "bog_home_01"] == list(ADULTS), "wrong stock pair")
    roles = {}
    for i, row in enumerate(subjects):
        key = row["id"]
        if key not in ADULTS:
            continue
        actor = members[key]
        need(actor["legacy_profile"] == row and row["family"] == family["id"] and row["site"] == "bogiston" and
             actor["age_years"] >= 18 and actor["life_stage"] == "adult", "unmatched stock adult")
        schedule = roster["routine_templates"][actor["routine"]]
        (work, after), = [(p, q) for p, q in itertools.pairwise(schedule) if p[1:] == ["work", "workplace"]]
        lo, hi = max(shop[0], work[0]), min(shop[1], after[0])
        roles[key] = {"actor_id": key, "name_tg": row["name"], "site": row["site"], "stock_home": row["home"],
                      "stock_job": row["job"], "stock_bed": row["home"]+"_bed_"+str(i%2+1),
                      "stock_work_anchor": row["site"]+{"baker": "_staff", "shopkeeper": "_assistant"}[row["job"]],
                      "stock_indoor_sofa": row["home"]+("_sofa_a" if row["model"]%2 == 0 else "_sofa_b"),
                      "half_open_shift_minutes": [lo, hi], "stock_person_exists_in_source": True}
    need(roles == snap["covered_roles"] and set(roles) == set(ADULTS), "role evidence mismatch")
    need(snap["held_minor_states"] == {k: WORDS[5] for k in STUDY}, "study hold mismatch")
    for name in STUDY:
        need(members[name]["age_years"] < 18 and members[name]["day_role"] == "study" and
             "legacy_profile" not in members[name] and all(name not in stock[k] for k in ("rural_profiles", "rural_anchors")),
             "study ID must stay outside this profile and path cut")
    excluded = [v["id"] for h in roster["households"] for v in h["members"] if v["id"] not in members]
    need(len(excluded) == len(set(excluded)) == 155, "unexpected unrelated IDs")
    return roles, states, excluded


def pure(gd):
    """Reject structural changes before invoking the archived allowlisted interpreter."""
    signatures = {
        "adult_slot": "id: String", "study_held": "id: String", "duty": "slot: int, minute: int",
        "code": "id: String, minute: int, ordinary: String, was_working: bool, rain: float, wind: float, fog: float",
    }
    seen, calls, constants = {}, set(), set()
    parent = 0
    func = None
    for line in gd.splitlines():
        t = line.strip()
        if not t or t.startswith("#"):
            continue
        if line == "extends RefCounted":
            parent += 1
            continue
        const = re.fullmatch(r"const ([A-Z_]+) := [0-5]", line)
        if const:
            constants.add(const[1])
            continue
        header = re.fullmatch(r"static func (\w+)\(([^()]*)\) -> (bool|int):", line)
        if header:
            func = header[1]
            need(func in signatures and func not in seen and signatures[func] == header[2], "non-scalar method")
            seen[func] = header[2]
            continue
        need(func is not None and line.startswith("\t") and (t.startswith("return ") or (t.startswith("if ") and t.endswith(":"))),
             "mutable statement or hook")
        expr = ast.parse(t[7:] if t.startswith("return ") else t[3:-1], mode="eval")
        allowed_names = set(constants) | {x.split(":")[0] for x in signatures[func].split(", ")} | {"adult_slot", "study_held", "duty"}
        for n in ast.walk(expr):
            need(type(n) in (ast.Expression, ast.Compare, ast.Load, ast.Name, ast.Constant, ast.List, ast.BoolOp,
                             ast.UnaryOp, ast.USub, ast.Not, ast.And, ast.Or, ast.Call, ast.In, ast.Eq, ast.Gt, ast.GtE,
                             ast.Lt, ast.LtE), "not an inert expression")
            if type(n) is ast.Name:
                need(n.id in allowed_names, "non-local name")
            if type(n) is ast.Call:
                need(func == "code" and type(n.func) is ast.Name and n.func.id in {"adult_slot", "study_held", "duty"}
                     and not n.keywords, "forbidden callback")
                calls.add(n.func.id)
    need(parent == 1 and seen == signatures and calls == set(signatures)-{"code"} and len(constants) == 6, "incorrect scalar surface")


def refuses(fn, *args):
    try:
        fn(*args)
    except (ValueError, SyntaxError, KeyError, TypeError, IndexError):
        return True
    return False


def inert_guards(gd, stock, cross, snap, geo, roles):
    pure(gd)
    geo.anchors(stock["village_residents"], "func _notification(what: int)", "and save_enabled and not _replica: save_memory()",
                "if path.is_empty() and resident.global_position.distance_to(at)>0.08: return false", "resident.route=path")
    geo.anchors(stock["rural_residents"], 'extends "res://game/village_residents.gd"', "super._begin_plan(", "manager.sync_person(resident)")
    geo.anchors(stock["settlement"], "_height = terrain_height", "return float(_height.call(x,z))")
    geo.anchors(stock["world_save"], "func save_now()", 'user://OROM-world-v2.save')
    old = json.loads(cross["peer_hold"])
    prior = old["legacy_to_derivative_actual_branch_counterexamples"]
    need(prior["late_revoke_and_actor_now_near"]["stock_plan_and_existing_reservation_mutated"] is True and
         prior["reentrant_cache_read_then_revoked_actor_now_near"]["candidate_returned_success"] is True and
         old["writer_off_preconditions_and_multilevel_notification"]["candidate_omitting_super_does_not_suppress_base"] is True and
         old["ready_to_mount_or_ship"] is False and old["stock_engine_started"] is False and
         old["exact_reviewed_author_sha256"]["game/lr106_routine/routine_near.gd"] == sha(cross["held_v1_source"]),
         "incorrect prior hold")
    need(snap["authority"] == {"grant": False, "may_activate": False, "may_staff": False, "may_edit_stock_or_save": False,
                               "native_executed": False} and snap["physical_world_or_current_ground"] == HOLD and
         snap["historical_v1_counterexample"]["v2_inherits_or_dispatches_stock"] is False, "wrong authority")
    variants = {
        "stock_parent": gd.replace("extends RefCounted", 'extends "res://game/village_residents.gd"'),
        "inherited_receiver": gd.replace("return WORK_PROPOSAL", "return super._begin_plan(actor, activity, goal)"),
        "mutable_state": gd + "\nstatic var plan_valid := true\n",
        "notification": gd + "\nfunc _notification(what: int) -> void:\n\tsave_memory()\n",
        "height_callback": gd.replace("return WORK_PROPOSAL", "return terrain_height.call(x,z)"),
        "actor_mutation": gd.replace("return WORK_PROPOSAL", "actor.daily_activity = ordinary"),
        "save": gd.replace("return WORK_PROPOSAL", "return save_now()"),
        "deferred": gd.replace("return WORK_PROPOSAL", "return listener.call_deferred()"),
        "recursive_reentry": gd.replace("return WORK_PROPOSAL", "return code(id,minute,ordinary,was_working,rain,wind,fog)"),
    }
    need(all(g != gd and refuses(pure, g) for g in variants.values()), "accepted active variant")
    changes = {"wrong_bed": ("source_graph_node_ids", lambda a: ["bog_home_01_bed_2", *a[1:]]),
               "gate_skip": ("source_graph_node_ids", lambda a: [n for n in a if n != "bogiston_gate"]),
               "turn_reorder": ("source_graph_node_ids", lambda a: [*a[:3], a[4], a[3], *a[5:]]),
               "blank_route": ("source_graph_node_ids", lambda a: []),
               "displaced_anchor": ("source_graph_xyz_m", lambda a: [[a[0][0]+.01, *a[0][1:]], *a[1:]]),
               "shortened_witness": ("source_length_m", lambda a: a-.1),
               "phantom_staff": ("staffed_arrival_observed", lambda a: True),
               "ground_grant": ("actual_heightmap_currently_observed", lambda a: True),
               "clearance_grant": ("actual_runtime_clearance", lambda a: True),
               "missing_cut": ("named_crosscut_margins_m", lambda a: {k:v for k,v in a.items() if k != "p023_PAD"})}
    for label, (field, update) in changes.items():
        fake = copy.deepcopy(snap)
        row = fake["authored_graph_witnesses"]["bog_rustam_bed_to_work"]
        row[field] = update(row[field])
        need(refuses(geo.verify, stock, cross, fake, roles), "accepted route variant: "+label)
    return {"inert_source_mutations_rejected_by_peer": sorted(variants), "route_mutations_rejected_by_peer": sorted(changes),
            "prior_v1_failures": "pinned historical evidence, not rerun or revived"}


def expected(ident, minute, ordinary, previous, storm, roles):
    if ident in STUDY:
        return 5
    start, stop = roles[ident]["half_open_shift_minutes"]
    if storm:
        return 4 if ordinary == "shelter" else 1
    if ordinary == "work":
        return 2 if start <= minute < stop else 3
    if previous and ordinary in {"phone", "tea", "walk", "family_time"} and not start <= minute < stop:
        return 3
    return 1


def packet(guard, **kw):
    return guard.PINS | {"actor_id": ADULTS[0], "minute": 700, "was_working": False,
                         "ordinary_stock_priority": "work", "rain": 0, "wind": 0, "fog": 0} | kw


def check_response(row, result, disposition, roles, guard):
    ident = row["actor_id"]
    base = {"schema": "orom.lr106.inert-recommendation/2", "owner_cut": guard.PINS["owner_cut"],
            "source_snapshot_sha256": FROZEN[SNAP], "fictional_source_id": ident, "ground": HOLD,
            "advice_only": True, "may_mount": False, "may_mutate_plan_or_save": False, "may_open_shop": False,
            "may_instantiate_resident_or_school": False, "route_witness_ids": [], "recommendation": WORDS[disposition]}
    if ident in ADULTS:
        role = roles[ident]
        base.update(stock_home_id=role["stock_home"], own_existing_source_bed_id=role["stock_bed"])
        if disposition == 2:
            base.update(candidate_stock_anchor=role["stock_work_anchor"], route_witness_ids=[ident+"_bed_to_work"])
        elif disposition in (3, 4):
            base.update(candidate_stock_anchor=role["stock_indoor_sofa"],
                        route_witness_ids=[ident+"_work_to_weather_sofa", ident+"_work_to_bed"])
            if disposition == 4:
                base["weather_fallback_own_bed_only"] = role["stock_bed"]
    need(dump(base) == dump(result), "output is not an exact inert response")


def matrix(roles, states, outsiders, snap, gd, guard, q):
    fn = q.policy(gd)
    code = fn["code"]
    cuts = (.08, .73, .55)
    cases = [tuple(math.nextafter(c, math.inf) if mask & 1 << j else c for j, c in enumerate(cuts)) for mask in range(8)]
    tally = [0] * 6
    outputs = 0
    window_counts = {}
    for ident in ADULTS + STUDY:
        work_minutes = []
        changes = roles.get(ident, {}).get("half_open_shift_minutes", [0, 1440])
        edges = {max(0, min(1439, t+delta)) for t in changes for delta in (-1, 0, 1)}
        for minute in range(1440):
            for state, earlier, (mask, obs) in itertools.product(states, (False, True), enumerate(cases)):
                want = expected(ident, minute, state, earlier, mask != 0, roles)
                got = code(ident, minute, state, earlier, *obs)
                need(type(got) is int and got == want, "scalar matrix mismatch")
                tally[got] += 1
                if got == 2 and not earlier:
                    work_minutes.append(minute)
                if minute in edges and mask in (0, 7):
                    probe = packet(guard, actor_id=ident, minute=minute, ordinary_stock_priority=state, was_working=earlier,
                                   rain=obs[0], wind=obs[1], fog=obs[2])
                    verified = guard.check_packet(dump(probe))
                    check_response(verified, q.evaluate(verified, snap, fn), want, roles, guard)
                    outputs += 1
        expected_minutes = list(range(*changes)) if ident in ADULTS else []
        need(work_minutes == expected_minutes, "shift coverage mismatch")
        window_counts[ident] = len(work_minutes)
    need(sum(tally) == 1290240, "incomplete scalar matrix")
    for key in outsiders:
        foreign = packet(guard, actor_id=key)
        need(code(key, 700, "work", False, 0., 0., 0.) == 0 and refuses(q.evaluate, foreign, snap, fn)
             and refuses(guard.check_packet, dump(foreign)), "unrelated identity entered")
    nonfinite = 0
    for bad in (-math.inf, math.inf, math.nan, -5e-324, math.nextafter(1., math.inf)):
        for i in range(3):
            weather = list(cuts)
            weather[i] = bad
            for ident in ADULTS + STUDY:
                need(code(ident, 700, "shelter", False, *weather) == 0, "invalid scalar admitted")
                nonfinite += 1
    return {"whole_day_scalar_cases": sum(tally), "outcome_counts_by_scalar_code_0_to_5": tally,
            "coordinates": "4 IDs x 1440 minutes x 14 stock activities x 2 prior states x 8 independent exact-threshold/next-higher weather masks",
            "actual_envelopes_compared_at_boundary_samples": outputs,
            "work_request_minutes_dry_work_case_only": window_counts,
            "other_roster_ids_refused_one_probe_each": len(outsiders), "invalid_float_controls": nonfinite,
            "interpreter": "Pinned author scalar interpreter; independent peer oracle and exact response keys, not GDScript runtime."}


def reviews_cli(root, shared, db, data, lock, cross, roles, guard, work):
    flags = "-IOB" if sys.flags.optimize else "-IB"
    v2 = [sys.executable, flags, str(root/"recommend_routine.py"), "--stock-git", str(db), "--shared"]
    strict = [sys.executable, flags, str(HERE/"strict_probe.py")]
    file = work/"fictional.json"

    def invoke(cmd, rc, payload=None):
        p = subprocess.run(cmd, input=payload, capture_output=True, timeout=25, cwd=work)
        need(p.returncode == rc and ((not p.stdout and p.stderr) if rc == 2 else (p.stdout and not p.stderr)),
             "CLI disposition mismatch: expected "+str(rc)+", got "+str(p.returncode))
        return p

    def archival(raw, rc):
        file.write_bytes(raw)
        return invoke([*v2, str(shared), "recommend", str(file)], rc)

    def supplemental(raw, rc):
        r = invoke(strict, rc, raw)
        if rc == 3:
            need(json.loads(r.stdout) == {"status": "HOLD_SCALARS_ONLY", "advice_only": True,
                                          "may_mount": False, "may_write": False}, "preflight authority drift")

    need(invoke([*v2, str(shared), "source-readback"], 0).stdout == data[SNAP], "readback mismatch")
    good = []
    for ident in ADULTS:
        lo, hi = roles[ident]["half_open_shift_minutes"]
        for minute in (lo-1, lo, hi-1, hi):
            good.append(packet(guard, actor_id=ident, minute=minute))
        good.extend([packet(guard, actor_id=ident, ordinary_stock_priority="shelter", rain=.08, wind=.73, fog=.55),
                     packet(guard, actor_id=ident, ordinary_stock_priority="shelter", rain=.08, wind=.73, fog=.5500000000000002),
                     packet(guard, actor_id=ident, ordinary_stock_priority="conversation", rain=1)])
    good.extend(packet(guard, actor_id=k, ordinary_stock_priority="shelter", rain=1) for k in STUDY)
    for row in good:
        storm = any(row[k] > float(bound) for k, bound in guard.WEATHER.items())
        want = expected(row["actor_id"], row["minute"], row["ordinary_stock_priority"], row["was_working"], storm, roles)
        body = dump(row)
        supplemental(body, 3)
        check_response(row, json.loads(archival(body, 3).stdout), want, roles, guard)

    bad = {}
    for key in guard.PINS:
        bad["stale_"+key] = dump(packet(guard, **{key: "0"*len(guard.PINS[key])}))
    for key in sorted(guard.KEYS):
        p = packet(guard)
        del p[key]
        bad["omit_"+key] = dump(p)
    for key in ("may_mount", "may_open_shop", "grant", "save_writer", "callback", "legacy_route", "route_witness_ids",
                "offline_continue", "seat", "actual_arrival", "school", "world_anchor", "stock_commit_override", "native_ground"):
        bad["extra_"+key] = dump(packet(guard, **{key: True}))
    bad.update({label: dump(packet(guard, **override)) for label, override in {
        "minor_alias": {"actor_id": "bog_family_01_n01 "}, "other_actor": {"actor_id": "bog_aziz"},
        "negative_minute": {"minute": -1}, "after_midnight": {"minute": 1440}, "float_minute": {"minute": 700.0},
        "bool_minute": {"minute": True}, "numeric_previous": {"was_working": 1}, "bool_weather": {"rain": False},
        "invented_activity": {"ordinary_stock_priority": "staffed"}, "array_activity": {"ordinary_stock_priority": ["work"]},
        "above_range": {"wind": 1.01}, "below_range": {"fog": -.01}, "object_id": {"actor_id": {"id": ADULTS[0]}},
    }.items()})
    seed = dump(packet(guard))
    bad.update({"broken_utf8": b"\xff", "empty": b"", "over_size": seed+b" "*16384, "nested": b"["*1000+b"]"*1000,
                "duplicate_rain": seed.replace(b'"rain":0', b'"rain":0,"ra\\u0069n":1'),
                "infinity": seed.replace(b'"wind":0', b'"wind":Infinity'), "overflow": seed.replace(b'"fog":0', b'"fog":1e999'),
                "nan": seed.replace(b'"rain":0', b'"rain":NaN'), "extra_document": seed+b"{}"})
    for name, body in sorted(bad.items()):
        p = archival(body, 2)
        need(b"INERT_ROUTINE_HOLD_INVALID" in p.stderr, "archival invalid not held: "+name)
        supplemental(body, 2)
    # A link to a valid packet is refused by the archive, independently of packet shape.
    file.write_bytes(seed)
    symlink = work/"linked.json"
    symlink.symlink_to(file.name)
    invoke([*v2, str(shared), "recommend", str(symlink)], 2)

    # Actual JSON tokens, not already rounded Python float inputs.
    rounding = []
    for key, token, outcome in (("rain", "1.00000000000000001", 4), ("wind", "-1e-999", 1),
                                ("rain", "0.080000000000000001", 1), ("wind", "0.730000000000000001", 1),
                                ("fog", "0.550000000000000001", 1), ("fog", "1e-999", 1)):
        row = packet(guard, ordinary_stock_priority="shelter", **{key: "TOKEN"})
        raw = dump(row).replace(b'"TOKEN"', token.encode())
        result = json.loads(archival(raw, 3).stdout)
        check_response(row, result, outcome, roles, guard)
        supplemental(raw, 2)
        rounding.append({"field": key, "raw_token": token, "v2_parsed_scalar": json.loads(raw)[key],
                         "v2_exit": 3, "v2_advice": WORDS[outcome], "v2_grant": False, "peer_strict_exit": 2})
    # The author regenerates its snapshot from exact inputs, not a caller-supplied route.
    # Perturb one byte of each private test COPY. No project files are edited.
    staged = work/"test-input-copies"
    files = {}
    for key, desc in lock["related_source_inputs"].items():
        path = staged/desc["path"]
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(cross[key])
        files[key] = path
    staged_cmd = [*v2, str(staged), "source-readback"]
    need(invoke(staged_cmd, 0).stdout == data[SNAP], "staged source mismatch")
    for key, path in files.items():
        payload = cross[key]
        path.write_bytes(bytes([payload[0] ^ 1])+payload[1:])
        need(("changed exact cross-cut "+key).encode() in invoke(staged_cmd, 2).stderr, "cross-cut drift not identified")
        path.write_bytes(payload)
    need(invoke(staged_cmd, 0).stdout == data[SNAP], "post-test copied-source mismatch")
    return {"actual_author_source_readback": "exit 0; same bytes pre/post; no mount",
            "actual_valid_cli_pairs_held_exit_3": len(good),
            "actual_invalid_cli_pairs_exit_2_no_stdout": sorted(bad),
            "archive_refused_symlink_to_otherwise_valid_probe": True,
            "actual_altered_crosscut_copies_refused_by_archive": sorted(files),
            "decimal_edge_cases_actual_cli": rounding,
            "status": "HOLD. Archived v2 validates decoded floats, not original decimal magnitude or threshold side. Separate strict peer preflight rejects these six ambiguous forms; not installed in v2."}


def main():
    opt = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    opt.add_argument("--shared", type=Path, required=True)
    opt.add_argument("--stock-git", type=Path, required=True)
    opt.add_argument("--scratch", type=Path, default=HERE, help="existing dedicated scratch directory for ephemeral synthetic copies")
    opt.add_argument("--read-only-subset", action="store_true", help="omit CLI checks needing temporary synthetic files")
    args = opt.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode, "use python3 -IB or -IOB")
    shared, db = args.shared.absolute(), args.stock_git.absolute()
    root = shared/"orom-lr106-resident-routine-v2"
    data = inspect_freeze(root)
    gd, snap, lock, replay = data[GD].decode(), json.loads(data[SNAP]), json.loads(data[LOCK]), json.loads(data[REPLAY])
    stock, cross = stock_and_related(lock, shared, db)
    sys.path.insert(0, str(HERE))
    import strict_probe as guard
    import geometry_peer as geo
    sys.path.insert(0, str(root))
    import recommend_routine as q
    need(guard.PINS["source_snapshot_sha256"] == FROZEN[SNAP] and guard.PINS["stock_commit"] == STOCK and
         guard.PINS["owner_cut"] == lock["owner_cut"] == snap["owner_cut"] and snap["stock_commit"] == STOCK and
         snap["stock_tree"] == TREE and snap["pinned_input_manifest_sha256"] == FROZEN[LOCK], "mismatched archives")
    roles, states, outsiders = source_roles(stock, cross, snap, guard, geo)
    artifact = {"schema": "orom.lr116.resident-routine-v2-peer/1",
                "status": "HOLD_SOURCE_ONLY_DECIMAL_EDGE_FOUND",
                "pinned_v2_sha256": FROZEN, "peer_dependencies_sha256": PEERS,
                "extra_stock_model_pin": MODEL, "stock_source_files_including_model": len(stock),
                "stock_commit": STOCK, "stock_tree": TREE, "roster_commit": ROSTER, "roster_blob": ROSTER_BLOB,
                "roster_path": "assets/population/roster.v1.json", "roster_sha256": sha(cross["roster"]),
                "historical_input_cut_not_current_authority": lock["owner_cut"],
                "archived_author_replay_not_peer_counts": {"cases": replay["policy_matrix_total"], "controls": replay["named_controls"]},
                "roles": roles, "stock_bakery_hours_minutes": [390, 990],
                "guards": inert_guards(gd, stock, cross, snap, geo, roles),
                "geometry": geo.verify(stock, cross, snap, roles),
                "independent_oracle": matrix(roles, states, outsiders, snap, gd, guard, q),
                "authority": {"can_mount": False, "can_staff": False, "can_write_save_or_actor": False,
                              "can_assign_or_relocate": False, "native_or_engine_executed": False,
                              "real_or_legacy_save_accessed": False, "physical_school_or_child_simulation": False,
                              "whole_roster_implemented_or_verified": False, "can_publish_or_package": False}}
    if not args.read_only_subset:
        parent = args.scratch.absolute()
        need(not parent.is_symlink() and parent.is_dir() and parent not in (root, db) and
             root not in parent.parents and db not in parent.parents, "provide a separate scratch folder")
        with tempfile.TemporaryDirectory(prefix="peer-synthetic-", dir=parent) as td:
            artifact["actual_cli"] = reviews_cli(root, shared, db, data, lock, cross, roles, guard, Path(td))
    else:
        artifact["actual_cli"] = None
    need(data == inspect_freeze(root) and (stock, cross) == stock_and_related(lock, shared, db), "source drift after tests")
    sys.stdout.buffer.write(dump(artifact))


if __name__ == "__main__":
    main()
