#!/usr/bin/env python3
"""Deterministic LR126 portable role-custody controls, exact source inputs, no work simulator."""
from collections import Counter
from itertools import product
from pathlib import Path
from hashlib import sha256
import json,sys
ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
import derive_livelihood_catalog as D
import livelihood_evidence as L

C=Counter()
E={}
SAMPLE=Counter()


def ck(k,v):
    if not v:
        raise ValueError(k)
    C[k]+=1


def exact():
    b=(ROOT/"exact-livelihood-catalog.json").read_bytes()
    o=D.derive()
    ck("exact_independent_source_projection_rebuild",json.dumps(o,indent=2,sort_keys=True,ensure_ascii=False).encode()+b"\n"==b)
    ck("scope_owner_stock_roster",o["owner"]==L.OWNER and o["owner_blob"]==D.OWNER_BLOB and o["stock"]==L.STOCK and
       o["stock_tree"]==D.TREE and o["roster_revision"]==L.ROSTER and sha256(b).hexdigest()==L.CATALOG)
    c=L.Catalog(b)
    ck("original_catalog_ground_count",len(c.people)==159 and len(c.posts)==4 and len(c.garden)==2 and
       Counter(p.basis for p in c.people.values())["stock_adult"]==18 and len(c.venues)==7)
    ck("exact_four_source_staff_posts",tuple((k,p.venue,p.source_role,p.post,p.presence_strict_mm)
       for k,p in c.posts.items())==(("bog_mavluda","bogiston_service","shopkeeper","bogiston_assistant",650),
       ("bog_rustam","bogiston_service","baker","bogiston_staff",650),
       ("cha_nigina","chashmasor_service","tea_host","chashmasor_assistant",650),
       ("cha_somon","chashmasor_service","mechanic","chashmasor_staff",650)))
    ck("exact_two_nonemployment_household_anchors",tuple((k,p.venue,p.post,p.presence_strict_mm)
       for k,p in c.garden.items())==(("bog_said","bog_home_02","bog_home_02_garden",480),
       ("bog_zebo","bog_home_02","bog_home_02_garden_b",480)))
    ck("source_guest_roster_studies_parts_separate",o["occupation_labels_global"]["study"]==75 and
       o["occupation_labels_by_village"]["chashmasor"]["study"]==26 and
       o["occupation_labels_by_village"]["chashmasor"].get("teaching",0)==0 and
       o["occupation_labels_global"]["teaching"]==5)
    ck("clinic_role_counts_not_assignments",o["occupation_labels_global"]["health_service"]==5 and
       o["occupation_labels_global"]["clinic_admin"]==3 and
       o["occupation_labels_by_village"]["bogiston"]["health_service"]==1 and
       o["occupation_labels_by_village"]["bogiston"]["clinic_admin"]==1 and
       all(c.people[k].basis=="roster_only_unplaced" for k in ("p026_n02","p029_n03")))
    ck("public_help_absent_role_not_other_offices",o["occupation_labels_global"].get("public_help",0)==0 and
       c.venues["lr106_yoqand_public_help_candidate"].category=="detached_proposal")
    ck("no_rights_or_external_transaction_data",o["effective_live_assignments_or_permissions"]==0 and
       c.venues["hire_transit_lane"].category=="delegated")
    for wire in (b"bad",b+b" ",bytearray(b)):
        try:
            L.Catalog(wire)
        except ValueError:
            ck("modified_catalog_unissued",True)
        else:
            ck("modified_catalog_unissued",False)
    return c,o


def sample(c,actor,venue,role,minute=595,**change):
    s=L.Stamp(L.STOCK,L.ROSTER,L.OWNER,L.SCHEMA,actor,venue,role,1,38,minute)
    po=(c.posts.get(actor) or c.garden.get(actor))
    venue_obj=c.venues[venue]
    ref=po.qualification_reference if po else "d"*64
    anchor=po.post if po else "unsupported_target"
    activity="garden" if venue=="bog_home_02" else "work"
    condition=L.Conditions(s,"open_fixture",12,300,100,"dry","available",230,"mild_fixture",True,620)
    return L.Snapshot(s,condition,L.Qualification(s,ref,"reviewed_fixture_only"),
       L.Arrival(s,anchor,activity,24,"arrived_fixture","clear_fixture"),L.Permission(s,ref,"allow_local_fixture_reference"),
       L.Supply(s,4) if venue_obj.option=="bakery" or role=="tea_host" else None)._replace(**change)


def run(c,a,b=None,status="hold",reason=None,blank=False):
    r=L.evaluate(c,a,a if b is None else b)
    ck("all_advice_is_inert",r.world_status==L.WORLD and r.effect_flags==() and r.disposition==status)
    ck("held_or_unsupported_has_no_anchor",r.positive_reference_anchor is None or status=="fixture_reference_only")
    if reason is not None:
        ck("expected_reason",r.reason==reason)
    if blank:
        ck("invalid_capture_all_stage_values_blank",r[3:7]==(None,)*4 and r[7]=="not_established" and
           r[8:13]==(None,)*5)
    SAMPLE[r.reason]+=1
    return r


def effects_and_boundary(c):
    for actor,post in (*c.posts.items(),*c.garden.items()):
        venue=c.venues[post.venue]
        a=sample(c,actor,post.venue,post.source_role)
        yes=run(c,a,status="fixture_reference_only")
        ck("six_exact_grounded_references_not_new_work",yes.positive_reference_anchor==post.post and
           yes.occupation_label==post.occupation and yes.source_role==post.source_role and
           yes.role_reference==("voluntary_household_reference" if post.strict_own_home else "exact_stock_post_reference") and
           yes[8:11]==(True,True,True))
        for lo,hi in venue.windows:
            for tick,pos in ((lo-1,False),(lo,True),(hi-1,True),(hi,False)):
                z=sample(c,actor,post.venue,post.source_role,tick)
                value=run(c,z,status="fixture_reference_only" if pos else "hold",
                           reason=yes.reason if pos else "outside_reference_window_or_closed_or_unknown_fixture")
                ck("exact_half_open_post_or_own_home_windows",value.time_in_source_window is pos)
        for delta in (None,0,post.presence_strict_mm-1,post.presence_strict_mm,post.presence_strict_mm+1):
            z=a._replace(arrival=a.arrival._replace(distance_mm=delta))
            y=run(c,z,status="fixture_reference_only" if delta is not None and delta<post.presence_strict_mm else "hold")
            ck("strict_source_presence_distance",y.current_arrival_fixture is (delta is not None and delta<post.presence_strict_mm))
        m=a._replace(qualification=None)
        v=run(c,m,reason="no_exact_current_role_qualification_fixture")
        ck("qualification_separate_from_exact_arrival_and_scope_permission",v[8:11]==(None,True,True))
        m=a._replace(arrival=None)
        v=run(c,m,reason="no_current_arrival_and_access_at_exact_role_post")
        ck("arrival_separate_from_qualification_and_permission",v[8:11]==(True,None,True))
        m=a._replace(permission=None)
        v=run(c,m,reason="no_separate_local_review_scope_permission_fixture")
        ck("permission_separate_from_qualification_and_arrival",v[8:11]==(True,True,None))
        for field,alt in (("qualification",a.qualification._replace(provenance="1"*64)),
                          ("permission",a.permission._replace(provenance="2"*64)),
                          ("arrival",a.arrival._replace(anchor="other_work_post")),
                          ("arrival",a.arrival._replace(agent_state="approaching")),
                          ("arrival",a.arrival._replace(access="blocked")),
                          ("arrival",a.arrival._replace(activity="other"))):
            run(c,a._replace(**{field:alt}))
        for q,z in (("closed_fixture",False),("unknown",False),("open_fixture",True)):
            run(c,a._replace(conditions=a.conditions._replace(declared_open=q)),status="fixture_reference_only" if z else "hold")
        for r in ("break","recovering","higher_priority","unknown"):
            run(c,a._replace(conditions=a.conditions._replace(rest=r)),
                reason="rest_break_or_higher_priority_before_optional_livelihood")
        for field,edge in (("rain_milli",80),("wind_milli",730),("fog_milli",550),("fatigue_milli",790)):
            for v,status in ((edge,"fixture_reference_only"),(edge+1,"hold"),(None,"hold")):
                run(c,a._replace(conditions=a.conditions._replace(**{field:v})),status=status)
        for season in ("cold_fixture","heat_fixture","unknown"):
            z=a._replace(conditions=a.conditions._replace(season=season))
            run(c,z,status="hold" if post.strict_own_home else "fixture_reference_only")
        for vol in (False,None):
            z=a._replace(conditions=a.conditions._replace(volunteers=vol))
            run(c,z,status="hold" if post.strict_own_home else "fixture_reference_only")
        for stock in (None,0,1,24,25,True):
            z=a._replace(supply=L.Supply(a.stamp,stock))
            apply=(venue.option=="bakery" or post.source_role=="tea_host")
            value=run(c,z,status="fixture_reference_only" if apply and type(stock) is int and stock in (1,24) else "hold",
                      blank=stock==25 or stock is True)
            if apply and stock in (None,0):
                ck("ready_offering_stock_separate_from_role_dims",value[8:11]==(True,True,True) and
                    value.supply_fixture==("empty" if stock==0 else "unknown"))
        if post.source_role=="household":
            for w,ok in ((None,False),(350,False),(351,True)):
                run(c,a._replace(conditions=a.conditions._replace(household_wander_milli=w)),
                    status="fixture_reference_only" if ok else "hold")


def freshness(c):
    a=sample(c,"bog_rustam","bogiston_service","baker")
    b=a._replace()
    ck("independent_portable_capture_container",a is not b and a==b and a.stamp is b.stamp)
    run(c,a,b,status="fixture_reference_only")
    for field,repl in (("conditions",a.conditions._replace(declared_open="closed_fixture")),
        ("conditions",a.conditions._replace(rest="break")),("conditions",a.conditions._replace(rain_milli=81)),
        ("conditions",a.conditions._replace(ground="wet")),("arrival",a.arrival._replace(agent_state="absent")),
        ("arrival",a.arrival._replace(distance_mm=650)),("permission",a.permission._replace(state="withheld")),
        ("qualification",a.qualification._replace(state="refused")),("supply",a.supply._replace(available_units=0))):
        z=a._replace(**{field:repl})
        run(c,a,z,reason="same_current_capture_not_confirmed",blank=True)
        run(c,z)
    for field in ("conditions","arrival","permission","qualification","supply"):
        z=a._replace(**{field:getattr(a,field)._replace(stamp=L.Stamp(*a.stamp))})
        run(c,a,z,reason="malformed_or_unscoped_complete_observation",blank=True)
    s=L.Stamp(*a.stamp)
    new=L.Snapshot(s,*(getattr(a,k)._replace(stamp=s) for k in ("conditions","qualification","arrival","permission","supply")))
    ck("separate_immutable_stamps_have_same_values_but_distinct_observation_scope",s==a.stamp and s is not a.stamp)
    run(c,a,new,reason="same_current_capture_not_confirmed",blank=True)
    run(c,new,status="fixture_reference_only")
    for malformed in (False,{},lambda:a,1,a._replace(stamp=a.stamp._replace(epoch=True)),
                      a._replace(conditions=a.conditions._replace(volunteers=1))):
        run(c,malformed,reason="malformed_or_unscoped_complete_observation",blank=True)
    ck("uninitialized_catalog_cleanly_held",L.evaluate(object.__new__(L.Catalog),a,a).reason=="exact_catalog_required")


def universe(c):
    admitted=set()
    thematic=Counter()
    for person,(key,v) in product(c.people,c.venues.items()):
        for role,label in v.roles:
            packet=sample(c,person,key,role)
            p=c.people[person]
            definitive=person in (c.garden if key=="bog_home_02" else c.posts) and (
                (c.posts.get(person) or c.garden.get(person))[:2]==(key,role))
            r=run(c,packet,status="fixture_reference_only" if definitive else "hold")
            if definitive:
                admitted.add((person,key,role))
                ck("only_exact_authored_admissions_with_no_extra_job",r.positive_reference_anchor is not None and p.age>=18 and
                   p.basis=="stock_adult")
            if p.age<18:
                ck("all_roster_minors_refused_independent_fictional_work",r.disposition=="hold")
            if v.category in ("detached_proposal","delegated"):
                ck("proposal_or_related_lane_never_maps_to_qualification_or_arrival",r[8:13]==(None,)*5 and
                   r.source_role is None and not r.effect_flags)
                thematic[(v.option or "delegated")+"_modeled_checks"]+=1
    ck("full_role_crosswalk_exact_result",len(admitted)==6 and len(c.people)==159)
    E["scope_veto_counts"]=dict(thematic)
    E["proposed_for_fixture_only"]=sorted(admitted)


def main():
    c,metadata=exact()
    effects_and_boundary(c)
    freshness(c)
    universe(c)
    out={"schema":"orom.lr126.detached-livelihood-author-replay/1","status":"DETACHED_TYPED_LOCAL_ROLE_REFERENCE__NO_ACTUAL_ASSIGNMENTS",
      "owner":L.OWNER,"owner_blob":D.OWNER_BLOB,"catalog_sha256":L.CATALOG,
      "source_sha256":sha256((ROOT/"livelihood_evidence.py").read_bytes()).hexdigest(),"checks":dict(C),
      "assertions":sum(C.values()),"portable_inert_decisions":sum(SAMPLE.values()),"decision_reasons":dict(SAMPLE),"exact_universe":E,
      "roster_people":metadata["reviewed_people"],"occupation_label_kinds":len(metadata["occupation_labels_global"]),
      "grounded_stock_adults":metadata["source_grounded_stock_adults"],"staff_post_rows":len(c.posts),"voluntary_garden_rows":len(c.garden),
      "actual_staffing_clinic_school_civic_help_repairs_or_garden_work":0,
      "traffic_transaction_world_stock_saves_native_or_APK_CI":False}
    print(json.dumps(out,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
