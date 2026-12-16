#!/usr/bin/env python3
"""Read-only roster/property cross-revision gate; not a replacement for LR-049/068 validators."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

LIMIT = 1024 * 1024
SHA = re.compile(r"[0-9a-f]{40}\Z")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def blob(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode() + raw).hexdigest()


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key: {key}")
        result[key] = value
    return result


def invalid_constant(value):
    raise ValueError(f"nonfinite JSON constant: {value}")


def load(path, expected=None):
    with Path(path).open("rb") as stream:
        raw = stream.read(LIMIT + 1)
    require(0 < len(raw) <= LIMIT, "invalid input size")
    digest = blob(raw)
    require(expected is None or digest == expected, "input blob mismatch")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=unique,
                      parse_constant=invalid_constant), digest


def array(rows, label):
    require(isinstance(rows, list), f"invalid {label} collection")
    return rows


def index(rows, key):
    require(isinstance(rows, list) and rows, f"empty or invalid {key} collection")
    result = {}
    for row in rows:
        require(isinstance(row, dict), "record is not an object")
        identifier = row[key]
        require(isinstance(identifier, str) and identifier and identifier not in result,
                f"invalid/duplicate {key}: {identifier!r}")
        result[identifier] = row
    return result


def home(row, property_side=False):
    binding = row["home" if property_side else "home_binding"]
    state = binding["state"]
    linked = {"source_bound_legacy", "source_bound_bogiston_review_pilot"} if property_side else {"existing_home"}
    if state in linked:
        key = "id" if property_side else "home_id"
        kind = "home"
    else:
        require(state == "awaiting_placement", f"unknown home state: {state!r}")
        key = "planned_plot_key" if property_side else "plot_key"
        kind = "plot"
    require(isinstance(binding[key], str) and binding[key], "missing home/plot identity")
    require(set(binding) == {"state", key}, "ambiguous home/plot binding")
    return kind, binding[key]


def roster_index(document):
    require(type(document["schema_version"]) is int and document["schema_version"] == 1
            and document["population_id"] == "orom_rural_roster", "unsupported roster")
    rows = index(document["households"], "id")
    people = {}
    for hid, row in rows.items():
        home(row)
        require(isinstance(row["site_id"], str) and row["site_id"], "invalid site identity")
        for pid in index(row["members"], "id"):
            require(pid not in people, f"ambiguous resident identity: {pid}")
            people[pid] = hid
    return rows, people


def audit(previous, candidate, prop, previous_blob, candidate_blob, property_blob):
    for digest in (previous_blob, candidate_blob, property_blob):
        require(isinstance(digest, str) and SHA.fullmatch(digest), "invalid source blob")
    require(type(prop["schema"]) is int and prop["schema"] == 1
            and prop["scope"] == "review_index_only_not_runtime", "unsupported property index")
    source = prop["evidence_pins"]["roster"]
    require(source["path"] == "assets/population/roster.v1.json", "invalid roster pin path")
    pin = source["blob"]
    require(pin == previous_blob, "previous roster is not the property index's pinned source")
    before, old_people = roster_index(previous)
    after, people = roster_index(candidate)
    properties = index(prop["households"], "household_id")
    for record in properties.values():
        home(record, True)
        require(isinstance(record["site_id"], str) and record["site_id"], "invalid property site")
        array(record["vehicles"]["claims"], "vehicle claims")
        array(record["livestock"]["planned_groups"], "livestock groups")
    findings = []

    def issue(code, **details):
        findings.append({"code": code, **details})

    if candidate_blob != pin:
        issue("PROPERTY_ROSTER_PIN_MISMATCH", expected=pin, candidate=candidate_blob)
    if previous["routine_templates"] != candidate["routine_templates"]:
        issue("ROUTINE_TEMPLATE_DRIFT")
    for hid in sorted(before.keys() | after.keys() | properties.keys()):
        old, new, record = before.get(hid), after.get(hid), properties.get(hid)
        if old is None or new is None or record is None:
            issue("HOUSEHOLD_COVERAGE_DRIFT", household_id=hid,
                  previous=old is not None, candidate=new is not None, property=record is not None)
            continue
        if record["site_id"] != old["site_id"] or home(record, True) != home(old):
            issue("PINNED_PROPERTY_HOME_MISMATCH", household_id=hid)
        if old["site_id"] != new["site_id"] or record["site_id"] != new["site_id"]:
            issue("SITE_DRIFT", household_id=hid)
        if home(record, True) != home(new):
            issue("HOME_BINDING_DRIFT", household_id=hid,
                  property_binding=home(record, True), candidate_binding=home(new),
                  affected_planned_groups=sorted(g["plan_group_id"] for g in record["livestock"]["planned_groups"]))
        if index(old["members"], "id") != index(new["members"], "id"):
            issue("RESIDENT_RECORD_DRIFT", household_id=hid)
        if old["family_edges"] != new["family_edges"]:
            issue("FAMILY_EDGE_DRIFT", household_id=hid)
        for claim in record["vehicles"]["claims"]:
            pid = claim["owner_resident_id"]
            if (old_people.get(pid) != hid or people.get(pid) != hid
                    or home(old) != ("home", claim["home_id"])
                    or home(new) != ("home", claim["home_id"])):
                issue("VEHICLE_OWNER_HOME_DRIFT", household_id=hid, vehicle_id=claim["id"])
    return {
        "source_blobs": {"previous": previous_blob, "candidate": candidate_blob, "property": property_blob},
        "counts": {"previous_households": len(before), "candidate_households": len(after),
                   "property_households": len(properties), "previous_residents": len(old_people),
                   "candidate_residents": len(people),
                   "previous_linked_homes": sum(home(row)[0] == "home" for row in before.values()),
                   "candidate_linked_homes": sum(home(row)[0] == "home" for row in after.values()),
                   "property_linked_homes": sum(home(row, True)[0] == "home" for row in properties.values())},
        "findings": findings, "composition_compatible": not findings,
        "runtime_verified": False, "ownership_granted": False,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--previous-roster", required=True)
    parser.add_argument("--candidate-roster", required=True)
    parser.add_argument("--property-index", required=True)
    parser.add_argument("--expect-candidate-blob")
    parser.add_argument("--expect-property-blob")
    args = parser.parse_args(argv)
    try:
        previous, a = load(args.previous_roster)
        candidate, b = load(args.candidate_roster, args.expect_candidate_blob)
        prop, c = load(args.property_index, args.expect_property_blob)
        result = audit(previous, candidate, prop, a, b, c)
    except (ValueError, KeyError, TypeError, OSError, RecursionError, AttributeError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    print(json.dumps(result, sort_keys=True, indent=2))
    return 0 if result["composition_compatible"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
