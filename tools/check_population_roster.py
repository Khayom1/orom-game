#!/usr/bin/env python3
"""Validate LR-049's authored roster offline against the current source layouts."""
import argparse
import ast
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
ROSTER = Path("assets/population/roster.v1.json")
STABLE_ID = re.compile(r"[a-z][a-z0-9_]{1,47}\Z")
ALLOWED_INTENTS = {
    "rest": {"home"}, "family": {"home", "home_yard"}, "visit": {"community"},
    "play": {"home_yard"}, "learn": {"school"}, "work": {"workplace"},
    "garden": {"home_yard"},
}
CONSUMER_ONLY = {"school", "workplace", "community"}
OCCUPATIONS = set("""
study orchard_work shop_work woodwork health_service mechanic teaching baker gardening tea_service
food_processing tailoring water_service transport minibus_service clinic_admin phone_repair
cold_storage retired
""".split())
COMPONENTS = {"partner", "sibling", "parent_of", "grandparent_of", "guardian_of"}


class InvalidRoster(ValueError):
    pass


def need(ok, message):
    if not ok:
        raise InvalidRoster(message)


def stable(value):
    return isinstance(value, str) and STABLE_ID.fullmatch(value) is not None


def keys(value, expected, label):
    need(isinstance(value, dict) and set(value) == set(expected.split()), f"Invalid fields: {label}")


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, f"Duplicate JSON key: {key}")
        result[key] = value
    return result


def read_roster(raw):
    return json.loads(raw, object_pairs_hook=unique_object)


def list_literal(root, rel, constant):
    source = (root / rel).read_text(encoding="utf-8")
    match = re.search(rf"(?ms)^const {constant}\s*:=\s*(\[\n.*?^\])", source)
    need(match is not None, f"Missing exact source table: {rel}:{constant}")
    # Only these known layout constructors, no evaluation of candidate code.
    return ast.literal_eval(re.sub(r"\b(?:Vector2|Rect2i)(?=\()", "", match[1]))


def source_contract(root):
    village = list_literal(root, "game/village_layout.gd", "HOMES")
    rural = list_literal(root, "game/rural_layout.gd", "VILLAGES")
    sites = {}
    homes = {}
    for site in [*rural, {"id": "sarband", "homes": village}]:
        sid = site["id"]
        need(stable(sid) and sid not in sites, f"Duplicate/invalid source settlement {sid}")
        sites[sid] = set()
        for row in site["homes"]:
            hid, family = row["id"], row["household"]
            need(stable(hid) and stable(family) and (sid, hid) not in homes,
                 f"Duplicate/invalid source home {sid}/{hid}")
            sites[sid].add(hid)
            homes[sid, hid] = family
    # Authoritative streamed infill definitions, not the NPC home graph.
    # Add only verified, represented geometry to the shared source contract.
    for source in ("game/rural_home_plots.gd", "game/bogiston_p023_home.gd"):
        if not (root / source).is_file():
            continue
        for row in list_literal(root, source, "PLOTS"):
            sid, hid, family = row["site"], row["id"], row["household"]
            need(sid in sites and stable(hid) and stable(family) and (sid, hid) not in homes,
                 f"Duplicate or missing infill anchor {sid}/{hid}")
            homes[sid, hid] = family
            sites[sid].add(hid)
    profiles = {}
    for path, code, inherited_site in (
        ("game/village_residents.gd", "PROFILES", "sarband"),
        ("game/rural_profiles.gd", "PEOPLE", None),
    ):
        for row in list_literal(root, path, code):
            pid, sid = row["id"], inherited_site or row["site"]
            need(stable(pid) and pid not in profiles and homes.get((sid, row["home"])) == row["family"],
                 f"Duplicate or unbound existing resident {pid}")
            profiles[pid] = sid, row
    return sites, homes, profiles


def age_stage(age):
    need(type(age) is int and 6 <= age <= 105, "Age must be an integer in the supported 6–105 range")
    return "child" if age < 12 else "adolescent" if age < 18 else "adult" if age < 65 else "elder"


def validate_templates(templates):
    need(isinstance(templates, dict) and templates, "No routine templates")
    activity_sets = {}
    for label, rows in templates.items():
        need(stable(label) and isinstance(rows, list) and 2 <= len(rows) <= 16, f"Bad routine: {label}")
        previous = -1
        activity_sets[label] = set()
        for i, row in enumerate(rows):
            need(isinstance(row, list) and len(row) == 3, f"Malformed routine slot: {label}")
            minute, activity, target = row
            need(type(minute) is int and previous < minute < 1440 and (i > 0 or minute == 0),
                 f"Schedule minute range/order: {label}")
            need(activity in ALLOWED_INTENTS and target in ALLOWED_INTENTS[activity],
                 f"Unknown symbolic routine goal: {label}")
            activity_sets[label].add(activity)
            previous = minute
        need(rows[0][1:] == ["rest", "home"] == rows[-1][1:], f"Routine must rest at home across midnight: {label}")
    return activity_sets


def relationship_graph(members, edges):
    need(isinstance(edges, list) and len(edges) <= 50, "Incompatible family edge list")
    seen, family = set(), defaultdict(set)
    parents, guardians, partners, siblings, ancestors = (defaultdict(set) for _ in range(5))
    for edge in edges:
        need(isinstance(edge, list) and len(edge) == 3 and all(isinstance(s, str) for s in edge),
             "Malformed family edge")
        kind, a, b = edge
        need(kind in COMPONENTS and a in members and b in members and a != b, "Dangling/cross-household kin edge")
        pair = tuple(sorted((a, b))) if kind in {"partner", "sibling"} else (a, b)
        key = (kind, *pair)
        need(key not in seen, "Duplicate (possibly reversed) family edge")
        seen.add(key)
        family[a].add(b)
        family[b].add(a)
        age_a, age_b = members[a]["age_years"], members[b]["age_years"]
        if kind in {"parent_of", "grandparent_of", "guardian_of"}:
            gap = {"parent_of": 16, "grandparent_of": 32, "guardian_of": 4}[kind]
            need(age_a >= 18 and age_a - age_b >= gap, "Implausible age under this fictional schema's kin role")
            if kind in {"parent_of", "grandparent_of"}:
                ancestors[b].add(a)
            if kind == "parent_of":
                parents[b].add(a)
            if kind == "guardian_of":
                need(age_b < 18, "Guardian edge must refer to a minor in this schema")
                guardians[b].add(a)
        elif kind == "partner":
            need(min(age_a, age_b) >= 18, "Partner edges require two adults")
            partners[a].add(b)
            partners[b].add(a)
        else:
            siblings[a].add(b)
            siblings[b].add(a)
    touched, queue = set(), [next(iter(members))]
    while queue:
        current = queue.pop()
        if current not in touched:
            touched.add(current)
            queue.extend(family[current] - touched)
    need(touched == members.keys(), "Household family graph disconnected")
    for pid, person in members.items():
        need(person["age_years"] >= 18 or parents[pid] or guardians[pid], f"Minor without co-resident caregiver: {pid}")
        need(len(parents[pid]) <= 2 and len(partners[pid]) <= 1, "Too many direct parents or partners in v1")
        for other in partners[pid] | siblings[pid]:
            lineage, queue = set(), list(ancestors[pid])
            while queue:
                old = queue.pop()
                if old not in lineage:
                    lineage.add(old)
                    queue.extend(ancestors[old] - lineage)
            need(other not in lineage, "Ancestor cannot be partner/sibling")
        for partner in partners[pid]:
            need(partner not in siblings[pid] and not (parents[pid] & parents[partner]), "Partner is a sibling")
    return Counter(edge[0] for edge in seen)


def validate(value, contract, *, require_all_homes=False):
    sites, homes, original = contract
    source_bound_families = {(site, family) for (site, _), family in homes.items()}
    keys(value, "schema_version population_id routine_templates households", "root")
    need(type(value["schema_version"]) is int and value["schema_version"] == 1
         and value["population_id"] == "orom_rural_roster", "Wrong roster revision")
    templates = validate_templates(value["routine_templates"])
    rows = value["households"]
    need(isinstance(rows, list) and 40 <= len(rows) <= 80, "At least 40 households needed")
    all_families, all_people, placements, occupied, preserved = set(), set(), set(), set(), set()
    content, stage, by_site, edges = Counter(), Counter(), Counter(), Counter()
    for household in rows:
        keys(household, "id site_id home_binding members family_edges", "household")
        hid, site_id, binding = household["id"], household["site_id"], household["home_binding"]
        need(stable(hid) and hid not in all_families and site_id in sites, "Duplicate/invalid household ID or site")
        all_families.add(hid)
        need(isinstance(binding, dict), "Missing house binding")
        state = binding.get("state")
        if state == "existing_home":
            keys(binding, "state home_id", hid)
            home_key = (site_id, binding["home_id"])
            need(home_key not in occupied and homes.get(home_key) == hid, f"Home mismatch: {hid}")
            occupied.add(home_key)
        else:
            keys(binding, "state plot_key", hid)
            place = binding["plot_key"]
            need((site_id, hid) not in source_bound_families, f"Verified source home link missing: {hid}")
            need(state == "awaiting_placement" and stable(place) and place not in placements
                 and place not in sites[site_id], f"Duplicate or false proposed plot: {hid}")
            placements.add(place)
        people = household["members"]
        need(isinstance(people, list) and 3 <= len(people) <= 6, f"Household size: {hid}")
        members = {}
        for person in people:
            needed = "id name age_years life_stage day_role routine"
            if isinstance(person, dict) and "legacy_profile" in person:
                needed += " legacy_profile"
            keys(person, needed, hid+" resident")
            pid, age, pname = person["id"], person["age_years"], person["name"]
            expected_stage = age_stage(age)
            need(stable(pid) and pid not in all_people and person["life_stage"] == expected_stage,
                 "Duplicate/invalid resident ID or age stage")
            need(isinstance(pname, str) and 1 <= len(pname) <= 48 and pname == unicodedata.normalize("NFC", pname)
                 and pname.strip() == pname and all(ch.isalpha() or ch in " -'" for ch in pname), "Invalid authored display name")
            role, routine = person["day_role"], person["routine"]
            need(role in OCCUPATIONS and routine in templates, f"Unknown role/routine: {pid}")
            activities = templates[routine]
            if age < 18:
                need(role == "study" and "learn" in activities and activities <= {"rest", "family", "learn", "play"},
                     f"Unsafe or no school intent for minor: {pid}")
            else:
                need(role != "study" and not activities.intersection({"learn", "play"}), f"Wrong adult program: {pid}")
                need(("work" in activities) == (role not in {"gardening", "retired"}), f"Wrong work intent for role: {pid}")
            if pid in original:
                old_site, old = original[pid]
                need(person.get("legacy_profile") == old and site_id == old_site and state == "existing_home"
                     and binding["home_id"] == old["home"] and old["family"] == hid and pname == old["name"] and age >= 18,
                     f"Changed legacy profile, identity or home: {pid}")
                preserved.add(pid)
            else:
                need("legacy_profile" not in person, f"Forged legacy profile: {pid}")
            all_people.add(pid)
            members[pid] = person
            stage[expected_stage] += 1
            by_site[site_id] += 1
        edges.update(relationship_graph(members, household["family_edges"]))
        for pid, person in members.items():
            if pid in preserved:
                known = person["legacy_profile"]["relative"]
                need(any(edge[0] == "partner" and {edge[1], edge[2]} == {pid, known}
                         for edge in household["family_edges"]), f"Legacy family link lost: {pid}")
        content[state + "_households"] += 1
        content[state + "_members"] += len(people)
    need(preserved == original.keys(), "Existing residents missing")
    if require_all_homes:
        need(not placements, f"{len(placements)} households have no real home; strict home-link gate refused")
    return {"households": len(rows), "resident_identities": len(all_people),
            "preserved_legacy_profiles": len(preserved), "by_life_stage": stage,
            "residents_by_planned_site": by_site, "family_edge_counts": edges,
            "placement": content, "all_homes_linked": not placements, "runtime_verified": False}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=ROOT)
    parser.add_argument("--roster", type=Path, help="Defaults to repository roster")
    parser.add_argument("--require-all-homes", action="store_true")
    args = parser.parse_args(argv)
    try:
        raw = (args.roster or (args.repo / ROSTER)).read_bytes()
        need(len(raw) <= 1024 * 1024, "Unexpectedly large roster")
        result = validate(read_roster(raw), source_contract(args.repo), require_all_homes=args.require_all_homes)
    except (ValueError, KeyError, TypeError, SyntaxError, OSError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    result["roster_sha256"] = sha256(raw).hexdigest()
    result["non_home_target_resolution"] = sorted(CONSUMER_ONLY)
    print(json.dumps(result, sort_keys=True, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
