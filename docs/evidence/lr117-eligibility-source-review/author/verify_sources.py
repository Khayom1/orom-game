#!/usr/bin/env python3
"""Read exact LR-117 source objects and existing SC-001 audit. Hold mismatched cuts."""
import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
from types import ModuleType

sys.path.insert(0, str(Path(__file__).absolute().parent))
from driving_contract import BYTE_LIMIT, Refusal, dump, eligibility, ident, require, strict_json

OWNER_REQUEST = "160f2253918a6453902e91fdc5f64eccfdea4fdd"
LR116 = "daa731521d09ec7943ef410076bf3375649bfed5"
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
CATALOG = "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
CATALOG_TREE = "3526d7b054fc7a373b76285d54b793f4a68f9497"
PREVIOUS_COMMIT = "c2c9b748545d8a0ff95885ccc45084968d1d7022"
ROSTER_COMMIT = "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
PROPERTY_COMMIT = "dd439782605724289818c4e7c0f1c77fc6721494"
ROSTER_PATH = "assets/population/roster.v1.json"
PROPERTY_PATH = "assets/population/lr068_property.v1.json"
SITES = ("bogiston", "chashmasor", "sarband")
OUTSIDE_CATALOG_SITES = {"lower_valley", "meadow", "orchard", "spring"}
IDENTITY = "812655e282833da6063de2a1b0519f3768e170f9c78c69726357180563120a64"

PINS = {
    "previous": ("9dfcf67d2bb1923ff98533747bcb6a2ab31204c3", "31a502f2d08715d2af52ce2b4354905d59e54dc4de2a26be033cdb702898ab2e"),
    "roster": ("7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0", "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"),
    "property": ("4ea0a7066200d7a6177a68bae5452ff4f38e3ebe", "d3a11f3432cdccb264792b711feea256a6a91410eaf3f84e284a8b335a8d3087"),
    "sc001": ("48bbed8e309fe995ae74aa12520e0cc0f7cb7405", "37a72a5bd56c81ec5fbab540b2ae2b408db08d98c149cbe5b57667f25ab5e64f"),
    "routine_peer": (None, "3716ee107038ad67c2a47f44dd264ac02712c06868c6130a5ed9d34af0c37858"),
}
WORLD = {
    "product": ("game/product_world.gd", "49a3e0b3a8fb4f23fc14817459cea8d159ff931c", "bffc10df8d7a75fbb9783ae477474ee06bea4a3a835357f30ccdb841edfe5511"),
    "village": ("game/village_layout.gd", "51d23fb132b98c6f70a0fb399bcb321d4ed03a45", "6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce"),
    "activity": ("game/resident_activity.gd", "d409af507ffba4e229272fea55e552b4f14e45c8", "a46ff44f379db7409684460160973738d18639513c85f1c83cb1be1a539d2066"),
    "lan": ("game/lan_session.gd", "dbe83464b08577d99fc98d26fded8a4f2b3e10b2", "acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1"),
    "save": ("game/world_save.gd", "18066e9479863defd7d6a8700a25ba9ec8f45153", "4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb"),
    "rural_life": ("game/rural_life.gd", "cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5", "db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea"),
    "delivery": ("game/rural_delivery.gd", "242cc3622c59d7f7ae65f09fd4eb2fc17ad49e4e", "f1ada50e0d319feb1bc8a0d0c35d946c3ae40e799aef01ba3fb7091cde2f61b8"),
}
HISTORY = {
    "catalog": ("game/fleet_parking_catalog.gd", "3728f7ad4330c603f0dfefb4497640f259129c40", "c0db6b7e5d07ee6b827f4ff9921d0ee4a44b221a6cd6905874f8819ba72a1b65"),
    "product": ("game/product_world.gd", "6f01d87889870b2ee6d06f4719cce1cf174a3441", "9f432d95c8d184d0161c75542048c1b2bb1b058c0afc2dc72350cc4c826391d9"),
    "village": WORLD["village"],
    "parking_readme": ("docs/evidence/lr048-parking/README.md", "569194ee876f48bab55d1dfce1d3ef4383e99904", "a63a2a2c27030cc12e17493071ca945605595b22c587d16a6fd82154408ac361"),
}


def blob(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode() + raw).hexdigest()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def verify_bytes(raw, expected_git, expected_sha, label):
    require(0 < len(raw) <= BYTE_LIMIT and sha(raw) == expected_sha
            and (expected_git is None or blob(raw) == expected_git), f"input blob or SHA-256 mismatch: {label}")
    return raw


def directory(path):
    p = Path(path).absolute()
    require(p.is_absolute() and ".." not in p.parts, "noncanonical input path")
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        for name in p.parts[1:]:
            nxt = os.open(name, flags, dir_fd=fd)
            os.close(fd)
            fd = nxt
        return fd
    except Exception:
        os.close(fd)
        raise


def file(path):
    p = Path(path).absolute()
    require(p.name not in {"", ".", ".."}, "invalid input leaf")
    d = directory(p.parent)
    try:
        fd = os.open(p.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=d)
        try:
            before = os.fstat(fd)
            require(stat.S_ISREG(before.st_mode) and 0 < before.st_size <= BYTE_LIMIT,
                    "not a bounded regular input")
            with os.fdopen(os.dup(fd), "rb") as stream:
                raw = stream.read(BYTE_LIMIT + 1)
            after = os.fstat(fd)
            def stamp(st):
                return st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns, st.st_ctime_ns
            require(len(raw) == before.st_size and stamp(before) == stamp(after), "input changed while read")
            return raw
        finally:
            os.close(fd)
    finally:
        os.close(d)


def pinned_file(path, key):
    return verify_bytes(file(path), *PINS[key], key)


def inherit_sc001(raw):
    # Only these exact read-only module bytes may run. Do not call its CLI.
    verify_bytes(raw, *PINS["sc001"], "sc001")
    mod = ModuleType("lr117_exact_sc001_composition")
    namespace = mod.__dict__
    exec(compile(raw, "sc001_exact_composition_snapshot.py", "exec"), namespace)
    return mod


def git_reader(root):
    root = Path(root).absolute()
    d = directory(root / "objects" / "info")
    try:
        for name in ("alternates", "http-alternates"):
            try:
                os.stat(name, dir_fd=d, follow_symlinks=False)
            except FileNotFoundError:
                continue
            raise Refusal("object-store alternates not allowed")
    finally:
        os.close(d)
    env = {"PATH": "/usr/bin:/bin", "LANG": "C", "GIT_OPTIONAL_LOCKS": "0", "GIT_NO_REPLACE_OBJECTS": "1",
           "GIT_NO_LAZY_FETCH": "1", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
           "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "protocol.allow",
           "GIT_CONFIG_VALUE_0": "never", "GIT_CONFIG_KEY_1": "core.hooksPath", "GIT_CONFIG_VALUE_1": "/dev/null"}

    def read(*args):
        result = subprocess.run(["/usr/bin/git", "--no-replace-objects", "--git-dir=" + str(root), *args], env=env,
                                capture_output=True, check=False, timeout=8)
        require(result.returncode == 0 and len(result.stdout) <= BYTE_LIMIT, "exact local Git object unavailable")
        return result.stdout
    return read


def approved_cut(git, rev, tree, group):
    require(git("rev-parse", "--verify", rev + "^{tree}").decode().strip() == tree, "unexpected exact world tree")
    data = {}
    for logical, (path, oid, digest) in group.items():
        require(git("rev-parse", "--verify", rev + ":" + path).decode().strip() == oid, "unexpected exact path blob: " + path)
        size = int(git("cat-file", "-s", oid).decode())
        require(0 < size <= BYTE_LIMIT, "unbounded Git object")
        data[logical] = verify_bytes(git("cat-file", "blob", oid), oid, digest, path).decode("utf-8")
    return data


def count_roster(comp, roster):
    households, membership = comp.roster_index(roster)
    residents = {}
    routine_table = roster["routine_templates"]
    require(type(routine_table) is dict and len(routine_table) == 6, "exact routine template table")
    for rkey, intervals in routine_table.items():
        ident(rkey, "routine ID")
        previous = -1
        require(type(intervals) is list and bool(intervals), "empty routine")
        for record in intervals:
            require(type(record) is list and len(record) == 3, "invalid routine step")
            minute, activity, location = record
            require(type(minute) is int and previous < minute < 1440, "invalid routine minute")
            ident(activity, "activity"); ident(location, "routine location"); previous = minute
        require(intervals[0][0] == 0, "routine coverage is not complete")
    for h in households.values():
        require(h["site_id"] in SITES, "unexpected roster village")
        for row in h["members"]:
            rid = ident(row["id"], "resident ID")
            exact = {"id", "name", "age_years", "life_stage", "day_role", "routine"}
            require(set(row) == exact or set(row) == exact | {"legacy_profile"}, "additional unreviewed roster assertion")
            age = row["age_years"]
            eligible = eligibility(age, None)
            stage = "child" if age < 12 else "adolescent" if age < 18 else "adult" if age < 65 else "elder"
            require(row["life_stage"] == stage and row["routine"] in routine_table, "roster age or routine drift")
            residents[rid] = {"id": rid, "household_id": h["id"], "site": h["site_id"], "age": age,
                              "occupation": ident(row["day_role"], "occupation"), "routine": row["routine"],
                              "explicit_driving_eligibility": None, "policy_eligibility": eligible}
    pairs = "\n".join(sorted(hid + "/" + rid for rid, hid in membership.items())) + "\n"
    require(sha(pairs.encode()) == IDENTITY and len(households) == 40 and len(residents) == 159,
            "stock identities drifted")
    return households, residents


def original_claims(world):
    table = re.search(r"(?ms)^const\s+PARKING\s*:?=\s*\[(.*?)^\]", world["village"])
    require(table is not None, "stock village vehicle table missing")
    claim = re.compile(r'"id"\s*:\s*"([a-z0-9_]+)"\s*,\s*"owner"\s*:\s*"([a-z0-9_]+)"\s*,\s*"home"\s*:\s*"([a-z0-9_]+)"')
    sarband = claim.findall(table[1])
    country = claim.findall(world["product"])
    require(len(sarband) == 2 and len(country) == 1 and 'car.set_meta("vehicle_id","beach")' in world["product"],
            "exact stock placements not recognized")
    out = {vid: (owner, home, site) for site, xs in (("sarband", sarband), ("bogiston", country))
           for vid, owner, home in xs}
    require(len(out) == 3, "stock placement IDs overlap")
    return out


def property_claims(comp, prop, previous, households, people, expected):
    out = {}
    for row in prop["households"]:
        hid = row["household_id"]
        require(row["site_id"] in SITES and hid in previous and hid in households, "unknown property household")
        v = row["vehicles"]
        require(type(v) is dict and set(v) == {"claims", "state"} and type(v["claims"]) is list,
                "ambiguous property vehicle relation")
        if v["claims"]:
            require(v["state"] == "source_bound_side_review", "historical ownership claim unexpectedly promoted")
        else:
            require(v["state"] == "no_private_vehicle_evidence", "unknown empty private list classification")
        for claim in v["claims"]:
            require(type(claim) is dict and set(claim) == {"id", "owner_resident_id", "home_id"}, "new vehicle claim shape")
            vid = ident(claim["id"], "vehicle identity")
            person = people.get(claim["owner_resident_id"])
            home = claim["home_id"]
            site = row["site_id"]
            require(vid not in out and person is not None and person["household_id"] == hid and person["site"] == site,
                    "duplicate vehicle or conflicting holder/household")
            require(comp.home(previous[hid]) == comp.home(row, True) == comp.home(households[hid]) == ("home", home),
                    "known vehicle's source home no longer matches")
            require(expected.get(vid) == (person["id"], home, site), "historical claim not same original stock relation")
            out[vid] = {"vehicle_id": vid,"source_relation_kind": "individual_claim_in_household_context",
                        "household_id": hid, "resident_id": person["id"], "home_id": home, "site": site,
                        "holder_occupation": person["occupation"], "driving_eligibility": person["policy_eligibility"],
                        "authorization": None, "approved_current_right": False}
    require(set(out) == set(expected), "stock vehicle links missing")
    return out


def catalog_records(text, doc, prop):
    pool_table = re.search(r"(?ms)^const BAYS\s*:?=\s*\[(.*?)^\]", text)
    types = re.search(r"(?ms)^const TYPES\s*:?=\s*\{(.*?)^\}", text)
    require(pool_table is not None and types is not None, "historical catalog table not recognized")
    models = set(re.findall(r'(?m)^\s*"([a-z0-9_]+)":\{"model":', types[1]))
    require(len(models) == 6, "historical vehicle body kinds drift")
    pool = {}
    for line in [line.strip() for line in pool_table[1].splitlines() if line.strip()]:
        fields = re.fullmatch(r'\{"id":"([a-z0-9_]+)","kind":"([a-z0-9_]+)","site":"([a-z0-9_]+)".*\},?', line)
        require(fields is not None, "historical pool row syntax drift")
        vid, kind, site = fields.groups()
        require(vid not in pool and kind in models and site in set(SITES) | OUTSIDE_CATALOG_SITES, "unknown catalog identity")
        pool[vid] = {"vehicle_id": vid, "site": site, "historical_body_kind": kind,
                     "vehicle_relation": "historical_pool_unassigned", "service_type": None, "authorization": None}
    unassigned = prop["unassigned_shared_vehicle_ids"]
    require(set(unassigned) == {"beach", "community_pool"} and unassigned["beach"] == ["beach"] and
            len(pool) == 17 and sorted(pool) == sorted(unassigned["community_pool"]), "historical pool/property mismatch")
    require("21 physical instances across seven" in doc and
            "starting location between neighborhood inspections" in doc and
            "does not verify\nsimultaneous multi-device" in doc, "old across-visit evidence changed")
    return pool


def describe_pin(commit, path, values):
    return {"commit": commit, "path": path, "git_blob": values[0], "sha256": values[1]}


def qualify_report(comp, prior, roster, prop, recent, history, routine_peer):
    old_h, old_p = count_roster(comp, prior)
    h, people = count_roster(comp, roster)
    require(old_p == people, "resident ownership context or occupation drift")
    audit = comp.audit(prior, roster, prop, PINS["previous"][0], PINS["roster"][0], PINS["property"][0])
    require(not audit["composition_compatible"] and not audit["ownership_granted"] and not audit["runtime_verified"],
            "prior SC-001 strict audit has changed disposition")
    require(audit["counts"]["previous_linked_homes"] == 11 and audit["counts"]["property_linked_homes"] == 11 and
            audit["counts"]["candidate_linked_homes"] == 12, "old/current home counts drift")
    by_code = {x["code"]: x for x in audit["findings"]}
    require(len(audit["findings"]) == 2 and set(by_code) == {"PROPERTY_ROSTER_PIN_MISMATCH", "HOME_BINDING_DRIFT"} and
            by_code["HOME_BINDING_DRIFT"]["household_id"] == "household_p023" and
            tuple(by_code["HOME_BINDING_DRIFT"]["candidate_binding"]) == ("home", "bog_infill_03"),
            "prior exact two SC-001 holds changed")
    # Confirm property *still pins* each original historic cut. Reads above do
    # not rewrite that pin or treat matching IDs as today's authority.
    evidence = prop["evidence_pins"]
    for row, key in (("fleet_main", "product"), ("fleet_sarband", "village"), ("fleet_catalog", "catalog")):
        path, oid, _ = HISTORY[key]
        require(evidence[row] == {"path": path, "commit": CATALOG, "blob": oid}, "historical property source pin mismatch")
    require(evidence["roster"] == {"path": ROSTER_PATH, "commit": PREVIOUS_COMMIT, "blob": PINS["previous"][0]},
            "SC-001 property roster was silently repinned")
    claims = original_claims(recent)
    require(original_claims(history) == claims, "original links changed between the fleet cuts")
    owned = property_claims(comp, prop, old_h, h, people, claims)
    pool = catalog_records(history["catalog"], history["parking_readme"], prop)
    require(not set(pool) & set(owned) and "beach" not in set(owned) | set(pool), "overlapping private/pool/shared vehicle identities")
    require('const ACTOR:="bog_aziz"' in recent["delivery"] and 'const CAR:="bogiston_pickup"' in recent["delivery"] and
            "func _local_loop" in recent["delivery"] and "func _grant_loan(peer_id: int,owner_id: String)" in recent["product"] and
            'get_meta("npc_driver_reserved","")' in recent["product"] and "func tick(delta: float)" in recent["activity"],
            "exact legacy cargo, resident and fleet authority boundaries drifted")
    require(routine_peer["stock_commit"] == STOCK and routine_peer["roster_blob"] == PINS["roster"][0] and
            routine_peer["status"] == "HOLD_SOURCE_ONLY_DECIMAL_EDGE_FOUND" and
            not routine_peer["authority"]["can_mount"], "routine's independent native hold changed")
    buckets = {}
    for site in SITES:
        p = [v for v in people.values() if v["site"] == site]
        occupations = Counter(z["occupation"] for z in p)
        status = Counter("unknown" if z["policy_eligibility"] is None else "eligible" if z["policy_eligibility"] else "ineligible"
                         for z in p)
        pv = [v for v in owned.values() if v["site"] == site]
        ph = [v for v in pool.values() if v["site"] == site]
        buckets[site] = {"residents": len(p), "adults": sum(z["age"] >= 18 for z in p),
                         "under_18": sum(z["age"] < 18 for z in p),
                         "driving_eligibility": {"eligible_explicit": status["eligible"], "ineligible_by_under_18_rule": status["ineligible"],
                                                 "adult_ineligible_explicit": 0, "adult_unknown": status["unknown"]},
                         "occupation_rows_not_driver_or_vehicle_counts": {"transport": occupations["transport"],
                                                                          "minibus_service": occupations["minibus_service"]},
                         "private_vehicle_source_claims": len(pv), "household_vehicle_title_records": 0,
                         "service_vehicle_assignment_records": 0, "current_pool_assignment_records": 0,
                         "historic_pool_catalog_bays_unassigned": len(ph),
                         "historic_minibus_body_models_not_active_service": sum(v["historical_body_kind"] == "minibus" for v in ph),
                         "active_service_count_unknown": True,
                         "service_type_assignment_records": {"taxi": 0, "minibus": 0},
                         "authorized_driver_vehicle_records": 0, "documented_trip_grants": 0,
                         "unresolved": {"adult_eligibility": status["unknown"], "private_claims_without_current_use": len(pv),
                                        "transport_role_without_driving_eligibility": sum(z["policy_eligibility"] is None and
                                            z["occupation"] in {"transport", "minibus_service"} for z in p),
                                        "stale_household_home_bindings": int(site == "bogiston")}}
    require(sum(x["under_18"] for x in buckets.values()) == 75 and
            sum(x["driving_eligibility"]["adult_unknown"] for x in buckets.values()) == 84,
            "minors and adult unresolved tally drift")
    require([buckets[s]["occupation_rows_not_driver_or_vehicle_counts"] for s in SITES] ==
            [{"transport": 0, "minibus_service": 0}, {"transport": 2, "minibus_service": 1},
             {"transport": 2, "minibus_service": 1}], "transport occupation source tallies drift")
    sources = {mode: {key: describe_pin(commit, tup[0], tup[1:]) for key, tup in snapshot.items()}
               for mode, commit, snapshot in (("public90", STOCK, WORLD), ("historic38", CATALOG, HISTORY))}
    sources.update(previous_roster=describe_pin(PREVIOUS_COMMIT, ROSTER_PATH, PINS["previous"]),
                   later_roster=describe_pin(ROSTER_COMMIT, ROSTER_PATH, PINS["roster"]),
                   legacy_property=describe_pin(PROPERTY_COMMIT, PROPERTY_PATH, PINS["property"]),
                   sc001_composition={"git_blob": PINS["sc001"][0], "sha256": PINS["sc001"][1]},
                   lr116_routine_peer_sha256=PINS["routine_peer"][1])
    return {"schema": "orom.lr117.exact-source-status/1", "classification": "HOLD_PROPERTY_ROSTER_PIN_DRIFT_NO_PROMOTION",
            "owner_requests": {"LR-117": OWNER_REQUEST, "LR-116": LR116},
            "stock_tree": TREE, "historical_catalog_tree": CATALOG_TREE, "source_pins": sources,
            "totals": {"residents": len(people), "adults_eligibility_unknown": 84, "under_18_ordinary_driving_ineligible": 75,
                       "explicit_eligible": 0, "explicit_ineligible_adults": 0, "transport_occupation": 4,
                       "minibus_service_occupation": 2, "source_stock_vehicle_placements": len(owned)+1,
                       "source_stock_private_claims": len(owned), "source_stock_shared_beach_not_village_assigned": 1,
                       "historical_38_pool_bays_only": len(pool), "historical_total_across_visits_not_current": len(pool)+len(owned)+1,
                       "historical_pool_bays_outside_roster_villages": sum(v["site"] not in SITES for v in pool.values()),
                       "active_vehicle_count_or_public_service_availability_unknown": True},
            "villages": buckets, "private_source_claims": owned, "historical_pool_records_only": pool,
            "stock_shared_beach": {"vehicle_id": "beach", "assigned_resident": None, "service_type": None,
                                   "authorization_claimed": False, "assigned_village": None},
            "composition_gate_inherited_verbatim": audit,
            "existing_special_case": {"actor_id": "bog_aziz", "vehicle_id": "bogiston_pickup",
                                      "classification": "source_authored_local_cargo_not_public_passenger_service",
                                      "does_not_establish_general_driving_eligibility_or_current_operation": True},
            "eligible_unknown_and_unsupported_relationships_not_inferred": True,
            "no_auto_dispatch_or_walking_route_or_passenger_seat_inferred": True,
            "authority": {"saves_read_or_changed": False, "stock_changed": False, "sc001_changed": False,
                          "native_measured": False, "game_opened": False, "world_routines_integrated": False,
                          "loans_or_reservations_or_dispatch_created": False, "runtime_permissions_granted": False,
                          "deploy_pr_ci_apk_or_external_write": False}}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    for option in ("previous", "roster", "property", "sc001", "routine-peer", "stock-git"):
        p.add_argument("--" + option, required=True, type=Path)
    args = p.parse_args(argv)
    try:
        git = git_reader(args.stock_git)
        prior = strict_json(pinned_file(args.previous, "previous"))
        roster = strict_json(pinned_file(args.roster, "roster"))
        prop = strict_json(pinned_file(args.property, "property"))
        comp = inherit_sc001(pinned_file(args.sc001, "sc001"))
        peer = strict_json(pinned_file(args.routine_peer, "routine_peer"))
        recent = approved_cut(git, STOCK, TREE, WORLD)
        history = approved_cut(git, CATALOG, CATALOG_TREE, HISTORY)
        result = qualify_report(comp, prior, roster, prop, recent, history, peer)
    except (Refusal, ValueError, TypeError, KeyError, AttributeError, OSError, RecursionError, subprocess.SubprocessError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    sys.stdout.write(dump(result))
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
