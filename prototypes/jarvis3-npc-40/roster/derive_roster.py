#!/usr/bin/env python3
"""Derive the private-field-free fictional art roster from pinned OROM JSON.

Read unmodified assets/population/roster.v1.json from the pinned commit on stdin.
By default print only the derived roster. Pass --check PATH to compare it byte for
byte with a shipped roster. No network access; no writes to source or workspace.
"""
import argparse
import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

SOURCE = {
    "commit": "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e",
    "path": "assets/population/roster.v1.json",
    "blob": "7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0",
    "sha256": "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298",
}
ART_SHA256 = "032b4e2aaeddbec92935782b02f29fb26b42d2986d0a6136bb7e9a0e8555eb07"
EXPECTED_BANDS = {"adult": 71, "elder": 13, "adolescent": 30, "child": 45}
EXPECTED_KIN = {"partner": 26, "parent_of": 137, "grandparent_of": 6,
                "guardian_of": 12, "sibling": 4}


def require(valid, reason):
    if not valid:
        raise ValueError(reason)


def derive(data):
    # Verify both hashes *before* parsing. Refuse a reordered or edited source:
    # positional IDs bind only to the exact immutable array order recorded above.
    header = b"blob %d\0" % len(data)
    require(hashlib.sha256(data).hexdigest() == SOURCE["sha256"] and
            hashlib.sha1(header + data).hexdigest() == SOURCE["blob"],
            "roster source differs from the pinned blob")
    households = json.loads(data)["households"]
    require(len(households) == len({h["id"] for h in households}) == 40,
            "household coverage")
    rows, edges = [], []
    seen = set()
    per_band = dict.fromkeys(EXPECTED_BANDS, 0)
    for f, home in enumerate(households, 1):
        fid = f"F{f:02d}"
        here = {}
        for n, member in enumerate(home["members"], 1):
            key = member["id"]
            require(key not in seen, "duplicate identity")
            seen.add(key)
            slot = f"{fid}M{n:02d}"
            here[key] = slot
            age, band = member["age_years"], member["life_stage"]
            require(type(age) is int and band in per_band, "invalid age band")
            per_band[band] += 1
            rows.append({"actor_id": slot, "household_id": fid,
                         "age_years": age, "age_band": band})
        for kind, first, second in home["family_edges"]:
            require(kind in EXPECTED_KIN and first != second
                    and first in here and second in here, "invalid kin edge")
            edges.append([kind, here[first], here[second]])
    require(len(rows) == 159 and per_band == EXPECTED_BANDS, "member coverage")
    require(Counter(e[0] for e in edges) == EXPECTED_KIN, "kin coverage")
    record = {
        "schema": "orom.fictional-art-roster/1",
        "scope": "Fictional art slots only, not placed actors or delivered models.",
        "source": SOURCE,
        "indexing": "F{household:02d}M{member:02d}; both one-based, original array order at pinned blob only.",
        "counts": {"households": len(households), "people": len(rows),
                   "kin_edges": len(edges), "age_bands": per_band},
        "rows": rows, "edges": edges,
    }
    result = (json.dumps(record, separators=(",", ":")) + "\n").encode("ascii")
    require(hashlib.sha256(result).hexdigest() == ART_SHA256, "unexpected output digest")
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--check", type=Path, help="Compare derived roster to this file")
    args = p.parse_args()
    try:
        result = derive(sys.stdin.buffer.read(1_048_576))
        if args.check:
            require(args.check.read_bytes() == result, "output differs from expected roster")
            print("PASS 40 households / 159 fictional slots / 185 source edges")
        else:
            sys.stdout.buffer.write(result)
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))


if __name__ == "__main__":
    main()
