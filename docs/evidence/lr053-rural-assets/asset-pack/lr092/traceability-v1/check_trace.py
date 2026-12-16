#!/usr/bin/env python3
"""Read-only LR-092 snapshot verifier. No network, engine, workflow or release action."""
import argparse
import hashlib
import json
from collections import Counter
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
BASE = "66254af2ff18edba3b141b2e550b456fe7c66871"
OWNER_BLOB = "a5eb0ef99104c9fa0db35baa938bef3a1cdc4c5f"
OWNER_SHA = "c76dd709401fa6ea5ca6e9fd07d578bfd7fdd6d95cdc677a65281d3d172efab0"
DATA_SHA = "1ce602bf3a0800ba7a163b1135ec2521a6f866edd72c6aa4ed0b769ea6ac1bd7"
ASSETS = {62: "trees", 63: "ground", 64: "stone", 65: "timber", 66: "materials",
          71: "silhouette", 72: "season", 73: "utility", 74: "terrain", 75: "gallery"}
REPORTS = {1, 7, 8, 11, 15, 16, 17, 18, 19, 29, 30, 53, 57, 58, 69, 77, 82}
BY = {21: 27, 26: 29, 32: 91, 35: 91, 51: 91, 52: 54, 78: 89, 79: 89, 86: 89, 88: 89, 90: 91}
STAGES = {"j2_asset": ["grocery", "visitor", "general_canopy", "catalog"],
          "j1_boundary": ["combined_source"],
          "native": ["ordinary_routes", "residents_fauna", "vehicle_dynamics",
                     "save_offline_lan", "performance"],
          "permission": ["specific_approval"], "device_after_approval": ["a35_retest"]}


def require(value, msg):
    if not value:
        raise ValueError(msg)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON key: " + key)
        result[key] = value
    return result


def decode(raw):
    return json.loads(raw, object_pairs_hook=unique,
                      parse_constant=lambda token: require(False, "nonfinite " + token))


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def git_id(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def read(path, maximum=1_500_000):
    require(path.is_file() and not path.is_symlink(), "regular input required: " + path.name)
    require(path.stat().st_size <= maximum, "oversized input: " + path.name)
    return path.read_bytes()


def snapshot(raw):
    require(digest(raw) == DATA_SHA, "reviewed reconciliation digest mismatch")
    return decode(raw)


def declarations(raw):
    # A repeated LR heading in the evidence section is not a declaration.
    text = raw.decode("utf-8")
    require(text.count("\n## Requests\n") == text.count("\n## New request format\n") == 1,
            "ambiguous ledger boundaries")
    lines = text.split("\n")
    start = lines.index("## Requests")
    end = lines.index("## New request format")
    require(start < end, "invalid ledger structure")
    headers = []
    for ix in range(start + 1, end):
        if lines[ix].startswith("### LR-"):
            match = re.fullmatch(r"### (LR-\d{3}) — (.+)", lines[ix])
            require(match, "malformed request heading")
            headers.append((ix + 1, match[1], match[2]))
    return lines, headers, end + 1


def check(matrix, raw):
    require(digest(raw) == OWNER_SHA and git_id(raw) == OWNER_BLOB, "wrong ledger snapshot")
    require(matrix["schema"] == "orom.lr092.snapshot.v1" and matrix["repo"] == "Khayom1/orom-game",
            "source identity mismatch")
    ref = matrix["ledger"]
    require((ref["commit"], ref["blob"], ref["sha256"], ref["path"]) ==
            (BASE, OWNER_BLOB, OWNER_SHA, "LIVE_REQUESTS.md"), "wrong source binding")
    lines, heads, end = declarations(raw)
    ids = [f"LR-{number:03}" for number in range(1, 93)]
    rows = matrix["rows"]
    require([h[1] for h in heads] == ids and [r["id"] for r in rows] == ids, "missing/duplicate/reordered LR")
    used = set()
    index = matrix["witnesses"]
    for i, row in enumerate(rows, 1):
        start, rid, title = heads[i-1]
        stop = (heads[i][0] if i < 92 else end) - 2
        require(row["title"] == title and row["range"] == [start, stop], rid + " heading or range")
        require(lines[start] == "- Status: " + row["declared"], rid + " declaration status drift")
        state, level = row["classification"], row["level"]
        require(state in {"complete","partial","standing","superseded","blocked","unverified"},
                rid + " unknown class")
        require(level in {"record","policy","source","asset","native","device_report"},
                rid + " unsupported proof level")
        require(row["scope"] in {"legacy","j1","j2","shared"} and row["assessment"].strip(), rid + " scope")
        require((state == "complete") == (i in REPORTS or i in ASSETS), rid + " unsupported completion")
        if i in ASSETS:
            require(level == "asset" and row["scope"] == "j2" and row["witnesses"] == [ASSETS[i]],
                    rid + " asset is not runtime proof")
        if i in REPORTS:
            require(level == "record", rid + " receipt misrepresented")
        require((state == "superseded") == (i in BY) and row.get("by") == BY.get(i),
                rid + " supersession error")
        require((level == "device_report") == (i == 22), rid + " handset evidence overclaim")
        if i in (83,84):
            require(state == "blocked", "unverified event activation")
        if i in (85,89,91):
            require(state == "standing", rid + " standing guard lost")
        if i in (87,92):
            require(state == "partial", rid + " outstanding acceptance lost")
        require(row["evidence"] and all(type(n) is int and 1 <= n <= len(lines) and lines[n-1].strip()
                                        for n in row["evidence"]), rid + " invalid evidence location")
        require(all(index[key]["line"] in row["evidence"] for key in row["witnesses"]),
                rid + " witness not in evidence")
        used.update(row["witnesses"])
    require(used == set(index) and len(index) == 26, "wrong witness coverage")
    for key, item in index.items():
        require(re.fullmatch("[a-z_]+", key), "bad witness key")
        require(all(re.fullmatch("[0-9a-f]{40}", item[f]) for f in ("commit","tree","blob")),
                key + " invalid Git object")
        require(item["commit"] in lines[item["line"]-1], key + " commit not in ledger")
        require(re.fullmatch("[0-9a-f]{64}", item["sha256"]) and item["size"] > 0, key + " bad checksum")
        require(not Path(item["path"]).is_absolute() and ".." not in Path(item["path"]).parts,
                key + " unsafe path")
    require([(g["stage"], g["id"]) for g in matrix["holds"]] ==
            [(stage, key) for stage, items in STAGES.items() for key in items], "gate dropped or reordered")
    for hold in matrix["holds"]:
        require(set(hold) == {"stage","id","requirements","evidence","open"}, "cannot promote a hold")
        require(hold["open"] and hold["requirements"] and set(hold["requirements"]) <= set(ids)
                and hold["evidence"] and all(0 < n <= len(lines) and lines[n-1].strip()
                                             for n in hold["evidence"]), "gate missing receipt")
    return rows


def inspect_witnesses(index, data):
    require(set(data) == set(index), "missing or extra witnesses")
    for key, entry in index.items():
        raw = data[key]
        require((len(raw), git_id(raw), digest(raw)) == (entry["size"], entry["blob"], entry["sha256"]),
                key + " witness byte mismatch")
    # Data only. Never execute a reviewed repository script or infer a live run.
    audit = decode(data["audit"])
    require(audit["apk_authorized"] is False and audit["game_integration"] == "NOT_TESTED"
            and audit["handoff"]["low_apricot_at_4m_any_yaw"] == "HOLD", "static hold mismatch")
    require(audit["modeled_surface_mip_bytes"]["eight_with_2_swaps"] >
            audit["modeled_surface_mip_bytes"]["eight_base"], "optional swaps are not free")
    houses = decode(data["houses"])
    require(houses["replay"]["runtime"] == "NOT_TESTED", "house proof is not native")
    shops, hinge, office = (decode(data[key]) for key in ("shops","hinge","office"))
    require(hinge["input_commit"] == index["shops"]["commit"], "wrong hinge baseline")
    require(len(office["boxes"]) == 15 and len(shops["general"]["collision_boxes"]) == 20,
            "stock obstacle counts changed")
    g = shops["grocery"]
    margin = (g["door"]["opening_center_m"][0] - g["door"]["hinge_when_closed_m"][0]
              - g["door"]["max_leaf_depth_from_hinge_m"] - g["approach"]["target_width_m"]/2)
    require(abs(margin - .009) < .000001, "wrong stock grocery margin")
    for tier in ("near", "far"):
        before, after = (hinge[x][tier] for x in ("stock_expected_rejection","candidate"))
        require(before["binary_line_witness"]["signed_panel_jamb_mm"] < 0
                and after["binary_line_witness"]["signed_panel_jamb_mm"] > 11.99
                and after["sweep_5mm"]["certified"] is True and after["proxy_sweep_5mm"]["certified"] is True,
                "paired general hinge precondition")
    bays = re.findall(rb'"id":"(pool_[^"]+)","kind":', data["fleet"])
    require(len(bays) == len(set(bays)) == 17, "isolated fleet additions mismatch")
    return {"verified":len(index), "bytes":sum(len(v) for v in data.values()),
            "original_grocery_margin_mm":round(margin*1000,3), "stock_ceiling_holds_retained":True,
            "hinge_pair_only":"verified-source", "isolated_extra_fleet_bays":len(bays)}


def assessment(rows, verified):
    return {"snapshot":BASE, "ledger_blob":OWNER_BLOB, "matrix_sha256":DATA_SHA,
            "requirements":len(rows), "classification":dict(Counter(r["classification"] for r in rows)),
            "historical_records_complete":len(REPORTS), "offline_asset_packages_complete":len(ASSETS),
            "observed_source_witnesses":verified, "open_gates":STAGES,
            "combined_native_candidate":"not_verified", "physical_A35":"not_verified",
            "consolidated_test_ready":False, "apk_authorized":False, "release_authorized":False}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--ledger", required=True, type=Path, help="exact historical LIVE_REQUESTS.md bytes")
    src = ap.add_mutually_exclusive_group()
    src.add_argument("--witness-dir", type=Path, help="26 raw files named for their witness keys")
    src.add_argument("--witness-json", type=Path, help="UTF-8 object of key to unmodified text")
    ap.add_argument("--current-ledger", type=Path, help="fail stale if the live file differs at all")
    ap.add_argument("--require-ready", action="store_true", help="reject incomplete source acceptance with exit 2")
    args = ap.parse_args()
    matrix = snapshot(read(HERE / "reconciliation.json"))
    raw = read(args.ledger)
    rows = check(matrix, raw)
    verified = {"verified":0, "mode":"ledger-only; source witnesses not re-read on this invocation"}
    if args.witness_dir or args.witness_json:
        if args.witness_json:
            data = {key: value.encode("utf-8") for key, value in decode(read(args.witness_json)).items()}
        else:
            data = {key:read(args.witness_dir/key) for key in matrix["witnesses"]}
        verified = inspect_witnesses(matrix["witnesses"], data)
    report = assessment(rows, verified)
    if args.current_ledger and read(args.current_ledger) != raw:
        report["current_ledger"] = "changed; reconcile before relying on snapshot"
        print(json.dumps(report, sort_keys=True, indent=2))
        return 3
    print(json.dumps(report, sort_keys=True, indent=2))
    return 2 if args.require_ready and not report["consolidated_test_ready"] else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, KeyError, OSError, TypeError, AttributeError, IndexError, UnicodeError) as exc:
        print("INVALID: " + str(exc), file=sys.stderr)
        sys.exit(1)
