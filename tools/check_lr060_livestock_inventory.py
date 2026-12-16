#!/usr/bin/env python3
"""Validate LR-060 authored livestock candidates, never runtime livestock."""
import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
ROSTER_PATH = "assets/population/roster.v1.json"
MANIFEST_PATH = "assets/livestock/lr060_inventory.v1.json"
ROSTER_SHA256 = "31a502f2d08715d2af52ce2b4354905d59e54dc4de2a26be033cdb702898ab2e"
ROSTER_COMMIT = "91f4a89b9bd76b03222dabbb6bf5aa4037acbc25"
BOUND = 256_000
OWNERS = {
    "family_01", "family_02", "family_03", "bog_family_01", "bog_family_02",
    "bog_family_03", "cha_family_01", "cha_family_02", "cha_family_03",
    "household_p021", "household_p022", "household_p023",
}
REQUESTED = {"cattle", "sheep", "goat", "chicken", "domestic_duck", "domestic_goose",
             "turkey", "donkey", "horse", "dog", "cat"}
EXPECTED_CHECKLIST = REQUESTED | {"house_sparrow", "mallard", "white_wagtail",
                                  "eurasian_magpie", "yak", "rabbit"}
SOURCE_HOSTS = {"climate.stat.tj", "www.unicef.org", "www.fao.org", "microdata.worldbank.org",
                "www.ifad.org", "ncz.tj", "mmih.adlia.tj", "www.keybiodiversityareas.org",
                "www.woah.org"}
STATUSES = {"core_candidate", "limited_candidate", "catalogue_only", "ambient_only", "research_hold"}
ROLES = {"livestock", "poultry", "companion", "working", "wild", "unresolved"}
LEVELS = {"regional_survey", "documented_household", "historical_category_only",
          "historical_and_grouped", "settlement_category_only", "site_inventory",
          "historical_national_only", "mixed_taxon_question"}
# Numerical bounds below are fictional game-layout guards, not farming advice,
# code compliance, or veterinary recommendations. Floor/run caps use capacity
# (not just occupied stalls), with a conservative adult-space design allowance.
# kind, run, allowed youth, adult min, count cap, inside/run m2 per slot, gate min,
# range cap, feed, dependency policy, water marker, dependent cap per guardian.
POLICY = {
    "cattle": ("dry_cow_calf_stall", "tall_fenced_yard", "calf", 1, 2, 5.0, 12.0, 1.6, 32,
               "hay_and_cut_forage", "calf_dam_follow", "protected_trough", 1),
    "sheep": ("ventilated_sheep_shed", "dry_group_run", "lamb", 2, 4, 1.8, 5.0, 1.0, 24,
              "hay_and_cut_forage", "lamb_dam_follow", "shallow_trough", 2),
    "goat": ("raised_dry_goat_shed", "secure_group_run", "kid", 2, 4, 1.8, 5.0, 1.0, 24,
             "browse_and_hay", "kid_dam_follow", "shallow_trough", 2),
    "chicken": ("secure_dry_coop", "covered_separate_poultry_run", "chick", 2, 6, .5, 2.0, .6, 14,
                "hen_feed_and_chick_section", "chick_brood_guardian", "chick_safe_drinker", 3),
    "domestic_duck": ("dry_duck_house", "separate_duck_run", None, 2, 4, .8, 3.0, .7, 16,
                      "duck_feed_separate", "adult_flock", "separate_drinker_and_head_dip_basin", 0),
    "dog": ("shaded_dog_retreat", "supervised_companion_yard", None, 1, 1, 2.5, 8.0, .8, 9,
            "companion_feed", "adult_with_caregiver", "clean_bowl", 0),
    "cat": ("quiet_high_cat_refuge", "enclosed_companion_yard", None, 1, 1, 2.5, 6.0, .6, 7,
            "companion_feed", "adult_with_refuge", "clean_bowl", 0),
}
WITNESS_PINS = {
    "existing_goats_and_sparrows": (30, "e9421b6f6cc0d0ed65f31fcba5396abb15728cd9",
                                   "preserve_existing", {"goat", "house_sparrow"}),
    "lakeside_ducks": (24, "37465aae411e7881ca2097d83fcdef7cb8f7c69d",
                       "review_draft_witness", set()),
    "sarband_hens": (50, "5f7a54d01ff3e8f07e083f2ccee835fbaa1d84bb",
                      "review_draft_witness", {"chicken"}),
}


class Rejected(ValueError):
    pass


def need(ok, reason):
    if not ok:
        raise Rejected(reason)


def keys(data, allowable, reason):
    need(isinstance(data, dict) and data.keys() == set(allowable.split()), reason)


def is_int(value, low, high):
    return type(value) is int and low <= value <= high


def number(value, low, high):
    return (type(value) in (int, float) and low <= value <= high
            and math.isfinite(value))


def note(value):
    return isinstance(value, str) and 0 < len(value.strip()) <= 500


def object_unique(items):
    result = {}
    for key, value in items:
        need(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def parse(raw):
    need(isinstance(raw, bytes) and 0 < len(raw) <= BOUND, "input size bound")
    try:
        return json.loads(raw.decode("utf-8"), object_pairs_hook=object_unique,
                          parse_constant=lambda _: need(False, "non-finite JSON"))
    except (UnicodeError, RecursionError, json.JSONDecodeError):
        raise Rejected("invalid JSON") from None


def get_roster(raw, pin):
    need(hashlib.sha256(raw).hexdigest() == pin, "unapproved roster bytes")
    r = parse(raw)
    need(r.get("population_id") == "orom_rural_roster" and r.get("schema_version") == 1,
         "roster schema")
    rows = {x["id"]: x for x in r["households"]}
    need(len(rows) == len(r["households"]) == 40, "roster household cardinality")
    return rows


def citation_list(values, available, required):
    return (isinstance(values, list) and (bool(values) or not required)
            and all(isinstance(x, str) and x in available for x in values)
            and len(values) == len(set(values)))


def review_catalogue(data):
    sources, species = data["sources"], data["species"]
    need(isinstance(sources, dict) and 8 <= len(sources) <= 24, "source inventory")
    for ref, row in sources.items():
        keys(row, "title url scope limits", "source fields")
        need(all(note(v) for v in row.values()), "source text")
        uri = urlsplit(row["url"])
        need(uri.scheme == "https" and uri.hostname in SOURCE_HOSTS and not uri.username
             and not uri.password and uri.path, "unrecognized source URL")
    need(isinstance(species, dict) and species.keys() == EXPECTED_CHECKLIST, "species scope or exclusions")
    for name, row in species.items():
        keys(row, "label_tg taxon role status evidence_level location_refs care_refs note", "species fields")
        need(all(note(row[k]) for k in ("label_tg", "taxon", "note")), "species text")
        need(row["role"] in ROLES and row["status"] in STATUSES and row["evidence_level"] in LEVELS,
             "species confidence")
        need(citation_list(row["location_refs"], sources, True)
             and citation_list(row["care_refs"], sources, False), "unknown evidence source")
        need((row["role"] == "wild") == (row["status"] == "ambient_only"), "wild visitor ownership")
        need((row["status"] in {"core_candidate", "limited_candidate"}) == (name in POLICY),
             "species eligibility changed without review")
    for name in ("domestic_goose", "yak", "rabbit"):
        need(species[name]["status"] == "research_hold", "research hold dropped")
    for name in ("horse", "donkey", "turkey"):
        need(species[name]["status"] == "catalogue_only", "catalogue-only animal booked")


def review_day(rows):
    need(isinstance(rows, list) and 6 <= len(rows) <= 12, "day timeline count")
    latest = -1
    modes = []
    for row in rows:
        need(isinstance(row, list) and len(row) == 2 and is_int(row[0], 0, 1439)
             and row[0] > latest, "time order")
        latest = row[0]
        need(row[1] in {"shelter", "feed_and_water_check", "bounded_day_yard",
                        "shade_and_water_check", "return_to_shelter"}, "undocumented routine")
        modes.append(row[1])
    need(rows[0] == [0, "shelter"] and modes[-1] == "shelter"
         and modes.count("feed_and_water_check") >= 2 and "shade_and_water_check" in modes
         and modes.count("return_to_shelter") == 1 and "bounded_day_yard" in modes
         and modes.index("bounded_day_yard") < modes.index("return_to_shelter")
         and "bounded_day_yard" not in modes[modes.index("return_to_shelter"):],
         "missing normal yard/feed/return or night closure")


def prior_witnesses(rows):
    need(isinstance(rows, list) and len(rows) == len(WITNESS_PINS), "existing fauna evidence count")
    seen = set()
    for row in rows:
        keys(row, "id kind species_ids pr commit binding_claim", "runtime evidence fields")
        ident = row["id"]
        need(ident in WITNESS_PINS and ident not in seen and note(row["binding_claim"]), "runtime evidence identity")
        seen.add(ident)
        pr, commit, kind, taxa = WITNESS_PINS[ident]
        need((row["pr"],row["commit"],row["kind"]) == (pr,commit,kind)
             and citation_list(row["species_ids"], taxa, bool(taxa))
             and set(row["species_ids"]) == taxa, "runtime witness pin")


def size_pair(values, minimum_area, reason):
    need(isinstance(values, list) and len(values) == 2
         and all(number(x, 1, 20) for x in values) and values[0]*values[1] >= minimum_area, reason)


def review_group(group, fid, species, animal_ids, pen_ids, slots):
    keys(group, "id species_id shelter range care animals", "group shape")
    name = group["species_id"]
    need(name in POLICY and species[name]["status"] in {"core_candidate", "limited_candidate"},
         "unapproved or wild owner allocation")
    gid = "lr060_"+fid+"_"+name
    need(group["id"] == gid, "group owner link")
    kind, day_run, young_stage, min_adults, cap, floor, run, gate, radius, feed, mode, water, brood_cap = POLICY[name]
    shell = group["shelter"]
    keys(shell, "id state kind day_run inside_m outside_m capacity gate_width_m separate_from_other_species dry_resting_area",
         "pen fields")
    need(shell["id"] == gid+"_shelter" and shell["id"] not in pen_ids, "duplicate/shared shelter")
    pen_ids.add(shell["id"])
    need(shell["state"] == "planned_unbuilt" and (shell["kind"],shell["day_run"]) == (kind,day_run)
         and shell["separate_from_other_species"] is True and shell["dry_resting_area"] is True,
         "misrepresented pen or skipped dry species isolation")
    n = shell["capacity"]
    need(is_int(n, min_adults, cap) and number(shell["gate_width_m"], gate, 3.0), "proposed capacity or gate")
    size_pair(shell["inside_m"], n*floor, "indoor capacity floor")
    size_pair(shell["outside_m"], n*run, "outdoor capacity floor")
    outing = group["range"]
    keys(outing, "mode radius_m no_road_or_river_crossing weather_fallback", "range fields")
    need(outing["mode"] == "fenced_day_yard" and number(outing["radius_m"], 3, radius)
         and outing["no_road_or_river_crossing"] is True and outing["weather_fallback"] == "stay_at_shelter",
         "unsafe stated range or no weather fallback")
    care = group["care"]
    keys(care, "feed young_feed_separated water dependent_policy", "care fields")
    need(care["feed"] == feed and care["dependent_policy"] == mode, "wrong feed or age policy")
    keys(care["water"], "kind clean_drinking_access locations", "drinker fields")
    need(care["water"] == {"kind":water, "clean_drinking_access":"continuous",
                           "locations":["shelter","day_yard"]}, "no independent clean water access")
    animals = group["animals"]
    need(isinstance(animals,list) and min_adults <= len(animals) <= n, "overcapacity or singleton group")
    herd = {}
    for i, animal in enumerate(animals,1):
        keys(animal, "id life_stage sex guardian_id appearance_slot", "animal fields")
        aid = animal["id"]
        need(aid == gid+"_"+f"{i:02}" and aid not in animal_ids, "duplicate/foreign animal ID")
        animal_ids.add(aid)
        herd[aid] = animal
        life = animal["life_stage"]
        need(life == "adult" or (young_stage is not None and life == young_stage), "impossible age stage")
        need(animal["sex"] in {"female","male","unspecified"}, "animal sex marker")
        slot = animal["appearance_slot"]
        if name == "cattle":
            need(isinstance(slot, str) and re.fullmatch(life+r"_0[1-4]",slot)
                 and slot not in slots, "duplicate/missing proposed cattle appearance slot")
            slots.add(slot)
        else:
            need(slot is None, "non-cattle appearance asset implied")

    juveniles = 0
    followers = Counter()
    for animal in animals:
        guardian = animal["guardian_id"]
        if animal["life_stage"] == "adult":
            need(guardian is None, "adult assigned a dam")
            continue
        juveniles += 1
        need(isinstance(guardian,str) and guardian in herd and herd[guardian]["life_stage"] == "adult"
             and herd[guardian]["sex"] == "female", "missing same-pen adult dam/brood guardian")
        followers[guardian] += 1
        need(followers[guardian] <= brood_cap, "too many dependants per guardian")
    need(len(animals)-juveniles >= min_adults, "group companionship shortfall")
    need(care["young_feed_separated"] is bool(juveniles), "young feed separation mismatch")
    if name == "cattle":
        need(len(animals) == 2 and juveniles == 1, "expected one cow and calf")
    return name, len(animals)


def validate(raw, roster_raw):
    roster = get_roster(roster_raw, ROSTER_SHA256)
    doc = parse(raw)
    keys(doc, "schema_version population_id intent roster sources species daily_minutes households prior_witnesses",
         "inventory fields")
    need(type(doc["schema_version"]) is int and doc["schema_version"] == 1
         and doc["population_id"] == "orom_lr060_livestock_plan"
         and doc["intent"] == "design_only_never_spawn", "runtime activation not authorized")
    need(doc["roster"] == {"path":ROSTER_PATH,"commit":ROSTER_COMMIT,"sha256":ROSTER_SHA256}, "roster provenance")
    review_catalogue(doc)
    review_day(doc["daily_minutes"])
    prior_witnesses(doc["prior_witnesses"])
    need(isinstance(doc["households"],list) and len(doc["households"]) == len(OWNERS), "twelve planned owners")
    owners, linked, unplaced, homes = set(), [], [], set()
    animal_ids, pen_ids, slots = set(), set(), set()
    counts = Counter()
    for h in doc["households"]:
        keys(h,"household_id site_id home_binding caretaker_id readiness groups","owner fields")
        fid = h["household_id"]
        need(fid in OWNERS and fid not in owners and fid in roster, "unknown or duplicate household")
        owners.add(fid)
        source = roster[fid]
        need(h["site_id"] == source["site_id"], "site not from roster")
        expect = source["home_binding"]
        need(h["home_binding"] == {"state":expect["state"],"home_id":expect.get("home_id")},
             "invented home binding or plot")
        need(h["readiness"] == "unplaced_livestock_plan", "runtime readiness claimed through design")
        hid = h["home_binding"]["home_id"]
        if expect["state"] == "existing_home":
            need(isinstance(hid,str) and hid and hid not in homes, "duplicate home link")
            homes.add(hid)
            linked.append(fid)
        else:
            need(expect["state"] == "awaiting_placement" and hid is None, "unplaced home fabricated")
            unplaced.append(fid)
        need(any(m["id"] == h["caretaker_id"] and is_int(m["age_years"],18,120)
                 and m["life_stage"] in {"adult","elder"} for m in source["members"]),
             "caretaker is not an adult of the same household")
        gs = h["groups"]
        need(isinstance(gs,list) and 1 <= len(gs) <= 2, "household draft group budget")
        assigned = set()
        for group in gs:
            name, count = review_group(group,fid,doc["species"],animal_ids,pen_ids,slots)
            need(name not in assigned, "duplicate household species group")
            assigned.add(name)
            counts[name] += count
        need(bool(assigned & {"cattle","sheep","goat","chicken","domestic_duck"}),
             "no productive livestock group for household target")

    need(set(counts) == set(POLICY) and slots == {f"{age}_{n:02}" for age in ("adult","calf") for n in range(1,5)},
         "proposed coverage or four distinct slots per cattle life stage")
    need(len(linked) == 11 and unplaced == ["household_p023"], "expected eleven linked and one unplaced")
    return {"status":"PLAN_VALID_ONLY","planned_households":len(owners),
            "registry_home_links":len(linked),"unplaced_home_ids":unplaced,
            "planned_enclosures":len(pen_ids),"functional_enclosures_verified":0,
            "planned_individuals":sum(counts.values()),"planned_species_counts":dict(sorted(counts.items())),
            "owned_animals_activated_by_manifest":0,
            "native_evidence":"ABSENT_FOR_THIS_PLAN",
            "strict_blockers":["unplaced household home", "no functional pen or animal ownership runtime receipt",
                               "no ordinary gameplay, save/LAN, handset or signed APK acceptance"]}


def read_small(path):
    with path.open("rb") as src:
        return src.read(BOUND+1)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--inventory",type=Path,default=ROOT/MANIFEST_PATH)
    ap.add_argument("--roster",type=Path,default=ROOT/ROSTER_PATH)
    ap.add_argument("--require-functional",action="store_true",
                    help="refuse this design-only format for any native or release gate")
    a=ap.parse_args(argv)
    try:
        result=validate(read_small(a.inventory),read_small(a.roster))
    except Rejected as ex:
        print(json.dumps({"status":"REJECTED","reason":str(ex)}),file=sys.stderr)
        return 2
    except (OSError,TypeError,KeyError,AttributeError,ValueError,OverflowError):
        print('{"status":"REJECTED","reason":"invalid or unreadable input"}',file=sys.stderr)
        return 2
    if a.require_functional:
        result["status"]="BLOCKED_FUNCTIONAL_EVIDENCE"
    print(json.dumps(result,sort_keys=True))
    return int(a.require_functional)


if __name__ == "__main__":
    raise SystemExit(main())
