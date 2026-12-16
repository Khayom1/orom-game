#!/usr/bin/env python3
"""Deterministic hostile edits in memory; inputs and repositories stay read-only."""
from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
from io import StringIO
import json
from pathlib import Path
import runpy
import sys
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
v = SimpleNamespace(**runpy.run_path(str(HERE / "check_delta.py")))
refusals = []


def demand(ok, name):
    if not ok:
        raise SystemExit("FAILED: " + name)


def refuse(name, fn, *args):
    try:
        fn(*args)
    except ValueError:
        refusals.append(name)
        return
    raise SystemExit("ACCEPTED INVALID INPUT: " + name)


def replace(tree, path, value):
    out = deepcopy(tree)
    target = out
    for field in path[:-1]:
        target = target[field]
    target[path[-1]] = value
    return out


def main():
    ns = v.arguments()
    d, m, prev = v.inputs(ns.base)
    b = v.read(ns.ledger)
    w = d["witnesses"]
    raw = v.collect(ns, w)
    evidence = v.verify_witnesses(w, raw)
    receipt, labels = v.evaluate(d, m, prev, b, raw)
    expected = v.read(HERE / "receipt.json")
    demand((json.dumps(receipt, sort_keys=True, indent=2)+"\n").encode() == expected, "receipt drift")
    demand(sum(receipt["classification"].values()) == len(labels) == 94, "coverage")
    demand(labels["LR-091"] == "superseded" and m["rows"][90]["classification"] == "standing",
           "no destructive change to historical staffing")
    demand(labels["LR-093"] == labels["LR-094"] == labels["LR-092"] == "partial", "no promotion")
    demand(len(receipt["source_acceptances"]) == 4 and not receipt["can_combine_motion_proofs"],
           "distinct motion and source scopes")
    refuse("duplicate key", v.parse, b'{"ok":true,"ok":false}')
    refuse("nonfinite", v.parse, b'{"p":NaN}')
    for pin, path in [(v.DELTA_SHA, HERE/"delta.json"), (d["parent"]["matrix_sha256"], ns.base/"reconciliation.json"),
                      (d["parent"]["receipt_sha256"], ns.base/"receipt.json")]:
        refuse("altered " + path.name, v.locked, v.read(path)+b" ", pin)
    for label, variant in [
        ("appended", b + b"\n"), ("newline", b.replace(b"\n", b"\r\n")),
        ("duplicate", b.replace(b"### LR-094", b"### LR-093")),
        ("historical edit", b.replace(b"LR-085", b"LR-086", 1)),
        ("false owner approval", b.replace(b"until specific owner approval", b"approved now")),
        ("truncated", b[:b.index(b"### LR-094")]),
    ]:
        demand(variant != b, "mutation: " + label)
        refuse(label, v.check_ledger, d, m, variant)
    for key in w:
        refuse("missing " + key, v.verify_witnesses, w, {k:x for k,x in raw.items() if k != key})
        refuse("changed " + key, v.verify_witnesses, w, {**raw, key:raw[key]+b" "})
    refuse("extra", v.verify_witnesses, w, {**raw, "candidate":b"passed"})
    for key, original in v.LIMITS.items():
        mutated = not original if isinstance(original, bool) else "verified"
        refuse("boundary " + key, v.check_ledger, replace(d, ["boundaries",key], mutated), m, b)
    for key, val in [("workers",12), ("workers",5), ("coordinator",0), ("reserve",1),
                     ("assignments",["catalog"]*6), ("reaffirmed_by","LR-092")]:
        refuse("staff " + key, v.check_ledger, replace(d, ["priority_cycle",key], val), m, b)
    for i in (0,1):
        refuse("promoted request " + str(i), v.check_ledger,
               replace(d, ["rows",i,"classification"], "complete"), m, b)
    for i, hold in enumerate(d["extra_holds"]):
        corrupt = deepcopy(d)
        del corrupt["extra_holds"][i]
        refuse("missing " + hold["id"], v.effective, m["rows"]+d["rows"], corrupt, m)
    for key in ("grocery","general_canopy","visitor","grocery_canopy"):
        refuse("wrong parent " + key, v.accepted, replace(d, ["witnesses",key,"parent"], "0"*40), m, evidence)
    edits = [
        (["grocery","lod","far","new","panel_jamb_signed_mm"], -3),
        (["grocery","lod","near","v2_route_extra_90_mm"], 9),
        (["grocery","lod","near","proof_lateral_10mm","certified"], False),
        (["grocery_canopy_contract","required_grocery_door_package","sha256"], {}),
        (["grocery_canopy","five_contact_witnesses"], []),
        (["grocery_canopy","full_yaw_mesh_and_proxy_vertical_gap_m"], 0),
        (["general_canopy","native_claim"], True),
        (["general_canopy","negative_controls"], {}),
        (["general_canopy_contract","shape","shape_count"], 2),
        (["grocery_canopy_contract","integration","no_lod_switch_instantiation"], False),
        (["visitor_contract","boxes",0,"min"], [0,0,0]),
        (["visitor_contract","boxes",17,"name"], "substitute"),
        (["visitor_contract","visual_lod_policy","fallback"], "allow far"),
        (["visitor","rays_blocked_near_far"], [0,0]),
        (["visitor","jump_scan_m",2,2], 2.8),
        (["visitor","input_git_blobs","game/player.gd"], w["canopy_player"]["blob"]),
        (["general_canopy_motion","input","source_motion_blobs","game/player.gd"], w["visitor_player"]["blob"]),
        (["grocery_canopy_motion","input","source_motion_commit"], w["visitor_player"]["commit"]),
        (["canopy_player"], evidence["visitor_player"]),
        (["visitor_player"], evidence["canopy_player"]),
    ]
    for path, value in edits:
        refuse("semantic " + str(path), v.accepted, d, m, replace(evidence, path, value))
    ns.current_ledger, ns.require_ready, ns.show_rows = ns.ledger, False, True
    status, details = v.result(ns)
    demand(status == 0 and details["effective_classification"] == labels, "effective output")
    ns.require_ready = True
    demand(v.result(ns)[0] == 2, "source cannot unlock release")
    ns.current_ledger = HERE/"receipt.json"
    status, details = v.result(ns)
    demand(status == 3 and details["stale"] and not details["consolidated_test_ready"], "stale takes priority")
    old = sys.argv[:]
    try:
        sys.argv.extend(["--ledger", str(HERE/"receipt.json")])
        with redirect_stdout(StringIO()), redirect_stderr(StringIO()):
            status = v.main()
        demand(status == 1, "invalid status")
    finally:
        sys.argv[:] = old
    print(f"PASS: 94 IDs, 12 raw inputs, {len(refusals)} expected refusals, statuses 0/1/2/3; not release-ready")


if __name__ == "__main__":
    main()
