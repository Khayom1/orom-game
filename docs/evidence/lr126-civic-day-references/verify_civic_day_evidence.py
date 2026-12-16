#!/usr/bin/env python3
"""Exact source grounding and playable-day fixture matcher; all services stay detached."""
from collections import Counter
from hashlib import sha1,sha256
from itertools import product
from pathlib import Path
from types import ModuleType
import json,sys

ROOT=Path(__file__).resolve().parent
S=ROOT.parent
sys.path.insert(0,str(ROOT))
import civic_day_evidence as C
COUNTS=Counter()
E={}
CUSTODY="6a020953af021b09b5a084c863d0815099e1658686e087f65e3bcfb3089b5ab9"
OWNER_BLOB="aa94e918209e43b6ee9653d4a6bbe64ed39283ce"
EXACT_DAYS=3


def ck(tag,cond):
    if not cond:raise ValueError(tag)
    COUNTS[tag]+=1


def d(b):return sha256(b).hexdigest()


def blob(b):return sha1(b"blob %d\0"%len(b)+b).hexdigest()


def source():
    p=ROOT/"public-custody.json"
    b=p.read_bytes()
    ck("author_custody_file_exact",d(b)==CUSTODY)
    m=json.loads(b)
    ck("owner_and_exact_read_only_by_commit_custody",m["owner"]==C.OWNER and m["owner_blob"]==OWNER_BLOB and len(m["files"])==12)
    by={}
    prov={}
    for row in m["files"]:
        p=S/row["local"]
        ck("direct_materialization_only",p.is_file() and p.resolve()==p)
        b=p.read_bytes()
        need_path=p.name==Path(row["path"]).name
        ck("matches_hosted_blob_size_and_local_sha256",need_path and (len(b),blob(b),d(b))==
           (row["bytes"],row["git_blob"],row["sha256"]))
        by[(row["component"],row["name"])]=b
        k="peer_"+row["component"] if "replay" in row["name"] else row["component"]
        prov[k]=[row["commit"],row["git_blob"],row["sha256"]]
    def load(label,name):
        p=ModuleType("exact_mtx_"+label)
        sys.modules[p.__name__]=p
        exec(compile(by[(label,name)],"<published "+label+">","exec"),p.__dict__)
        return p
    a=load("school","author/school_pilot_v11.py")
    b=load("clinic","author/clinic_pilot.py")
    h=load("civic","author/help_desk_v11.py")
    l=load("livelihood","livelihood_evidence.py")
    ck("exact_school_clinic_and_public_help_schedules_and_site_ids",[(x.site,x.village,x.open_window) for x in (C.SCHOOL,C.CLINIC,C.CIVIC)]==
       [(a.SITE,a.VILLAGE,a.BOARD_HOURS),(b.SITE,b.VILLAGE,b.HOURS),(h.SITE,h.VILLAGE,h.OPEN)])
    ck("exact_published_current_predecessor_refs_only",[C.SCHOOL.commit,C.CLINIC.commit,C.CIVIC.commit,C.LIVELIHOOD]==
       [prov["school"][0],prov["clinic"][0],prov["civic"][0],prov["livelihood"][0]])
    ck("school_registry_has_zero_real_staff_or_students_or_substitutes",a.STAFF_ASSIGNMENTS==a.STUDENT_ENROLMENTS==a.ACTUAL_SUBSTITUTE_POOL==())
    ck("clinic_no_receiving_service_no_reception_or_exam_assignment",not b.RECEIVING_SERVICES and
       b.SITE_ROLES["reception"]==b.SITE_ROLES["examination"]==() and b.CELLS==((8,12),(8,13)))
    ck("civic_neutral_scope_zero_staff_or_admission",h.ACTUAL_STAFF_ASSIGNMENTS==h.ACTUAL_SUBSTITUTE_ASSIGNMENTS==h.ACTUAL_PUBLIC_SERVICE_ADMISSION==())
    ck("published_civic_peer_clears_only_earlier_synthetic_absence_conflict",json.loads(by[("civic","peer/peer-replay.json")])["relief_held"]==76)
    up=json.loads(by[("livelihood","exact-livelihood-catalog.json")])
    lp=json.loads(by[("livelihood","independent-replay.json")])
    ck("livelihood_is_independently_reviewed_reference_not_live_authority",lp["total"]==50233 and up["effective_live_assignments_or_permissions"]==0 and
       all(up["venue_sources"][site]["kind"]=="detached_proposal" and len(up["venue_sources"][site]["hours"])==1
           for site in C.STATIONS))
    cat=l.Catalog(by[("livelihood","exact-livelihood-catalog.json")])
    r=(S/"orom-lr106-housing-chekal/inputs/roster.v1.json").read_bytes()
    ck("historical_roster_authorized_exact_bytes_not_new_assignments",blob(r)=="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0" and d(r)==a.ROSTER_SHA==b.ROSTER_SHA)
    E["published_refs"]={group:next(row["commit"] for row in m["files"] if row["component"]==group)
                         for group in ("school","clinic","civic","livelihood")}
    return a,b,h,l,cat,r


def mk(site,minute,request=None,day=2):
    return C.SliceKey(C.OWNER,C.STOCK,C.ROSTER,C.LIVELIHOOD,C.SCHEMA,site.site,request or site.requests[0],
                      7,day,minute,minute+12)


def scan(s,k,closure="no_fixture_pause",weather="matched_dry_fixture",access="matched_local_fixture",claims=(),relief=None):
    return C.Capture(k,"initial",s.site,s.commit,closure,weather,access,
        tuple(C.Proof(k,s.site,s.commit,item,grade) for item,grade in claims),relief)


def run(first,last=None,reason=None,blank=False):
    last=first._replace(phase="terminal") if last is None else last
    q=C.evaluate(first,last)
    ck("availability_and_every_effect_flag_remain_false",q.operating_availability=="not_available" and
       q.as_record()["effects"] and all(v is False for v in q.as_record()["effects"].values()))
    if reason:ck("expected_exact_scope_status",q.status==reason)
    if blank:ck("replaced_or_malformed_sample_never_recites_old_source_advice",
                (q.station,q.published_reference_window,q.within_reference_window,q.blockers,q.missing_live_evidence,
                 q.matched_fixture_only,q.relief_sample,q.same_fixture_receipt)==(None,None,None,(),(),(),None,None))
    return q


def exact_days():
    for s in C.STATIONS.values():
        stats=Counter()
        for day in range(EXACT_DAYS):
            for minute in range(1440):
                k=mk(s,minute,day=day)
                q=run(scan(s,k))
                fits=s.open_window[0]<=minute<s.open_window[1]
                ck("same_half_open_board_calendar_hours_not_service",q.within_reference_window is fits and
                   q.published_reference_window==s.open_window and q.station==s.site and not q.matched_fixture_only and
                   len(q.same_fixture_receipt)==64 and tuple(q.missing_live_evidence)==s.source_authority_missing)
                stats["reference_window_only" if fits else "outside_reference_window"]+=1
        E[s.site]={"hours":s.open_window,"model_days":EXACT_DAYS,"sample_counts":dict(stats),"actual_open_minutes":0,
                   "missing_authority_fields":s.source_authority_missing}
        for name,lo in product(s.requests,range(2)):
            for t in (s.open_window[0]-1,s.open_window[0],s.open_window[1]-1,s.open_window[1]):
                k=mk(s,t,name)
                for closure,weather,access,risk in product(("fixture_pause","not_reported","no_fixture_pause"),
                    ("blocked","unknown","matched_dry_fixture"),("blocked","unknown","matched_local_fixture"),
                    ("matched_fixture_only","contradictory")):
                    observations=tuple((w,risk) for w in s.source_authority_missing[:1+lo])
                    q=run(scan(s,k,closure,weather,access,observations))
                    ck("operation_never_released_by_mixed_availability_matrix",
                       len(q.missing_live_evidence)==len(s.source_authority_missing) and
                       (("closure_state_unknown" in q.blockers)==(closure=="not_reported")) and
                       (("explicit_fixture_closure" in q.blockers)==(closure=="fixture_pause")) and
                       (("conflicting_role_or_presence_report" in q.blockers)==(risk=="contradictory")) and
                       (q.status!="within_window_but_no_actual_authority" or
                        (closure=="no_fixture_pause" and weather=="matched_dry_fixture" and access=="matched_local_fixture" and
                         risk=="matched_fixture_only" and q.within_reference_window is True and name!="relief_evidence")))
        k=mk(s,700)
        a=scan(s,k,claims=tuple((x,"matched_fixture_only") for x in s.source_authority_missing))
        r=run(a)
        ck("even_all_matched_fixtures_cannot_fill_missing_current_appointments_enrollment_or_service",
           r.status=="within_window_but_no_actual_authority" and r.matched_fixture_only==r.missing_live_evidence and
           len(r.matched_fixture_only)>0 and r.blockers==C.NOAUTH)
        z=a._replace(phase="terminal")
        for kname,val in (("closed","fixture_pause"),("weather","blocked"),("access","unknown"),
                          ("proofs",z.proofs[:-1]),("proofs",(z.proofs[0]._replace(grade="contradictory"),)+z.proofs[1:])):
            run(a,z._replace(**{kname:val}),"terminal_civic_evidence_changed",True)
        for x in (a._replace(proofs=(a.proofs[0],a.proofs[0])),a._replace(prior_commit=C.LIVELIHOOD),
                  a._replace(proofs=(a.proofs[0]._replace(station="foreign"),)),
                  a._replace(proofs=(a.proofs[0]._replace(grade="actual_authority"),)),
                  a._replace(proofs=(a.proofs[0]._replace(commit=C.LIVELIHOOD),)),
                  a._replace(proofs=(a.proofs[0]._replace(key=k._replace()),))):
            run(x,reason="invalid_or_misbound_civic_observation",blank=True)
        wrong=next(x for x in C.STATIONS.values() if x!=s)
        run(a,scan(wrong,mk(wrong,700))._replace(phase="terminal"),"terminal_civic_evidence_changed",True)
    E["playable_day_grid"]={"station_minute_states":3*1440*EXACT_DAYS,"physical_or_authentic_provider":False}


def aid_restrictions():
    s=C.CIVIC
    k=mk(s,655,"relief_evidence")
    for same,shift,p,r,witness in product((False,True),("on_shift","break","off_shift","unknown"),
         ("at_counter","away","en_route","unknown"),("at_counter","away","en_route","unknown"),(None,"away","en_route")):
        relief=C.Relief(k,shift,p,r,witness,same)
        q=run(scan(s,k,relief=relief))
        match=shift in ("break","off_shift") and same and r=="at_counter" and p in ("away","en_route") and p==witness
        ck("explicit_independent_nonconflicting_primary_absence_only_preserves_symbolic_relief",
           (q.relief_sample=="compatible_relief_fixture_only_no_staff_assignment")==match and q.missing_live_evidence==s.source_authority_missing)
    k=mk(s,655,"inapplicable_service")
    run(scan(s,k),reason="invalid_or_misbound_civic_observation",blank=True)


def exact_upstream(School,Clinic,Help,Live,c,roster):
    a=School.SchoolPilot(roster)
    s=School.fixture_stamp(8,451,1)
    def school(t,state="no_fixture_closure_reported",weather=None,aperture="fixture_clear"):
        if weather is None:weather={"rain":0.,"wind":.1,"fog":.2}
        access={"actor_distance_m":1.2,"primary_offset_m":1.,"cover_ready":True,"cover_center":list(School.COVER_CENTER),
                "cover_radius_m":School.COVER_RADIUS_M,"scope":"fixture_only","path_boundary":aperture,
                "cells":[{"key":list(cell),"frame":s.frame,"ready_frame":s.frame-1,"grid_m":2,"lod":0,"physics":True,
                            "visual":True,"body_rid":630+i*2,"shape_rid":631+i*2} for i,cell in enumerate(School.PHYSICAL_CELLS)]}
        return json.dumps({"schema":School.SCHEMA,"stock":School.BASE,"roster":School.ROSTER_SHA,"shape_probe":School.PROBE_SHA,
            "stamp":dict(zip(School.STAMP_KEYS,School.values(s))),"minute":t,"closure":state,"weather":weather,
            "access":access,"reports":[],"substitute_candidate":None},sort_keys=True,separators=(",",":")).encode()
    for t,status in ((479,"outside_authored_board_window"),(480,"reference_window_but_no_assigned_staff_or_enrollees"),
                     (929,"reference_window_but_no_assigned_staff_or_enrollees"),(930,"outside_authored_board_window")):
        f=school(t); z=a.read(School.Observation(School.INITIAL_PHASE,s,f),School.Observation(School.TERMINAL_PHASE,s,f))
        ck("school_predecessor_board_time_never_staffs_or_enrolls",z["status"]==status and not z["current_school_open"] and
           z["teacher_confirmed"]==z["attendance_confirmed"]==0 and z["staff_assignments"]==z["enrolments"]==[])
    for term,why in ((school(500,"fixture_local_pause"),"fixture_closure_reported"),
                     (school(500,"unknown"),"closure_state_unknown"),
                     (school(500,aperture="blocked"),"hold_unverified_school_access"),(school(500,weather={"rain":.081,"wind":0,"fog":0}),"hold_unknown_weather_or_shelter")):
        z=a.read(School.Observation(School.INITIAL_PHASE,s,term),School.Observation(School.TERMINAL_PHASE,s,term))
        ck("school_reference_held_for_explicit_closure_unknown_access_or_weather",z["status"]==why and not z["may_attend_or_move"])
        z=a.read(School.Observation(School.INITIAL_PHASE,s,school(500)),School.Observation(School.TERMINAL_PHASE,s,term))
        ck("school_real_source_portable_terminal_payload_changes_fail_closed",z["status"]=="fixture_payload_changed_at_terminal")
    q=Clinic.stamp_fixture(8,450,100)
    ticket=Clinic.fixture_row(q,"queue",{"ticket":"fixture_0001","lane":"reception_access","entered_tick":25,
                                       "entered_epoch":q.epoch,"order":1})
    staff={n:None for n in Clinic.LOCAL}
    n="p026_n02"
    staff[n]=Clinic.fixture_row(q,"presence",{"site":Clinic.SITE,"id":n,"occupation":"clinic_admin","role_claim":"reception",
                                               "state":"claimed_present","position":list(Clinic.RECEPTION)})
    def cl(t):
        return {"schema":Clinic.SCHEMA,"stock":Clinic.BASE,"roster_sha":Clinic.ROSTER_SHA,"alternate_peer_sha":Clinic.PEER,
                "stamp":dict(zip(Clinic.STAMP_KEYS,Clinic.imprint(q))),"minute":t,"presence":staff,"queue":[ticket],
                "approach":{"origin":"suman_east_loop_anchor","weather":{"rain":.0,"wind":.0,"fog":.0},
                            "terrain":None,"crossing":"unknown"},"requested_referral":Help.SITE}
    for t,within in ((479,False),(480,True),(1019,True),(1020,False)):
        z=Clinic.assess(q,cl(t))
        ck("clinic_reference_hours_do_not_create_reception_exam_or_referral",z["availability"]["reference_window_open"] is within and
           not z["availability"]["live_open"] and not z["may_open"] and z["availability"]["reception"]["staff_ids"]==[] and
           z["availability"]["examination"]["staff_ids"]==[] and z["referral"]["state"]=="UNKNOWN_NO_MAPPED_RECEIVING_SERVICE" and
           not z["referral"]["assigned"] and z["queue"]["rows"][0]["state"]=="expired_without_action" and
           not z["may_book_or_assign"] and not z["approach"]["safe_to_travel"])
    u=iter(((q,cl(600)),(q,dict(cl(600),requested_referral=None))))
    z=Clinic.SnapshotReader().read(q,lambda:next(u))
    ck("clinic_exact_combined_fixture_reader_holds_changed_terminal_payload",z["reason"]=="payload_changed_before_return" and not z["currently_open"])
    p=Help.Stamp(Help.STOCK,Help.SITE_PLAN,Help.SITE,Help.VILLAGE,Help.FIXTURE,Help.SAMPLE_SCENE,7,444)
    w=Help.Weather(.0,.1,.2,False,"dry")
    ac=Help.Access(Help.VISITOR,"clear",Help.APPROACH,Help.COUNTER,"centered","chest_and_eye_clear")
    primary=Help.Duty(Help.PRIMARY,Help.SITE,Help.VILLAGE,p.day,"primary",38,(480,800),(650,680),"away","local_walk_proved_in_fixture",None)
    reserve=Help.Duty(Help.RESERVE,Help.SITE,Help.VILLAGE,p.day,"substitute",44,(600,850),None,"at_desk","local_walk_proved_in_fixture",Help.PRIMARY)
    report=Help.Absence(p,655,Help.PRIMARY,Help.RESERVE,"away","independent_presence_fixture","not_at_public_counter_in_fixture")
    a=Help.Observation(p,655,"none",w,ac,(primary,reserve),report)
    u=Help.Request("lost_item","bag")
    for x,expected in ((a,"neutral_text_sample"),(a._replace(primary_absence=None),"fixture_primary_absence_unverified"),
                       (a._replace(duties=(primary._replace(presence="at_desk"),reserve),primary_absence=None),"conflicting_fixture_assignment"),
                       (a._replace(closure="posted"),"posted_closure_sample"),(a._replace(closure="unknown"),"closure_unverified")):
        z=Help.preview(u,x,x)
        ck("civic_public_v11_relief_and_closure_are_sample_only",z.status==expected and z.actual_effects==() and z.world_status==Help.WORLD_HOLD)
    z=Help.preview(u,a,a._replace(closure="posted"))
    ck("civic_public_v11_current_fixture_never_reuses_old_direction_after_closure",z.status=="fixture_capture_changed" and z.actual_effects==() and not z.notice_tg)
    for site,actor,role in ((C.SCHOOL,"gulnora","teacher"),(C.CLINIC,"p026_n02","reception"),(C.CLINIC,"p029_n03","examination"),
                            (C.CIVIC,"navruz","directions_and_lost_property")):
        m=Live.Stamp(Live.STOCK,Live.ROSTER,Live.OWNER,Live.SCHEMA,actor,site.site,role,1,1,650)
        co=Live.Conditions(m,"open_fixture",0,0,0,"dry","available",0,"mild_fixture",True,620)
        v=Live.Snapshot(m,co,None,None,None,None)
        r=Live.evaluate(c,v,v)
        ck("livelihood_labels_and_reference_windows_cannot_supply_staff_receipts",r.disposition=="hold" and
           r.source_kind=="detached_proposal" and r.source_role is None and r.qualification_fixture is None and r.effect_flags==())


def table():
    # Deliberately compact comparison aid; full minute populations are in
    # source-replay.json. This is not a fixture scheduler or player HUD.
    print("site	case	logical_minute	within_reference_window	actual_availability	decision	blockers	missing_current_evidence	relief_sample")
    for site in C.STATIONS.values():
        lo,hi=site.open_window
        grid=[("before_window",lo-1,{}),("first_reference_minute",lo,{}),
              ("final_reference_minute",hi-1,{}),("boundary_closed",hi,{}),
              ("explicit_pause_at_noon",720,{"closure":"fixture_pause"}),
              ("unknown_closure_at_noon",720,{"closure":"not_reported"}),
              ("weather_unknown_at_noon",720,{"weather":"unknown"}),
              ("path_blocked_at_noon",720,{"access":"blocked"}),
              ("conflicting_presence_at_noon",720,{"claims":((site.source_authority_missing[0],"contradictory"),)}),
              ("every_component_matches_synthetic_sample",720,{"claims":tuple((x,"matched_fixture_only") for x in site.source_authority_missing)})]
        for name,t,opt in grid:
            a=scan(site,mk(site,t),**opt)
            z=C.evaluate(a,a._replace(phase="terminal"))
            print("\t".join((site.site,name,str(t),str(z.within_reference_window).lower(),z.operating_availability,z.status,
                  ",".join(z.blockers),",".join(z.missing_live_evidence),z.relief_sample or "")))
    site=C.CIVIC
    k=mk(site,655,"relief_evidence")
    for nm,r in (("relief_without_absence",C.Relief(k,"break","unknown","at_counter",None,False)),
         ("relief_dual_at_counter",C.Relief(k,"break","at_counter","at_counter",None,False)),
         ("relief_symbolic_confirmed_absence",C.Relief(k,"break","away","at_counter","away",True))):
        a=scan(site,k,relief=r)
        z=C.evaluate(a,a._replace(phase="terminal"))
        print("\t".join((site.site,nm,str(k.minute),"true",z.operating_availability,z.status,
              ",".join(z.blockers),",".join(z.missing_live_evidence),z.relief_sample or "")))

def main():
    src=source()
    exact_days()
    aid_restrictions()
    exact_upstream(*src)
    o={"schema":"orom.lr126.civic-day-author-replay/1","owner":C.OWNER,"owner_blob":OWNER_BLOB,
       "public_custody_sha256":CUSTODY,"policy_sha256":d((ROOT/"civic_day_evidence.py").read_bytes()),
       "total_assertions":sum(COUNTS.values()),"checks":dict(COUNTS),"scope_and_grid":E,
       "actual_appointments_attendance_assignments_relief_referral_treatment_or_contact":0,
       "live_route_native_device_or_APK_CI_saves":False,"status":"MATCH_DETACHED_REFERENCES__MAINTAIN_CLOSED_OR_UNKNOWN"}
    print(json.dumps(o,sort_keys=True,indent=2,ensure_ascii=False))


if __name__=="__main__":
    if sys.argv[1:]==["--table"]:
        table()
    elif not sys.argv[1:]:
        main()
    else:
        raise SystemExit("usage: verify_civic_day_evidence.py [--table]")
