"""Exact-source compilation for the bounded LR-118 fictional fixture."""
import hashlib
import json
import re
from types import MappingProxyType

from household_scope import (Catalog, Resident, StockHome, _CATALOG_SEAL, HISTORICAL,
                             SITES, P023, is_id, whole)

# Local frozen materialization read by the verifier, not by the pure policy.
# (bytes, SHA-256, SHA-1 Git blob preimage); no Git process and no network.
LOCKS = MappingProxyType({
    "canon/roster.v1.json": (43112,"5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298","7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"),
    "canon/rural_home_plots.gd": (9197,"de3b66f6ee03e31ed0dbae43576f894198b3f53af80ff0ff7f6d4d1039157fb9","870bc3b11228538cc36c0acf0bd657d8b723c0ba"),
    "canon/bogiston_p023_home.gd": (7928,"a4964ea75fb87bfa83bd2854e020bb1b856421b3e106d6bc53a2baeb21b96a41","39d5387244ea1eea582305d71ae207cd79af45bb"),
    "game/rural_profiles.gd": (3547,"e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d","8b47994b494d00da86306b1e89550546bb50d8bc"),
    "game/rural_layout.gd": (21327,"f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9","9365c7a890a4db64a0b497e1300f4cdf64c15c48"),
    "game/rural_anchors.gd": (8093,"d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08","a5edddadcb965966cfd486ade0e2e18bea0a62e7"),
    "game/rural_life.gd": (55467,"db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea","cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5"),
    "game/rural_residents.gd": (9747,"4760bed04cb7bfe7011d234ec24eb2ba0040ee641784252d6f36463713532ccb","f0db6ae43a335579b6c07f6d4d44a64e78c687b1"),
    "game/rural_resident.gd": (778,"cc4d46a3d7479506f5a2b0bd3d607b522429af4ba89b8b05d92a99b123e3db13","64261fbea89a434f4c512c09dd50fc46f8140aae"),
    "game/village_layout.gd": (1747,"6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce","51d23fb132b98c6f70a0fb399bcb321d4ed03a45"),
    "game/village_residents.gd": (33856,"101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8","ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6"),
    "game/village_resident.gd": (4029,"7f590b8543f5aba6aa58806689126044f4314bc4193b9790aab827937e65d55b","df9c3d2bebd9e60fc8cb4273642ce2071212b388"),
    "game/settlement.gd": (30759,"faeb661ac85296ef1e3f7035eb840c26ceb6009da3b09bfffae92ce59e6c5f03","003078c16e148d8c7c7b2734e6f79cf93f2d4276"),
    "game/dialogue.gd": (4131,"6ef4f6e350867df105150db40ee42c4ac9ba70ca72dc646b9aaec8a56b30b05b","da6eda51185401c3a3f58f456108900048f5a51c"),
})
# Each pair lists (other's role viewed from left, other's role viewed from right).
ROLES = MappingProxyType({"partner": ("partner", "partner"), "sibling": ("sibling", "sibling"),
                         "parent_of": ("child", "parent"), "guardian_of": ("ward", "guardian"),
                         "grandparent_of": ("grandchild", "grandparent")})


class SourceRefused(ValueError):
    pass


def need(value, message):
    if not value:
        raise SourceRefused(message)


def _pairs(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, "duplicate JSON field")
        result[key] = value
    return result


def _constant(_):
    raise SourceRefused("non-JSON constant")


def decode_roster(wire):
    return json.loads(wire.decode("utf-8"), object_pairs_hook=_pairs, parse_constant=_constant)


def _band(age):
    return "child" if age < 12 else "adolescent" if age < 18 else "adult" if age < 65 else "elder"


def _project_roster(document):
    """Narrow decoder only after an exact pin; not a general roster validator."""
    need(type(document) is dict and type(document.get("schema_version")) is int
         and document["schema_version"] == 1 and document.get("population_id") == "orom_rural_roster"
         and type(document.get("households")) is list, "unsupported exact roster shape")
    people, pair_roles, home_catalog, legacy = {}, {}, {}, {}
    household_ids, home_ids, seen_edges = set(), set(), set()
    for h in document["households"]:
        hid, site, members = h["id"], h["site_id"], h["members"]
        need(is_id(hid) and hid not in household_ids and type(site) is str and site in SITES, "household identity")
        need(type(members) is list and members and type(h["family_edges"]) is list, "household rows")
        household_ids.add(hid)
        binding = h["home_binding"]
        if binding.get("state") == "existing_home":
            home = binding.get("home_id")
            need(set(binding) == {"state", "home_id"} and is_id(home) and home not in home_ids, "home identity")
            home_ids.add(home)
            home_catalog[home] = (site, hid)
        else:
            home = None
            need(set(binding) == {"state", "plot_key"} and binding["state"] == "awaiting_placement"
                 and is_id(binding["plot_key"]), "unplaced binding")
        local = set()
        for actor in members:
            rid, age, stage = actor["id"], actor["age_years"], actor["life_stage"]
            need(is_id(rid) and rid not in people, "duplicate or noncanonical resident")
            need(whole(age, 0, 120) and type(stage) is str and stage == _band(age), "life stage/age mismatch")
            need(age >= 18 or (actor["day_role"] == "study" and actor["routine"] in ("school_am","school_pm")),
                 "minor authored routine not supported")
            people[rid] = Resident(site, hid, age, stage, home)
            local.add(rid)
            if "legacy_profile" in actor:
                row = actor["legacy_profile"]
                need(type(row) is dict and row["id"] == rid and row.get("site", "sarband") == site
                     and row["home"] == home and row["family"] == hid and row["name"] == actor["name"]
                     and age >= 18, "legacy source identity mismatch")
                legacy[rid] = row
        for row in h["family_edges"]:
            need(type(row) is list and len(row) == 3 and all(is_id(token) for token in row), "noncanonical edge")
            kind, left, right = row
            need(kind in ROLES and left in local and right in local and left != right, "unsupported or out-of-household edge")
            key = (kind, *sorted((left, right))) if kind in ("partner","sibling") else (kind, left, right)
            need(key not in seen_edges, "duplicate relationship edge")
            seen_edges.add(key)
            a, b = people[left].age, people[right].age
            valid_age = (kind == "sibling" or (kind == "partner" and min(a,b) >= 18)
                         or (kind == "parent_of" and a >= 18 and a-b >= 12)
                         or (kind == "grandparent_of" and a >= 18 and a-b >= 24)
                         or (kind == "guardian_of" and a >= 18 and b < 18))
            need(valid_age, "relationship age outside slice")
            x, y = ROLES[kind]
            pair_roles.setdefault((left,right), set()).add(x)
            pair_roles.setdefault((right,left), set()).add(y)
    pairs = {key: tuple(sorted(value)) for key, value in pair_roles.items()}
    for roles in pairs.values():
        need(roles in (("child",), ("parent",), ("partner",), ("sibling",), ("guardian",),
                       ("ward",), ("grandparent",), ("grandchild",),
                       ("grandparent","guardian"), ("grandchild","ward")), "contradictory relationship roles")
    return people, pairs, home_catalog, legacy, (len(household_ids),len(seen_edges))


def _block(source, name):
    return source.split("const " + name + " := [",1)[1].split("\n]",1)[0]


def _key_fields(source, keys):
    return {k: re.search(r'"' + k + r'"\s*:\s*"([a-z][a-z0-9_]*)"', source)[1] for k in keys}


def _home_rows(text):
    return re.findall(r'"id"\s*:\s*"([a-z][a-z0-9_]*)"[^\n]*?"household"\s*:\s*"([a-z][a-z0-9_]*)"', text)


def compile_catalog(raw):
    """Make a policy catalog only from exact locally supplied frozen preimages."""
    need(type(raw) is dict, "source map type mismatch")
    snapshot = raw.copy()
    need(len(snapshot) == len(LOCKS) and all(type(k) is str for k in snapshot)
         and set(snapshot) == set(LOCKS), "source set mismatch")
    source = {}
    for name, (size, sha, blob) in LOCKS.items():
        value = snapshot[name]
        need(type(value) is bytes and len(value) == size
             and hashlib.sha256(value).hexdigest() == sha
             and hashlib.sha1(("blob %d\0" % size).encode("ascii") + value).hexdigest() == blob,
             "source preimage mismatch: " + name)
        source[name] = value.decode("utf-8")
    people, pairs, all_homes, legacy, totals = _project_roster(decode_roster(snapshot["canon/roster.v1.json"]))
    need((len(people), len(all_homes), len(legacy), totals) == (159, 12, 18, (40, 185)), "exact roster totals")
    hst = {k: ("bogiston", h) for k, h in HISTORICAL.items()}
    need(all(all_homes.get(k) == v for k, v in hst.items()) and all(people[k].roster_home == "bog_infill_03" for k in P023)
         and '"id":"bog_infill_03","site":"bogiston","household":"household_p023"' in source["canon/bogiston_p023_home.gd"]
         and '"res://game/bogiston_p023_home.gd"' in source["canon/rural_home_plots.gd"], "historical scope disagreement")

    village = source["game/village_residents.gd"]
    rural = source["game/rural_life.gd"]
    near = source["game/rural_residents.gd"]
    anchors = source["game/rural_anchors.gd"]
    walls = source["game/settlement.gd"]
    need('i % 2 < beds.size(): resident.assigned_bed = str(beds[i % 2].id)' in village
         and 'resident.actor_id = profile.id' in village and 'if item.kind == "bed" and id != resident.assigned_bed:' in village
         and "for i in Profiles.PEOPLE.size()" in rural and 'str(home.beds[i%2].id)' in rural
         and 'person.assigned_bed=str(value.bed)' in near and 'var bed_id:=id+"_bed_"+str(index+1)' in anchors
         and 'for index in 2:' in anchors and 'id+("_left_room" if index==0 else "_right_room")' in anchors
         and 'for room in 2:' in walls and 'str(data.id)+"_bed_"+str(room+1)' in walls
         and 'homes.append({"id":str(data.id),"name":str(data.name),"household":str(data.household)' in walls,
         "stock bed and room mapping not found")
    need('distance_to(who.global_position)<2.8 and _line_clear(' in near
         and 'distance_to(who.global_position)>=2.8 or not _line_clear(' in village
         and '_line_clear(resident.global_position,other.global_position)' in village
         and 'if not same_room:continue' in rural, "stock non-omniscience baselines not found")
    need('var id:=prefix+"tea_yard_%d_%d"%[index,seat]' in anchors and 'yaw+PI,"community","seat",false)' in anchors
         and 'for index in 2:\n\t\tfor seat in 2:' in anchors
         and '("" if site_id=="sarband" else site_id+"_")+"tea_yard_%d_%d"%[index,j]' in walls
         and 'for j in 2:community_seats.append' in walls, "outdoor common meeting anchors not found")
    need('str(home.id)+"_yard"' in village and '_goal(result,outdoor,home.yard,false,yaw,id,"yard",false)' in anchors
         and '"sofa_a",Vector3(.38,.02,-1.03),true,"sofa_hall"' in anchors
         and '"sofa_b",Vector3(1.62,.02,-1.03),true,"sofa_hall"' in anchors
         and all(walls.count('str(data.id)+"_sofa_'+side+'"') == 2 for side in ("a","b"))
         and "for index in 2:" in anchors and "while recent.size() > 8:" in source["game/dialogue.gd"],
         "home yard/common rooms or bounded stock dialogue baselines not found")

    vlayout = source["game/village_layout.gd"]
    rlayout = _block(source["game/rural_layout.gd"],"VILLAGES")
    blocks = (("sarband",_block(vlayout,"HOMES")), ("bogiston",rlayout.split('{"id":"chashmasor"',1)[0]),
              ("chashmasor",rlayout.split('{"id":"chashmasor"',1)[1]))
    stock_places = {}
    stock_households = set()
    for site, block in blocks:
        rows = _home_rows(block)
        need(len(rows) == 3, "stock homes per site")
        for home, household in rows:
            need(home not in stock_places and household not in stock_households
                 and all_homes.get(home) == (site,household), "stock home/roster mismatch")
            stock_places[home] = (site,household)
            stock_households.add(household)
    need(set(all_homes) - set(stock_places) == set(HISTORICAL), "historical homes must stay outside stock")

    stock, used_beds = {}, set()
    profile_blocks = (("sarband",_block(village,"PROFILES"),6),
                      (None,_block(source["game/rural_profiles.gd"],"PEOPLE"),12))
    for constant_site, block, expected_count in profile_blocks:
        lines = [line for line in block.splitlines() if '"relative"' in line]
        need(len(lines) == expected_count, "stock profile count")
        for index, line in enumerate(lines):
            v = _key_fields(line,("id","home","family","relative"))
            site = constant_site or _key_fields(line,("site",))["site"]
            actor, home, family, relative = (v[k] for k in ("id","home","family","relative"))
            room = index % 2 + 1  # exact stock iteration and bed indexing.
            bed = f"{home}_bed_{room}"
            need(stock_places.get(home) == (site,family) and actor not in stock and actor in legacy
                 and all(legacy[actor][k] == v[k] for k in v) and bed not in used_beds
                 and pairs.get((actor,relative)) == ("partner",), "stock identity/room disagreement")
            stock[actor] = StockHome(site, family, bed, room)
            used_beds.add(bed)
    need(set(stock) == set(legacy) and len(used_beds) == 18, "stock projection mismatch")
    public = {("" if site == "sarband" else site + "_") + f"tea_yard_{i}_{j}": site
              for site in SITES for i in range(2) for j in range(2)}
    common = {home + "_sofa_" + side:(site,home) for home,(site,_) in stock_places.items() for side in ("a","b")}
    return Catalog(_CATALOG_SEAL, MappingProxyType(people), MappingProxyType(pairs),
                   MappingProxyType(stock), MappingProxyType(public), MappingProxyType(common))
