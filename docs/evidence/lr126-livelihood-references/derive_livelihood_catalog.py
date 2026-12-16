#!/usr/bin/env python3
"""Exact read-only base, roster and prior detached source audit for LR126."""
from collections import Counter
from hashlib import sha1,sha256
from pathlib import Path
import ast,json,re,sys

S=Path(__file__).resolve().parent.parent
STOCK=S/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project/game"
R="orom-lr106-housing-chekal/inputs/roster.v1.json"
F="orom-lr125-family-routine-v1.1"
PINS={
 "rural_profiles.gd":("e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d","8b47994b494d00da86306b1e89550546bb50d8bc"),
 "rural_layout.gd":("f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9","9365c7a890a4db64a0b497e1300f4cdf64c15c48"),
 "rural_anchors.gd":("d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08","a5edddadcb965966cfd486ade0e2e18bea0a62e7"),
 "rural_life.gd":("db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea","cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5"),
 R:("5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298","7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"),
 F+"/exact-family-catalog.json":("3901ef339f179e914e72f6f81d42609e56a20b1852578959a74a9f9595b91d00",None),
}
PUB={
 "bakery":("orom-lr118-bakery-v131-public-j2","cfdcd784d8af8c664d42de00645ace9f98d83e34332eba8fd85527a38b534a68","independent-result.json","adb92744b60aeaf3f84a83b5169bd798265516609d4017af24e7adf0886ee9fa","bakery_pilot.py","8a88febfac43fc1a1f23bcdb35ba8fc2f0bafb6dfece4b14d98ab19d995eb4e0"),
 "workshop":("orom-lr119-workshop-v11-public","1db6a3e6bb148c60961f4754c7ef42a80befe38681b7bddff08c81ee16f02753","peer-replay.json","f310191c81cace128d832ef1b20535b3a834690cbd1842a090442fe7a9a52044","source-replay.json","08fcb79e609e8a59b9120795c72ec1bfcba2b9286284b78f3c2c3abacd54068a"),
 "garden":("orom-lr118-home-garden-public-j2","d7bcf93270327c0eb4c9514363f6e5158df5dcaab7385c92a26af97cddb3542d","independent-garden-result.json","527a3b2e98059a6258a77f19f0294bad2def8214b0c9531d30c7ba1aabf94f13","garden_routine.py","daebe08d676298d135c010d6a5f98f29d87002dfd1957ef9b1027033aad06279"),
 "school":("orom-lr118-school-v11-public-j2","91013e529da8fc6b70530231bc0e507076f240490d6cacf27d01a4d808743547","peer-replay.json","91b46ea49f1e0002688ce2f3de465b0d143c0e134df56c858852ac11ba02a5e1","school_pilot_v11.py","f091f5d22d7bcf6fb26f1aa5818aa809a7c85292c3dfa3ffa39bc98b0399587d"),
 "clinic":("orom-lr118-clinic-v12-public","5db416c6083e7db1182fbd48f962bcefcafb60edfb98544375c69b176f10aa7f","peer-replay.json","c6b9fe1735b998e926235d876da80d1d918f224ce66e9f575b4e14f011c8fd8a","clinic_pilot.py","9d4ee9b5825e9d0024998d62cf6f6b5166338379d22b5f5068639baf9b232161"),
 "civic_help":("orom-lr118-public-help-offline-public","4bed3be13e8b3fb6bc94f85b11c207f60ebc88b77c419a4bb48cb4ba6e6040a8","peer-replay.json","59602611c053360c53a1d3b9bb8b1040acf051d5eda52de83a80fe0e0537c191","help_desk.py","f101edb82a57108c96286ac26a5ca672cdeb9418fb833931d63dd09342590198"),
}
HANDOFFS={
 "bakery":"462939268ae2a107b84c8dd790fe2194bc1386f096c790575389083ab730fd2e",
 "workshop":"724e5d2a544b8500463d10a12e31019ee71372879bd3c53e58bc9437db680032",
 "garden":"dbe86f9b4dae599404e78e9fd38e7215cbc6c0312e5b311374cf030dcd689741",
 "school":"a9031a4cf9566a70815bde1de95e911976efef2fc0dac53a57b5493f2a419400",
 "clinic":"7787d3af9df9f46d1029ef9d2bd3f23b519c9d908079f035b40b3a09f852b07f",
 "civic_help":"8d947b829146ba24996d8d697f8ec3cf369f3ebdfcd4733dd79c1dffbf51718c"
}
OWNER="2aed6ee715ea7a3493eea49c9a150a5e0c33dc00"
OWNER_BLOB="aa94e918209e43b6ee9653d4a6bbe64ed39283ce"
SOURCE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"


def need(p,m):
    if not p:
        raise ValueError(m)


def raw(p,h,g=None):
    need(p.is_file() and p.resolve()==p,"regular local file "+p.name)
    b=p.read_bytes()
    need(sha256(b).hexdigest()==h and (g is None or sha1(b"blob %d\0"%len(b)+b).hexdigest()==g),"exact pin "+p.name)
    return b


def literal(b,key):
    pattern=rf"(?m)^{key}\s*=\s*(.+?)\s*$"
    m=re.search(pattern,b.decode())
    need(m is not None,"exact prior source literal "+key)
    return ast.literal_eval(m.group(1))


def derive():
    bytes_={n:raw(STOCK/n if n.endswith(".gd") else S/n,*pins) for n,pins in PINS.items()}
    public={}
    for name,(root,manifest,pfile,ph,artifact,ah) in PUB.items():
        r=S/root
        raw(r/"author/freeze-manifest.json",manifest)
        raw(r/"peer"/pfile,ph)
        a=raw(r/"author"/artifact,ah)
        handoff=json.loads(raw(r/"author/handoff.NON_RUNNABLE.json",HANDOFFS[name]))
        public[name]=(a,handoff,ah)
    r=json.loads(bytes_[R])
    fam=json.loads(bytes_[F+"/exact-family-catalog.json"])
    stock_adults={a["id"]:(h["home"],h["site"],a["stock_job"],a["age"]) for h in fam["households"] for a in h["adults"]}
    profiles=json.loads(re.search(rb"const PEOPLE := (\[.*?\n\])",bytes_["rural_profiles.gd"],re.S)[1].decode("utf-8")
                       .replace(":.",":0."))
    byid={d["id"]:d for d in profiles}
    life=bytes_["rural_life.gd"].decode()
    layout=bytes_["rural_layout.gd"].decode()
    anchors=bytes_["rural_anchors.gd"].decode()
    need(all(x in life for x in ('hour>=6.5 and hour<16.5','hour>=9.0 and hour<17.5','return rain>.08 or wind>.73 or fog>.55',
         'float(value.fatigue)>.79','float(value.fatigue)>.38','value.position.distance_to(anchors[id].goals[goal_id].at)<.65',
         'value.activity=="work" and bool(value.arrived) and value.goal==goal_id','"open":scheduled_open(id) and staffed',
         'id+("_staff" if value.job in ["baker","mechanic"] else "_assistant")','"stock":12,"capacity":24')),
         "exact original window, rest, weather, staff or capacity missing")
    need(all(x in layout for x in ('"community":Vector2(-221,824),"service":"bakery"','"community":Vector2(309,1554),"service":"workshop"',
          'str(site.id)+"_service"')) and all(x in anchors for x in ('id+"_garden"','id+"_garden_b"','["staff",Vector3','["assistant",Vector3')),
          "original source venue/post labels")
    basis={
      "bogiston_service":{"kind":"stock_venue","village":"bogiston","option":"bakery","hours":[[390,990]],"capacity":24,
        "roles":{"baker":"baker","shopkeeper":"shop_work"},"origin":"#90 authored stock site, route and presence unobserved"},
      "chashmasor_service":{"kind":"stock_venue","village":"chashmasor","option":"workshop","hours":[[540,1050]],"capacity":24,
        "roles":{"mechanic":"mechanic","tea_host":"tea_service"},"origin":"#90 authored stock site; no real repair/appointment"},
      "bog_home_02":{"kind":"voluntary_home_reference","village":"bogiston","option":"garden","hours":literal(public["garden"][0],"OPEN_WINDOWS"),"capacity":None,
        "roles":{"garden":"orchard_work","household":"gardening"},"origin":"own garden only; role label is not orchard/farm placement or payment"},
      literal(public["school"][0],"SITE"):{"kind":"detached_proposal","village":"chashmasor","option":"school","hours":[literal(public["school"][0],"BOARD_HOURS")],"capacity":None,
        "roles":{"teacher":"teaching"},"origin":"detached board only; zero assignments or real attendance"},
      literal(public["clinic"][0],"SITE"):{"kind":"detached_proposal","village":"bogiston","option":"clinic","hours":[literal(public["clinic"][0],"HOURS")],"capacity":None,
        "roles":{"reception":"clinic_admin","examination":"health_service"},"origin":"detached alternate fictional site, no medical service or staff"},
      public["civic_help"][1]["original_site_key"]:{"kind":"detached_proposal","village":"sarband","option":"civic_help",
        "hours":[public["civic_help"][1]["planned_hours_half_open_game_minutes"]],"capacity":None,
        "roles":{"directions_and_lost_property":"public_help"},"origin":"offline local directions and lost-property guidance only; no employee or service"},
      "hire_transit_lane":{"kind":"delegated","village":None,"option":None,"hours":[],"capacity":None,
        "roles":{"driver":"transport","minibus":"minibus_service"},"origin":"other lane owns qualification, vehicle eligibility, or fare; no route inferred"}
    }
    need(public["school"][1]["real_attendance_or_staff_assignment"]==0 and public["clinic"][1]["staff_assignments"]==[] and
         public["civic_help"][1]["staff_department_or_employee_assigned"]==0 and
         public["civic_help"][1]["original_station_is_offline_archive_not_public_cut"] is True and
         public["workshop"][1]["real_repairs"]==public["workshop"][1]["real_appointments"]==0 and
         public["garden"][1]["actually_added_workers_jobs_fields_plot_rights_or_routes"]==0 and
         public["bakery"][1]["no_new_capture_or_stock_native_service_rights"] is True,"upstream detached authority ceilings")
    people={}
    for h in r["households"]:
        for m in h["members"]:
            k=m["id"]; o=stock_adults.get(k); home=h["home_binding"].get("home_id")
            item={"site":h["site_id"],"home":home,"age":m["age_years"],"label":m["day_role"],"routine":m["routine"],
                  "basis":"stock_adult" if o else "roster_only_mapped_home" if home else "roster_only_unplaced",
                  "stock_role":o[2] if o else None}
            if o:
                need((item["home"],item["site"],item["age"])==(o[0],o[1],o[3]),"grounded roster adult place")
            need(k not in people,"duplicate person")
            people[k]=item
    posts={}
    for k,a in byid.items():
        row=people[k]
        need(a["job"]==row["stock_role"] and a["site"]==row["site"] and a["home"]==row["home"],"job and home source match")
        job=a["job"]; venue=a["site"]+"_service"
        if job in basis[venue]["roles"]:
            need(basis[venue]["roles"][job]==row["label"],"occupation versus role table")
            gate=venue.removesuffix("_service")+("_staff" if job in ("baker","mechanic") else "_assistant")
            posts[k]={"venue":venue,"source_role":job,"post":gate,"occupation":row["label"],"presence_strict_mm":650,
                      "qualification_reference":public[basis[venue]["option"]][2],"strict_own_home":None}
    garden={}
    for i,k in enumerate(public["garden"][1]["used_stock_adult_profile_ids"]):
        row=people[k]; role=row["stock_role"]; home=public["garden"][1]["scope_home"]
        need(home==row["home"] and basis[home]["roles"][role]==row["label"] and byid[k]["model"]%2==i,"owned garden anchor scope")
        garden[k]={"venue":home,"source_role":role,"post":home+("_garden" if not i else "_garden_b"),
          "occupation":row["label"],"presence_strict_mm":480,"qualification_reference":public["garden"][2],"strict_own_home":home}
    label_counts=Counter(p["label"] for p in people.values())
    local={site:dict(Counter(x["label"] for x in people.values() if x["site"]==site))
              for site in ("sarband","bogiston","chashmasor")}
    need(len(people)==159 and len(label_counts)==19 and len(stock_adults)==18 and len(posts)==4 and len(garden)==2 and
         label_counts["teaching"]==label_counts["health_service"]==5 and label_counts["clinic_admin"]==3 and
         label_counts["transport"]==4 and label_counts["minibus_service"]==2 and label_counts["public_help"]==0 and
         local["chashmasor"].get("teaching",0)==0 and local["bogiston"]["clinic_admin"]==local["bogiston"]["health_service"]==1,
         "global/local job/grounding counts")
    return {"schema":"orom.lr126.fictional-livelihood-source-catalog/1","owner":OWNER,"owner_blob":OWNER_BLOB,
            "stock":SOURCE,"stock_tree":TREE,"roster_revision":ROSTER,"roster_blob":PINS[R][1],
            "pinned_prior":{"files":{n:[*v] for n,v in PINS.items()},"previous_detached":PUB,"upstream_non_runnable_handoffs":HANDOFFS},
            "reviewed_people":159,"source_grounded_stock_adults":18,"occupation_labels_global":dict(label_counts),
            "occupation_labels_by_village":local,"stock_work_posts":posts,"household_activity_refs":garden,
            "venue_sources":basis,"effective_live_assignments_or_permissions":0,"people":people}


if __name__=="__main__":
    print(json.dumps(derive(),indent=2,sort_keys=True,ensure_ascii=False))
