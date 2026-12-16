#!/usr/bin/env python3
"""Cross-check the LR-068 review property index against exact authored sources.

This is an offline authority join, not a source-code interpreter or a game
loader. Review mode verifies the declared incomplete result. --require-playable
fails while no trusted parcel/ownership/save proof exists.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
INDEX = ROOT / "assets/population/lr068_property.v1.json"
MAX_INPUT = 256 * 1024
PINS = {
    "fleet_catalog": {
        "commit": "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8",
        "path": "game/fleet_parking_catalog.gd",
        "blob": "3728f7ad4330c603f0dfefb4497640f259129c40"
    },
    "fleet_main": {
        "commit": "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8",
        "path": "game/product_world.gd",
        "blob": "6f01d87889870b2ee6d06f4719cce1cf174a3441"
    },
    "fleet_sarband": {
        "commit": "f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8",
        "path": "game/village_layout.gd",
        "blob": "51d23fb132b98c6f70a0fb399bcb321d4ed03a45"
    },
    "infill": {
        "commit": "c2c9b748545d8a0ff95885ccc45084968d1d7022",
        "path": "game/rural_home_plots.gd",
        "blob": "8902a874be85569ffc32d815e174ae772faeefea"
    },
    "infill_registry": {
        "commit": "c2c9b748545d8a0ff95885ccc45084968d1d7022",
        "path": "game/infill_household_registry.gd",
        "blob": "87a0f81b5c71141624ae12d2e060359bf74281d5"
    },
    "livestock": {
        "commit": "2618c9a357dc02066c126d130999efbb51bd38a7",
        "path": "assets/livestock/lr060_inventory.v1.json",
        "blob": "392302a76c852f7898ad32c9024c558e229bc2d2"
    },
    "roster": {
        "commit": "c2c9b748545d8a0ff95885ccc45084968d1d7022",
        "path": "assets/population/roster.v1.json",
        "blob": "9dfcf67d2bb1923ff98533747bcb6a2ab31204c3"
    },
    "rural": {
        "commit": "c2c9b748545d8a0ff95885ccc45084968d1d7022",
        "path": "game/rural_layout.gd",
        "blob": "9365c7a890a4db64a0b497e1300f4cdf64c15c48"
    },
    "sarband": {
        "commit": "c2c9b748545d8a0ff95885ccc45084968d1d7022",
        "path": "game/village_layout.gd",
        "blob": "51d23fb132b98c6f70a0fb399bcb321d4ed03a45"
    }
}
ID = re.compile(r"^[a-z][a-z0-9_]{0,63}$")
SITES = ("sarband", "bogiston", "chashmasor")
REVIEW_IRREDUCIBLE = ["no_verified_land_rights", "no_live_lr060_livestock_ownership",
                      "separate_review_vehicle_candidate", "no_integrated_property_save_replay"]


class GateError(ValueError):
    pass


def require(value, msg):
    if not value:
        raise GateError(msg)


def valid_id(value, context):
    require(isinstance(value,str) and ID.fullmatch(value), f"invalid {context} id")
    return value


def no_duplicate_keys(pairs):
    obj={}
    for key,value in pairs:
        require(key not in obj, f"duplicate JSON key: {key}")
        obj[key]=value
    return obj


def reject_nonfinite(token):
    raise GateError(f"invalid JSON number: {token}")


def json_text(text):
    return json.loads(text,object_pairs_hook=no_duplicate_keys,parse_constant=reject_nonfinite)


def digest_blob(raw):
    return hashlib.sha1(b"blob "+str(len(raw)).encode("ascii")+b"\0"+raw).hexdigest()


def decode_pin(label, raw):
    require(0<len(raw)<=MAX_INPUT,f"evidence size exceeds bound: {label}")
    require(digest_blob(raw)==PINS[label]["blob"],f"immutable evidence mismatch: {label}")
    return raw.decode("utf-8")


def read_evidence(repo, snapshot):
    out={}
    for label,pin in PINS.items():
        if snapshot is not None:
            path=snapshot/(label+".txt")
            require(path.is_file() and not path.is_symlink(),f"missing local evidence: {label}")
            require(0<path.stat().st_size<=MAX_INPUT,f"wrong local evidence size: {label}")
            raw=path.read_bytes()
        else:
            command=["git","--no-replace-objects","-C",str(repo),"show",pin["commit"]+":"+pin["path"]]
            result=subprocess.run(command,check=False,capture_output=True,timeout=5)
            require(result.returncode==0,f"missing pinned Git evidence: {label} {pin['commit']}")
            raw=result.stdout
        out[label]=decode_pin(label,raw)
    return out


def top_level(text):
    """Split fixed author structures; scalars remain inert token strings."""
    pairs={')':'(',']':'[','}':'{'}
    depth=[]
    fields=[]
    start=0
    quoted=False
    escaped=False
    for i,c in enumerate(text):
        if quoted:
            if escaped:
                escaped=False
            elif c=="\\":
                escaped=True
            elif c=='"':
                quoted=False
        elif c=='"':
            quoted=True
        elif c in "[({":
            depth.append(c)
        elif c in "])}":
            require(bool(depth) and depth.pop()==pairs[c],"unbalanced source token")
        elif c==',' and not depth:
            fields.append(text[start:i].strip())
            start=i+1
    require(not depth and not quoted,"unterminated source token")
    if text[start:].strip():fields.append(text[start:].strip())
    return fields


def const_sequence(code, name):
    match=re.search(r"(?ms)^const "+re.escape(name)+r"\s*:=\s*(\[.*?^\])(?:\n|$)", code)
    require(match,f"missing expected source array: {name}")
    return sequence(match.group(1))


def sequence(text):
    require(text.startswith("[") and text.endswith("]"),"invalid source array")
    return top_level(text[1:-1])


def fields(text):
    require(text.startswith("{") and text.endswith("}"),"invalid source object")
    obj={}
    for item in top_level(text[1:-1]):
        key,sep,value=item.partition(":")
        require(bool(sep),"invalid field token")
        name=json_text(key.strip())
        require(isinstance(name,str) and name not in obj,"invalid or duplicate source field")
        obj[name]=value.strip()
    return obj


def word(obj, key):
    require(key in obj,f"missing source field: {key}")
    return valid_id(json_text(obj[key]),key)


def unique_dict(rows, id_of, label):
    values={}
    for row in rows:
        key=id_of(row)
        require(key not in values,f"duplicate {label}: {key}")
        values[key]=row
    return values


def home_claims(sources, roster):
    claims={}
    def add(row, site, state):
        home=word(row,"id")
        household=word(row,"household")
        require(home not in claims,f"duplicate world home: {home}")
        require(household in roster and roster[household]["site_id"]==site,f"home site/household mismatch: {home}")
        claims[home]={"household":household,"site":site,"state":state}
    for raw in const_sequence(sources["sarband"],"HOMES"):
        add(fields(raw),"sarband","source_bound_legacy")
    for raw in const_sequence(sources["rural"],"VILLAGES"):
        village=fields(raw)
        site=word(village,"id")
        require(site in SITES[1:],f"unknown village: {site}")
        for house in sequence(village["homes"]):
            add(fields(house),site,"source_bound_legacy")
    for raw in const_sequence(sources["infill"],"PLOTS"):
        house=fields(raw)
        add(house,word(house,"site"),"source_bound_bogiston_review_pilot")
    pilot=unique_dict([fields(x) for x in const_sequence(sources["infill_registry"],"HOUSEHOLDS")],
                      lambda x:word(x,"id"),"pilot household")
    for house, info in claims.items():
        if info["state"]!="source_bound_bogiston_review_pilot":continue
        household=info["household"]
        require(household in pilot and word(pilot[household],"home_id")==house,
                f"pilot home missing actor registry: {house}")
        present=unique_dict([fields(x) for x in sequence(pilot[household]["members"])],
                            lambda x:word(x,"id"),"pilot actor")
        require(set(present)=={m["id"] for m in roster[household]["members"]},f"pilot roster drift: {household}")
    require(set(pilot)=={x["household"] for x in claims.values()
                         if x["state"]=="source_bound_bogiston_review_pilot"},"unbound pilot registry")
    require(len(claims)==11,"unexpected authored home count")
    return claims


def vehicle_claims(sources, homes, members):
    require(sources["sarband"]==sources["fleet_sarband"],"fleet references different Sarband homes")
    parking=[fields(x) for x in const_sequence(sources["fleet_sarband"],"PARKING")]
    product=sources["fleet_main"]
    pickup=re.findall(r'(?m)^\s*work_car\.configure_owned\((\{[^{}]+\}),game\._shore_height,game\.climate\)$',product)
    require(len(pickup)==1,"unknown private pickup reference")
    parking.append(fields(pickup[0]))
    beach=re.findall(r'(?m)^\s*car\.set_meta\("vehicle_id","([a-z_0-9]+)"\)$',product)
    require(beach==["beach"],"unrecognized public beach vehicle")
    catalog=sources["fleet_catalog"]
    require(bool(re.search(r'(?m)^const OWNER\s*:=\s*"fleet_pool"$',catalog)),"unknown community fleet owner")
    pool=unique_dict([fields(b) for b in const_sequence(catalog,"BAYS")],lambda x:word(x,"id"),"pooled bay")
    require(len(pool)==17 and all(k.startswith("pool_") for k in pool),"unexpected pooled bays")
    require(not set(beach)&set(pool),"public and pooled IDs collide")
    allocated={}
    evidence={}
    for row in parking:
        car,owner,home=(word(row,x) for x in ("id","owner","home"))
        require(car not in allocated and car not in pool and car not in beach,f"vehicle conflict: {car}")
        who=members.get(owner)
        require(who is not None and home in homes and homes[home]["household"]==who,
                f"private vehicle owner/home mismatch: {car}")
        allocated[car]=who
        evidence.setdefault(who,[]).append({"id":car,"owner_resident_id":owner,"home_id":home})
    require(len(allocated)==3,"unexpected private vehicle count")
    return evidence,beach,sorted(pool)


def livestock_candidates(sources, roster, members):
    plan=json_text(sources["livestock"])
    require(plan.get("intent")=="design_only_never_spawn","unverified livestock authority")
    require(plan["roster"]["sha256"]==hashlib.sha256(sources["roster"].encode("utf-8")).hexdigest(),
            "livestock plan names a different roster")
    households=unique_dict(plan["households"],lambda h:valid_id(h["household_id"],"livestock household"),
                           "livestock household")
    require(len(households)==12,"unexpected proposed livestock household count")
    seen_groups,seen_shelters,seen_animals=set(),set(),set()
    projection={}
    for key,h in households.items():
        require(key in roster and h["site_id"]==roster[key]["site_id"],f"livestock site mismatch: {key}")
        require(members.get(h["caretaker_id"])==key,f"unknown caretaker: {key}")
        require(h["readiness"]=="unplaced_livestock_plan",f"unreviewed livestock readiness: {key}")
        binding=roster[key]["home_binding"]
        require(h["home_binding"]["state"]==binding["state"] and
                h["home_binding"].get("home_id")==binding.get("home_id"),f"livestock home mismatch: {key}")
        groups=[]
        for g in h["groups"]:
            group=valid_id(g["id"],"livestock group")
            species=valid_id(g["species_id"],"species")
            shelter=valid_id(g["shelter"]["id"],"shelter")
            require(group not in seen_groups and shelter not in seen_shelters,f"duplicate livestock group/shelter: {group}")
            require(species in plan["species"] and g["shelter"]["state"]=="planned_unbuilt",f"unproven shelter: {shelter}")
            seen_groups.add(group);seen_shelters.add(shelter)
            by_stage={}
            for animal in g["animals"]:
                animal_id=valid_id(animal["id"],"proposed animal")
                stage=valid_id(animal["life_stage"],"life stage")
                require(animal_id not in seen_animals,f"duplicate proposed animal: {animal_id}")
                seen_animals.add(animal_id)
                by_stage[stage]=by_stage.get(stage,0)+1
            require(bool(by_stage) and sum(by_stage.values())<=g["shelter"]["capacity"],f"planned shelter over capacity: {shelter}")
            groups.append({"plan_group_id":group,"species_id":species,"planned_shelter_id":shelter,
                           "planned_counts_by_age":by_stage})
        require(bool(groups),f"empty livestock ownership plan: {key}")
        projection[key]=groups
    return projection,len(seen_animals)


def project_index(sources):
    roster=unique_dict(json_text(sources["roster"])["households"],lambda r:valid_id(r["id"],"household"),"roster household")
    require(len(roster)==40,"incomplete baseline household roster")
    members={}
    for key,row in roster.items():
        require(row["site_id"] in SITES,f"unknown roster site: {key}")
        for m in row["members"]:
            who=valid_id(m["id"],"resident")
            require(who not in members,f"duplicate resident identity: {who}")
            members[who]=key
    homes=home_claims(sources,roster)
    private,beach,pooled=vehicle_claims(sources,homes,members)
    livestock,animals=livestock_candidates(sources,roster,members)
    used_homes,used_plots=set(),set()
    rows=[]
    for key,row in roster.items():
        vb=row["home_binding"]
        if vb["state"]=="existing_home":
            house=valid_id(vb["home_id"],"home")
            require(house in homes and house not in used_homes and homes[house]["household"]==key,
                    f"household assigned an unverified/duplicate home: {key}")
            used_homes.add(house)
            home={"state":homes[house]["state"],"id":house}
        else:
            require(vb["state"]=="awaiting_placement","unknown home readiness state")
            plot=valid_id(vb["plot_key"],"unplaced plot")
            require(plot not in used_plots and plot not in homes,f"duplicate or already bound proposed plot: {plot}")
            used_plots.add(plot)
            home={"state":"awaiting_placement","planned_plot_key":plot}
        actual=private.get(key,[])
        plan=livestock.get(key,[])
        rows.append({
            "household_id":key,"site_id":row["site_id"],"home":home,
            "land":{"state":"unmapped_no_rights_claim","parcel_ids":[]},
            "vehicles":{"state":"source_bound_side_review" if actual else "no_private_vehicle_evidence","claims":actual},
            "livestock":{"state":"proposed_side_review_only" if plan else "no_candidate_in_pinned_plan",
                         "planned_groups":plan,"verified_ownership_ids":[]},
            "other_resources":{"state":"unmapped_no_rights_claim","ids":[]},
        })
    require(set(homes)==used_homes,"home source has a record outside valid roster links")
    return {
        "schema":1,"scope":"review_index_only_not_runtime",
        "evidence_pins":PINS,
        "stats":{"households":len(rows),"source_bound_homes":len(used_homes),"awaiting_home":len(used_plots),
                 "known_private_rides":sum(map(len,private.values())),"beach_shared":len(beach),
                 "community_pool":len(pooled),"verified_land_parcels":0,"candidate_livestock_households":len(livestock),
                 "planned_livestock_animals":animals,"verified_lr060_owned_animals":0},
        "unassigned_shared_vehicle_ids":{"beach":beach,"community_pool":pooled},
        "promotion":{"ready":False,"blockers":["unplaced_households"]+REVIEW_IRREDUCIBLE},
        "households":rows,
    }


def validate_index(candidate, expected):
    canonical=lambda x:json.dumps(x,ensure_ascii=False,sort_keys=True,allow_nan=False)
    require(canonical(candidate)==canonical(expected),
            "index mismatches authoritative projection; owner/property claims rejected")


def run(argv=None):
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--repo",type=Path,default=ROOT,help="Git object database with all exact review commits")
    cli.add_argument("--evidence-dir",type=Path,help="Offline exact evidence by label; Git blob IDs still checked")
    cli.add_argument("--index",type=Path,default=INDEX)
    cli.add_argument("--print-index",action="store_true",help="Produce reviewed JSON on stdout, never write the repository")
    cli.add_argument("--require-playable",action="store_true",help="Exit nonzero until all verified rights and play gates exist")
    args=cli.parse_args(argv)
    try:
        actual=project_index(read_evidence(args.repo,args.evidence_dir))
        if args.print_index:
            print(json.dumps(actual,sort_keys=True,indent=2,ensure_ascii=False))
        else:
            require(0<args.index.stat().st_size<=MAX_INPUT,"property index outside size bound")
            validate_index(json_text(args.index.read_text(encoding="utf-8")),actual)
            print(json.dumps({"validated_review_index":True,"stats":actual["stats"],
                              "promotion":actual["promotion"]},sort_keys=True))
        return 3 if args.require_playable and not actual["promotion"]["ready"] else 0
    except (GateError,KeyError,OSError,UnicodeError,ValueError,subprocess.SubprocessError) as e:
        print(f"LR068 property validation stopped: {e}",file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(run())
