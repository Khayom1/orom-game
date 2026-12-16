#!/usr/bin/env python3
"""Strict source-only OROM lore continuity contract; never schedules or spawns."""
import argparse
import ast
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
DATA = "assets/population/household_histories.v1.json"
ROSTER = "assets/population/roster.v1.json"
PIN = "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
SCOPED_LORE = "fictional_histories_not_runtime"
SOURCES = {
    "mvd_courtyard": "https://www.mvd.tj/1096-ergashboybacha-ethnographic-house-museum.html",
    "fao_nurseries": "https://www.fao.org/in-action/fao-turkey-partnership/projects/project-detail/en/c/1364840/",
    "fao_tajik_families": "https://www.fao.org/family-farming/detail/en/c/1128092/",
    "unesco_chakan": "https://ich.unesco.org/en/RL/chakan-embroidery-art-in-the-republic-of-tajikistan-01397",
    "unesco_palav": "https://ich.unesco.org/en/RL/oshi-palav-a-traditional-meal-and-its-social-and-cultural-contexts-in-tajikistan-01191",
    "unicef_climate": "https://www.unicef.org/tajikistan/reports/climate-change-education-tajikistan",
}
# Vocabulary only, not actions or routing targets. Neither times, coordinates,
# assets, ownership claims, jobs nor state transitions fit this schema.
TOPICS = {
    "orchard": ("fao_nurseries", "observe_growth", "share_observation"),
    "woodwork": ("mvd_courtyard", "remember_material", "explain_access"),
    "repair": ("fao_tajik_families", "compare_clues", "explain_observation"),
    "food": ("unesco_palav", "remember_food_culture", "share_observation"),
    "weather": ("unicef_climate", "compare_environment", "share_observation"),
    "water": ("fao_tajik_families", "remember_water_context", "compare_clues"),
    "craft": ("unesco_chakan", "remember_pattern", "explain_observation"),
    "learning": ("unicef_climate", "ask_question", "explain_observation"),
    "notes": ("unicef_climate", "clarify_message", "compare_clues"),
    "neighbors": ("mvd_courtyard", "listen_to_memory", "clarify_message"),
}
SEASONS = {"spring", "summer", "autumn", "winter"}
CYRILLIC = re.compile(r"[\u0400-\u04FF]")


class InvalidHistory(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise InvalidHistory(message)


def unique_json(raw):
    require(0 < len(raw) <= 512 * 1024, "unexpected JSON size")
    def object_pairs(pairs):
        out = {}
        for key, value in pairs:
            require(key not in out, f"duplicate JSON key: {key}")
            out[key] = value
        return out
    return json.loads(raw, object_pairs_hook=object_pairs)


def keys(row, needed, label):
    require(isinstance(row, dict) and set(row) == set(needed.split()), f"unexpected fields: {label}")


def prose(text, minimum, maximum, seen, section):
    require(isinstance(text, str) and minimum <= len(text) <= maximum
            and text == text.strip() == unicodedata.normalize("NFC", text)
            and text.isprintable() and len(CYRILLIC.findall(text)) >= minimum // 2
            and "http:" not in text and "https:" not in text,
            f"invalid original Tajik text: {section}")
    normalized = " ".join(re.findall(r"[^\W_]+", text.casefold(), re.UNICODE))
    require(normalized not in seen, f"duplicate prose: {section}")
    seen.add(normalized)


def explicit_names(text, residents):
    # Exact proper-name tokens in local prose; a spelling with a missing
    # or extra Cyrillic macron must not silently lose a witness. This is
    # not semantic recognition of an implied or prospective participant.
    def fold(name):
        return "".join(ch for ch in unicodedata.normalize("NFD", name.casefold())
                       if not unicodedata.combining(ch))
    by_spelling = {person["name"]: pid for pid, person in residents.items()}
    close_spellings = {fold(name) for name in by_spelling}
    found = set()
    for token in re.findall(r"[^\W\d_]+", text, flags=re.UNICODE):
        if token in by_spelling:
            found.add(by_spelling[token])
        elif token[0].isupper() and fold(token) in close_spellings:
            raise InvalidHistory(f"noncanonical resident name spelling: {token}")
    return found


def source_places(root):
    """Check small allowlists against the authored game data without running Godot."""
    village = (root / "game/village_layout.gd").read_text(encoding="utf-8")
    village_points = re.search(r"(?s)static func points\(\).*?return result", village)
    require(village_points is not None, "missing Sarband layout markers")
    names = set(re.findall(r'"id"\s*:\s*"([a-z_]+)"', village_points[0]))
    require({"village", "teahouse"} <= names, "unsupported Sarband marker")

    rural = (root / "game/rural_layout.gd").read_text(encoding="utf-8")
    villages = re.search(r"(?ms)^const VILLAGES\s*:=\s*(\[.*?^\])", rural)
    require(villages is not None, "missing rural site table")
    records = ast.literal_eval(re.sub(r"\b(?:Vector2|Rect2i)(?=\()", "", villages[1]))
    services = {s["id"]: s["service"] for s in records}
    require(services.get("bogiston") == "bakery" and services.get("chashmasor") == "workshop",
            "unsupported rural service anchor")
    landmarks = re.search(r"(?ms)^const BASE_LANDMARKS\s*:=\s*(\[.*?^\])", rural)
    require(landmarks is not None, "missing rural landmark table")
    regional = set(re.findall(r'"id"\s*:\s*"([a-z_]+)"', landmarks[1]))
    require({"farm", "orchard"} <= regional, "unsupported Bogiston markers")
    return {
        "sarband": {"village", "teahouse"},
        "bogiston": {"bogiston", "bakery", "orchard", "farm"},
        "chashmasor": {"chashmasor", "workshop"},
    }


def load(root):
    roster_bytes = (root / ROSTER).read_bytes()
    require(sha256(roster_bytes).hexdigest() == PIN, "canonical roster differs from reviewed authoring dependency")
    return unique_json((root / DATA).read_bytes()), unique_json(roster_bytes), source_places(root)


def validate(value, roster, places):
    keys(value, "schema_version scope roster_source_sha256 locale regional_context households", "history root")
    require(type(value["schema_version"]) is int and value["schema_version"] == 1
            and value["scope"] == SCOPED_LORE and value["locale"] == "tg-TJ"
            and value["roster_source_sha256"] == PIN, "wrong scope, locale, schema or roster identity")
    require(value["regional_context"] == SOURCES, "unreviewed regional source")
    require(roster["population_id"] == "orom_rural_roster" and roster["schema_version"] == 1,
            "wrong canonical population")
    canonical = {x["id"]: x for x in roster["households"]}
    rows = value["households"]
    require(len(canonical) == len(roster["households"]) == 40 and isinstance(rows, list) and len(rows) == 40,
            "exactly 40 authored household records required")
    seen_households, seen_events, seen_hooks, seen_text = set(), set(), set(), set()
    count = Counter()
    for row in rows:
        keys(row, "household_id site_id home_context title_tg topic context_sources kin_reference events resident_threads planning_hooks",
             "household history")
        hid = row["household_id"]
        require(isinstance(hid, str) and hid in canonical and hid not in seen_households, "unknown or duplicate household")
        seen_households.add(hid)
        authoritative = canonical[hid]
        site = authoritative["site_id"]
        require(row["site_id"] == site and site in places, f"site mismatch: {hid}")
        require(row["home_context"] == authoritative["home_binding"], f"unsupported home/placement: {hid}")
        linked = row["home_context"]["state"] == "existing_home"
        count["linked" if linked else "unplaced"] += 1
        prose(row["title_tg"], 12, 110, seen_text, hid+" title")
        topic = row["topic"]
        require(isinstance(topic, str) and topic in TOPICS, f"unknown theme: {hid}")
        source, a_intent, b_intent = TOPICS[topic]
        require(row["context_sources"] == [source], f"context source mismatch: {hid}")
        require(row["kin_reference"] in authoritative["family_edges"], f"unsupported kin edge: {hid}")
        count["relationship_records"] += 1
        people = {m["id"]: m for m in authoritative["members"]}
        threads = row["resident_threads"]
        require(isinstance(threads, list) and len(threads) == len(people), f"missing resident perspectives: {hid}")
        seen_people = set()
        for thread in threads:
            keys(thread, "resident_id age_years day_role life_stage perspective_tg", "resident perspective")
            who = thread["resident_id"]
            require(isinstance(who, str) and who in people and who not in seen_people,
                    f"unknown, duplicate or foreign resident: {hid}")
            seen_people.add(who)
            member = people[who]
            require(type(thread["age_years"]) is int
                    and all(thread[field] == member[field] for field in ["age_years", "day_role", "life_stage"]),
                    f"identity age, role or life-stage drift: {who}")
            prose(thread["perspective_tg"], 38, 240, seen_text, who)
            explicit_names(thread["perspective_tg"], people)
            count["resident_threads"] += 1

        events = row["events"]
        require(isinstance(events, list) and len(events) == 2, f"exactly two ordered histories required: {hid}")
        older_than = 81
        for tag, event in zip(("_memory", "_followup"), events, strict=True):
            keys(event, "id season years_ago location member_ids text_tg", "past event")
            eid, when = event["id"], event["years_ago"]
            require(eid == hid+tag and eid not in seen_events, f"wrong or duplicate event ID: {hid}")
            seen_events.add(eid)
            require(type(when) is int and 1 <= when < older_than and event["season"] in SEASONS,
                    f"future or out-of-order memory: {eid}")
            older_than = when
            keys(event["location"], "site_id anchor", "symbolic source geography")
            loc = event["location"]
            require(loc["site_id"] == site and loc["anchor"] in places[site], f"unsupported location: {eid}")
            actors = event["member_ids"]
            require(isinstance(actors, list) and 1 <= len(actors) <= len(people)
                    and all(isinstance(pid, str) and pid in people for pid in actors)
                    and len(set(actors)) == len(actors), f"mixed-household or repeated witness: {eid}")
            require(tag != "_memory" or set(row["kin_reference"][1:]) <= set(actors),
                    f"earlier storytellers do not support kin reference: {eid}")
            require(all(people[pid]["age_years"]-when >= 4 for pid in actors),
                    f"witness too young or not yet born: {eid}")
            prose(event["text_tg"], 70, 440, seen_text, eid)
            require(explicit_names(event["text_tg"], people) <= set(actors),
                    f"named resident not declared as a witness: {eid}")
            count["events"] += 1

        hooks = row["planning_hooks"]
        require(isinstance(hooks, list) and len(hooks) == 2, f"expected two advisory hooks: {hid}")
        for suffix, intent, event, hook in zip(("_seed_a", "_seed_b"), (a_intent,b_intent), events, hooks, strict=True):
            keys(hook, "id resident_id memory_id intent", "advisory planning hook")
            require(hook["id"] == hid+suffix and hook["id"] not in seen_hooks
                    and hook["memory_id"] == event["id"] and hook["resident_id"] in event["member_ids"]
                    and hook["intent"] == intent, f"unsupported planning hook: {hid}")
            seen_hooks.add(hook["id"])
            count["planning_hooks"] += 1

    require(count == {"linked": 12, "unplaced": 28, "relationship_records": 40,
                      "resident_threads": 159, "events": 80, "planning_hooks": 80},
            "authored/pinned aggregate changed")
    return {"households": len(seen_households), **count, "regional_context_sources": len(SOURCES),
            "advisory_only": True, "runtime_verified": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        result = validate(*load(args.repo))
    except (ValueError, KeyError, TypeError, OSError, SyntaxError, RecursionError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
