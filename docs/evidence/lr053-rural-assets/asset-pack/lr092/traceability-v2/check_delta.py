#!/usr/bin/env python3
"""Pinned, read-only LR-093/094 overlay. No execution of witness or parent code."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
DELTA_SHA = "4c6a26c56fdab66c6af220e1d1b613a06332d710b43643f526d06eb8bf1e1339"
PIN = "eb37c47bfd4ec608883bfa64c764aaedb0c827f0"
LIMITS = dict(runtime_owner="J1", source_only=True, combined_native_candidate="not_verified",
              physical_A35="not_verified", consolidated_test_ready=False, apk_authorized=False,
              ci_authorized=False, release_authorized=False, protected_merge_authorized=False,
              spend_authorized=False)


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def unique(pairs):
    result = {}
    for k, v in pairs:
        need(k not in result, "duplicate field: " + k)
        result[k] = v
    return result


def parse(raw):
    return json.loads(raw.decode("utf-8"), object_pairs_hook=unique,
                      parse_constant=lambda s: need(False, "nonfinite: " + s))


def read(p):
    need(p.is_file() and not p.is_symlink() and p.stat().st_size < 1_000_000,
         "expected regular input under 1 MB: " + p.name)
    return p.read_bytes()


def sha(b):
    return hashlib.sha256(b).hexdigest()


def blob(b):
    return hashlib.sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest()


def bound(b, pin, name):
    need(blob(b) == pin["blob"] and sha(b) == pin["sha256"] and len(b) == pin.get("size", len(b)),
         name + ": byte mismatch")


def locked(b, expected):
    need(sha(b) == expected, "snapshot hash drift")
    return parse(b)


def inputs(base):
    d = locked(read(HERE / "delta.json"), DELTA_SHA)
    p = d["parent"]
    m = locked(read(base / "reconciliation.json"), p["matrix_sha256"])
    prev = locked(read(base / "receipt.json"), p["receipt_sha256"])
    need(prev["snapshot"] == m["ledger"]["commit"] and prev["matrix_sha256"] == p["matrix_sha256"]
         and prev["ledger_blob"] == m["ledger"]["blob"] and prev["requirements"] == len(m["rows"]) == 92
         and prev["classification"] == Counter(r["classification"] for r in m["rows"])
         and prev["consolidated_test_ready"] is prev["apk_authorized"] is False, "parent inconsistency")
    return d, m, prev


def check_ledger(d, m, ledger):
    need(d["ledger"]["commit"] == PIN and d["repository"] == m["repo"], "wrong ledger")
    bound(ledger, d["ledger"], "ledger")
    start = ledger.index(b"### LR-093 ")
    end = ledger.index(b"## New request format")
    bound(ledger[start:end], d["insert"], "owner declarations")
    old = (ledger[:start] + ledger[end:])[:d["parent"]["ledger_size"]]
    bound(old, m["ledger"], "recovered historical ledger")
    lines = ledger.decode().splitlines()
    lo, hi = lines.index("## Requests"), lines.index("## New request format")
    headers = [(i+1, lines[i]) for i in range(lo+1, hi) if lines[i].startswith("### LR-")]
    rows = m["rows"] + d["rows"]
    need([r["id"] for r in rows] == [f"LR-{i:03d}" for i in range(1, 95)] and
         headers == [(r["range"][0], f"### {r['id']} — {r['title']}") for r in rows], "coverage")
    for row in d["rows"]:
        begin, last = row["range"]
        rec = lines[row["evidence"][0]-1]
        need(lines[begin] == "- Status: " + row["declared"] == "- Status: NEW"
             and row["classification"] == "partial" and last == begin+6
             and row["id"] in rec and "JARVIS 2" in rec
             and all(v in rec for v in row["owner_change"].values()), "intake evidence")
    cycle = d["priority_cycle"]
    jobs = cycle["assignments"]
    need((cycle["coordinator"], cycle["workers"], cycle["reserve"]) == (1, 6, 0)
         and cycle["temporarily_supersedes"] == "LR-091" and cycle["reaffirmed_by"] == "LR-094"
         and len(set(jobs)) == len(jobs) == 6 and all(job in lines[cycle["assignment_line"]-1] for job in jobs)
         and "no relaunch" in lines[cycle["continuation_line"]-1], "cycle staffing")
    need(json.dumps(d["boundaries"], sort_keys=True) == json.dumps(LIMITS, sort_keys=True)
         and d["comparison"]["target_sustained_fps"] == 30
         and d["comparison"]["frame_budget_ms"] == 33.3, "scope or benchmark inflation")
    need([r["key"] for r in d["source_changes"]] == ["grocery","general_canopy","visitor","grocery_canopy"]
         and [r["replaces_hold"] for r in d["source_changes"]] == ["grocery","general_canopy","visitor",None],
         "wrong scope of source changes")
    for change in d["source_changes"]:
        need(d["witnesses"][change["key"]]["commit"] in lines[change["line"]-1], "source receipt")
    return rows


def collect(ns, idx):
    if ns.witness_json:
        data = parse(read(ns.witness_json))
        need(type(data) is dict and all(type(v) is str for v in data.values()), "raw witness map")
        return {k: v.encode("utf-8") for k,v in data.items()}
    return {k: read(ns.witness_dir / k) for k in idx}


def verify_witnesses(idx, raw):
    need(set(raw) == set(idx) and len(raw) == 12, "incomplete or mixed witness set")
    for key, content in raw.items():
        bound(content, idx[key], key)
    return {k: v.decode() if k.endswith("_player") else parse(v) for k, v in raw.items()}


def accepted(d, m, data):
    w = d["witnesses"]
    stock = m["witnesses"]
    grocery, visitor = data["grocery"], data["visitor"]
    general, canopy = data["general_canopy"], data["grocery_canopy"]
    need(grocery["stock_commit"] == w["grocery"]["parent"] == stock["shops"]["commit"]
         and set(grocery["lod"]) == {"near","far"}, "grocery ancestry")
    for rec in grocery["lod"].values():
        guards = rec["controls_refused"]
        proofs = rec["proof_7_999mm"]
        need(rec["old"]["panel_jamb_signed_mm"] < 0 < 11.99 < rec["new"]["panel_jamb_signed_mm"]
             and 8.99 < rec["stock_route_extra_90_mm"] < 9.01
             and rec["v2_route_extra_90_mm"] == 69 and rec["v2_route_extra_88_90_mm"] > 30.8
             and len(guards) == 6 and all(v is True for v in guards.values())
             and len(proofs) == 3 and all(p["certified"] is True for p in proofs.values())
             and rec["proof_lateral_10mm"]["certified"] is True, "grocery clearance/controls")
    need(canopy["matched_door_commit"] == w["grocery_canopy"]["parent"] == w["grocery"]["commit"]
         and w["general_canopy"]["parent"] == stock["hinge"]["commit"]
         and data["general_canopy_contract"]["required_door_pair"]["commit"] == stock["hinge"]["commit"]
         and data["general_canopy_contract"]["base_shop"]["commit"] == grocery["stock_commit"],
         "wrong door/canopy parent")
    pair = data["grocery_canopy_contract"]["required_grocery_door_package"]
    need(pair["commit"] == w["grocery"]["commit"] and pair["sha256"] == grocery["artifacts_sha256"]
         and len(pair["sha256"]) == 4, "mixed grocery artifacts")
    for key in ("general_canopy", "grocery_canopy"):
        contract = data[key+"_contract"]
        model = data[key+"_motion"]
        motion = model["input"]
        shape = contract["shape"]
        need(w[key]["commit"] == w[key+"_contract"]["commit"] == w[key+"_motion"]["commit"]
             and data[key]["contract_sha256"] == model["exact_contract_sha256"] == w[key+"_contract"]["sha256"]
             and shape["shape_count"] == 1 and len(set(map(tuple,shape["points_m"]))) == len(shape["points_m"]) == 8
             and contract["integration"]["keep_two_lods_shared"] is True
             and contract["integration"]["no_lod_switch_instantiation"] is True, "shared hull")
        need(motion["source_motion_commit"] == w["canopy_player"]["commit"] == canopy["matched_motion_commit"]
             and motion["source_motion_blobs"]["game/player.gd"] == w["canopy_player"]["blob"], "canopy motion")
    release = general["continuous_release_witness"]
    need(general["native_claim"] is False and 8 < release["first_contact_tick"] < 9
         and release["walk_gap_m"] > .622 and release["leaf_gap_m"] > .220
         and len(general["negative_controls"]) == 10 and set(general["negative_controls"].values()) == {"rejected"},
         "general modeled evidence")
    contacts = canopy["five_contact_witnesses"]
    need(len(contacts) == 5 and 7.047 < contacts[1]["contact_tick_linear"] < 7.049
         and all(c["tick_interval"][0] < c["contact_tick_linear"] < c["tick_interval"][1] for c in contacts)
         and canopy["outward_manifold_triangles_per_lod"] == 12
         and canopy["full_yaw_mesh_and_proxy_vertical_gap_m"] > .090
         and canopy["bidirectional_strip_90cm_canopy_clearance_m"] > .492
         and canopy["off_canopy_control_gap_m"] > .869
         and len(set(canopy["negative_controls"])) == 7, "grocery canopy evidence")
    v2, v1 = data["visitor_contract"], data["visitor_stock"]
    need(v2["provenance"]["stock_commit"] == w["visitor"]["parent"] == stock["office"]["commit"]
         == w["visitor_stock"]["commit"] == w["visitor_player"]["commit"]
         and w["visitor"]["commit"] == w["visitor_contract"]["commit"]
         and visitor["contract_sha256"] == w["visitor_contract"]["sha256"]
         and visitor["input_git_blobs"]["placement.json"] == w["visitor_stock"]["blob"] == stock["office"]["blob"]
         and v2["provenance"]["sha256"]["placement.json"] == w["visitor_stock"]["sha256"],
         "visitor contract")
    policy = v2["visual_lod_policy"]
    need(v2["boxes"][:15] == v1["boxes"] and len(v2["boxes"]) == 18
         and all(v2[k] == v1[k] for k in ("entry", "ramp_top_vertices_xyz", "anchors"))
         and [x["name"] for x in v2["boxes"][15:]] == visitor["both_lod_overhead_names"]
         and visitor["rays_blocked_near_far"] == [0,9] and visitor["lateral_policy_cases_including_defer"] == 7128
         and len(policy["near_if_any_true_or_unknown"]) == 4 and "defer placement" in policy["fallback"]
         and len(visitor["jump_scan_m"]) == 5 and all(hit[2] == 2.5299 for hit in visitor["jump_scan_m"])
         and len(visitor["negative_controls"]) == 11 and set(visitor["negative_controls"].values()) == {"rejected"},
         "visitor closed-far or stock regression")
    need(visitor["input_git_blobs"]["game/player.gd"] == w["visitor_player"]["blob"] != w["canopy_player"]["blob"],
         "historical motion sources collapsed")
    for key in ("visitor_player","canopy_player"):
        src = set(x.strip() for x in data[key].splitlines())
        need({"const GRAVITY := 18.0", "const JUMP_SPEED := 5.7", "var _standing_height := 1.74",
              "capsule.radius = 0.29", "capsule.height = _standing_height"} <= src, "motion constants")
    need("if collision_shape.transform!=capsule_pose:" in data["visitor_player"]
         and "if collision_shape.transform!=capsule_pose:" not in data["canopy_player"], "motion path identity")


def effective(rows, d, m):
    labels = {r["id"]: r["classification"] for r in rows}
    labels["LR-091"] = "superseded"
    need(labels["LR-085"] == "standing" and labels["LR-087"] == labels["LR-092"] == "partial",
         "old row promotion")
    replaced = {s["replaces_hold"] for s in d["source_changes"]} - {None}
    active = [g for g in m["holds"] if g["id"] not in replaced] + d["extra_holds"]
    required = {"catalog", "house_facade", "house_entry_vector", "house_porch", "school_sweep",
                "asset_regression", "combined_source", "ordinary_routes", "residents_fauna",
                "vehicle_dynamics", "save_offline_lan", "performance", "motion_rebase",
                "specific_approval", "a35_retest"}
    need(len(active) == len(required) and {g["id"] for g in active} == required
         and all(g["open"] and set(g["requirements"]) <= labels.keys() for g in active), "dropped hold")
    groups = {}
    for g in active:
        groups.setdefault(g["stage"], []).append(g["id"])
    need("motion_rebase" in groups["native"] and groups["permission"] == ["specific_approval"]
         and groups["device_after_approval"] == ["a35_retest"], "stage confusion")
    return labels, groups


def evaluate(d, m, prev, ledger, raw):
    rows = check_ledger(d, m, ledger)
    data = verify_witnesses(d["witnesses"], raw)
    accepted(d, m, data)
    labels, groups = effective(rows, d, m)
    return dict(**LIMITS, snapshot=PIN, ledger_blob=blob(ledger), delta_sha256=DELTA_SHA,
                parent=d["parent"]["commit"], historical_ledger=prev["snapshot"],
                requirements=len(labels), classification=Counter(labels.values()),
                historical_records_complete=prev["historical_records_complete"],
                offline_asset_packages_complete=prev["offline_asset_packages_complete"],
                scope="dated policy and asset overlay, not a combined candidate",
                priority_cycle={"J2_coordinator":1, "J2_workers_at_intake":6, "reserve":0,
                                "temporarily_superseded":"LR-091", "LR-094":"reaffirms; no relaunch"},
                verified_source_inputs=len(raw), input_bytes=sum(map(len,raw.values())),
                source_acceptances={s["key"]: d["witnesses"][s["key"]]["commit"] for s in d["source_changes"]},
                historical_player_blobs={k: d["witnesses"][k]["blob"] for k in ("canopy_player","visitor_player")},
                can_combine_motion_proofs=False, open_gates=groups), labels


def arguments(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--base", type=Path, default=HERE.parent / "traceability-v1")
    ap.add_argument("--ledger", type=Path, required=True, help="exact LR-094 snapshot")
    grp = ap.add_mutually_exclusive_group(required=True)
    grp.add_argument("--witness-json", type=Path, help="name -> raw UTF-8 text")
    grp.add_argument("--witness-dir", type=Path, help="file per key, raw Git bytes")
    ap.add_argument("--current-ledger", type=Path, help="optional additional freshness check")
    ap.add_argument("--require-ready", action="store_true")
    ap.add_argument("--show-rows", action="store_true")
    return ap.parse_args(argv)


def result(args):
    d, m, prev = inputs(args.base)
    ledger = read(args.ledger)
    raw = collect(args, d["witnesses"])
    receipt, labels = evaluate(d, m, prev, ledger, raw)
    if args.current_ledger is not None and read(args.current_ledger) != ledger:
        return 3, {"stale":True, "supplied_snapshot":PIN, "consolidated_test_ready":False}
    if args.show_rows:
        receipt["effective_classification"] = labels
    return (2 if args.require_ready else 0), receipt


def main():
    args = arguments()
    try:
        status, output = result(args)
        print(json.dumps(output, sort_keys=True, indent=2))
        return status
    except (OSError, ValueError, TypeError, KeyError, IndexError, RecursionError) as err:
        print("invalid LR-094 overlay:", err, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
