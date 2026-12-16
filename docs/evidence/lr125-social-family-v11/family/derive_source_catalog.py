#!/usr/bin/env python3
"""Exact fictional role/bed scope compilation from #90 and the a627ebdb roster."""
from collections import Counter
from hashlib import sha1,sha256
import json
from pathlib import Path
import re
import sys

ROOT=Path(__file__).resolve().parent
SHARED=ROOT.parent
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_BLOB="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
STOCK_GAME=SHARED/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project/game"
ROSTER_FILE=SHARED/"orom-lr106-housing-chekal/inputs/roster.v1.json"
PINS={
 "roster":(43112,"5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298",ROSTER_BLOB),
 "village_layout.gd":(1747,"6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce","51d23fb132b98c6f70a0fb399bcb321d4ed03a45"),
 "village_residents.gd":(33856,"101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8","ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6"),
 "rural_profiles.gd":(3547,"e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d","8b47994b494d00da86306b1e89550546bb50d8bc"),
 "rural_layout.gd":(21327,"f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9","9365c7a890a4db64a0b497e1300f4cdf64c15c48"),
 "rural_life.gd":(55467,"db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea","cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5"),
 "rural_anchors.gd":(8093,"d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08","a5edddadcb965966cfd486ade0e2e18bea0a62e7"),
 "settlement.gd":(30759,"faeb661ac85296ef1e3f7035eb840c26ceb6009da3b09bfffae92ce59e6c5f03","003078c16e148d8c7c7b2734e6f79cf93f2d4276"),
}


def verify(b,w):
    if type(b) is not bytes or (len(b),sha256(b).hexdigest(),sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest())!=w:
        raise ValueError("exact pinned source inputs required before compiling fictional scope")


def read_pins():
    d={}
    for name,pin in PINS.items():
        p=ROSTER_FILE if name=="roster" else STOCK_GAME/name
        if not p.is_file() or p.resolve()!=p:raise ValueError("regular exact local source required")
        b=p.read_bytes();verify(b,pin);d[name]=b
    return d


def must(ok,label):
    if not ok:raise ValueError(label)


def block(s,k):
    return s.split("const "+k+" := [",1)[1].split("\n]",1)[0]


def derive(raw):
    must(type(raw) is dict and raw.keys()==PINS.keys(),"source pin set")
    src={}
    for k,pin in PINS.items():
        verify(raw[k],pin);src[k]=raw[k].decode()
    r=json.loads(src["roster"]);legacy={}
    all_homes={h["home_binding"]["home_id"]:h for h in r["households"] if h["home_binding"]["state"]=="existing_home"}
    must(len(r["households"])==40 and sum(len(h["members"]) for h in r["households"])==159,"exact roster totals")
    for h in r["households"]:
        for p in h["members"]:
            if "legacy_profile" in p:legacy[p["id"]]=(h,p)
    s=src["rural_layout.gd"].split('{"id":"chashmasor"',1)
    stock_homes={}
    for site,source in (("sarband",block(src["village_layout.gd"],"HOMES")),("bogiston",s[0]),("chashmasor",s[1])):
        stock_homes.update({k:(site,f) for k,f in re.findall(r'"id":"([a-z0-9_]+)"[^\n]*"household":"([a-z0-9_]+)"',source)})
    must(len(stock_homes)==9 and set(all_homes)-set(stock_homes)=={"bog_infill_01","bog_infill_02","bog_infill_03"},"stock and historical separable")
    profiles=[]
    for n,k in (("village_residents.gd","PROFILES"),("rural_profiles.gd","PEOPLE")):
        lines=[x for x in block(src[n],k).splitlines() if '"relative":' in x]
        for i,q in enumerate(lines):
            v=dict(re.findall(r'"([a-z_]+)":"([a-z0-9_]+)"',q))
            h,p=legacy[v["id"]]
            key=sorted(x for x in ("site","home","family","job","relative") if x in v)
            must(all(p["legacy_profile"][x]==v[x] for x in key) and v["family"]==h["id"]
                 and p["life_stage"]=="adult" and p["age_years"]>=18 and stock_homes[v["home"]]==(h["site_id"],h["id"])
                 and h["home_binding"]["home_id"]==v["home"],"stock adult must match legacy, household and home")
            slot=i%2+1
            profiles.append({"id":v["id"],"age":p["age_years"],"stock_job":v.get("job","no_source_staff_post"),
              "roster_occupation":p["day_role"],"roster_routine_label":p["routine"],"household":h["id"],
              "home":v["home"],"site":h["site_id"],"bed":v["home"]+"_bed_"+str(slot),"slot":slot,"partner":v["relative"]})
    homes=[]
    for home,(site,f) in sorted(stock_homes.items()):
        q=all_homes[home]
        adults=[x for x in profiles if x["home"]==home]
        keys={x["id"] for x in adults}
        must(len(adults)==2 and all(x["partner"] in keys and x["partner"]!=x["id"] for x in adults),"known own pair")
        people={x["id"]:x for x in q["members"]}
        care=[]
        for k,m in sorted(people.items()):
            if k in keys:continue
            role="paper_child" if m["age_years"]<18 else "paper_elder" if m["age_years"]>=65 else None
            must(role is not None and "legacy_profile" not in m,"no stock body or bed for dependent")
            allowed=[]
            for typ,i,j in q["family_edges"]:
                if role=="paper_child" and typ in ("parent_of","guardian_of") and j==k and i in keys:
                    allowed.append(i)
                if role=="paper_elder" and typ=="parent_of" and i==k and j in keys:
                    allowed.append(j)
            care.append({"id":k,"age":m["age_years"],"paper_role":role,"stock_body":None,"stock_bed":None,
                         "exact_household_family_edges_to_allowed_adults":sorted(set(allowed))})
        homes.append({"household":f,"site":site,"home":home,"adults":adults,"paper_dependents":care,
                      "own_common_labels":[home+"_sofa_a",home+"_sofa_b"],"own_yard":home+"_yard"})
    must(len(profiles)==len(legacy)==18 and len({x["bed"] for x in profiles})==18,"no reassigned beds")
    must(Counter(p["paper_role"] for h in homes for p in h["paper_dependents"])=={"paper_child":16,"paper_elder":3},
         "exact dependents in source grounded homes")
    return {"schema":"orom.lr125.exact-stock-adults-and-paper-household-dependents/1",
            "base":STOCK,"tree":TREE,"roster":ROSTER,"roster_blob":ROSTER_BLOB,"households":homes,
            "global_roster_people":159,"global_roster_households":40,
            "historical_home_ids_never_admitted":["bog_infill_01","bog_infill_02","bog_infill_03"]}


def wire(v):
    return (json.dumps(v,indent=2,sort_keys=True,ensure_ascii=True,allow_nan=False)+"\n").encode()


if __name__=="__main__":
    sys.stdout.buffer.write(wire(derive(read_pins())))
