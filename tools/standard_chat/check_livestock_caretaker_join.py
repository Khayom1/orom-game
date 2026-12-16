#!/usr/bin/env python3
"""SC-001 additive offline LR-060 property/candidate-caretaker join, never activation."""
from __future__ import annotations

import argparse
from collections import defaultdict
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import sys
from types import ModuleType


BYTE_LIMIT = 1024 * 1024
BASE_COMMIT = "fc783a176301738e6d4cb0d4350fedf529786341"
OWNER_LEDGER = "1a306ed830aa0ddcc833412eb47e14ae9cd28e83"
PREVIOUS_BLOB = "9dfcf67d2bb1923ff98533747bcb6a2ab31204c3"
CANDIDATE_BLOB = "7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
PROPERTY_BLOB = "4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"
INVENTORY_BLOB = "392302a76c852f7898ad32c9024c558e229bc2d2"
PROPERTY_COMMIT = "dd439782605724289818c4e7c0f1c77fc6721494"
INVENTORY_COMMIT = "2618c9a357dc02066c126d130999efbb51bd38a7"
ROSTER_PRIOR_COMMIT = "c2c9b748545d8a0ff95885ccc45084968d1d7022"
ROSTER_CURRENT_COMMIT = "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
PINNED_HELPERS = {
    "composition": "48bbed8e309fe995ae74aa12520e0cc0f7cb7405",
    "roster": "252ac2006320b872378961b2fb33295c0574f3bb",
    "lr068": "028e2c650685f0a7fc06109c54d5d62b03d7ab0c",
    "lr060": "9a88f119f45d2258de8dcccc193395e1be366dd5",
}
RAW_SOURCES = {
    "previous": {"commit": ROSTER_PRIOR_COMMIT, "path": "assets/population/roster.v1.json", "blob": PREVIOUS_BLOB},
    "current": {"commit": ROSTER_CURRENT_COMMIT, "path": "assets/population/roster.v1.json", "blob": CANDIDATE_BLOB},
    "inventory": {"commit": INVENTORY_COMMIT, "path": "assets/livestock/lr060_inventory.v1.json", "blob": INVENTORY_BLOB},
    "property": {"commit": PROPERTY_COMMIT, "path": "assets/population/lr068_property.v1.json", "blob": PROPERTY_BLOB},
}
CARE_EVENTS = {"feed_and_water_check", "shade_and_water_check"}
SOURCE_GROUP_FIELDS = {"plan_group_id", "species_id", "planned_shelter_id", "planned_counts_by_age"}
CARETAKER_FIELDS = ("age_years", "life_stage", "day_role", "routine")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def git_blob(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode() + raw).hexdigest()


def read_small(path):
    with Path(path).open("rb") as f:
        raw = f.read(BYTE_LIMIT + 1)
    require(0 < len(raw) <= BYTE_LIMIT, "empty or oversized source input: " + str(path))
    return raw


def pinned_helper(logical_name, path):
    """Execute only an allowlisted exact old source read from this one snapshot."""
    raw = read_small(path)
    require(git_blob(raw) == PINNED_HELPERS[logical_name], "unverified helper: " + logical_name)
    name = "_orom_sc001_inherited_" + logical_name
    ns = ModuleType(name)
    ns.__file__ = str(Path(path).resolve())
    exec(compile(raw, ns.__file__, "exec"), ns.__dict__)
    return ns


@dataclass(frozen=True)
class Validators:
    composition: ModuleType
    roster: ModuleType
    lr068: ModuleType
    lr060: ModuleType

    @classmethod
    def from_paths(cls, **paths):
        require(set(paths) == set(PINNED_HELPERS), "provide the four exact inherited source modules")
        return cls(**{k: pinned_helper(k, paths[k]) for k in PINNED_HELPERS})


@dataclass(frozen=True)
class Historical:
    previous: dict
    inventory: dict
    expected_by_household: dict
    inventory_validator_receipt: dict
    livestock_count: int


def decode(raw, comp):
    # The inherited decoder supplies exact duplicate-key/nonfinite behavior.
    return json.loads(raw.decode("utf-8"), object_pairs_hook=comp.unique,
                      parse_constant=comp.invalid_constant)


def historical_context(validators, previous_raw, livestock_raw):
    require(git_blob(previous_raw) == PREVIOUS_BLOB, "previous roster differs from pinned evidence")
    require(git_blob(livestock_raw) == INVENTORY_BLOB, "livestock plan differs from pinned evidence")
    v = validators
    before = decode(previous_raw, v.composition)
    households, membership = v.composition.roster_index(before)
    # LR-060 checks its historical inventory content, original caretaker adult/
    # family link, animal identities and physical-plan metadata. LR-068 projects
    # that same historical plan into group/shelter/species/age counts. Neither
    # qualifies tentative candidate roster relationships.
    lr060 = v.lr060.validate(livestock_raw, previous_raw)
    plan = v.lr060.parse(livestock_raw)
    expected, animals = v.lr068.livestock_candidates(
        {"roster": previous_raw.decode("utf-8"), "livestock": livestock_raw.decode("utf-8")}, households, membership
    )
    require(lr060["status"] == "PLAN_VALID_ONLY" and lr060["native_evidence"] == "ABSENT_FOR_THIS_PLAN"
            and lr060["planned_individuals"] == animals and lr060["owned_animals_activated_by_manifest"] == 0,
            "historical review evidence is not a design-only plan")
    return Historical(before, plan, expected, lr060, animals)


def stable(value, r, topic):
    require(r.stable(value), "noncanonical " + topic)
    return value


def _exact_age_counts(x, r):
    return type(x) is dict and bool(x) and all(r.stable(k) and type(n) is int and n > 0 for k, n in x.items())


def property_livestock(expected_by_household, properties, r):
    """Join LR-068's already-projected fields without reconstructing the builder."""
    observed = defaultdict(list)
    known = {}
    holds = []
    for hid, groups in expected_by_household.items():
        for row in groups:
            gid = row["plan_group_id"]
            require(gid not in known, "inherited projection has ambiguous group ID")
            known[gid] = hid, row
    for hid, prop in sorted(properties.items()):
        state = prop["livestock"]
        if type(state) is not dict or set(state) != {"planned_groups", "state", "verified_ownership_ids"}:
            holds.append({"code": "PROPERTY_LIVESTOCK_FIELDS_UNRECOGNIZED", "household_id": hid})
        # The inherited composition validator already checks that planned_groups
        # is an array. Never interpret a non-empty/malformed verified list as a
        # stable ownership identity, even for otherwise valid planned rows.
        if type(state.get("verified_ownership_ids")) is not list or state["verified_ownership_ids"]:
            holds.append({"code": "PROPERTY_LIVESTOCK_OWNERSHIP_UNSUPPORTED", "household_id": hid})
        want_state = "proposed_side_review_only" if hid in expected_by_household else "no_candidate_in_pinned_plan"
        if state.get("state") != want_state:
            holds.append({"code": "PROPERTY_LIVESTOCK_STATE_MISMATCH", "household_id": hid})
        for row in state["planned_groups"]:
            require(type(row) is dict, "malformed property livestock group")
            gid = stable(row.get("plan_group_id"), r, "property plan group ID")
            observed[gid].append((hid, row))
    ok = set()
    for gid in sorted(known.keys() | observed.keys()):
        intended = known.get(gid)
        seen = observed.get(gid, [])
        if len(seen) > 1:
            holds.append({"code": "PROPERTY_LIVESTOCK_GROUP_DUPLICATE", "plan_group_id": gid,
                          "occurrence_household_ids": sorted(a for a, _ in seen)})
        if intended is None:
            holds.append({"code": "PROPERTY_LIVESTOCK_GROUP_UNKNOWN", "plan_group_id": gid})
            continue
        hid, baseline = intended
        if not seen:
            holds.append({"code": "PROPERTY_LIVESTOCK_GROUP_MISSING", "plan_group_id": gid, "household_id": hid})
            continue
        if len(seen) != 1:
            continue
        actual_house, row = seen[0]
        if actual_house != hid:
            holds.append({"code": "PROPERTY_LIVESTOCK_GROUP_HOUSEHOLD_MISMATCH", "plan_group_id": gid,
                          "expected_household_id": hid, "observed_household_id": actual_house})
            continue
        bad = []
        if set(row) != SOURCE_GROUP_FIELDS:
            bad.append("field_set")
        for k in ("planned_shelter_id", "species_id"):
            if row.get(k) != baseline[k]:
                bad.append(k)
        if not _exact_age_counts(row.get("planned_counts_by_age"), r) or row["planned_counts_by_age"] != baseline["planned_counts_by_age"]:
            bad.append("planned_counts_by_age")
        if bad:
            holds.append({"code": "PROPERTY_LIVESTOCK_GROUP_CONTENT_MISMATCH", "plan_group_id": gid,
                          "household_id": hid, "fields": sorted(bad)})
            continue
        if any(h.get("household_id") == hid for h in holds):
            continue
        ok.add(gid)
    return ok, holds


def _summary(p):
    return {k: p[k] for k in CARETAKER_FIELDS}


def _local_care_window(minute, action, rows):
    # Last authored transition at/before minute, as a symbolic comparison only.
    # A home/family label is not a feeding assignment or a navigation proof.
    start, activity, target = next(slot for slot in reversed(rows) if slot[0] <= minute)
    relation = (
        "away_symbolically" if target in {"workplace", "community", "school"} else
        "rest_not_care_authority" if activity == "rest" else
        "home_label_only_not_a_care_assignment"
    )
    return {"minute": minute, "historical_care_kind": action, "active_slot_start": start,
            "roster_activity": activity, "symbolic_location": target, "relation": relation}


def candidate_metadata(row, schedules, roster_validator):
    a = row.get("age_years")
    try:
        expected_stage = roster_validator.age_stage(a)
    except ValueError:
        return None, "CANDIDATE_CARETAKER_AGE_INVALID"
    if a < 18 or row.get("life_stage") != expected_stage or expected_stage not in {"adult", "elder"}:
        return None, "CANDIDATE_CARETAKER_AGE_OR_STAGE_MISMATCH"
    role, routine = row.get("day_role"), row.get("routine")
    if not roster_validator.stable(role) or role not in roster_validator.OCCUPATIONS or role == "study":
        return None, "CANDIDATE_CARETAKER_ROLE_UNRESOLVED"
    if not roster_validator.stable(routine) or type(schedules) is not dict or routine not in schedules:
        return None, "CANDIDATE_CARETAKER_ROUTINE_UNRESOLVED"
    try:
        activities = roster_validator.validate_templates({routine: schedules[routine]})[routine]
    except (ValueError, TypeError, KeyError):
        return None, "CANDIDATE_CARETAKER_ROUTINE_INVALID"
    if activities & {"learn", "play"} or ("work" in activities) != (role not in {"gardening", "retired"}):
        return None, "CANDIDATE_CARETAKER_ROLE_ROUTINE_MISMATCH"
    return _summary(row), None


def joined_view(validators, historical, candidate, prop, candidate_blob, prop_blob):
    # Call the inherited gate exactly. This report can add holds, never clear,
    # reinterpret, redefine or suppress its earlier incompatibility results.
    comp = validators.composition
    r = validators.roster
    original = historical.previous
    baseline = comp.audit(original, candidate, prop, PREVIOUS_BLOB, candidate_blob, prop_blob)
    households, membership = comp.roster_index(candidate)
    before, _ = comp.roster_index(original)
    properties = comp.index(prop["households"], "household_id")
    groups_ok, records = property_livestock(historical.expected_by_household, properties, r)
    plan_houses = comp.index(historical.inventory["households"], "household_id")
    care_minutes = [(minute, action) for minute, action in historical.inventory["daily_minutes"] if action in CARE_EVENTS]
    scheduled = []
    seen_resolution = 0
    home_drifts = 0
    care_windows_checked = 0
    windows_away = 0
    windows_rest = 0
    for hid, plan in sorted(plan_houses.items()):
        pid = plan["caretaker_id"]
        prior_home = comp.home(before[hid])
        property_home = comp.home(properties[hid], True) if hid in properties else None
        current = households.get(hid)
        entry = {
            "household_id": hid, "historical_site_id": plan["site_id"],
            "planned_caretaker_id": pid, "candidate_caretaker": None,
            "historical_roster_home": list(prior_home),
            "property_home": list(property_home) if property_home is not None else None,
            "candidate_home": None, "home_reference_status": "unresolved",
            "home_activation_permitted": False,
            "plan_groups": [{"historical": group,
                             "property_group_matches": group["plan_group_id"] in groups_ok}
                             for group in sorted(historical.expected_by_household[hid], key=lambda g: g["plan_group_id"])],
            "symbolic_care_time_comparison": [],
            "care_work_granted": False, "ownership_granted": False,
        }

        def diag(code, **extra):
            records.append({"code": code, "household_id": hid, "caretaker_id": pid, **extra})

        found = None
        if current is None:
            diag("CANDIDATE_LIVESTOCK_HOUSEHOLD_UNRESOLVED")
        else:
            current_home = comp.home(current)
            entry["candidate_home"] = list(current_home)
            if current["site_id"] != plan["site_id"]:
                diag("CANDIDATE_LIVESTOCK_SITE_MISMATCH", observed_site_id=current["site_id"])
            elif pid not in membership:
                diag("CANDIDATE_CARETAKER_ID_UNRESOLVED")
            elif membership[pid] != hid:
                diag("CANDIDATE_CARETAKER_HOUSEHOLD_MISMATCH", observed_household_id=membership[pid])
            else:
                found = comp.index(current["members"], "id")[pid]
            if prior_home != current_home or property_home != current_home:
                home_drifts += 1
                entry["home_reference_status"] = "held_home_or_property_binding_drift"
                diag("CANDIDATE_LIVESTOCK_HOME_BINDING_HELD", expected=list(prior_home), observed=list(current_home))
            else:
                # This is a source reference check only. A pending plot is
                # not a placed pen, and a verified home isn't an animal right.
                entry["home_reference_status"] = (
                    "held_site_drift" if current["site_id"] != plan["site_id"] else
                    "matched_pending_plot_only" if current_home[0] == "plot" else "matched_linked_home_reference_only"
                )
        if found is not None:
            profile, reason = candidate_metadata(found, candidate.get("routine_templates"), r)
            if reason:
                diag(reason)
            else:
                old = comp.index(before[hid]["members"], "id")[pid]
                previous_profile = _summary(old)
                if profile != previous_profile or original["routine_templates"].get(profile["routine"]) != candidate["routine_templates"][profile["routine"]]:
                    diag("CANDIDATE_CARETAKER_METADATA_OR_TIMETABLE_DRIFT",
                         previous=previous_profile, observed=profile)
                entry["candidate_caretaker"] = {"id": pid, "household_id": hid, **profile}
                seen_resolution += 1
                rows = candidate["routine_templates"][profile["routine"]]
                windows = [_local_care_window(m, a, rows) for m, a in care_minutes]
                entry["symbolic_care_time_comparison"] = windows
                care_windows_checked += len(windows)
                windows_away += sum(w["relation"] == "away_symbolically" for w in windows)
                windows_rest += sum(w["relation"] == "rest_not_care_authority" for w in windows)
        scheduled.append(entry)

    # Each row is an observation: even if matches, never treat the candidate
    # as the property pin. In particular the p023 planned sheep group stays
    # attached to the old planned group record, not to bog_infill_03.
    return {
        "schema": "orom.sc001.lr060-cross-cut-review/1",
        "source_blobs": {**baseline["source_blobs"], "inventory": INVENTORY_BLOB},
        "inherited_composition": baseline,
        "historical_inventory_validation": historical.inventory_validator_receipt,
        "planned_household_rows": scheduled, "livestock_join_findings": records,
        "counts": {
            "historical_planned_households": len(plan_houses),
            "stable_candidate_caretaker_records_observed": seen_resolution,
            "unresolved_candidate_caretaker_records": len(plan_houses) - seen_resolution,
            "planned_groups_property_match": len(groups_ok),
            "historical_planned_animals": historical.livestock_count,
            "historical_planned_households_with_candidate_home_drift": home_drifts,
            "symbolic_care_windows_checked": care_windows_checked,
            "symbolic_care_windows_away": windows_away,
            "symbolic_care_windows_rest": windows_rest,
        },
        "source_consistent_for_these_exact_inputs_only": baseline["composition_compatible"] and not records,
        "care_windows_are_assignments_or_simulation": False,
        "permit_property_repin": False, "permit_native_placement": False,
        "any_property_or_runtime_writes": False, "ownership_granted": False, "runtime_verified": False,
    }


def run_exact(v, previous_raw, candidate_raw, prop_raw, inventory_raw):
    actual_candidate = git_blob(candidate_raw)
    actual_property = git_blob(prop_raw)
    require(actual_candidate in {PREVIOUS_BLOB, CANDIDATE_BLOB}, "candidate is not an exact approved readonly comparison")
    require(actual_property == PROPERTY_BLOB, "property index differs from its evidence (do not repin)")
    before = historical_context(v, previous_raw, inventory_raw)
    return joined_view(v, before, decode(candidate_raw, v.composition), decode(prop_raw, v.composition),
                       actual_candidate, actual_property)


def canonical(result):
    return json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False) + "\n"


def main(argv=None):
    root = Path(__file__).resolve().parent
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--previous-roster", required=True, type=Path)
    p.add_argument("--candidate-roster", required=True, type=Path)
    p.add_argument("--property-index", required=True, type=Path)
    p.add_argument("--livestock-inventory", required=True, type=Path)
    p.add_argument("--composition-validator", default=root / "check_population_composition.py", type=Path)
    p.add_argument("--roster-validator", default=root.parent / "check_population_roster.py", type=Path)
    p.add_argument("--lr068-validator", required=True, type=Path)
    p.add_argument("--lr060-validator", required=True, type=Path)
    a = p.parse_args(argv)
    try:
        v = Validators.from_paths(composition=a.composition_validator, roster=a.roster_validator,
                                  lr068=a.lr068_validator, lr060=a.lr060_validator)
        result = run_exact(v, read_small(a.previous_roster), read_small(a.candidate_roster),
                           read_small(a.property_index), read_small(a.livestock_inventory))
    except (ValueError, KeyError, TypeError, OSError, RecursionError, AttributeError, SyntaxError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    sys.stdout.write(canonical(result))
    return 0 if result["source_consistent_for_these_exact_inputs_only"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
