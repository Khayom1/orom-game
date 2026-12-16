#!/usr/bin/env python3
"""Read-only supplement to LR-049 roster validation (historical PR 97)."""
import argparse
from collections import Counter
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import re
import sys

IDENTITIES = "812655e282833da6063de2a1b0519f3768e170f9c78c69726357180563120a64"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def identity_hash(rows):
    pairs = sorted(f'{h["id"]}/{p["id"]}' for h in rows for p in h["members"])
    return sha256(("\n".join(pairs) + "\n").encode("utf-8")).hexdigest()


def audit(data, homes, *, counts=(40, 159), fingerprint=IDENTITIES):
    """Supplement, not replacement, for check_population_roster.validate."""
    rows = data["households"]
    people = [p for h in rows for p in h["members"]]
    require((len(rows), len(people)) == counts, "exact population count drift")
    require(len({h["id"] for h in rows}) == len(rows), "duplicate household ID")
    require(len({p["id"] for p in people}) == len(people), "duplicate resident ID")
    require(identity_hash(rows) == fingerprint, "stable identity or household membership drift")
    by_family = {h["id"]: h for h in rows}
    owner_count = Counter(homes.values())
    require(set(owner_count) <= set(by_family), "unknown source home owner")
    require(all(n == 1 for n in owner_count.values()), "multiple source homes for one household")
    for (site, home), owner in homes.items():
        h = by_family[owner]
        require(h["site_id"] == site and h["home_binding"] ==
                {"state": "existing_home", "home_id": home}, "source home hidden or mismatched")
    pending = bound = edges = 0
    for h in rows:
        hid, site, binding = h["id"], h["site_id"], h["home_binding"]
        if binding["state"] == "existing_home":
            require(homes.get((site, binding["home_id"])) == hid, "unowned declared home")
            bound += len(h["members"])
        else:
            match = re.fullmatch(r"household_(p[0-9]{3})", hid)
            require(binding["state"] == "awaiting_placement" and match is not None
                    and binding["plot_key"] == match[1], "unstable planned plot reservation")
            pending += 1
        members = {p["id"]: p for p in h["members"]}
        kin = set(map(tuple, h["family_edges"]))
        require(len(kin) == len(h["family_edges"]), "duplicate family edge")
        parents = {(a, b) for k, a, b in kin if k == "parent_of"}
        grandparents = {(a, b) for k, a, b in kin if k == "grandparent_of"}
        derived = {(a, c) for a, b in parents for x, c in parents if b == x}
        require(not parents.intersection(grandparents | derived), "direct parent also grandparent")
        for k, a, b in kin:
            require(a in members and b in members and a != b, "dangling family reference")
        edges += len(kin)
        for p in members.values():
            age = p["age_years"]
            require(type(age) is int and 6 <= age <= 105, "invalid age")
            stage = "child" if age < 12 else "adolescent" if age < 18 else "adult" if age < 65 else "elder"
            require(p["life_stage"] == stage, "age stage mismatch")
            slots = data["routine_templates"][p["routine"]]
            require(any(a == "family" for _, a, _ in slots), "routine lacks family time")
            if p["day_role"] in {"gardening", "retired"}:
                require(any(a == "garden" for _, a, _ in slots), "routine lacks garden intent")
    return {"households": len(rows), "residents": len(people), "family_edges": edges,
            "linked_homes": len(homes), "linked_residents": bound,
            "pending_households": pending, "pending_residents": len(people)-bound,
            "identity_sha256": fingerprint, "property_beyond_homes": "not represented",
            "runtime_verified": False}


def audit_repo(root):
    spec = importlib.util.spec_from_file_location("lr049", root / "tools/check_population_roster.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    raw = (root / module.ROSTER).read_bytes()
    require(len(raw) <= 1024 * 1024, "oversized roster")
    data = module.read_roster(raw)
    contract = module.source_contract(root)
    module.validate(data, contract)
    result = audit(data, contract[1])
    result["roster_sha256"] = sha256(raw).hexdigest()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    try:
        print(json.dumps(audit_repo(args.repo), indent=2, sort_keys=True))
        return 0
    except (ValueError, KeyError, TypeError, OSError, SyntaxError, AttributeError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
