#!/usr/bin/env python3
"""Pin detached dependency, original stock and authoritative roster, run synthetic proofs."""
from collections import Counter
from dataclasses import FrozenInstanceError, replace
import argparse
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
PUB="e6355c9b7af4655e157673998813c2cb4e576f87"
PREFIX="orom-lr118-household-public-j2"
S="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
T="c22088d6472efbd1a9651ac522fd330dc6aa524b"
R="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
SOURCE_OWNER="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
H="3a6dbdedf5bd8b053ad6bda1f74557d95e27b78f297ccbbffb6d8290ff8e9263"
SOURCE_REPLAY="bf8598ed7a0d1af026569971ebf9cfc2ce4deb7c50a0620400080dca5030f4ab"
PEER_REPLAY="b3c9bfbdd9ed82582608c40d604a27fed4df798084ac5049a5e356ad0da08fc9"
GIT_SAFE={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
          "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
          "GIT_TERMINAL_PROMPT":"0"}
counts=Counter()


def must(x,m):
    if not x:
        raise RuntimeError(m)


def ck(k,x):
    must(x,k)
    counts[k]+=1


def sha(x):
    return hashlib.sha256(x).hexdigest()


def oid(type_,x):
    return hashlib.sha1((type_+" "+str(len(x))+"\0").encode()+x).hexdigest()


def read(p):
    must(p.absolute()==p.resolve() and p.is_file() and p.stat().st_size<500000,"regular named source input: "+str(p))
    return p.read_bytes()


def deps(a):
    public=a.shared/PREFIX
    stock_dir=a.stock_dir
    roster=a.roster_dir
    public_lock=json.loads(read(ROOT/"public-readback.json"))
    recorded=public_lock["published_household"]
    must(recorded["commit"]==PUB and recorded["all_paths_in_evidence_prefix"] is True and
         set(v["file"] for v in recorded["rows"])=={p.name for p in public.iterdir() if p.is_file()} and
         len(recorded["rows"])==8,"eight evidence-only publication bytes")
    content={}
    for q in recorded["rows"]:
        b=read(public/q["file"])
        must(sha(b)==q["sha256"] and oid("blob",b)==q["blob"] and len(b)==q["bytes"],"public detached file "+q["file"])
        content[q["file"]]=b
    must(sha(content["SHA256SUMS"])==H and sha(content["source-replay.json"])==SOURCE_REPLAY and
         sha(content["independent-replay.json"])==PEER_REPLAY and
         {n:h for h,n in (l.split("  ",1) for l in content["SHA256SUMS"].decode().splitlines())}==
         {n:sha(b) for n,b in content.items() if n!="SHA256SUMS"},"fully sealed household authority")
    sys.path[:0]=[str(ROOT),str(public)]
    import pinned_source as pin
    import household_scope as P
    import presence_arbitration as A
    must(P.STOCK==S and P.STOCK_TREE==T and P.ROSTER==R and P.OWNER==SOURCE_OWNER and A.PUBLIC_POLICY==PUB,"owner/stock/roster agreement")
    def g(*args):
        return subprocess.run(["/usr/bin/git","-c","protocol.allow=never","--git-dir="+str(a.stock_git),*args],
                              env=GIT_SAFE,capture_output=True,check=True,timeout=10).stdout
    commit=g("cat-file","commit",S)
    must(oid("commit",commit)==S and commit.startswith(("tree "+T+"\n").encode()) and oid("tree",g("cat-file","tree",T))==T,
         "historical commit and root tree")
    public_roster=public_lock["roster"]
    must(public_roster["commit"]==R and len(public_roster["rows"])==3,"roster publication scope")
    locked={Path(r["path"]).name:r for r in public_roster["rows"]}
    raw={}
    for k,(n,h,id_) in pin.LOCKS.items():
        filename=Path(k).name
        if k.startswith("canon/"):
            b=read(roster/filename);r=locked[filename]
            must(r["blob"]==id_ and r["sha256"]==h and r["bytes"]==n and not r["error"],"remote exact roster preimage "+k)
        else:
            b=read(stock_dir/k)
            must(b==g("cat-file","blob",S+":"+k) and g("ls-tree",T,"--",k)==f"100644 blob {id_}\t{k}\n".encode(),
                 "exact #90 readback "+k)
        must(len(b)==n and sha(b)==h and oid("blob",b)==id_,"compiled input preimage "+k)
        raw[k]=b
    catalog=pin.compile_catalog(raw)
    env=GIT_SAFE|{"OROM_EXACT_STOCK_ROOT":str(stock_dir),"OROM_EXACT_ROSTER_ROOT":str(roster)}
    mode="-IOB" if sys.flags.optimize else "-IB"
    for exe,expected in (("verify_household_scope.py","source-replay.json"),("independent_household.py","independent-replay.json")):
        run=subprocess.run([sys.executable,mode,str(public/exe)],env=env,cwd=public,capture_output=True,check=True,timeout=45)
        must(run.stdout==content[expected],"upstream replay mismatch "+exe)
    proof=json.loads(content["independent-replay.json"])
    must(proof["total"]==2484 and proof["runtime_accepted"] is False,"upstream is no native authority")
    return A,P,catalog,pin.decode_roster(raw["canon/roster.v1.json"]),{
        "public_commit":PUB,"public_file_bytes_matched":8,"upstream_sums":H,"upstream_source_replay":SOURCE_REPLAY,
        "upstream_independent_replay":PEER_REPLAY,"upstream_both_replays_exact_in_current_interpreter_mode":True,
        "upstream_independent_assertions":proof["total"],"exact_stock_commit":S,"exact_stock_tree":T,
        "exact_stock_source_paths":len(raw)-len(locked),"exact_roster_commit":R,"public_roster_byte_matches":len(locked),
        "owner_revision":SOURCE_OWNER}


def compile_cases(A,P,c,roster):
    by_site={}
    stock_homes={}
    for actor,stock in sorted(c.stock_homes.items()):
        h=c.residents[actor].roster_home
        stock_homes.setdefault(h,[]).append(actor)
        by_site.setdefault(stock.site,{}).setdefault(h,[]).append(actor)
    ck("source_scope", len(c.residents)==159 and len(stock_homes)==9 and len(c.stock_homes)==18 and
       len({v.bed for v in c.stock_homes.values()})==18 and all(len(v)==2 for v in stock_homes.values()) and
       all(len(v)==3 for v in by_site.values()))
    fixture_roles={m["id"]:(h["site_id"],m["day_role"],m["routine"]) for h in roster["households"] for m in h["members"]}
    minority=[rid for rid,r in c.residents.items() if r.age<18]
    ck("source_scope",len(minority)==75 and not any(i in c.stock_homes for i in minority) and
       all(fixture_roles[i][1]=="study" for i in minority))
    p023=next(h for h in roster["households"] if h["id"]=="household_p023")
    ck("source_scope",set(P.P023)=={m["id"] for m in p023["members"]} and
       all(m not in c.stock_homes for m in P.P023) and p023["home_binding"]=={"state":"existing_home","home_id":"bog_infill_03"})
    ck("source_scope", all(v==("grandchild","ward") for (i,j),v in c.directed_roles.items() if i=="p023_n01" and j in P.P023[1:]) and
       "bog_infill_03_sofa_a" not in c.common_rooms)
    ck("source_scope",{fixture_roles["bog_rustam"][1],fixture_roles["cha_somon"][1]}=={"baker","mechanic"})
    for k in P.P023[1:]:
        direct=P.decide(c,P.Request("recognize","p023_n01",k))
        ck("p023_exact_kin_fact_without_any_access",direct.status=="source_fact" and
           direct.roles_of_other==("grandchild","ward") and all(v is False for v in direct.as_record()["effects"].values()))

    def moment(site,second=800,epoch=3):
        return P.Moment("fixture_household_observation",epoch,second,site)
    def access(m,a,bed=None,state="unknown",unlocked=True):
        home=c.residents[a].roster_home
        if bed is None:
            return P.OwnAccess(m,a,home,True,unlocked)
        return P.OwnAccess(m,a,home,True,unlocked,bed.bed,bed.room_index,state,True)
    def intent(m,a,f=None,*,safe=True,tired=False,social=False,other=None):
        return A.Intent(m,a,P.Frame(m) if f is None else f,safe,tired,social,other)
    def room(m,a,case="own_room"):
        h=c.residents[a].roster_home
        stock=c.stock_homes[a]
        return A.Presence(m,a,case,stock.bed if case=="own_bed" else h,stock.room_index)
    def single(m,p,f,*,shelter=False):
        return A.Snapshot(m,shelter,(p,),(f,))
    def pair(m,a,b):
        aa,ab=access(m,a),access(m,b)
        ha=c.residents[a].roster_home
        pa=A.Presence(m,a,"common_room",ha+"_sofa_a")
        pb=A.Presence(m,b,"common_room",ha+"_sofa_b")
        f1=P.Frame(m,contact=P.Contact(m,a,b,pa.place,1.625,True,True,True,True,same_common_room=True),access=aa,other_access=ab)
        f2=P.Frame(m,contact=P.Contact(m,b,a,pb.place,1.625,True,True,True,True,same_common_room=True),access=ab,other_access=aa)
        return A.Snapshot(m,False,(pa,pb),(intent(m,a,f1,social=True,other=b),intent(m,b,f2,social=True,other=a)))
    def evaluate(m,snap,trace_focus=None):
        r=A.resolve(c,m,snap,trace_focus)
        wire=r.as_record()
        ck("all_outputs_non_effectful",len(wire["effects"])==len(A.EFFECTS) and
           all(v is False for v in wire["effects"].values()) and
           set(wire)=={"schema","public_household_policy","status","reason","decisions","trace","effects"})
        ck("no_duplicate_result_actor",len({d.actor for d in r.decisions})==len(r.decisions))
        return r
    def decision(r,actor):
        return next(d for d in r.decisions if d.actor==actor)
    def want_hold(group,m,snap):
        r=evaluate(m,snap)
        ck(group,r.status=="hold_snapshot" and not r.decisions and r.trace is None)
        return r
    def want_pattern(group,m,snap,actor,pat, reason=None):
        r=evaluate(m,snap)
        d=decision(r,actor)
        ck(group,r.status=="reviewed_fixture" and d.pattern==pat and (reason is None or d.reason==reason))
        return r

    for actor,stk in sorted(c.stock_homes.items()):
        m=moment(stk.site)
        for state,kind in (("clear","own_room"),("self","own_bed")):
            p=room(m,actor,kind)
            f=intent(m,actor,P.Frame(m,access=access(m,actor,stk,state)),tired=True,social=True)
            want_pattern("unique_and_already_local_own_bed",m,single(m,p,f),actor,"own_bed_observation_eligible")
            want_pattern("weather_before_bed",m,single(m,p,f,shelter=True),actor,"shelter_already_in_own_home")
            want_pattern("danger_before_bed_and_weather",m,single(m,p,replace(f,safe_now=False),shelter=True),actor,"none","unsafe_hold_without_route")
            for flag in (None,True):
                if flag is None:
                    want_pattern("unknown_weather_hold",m,single(m,p,f,shelter=flag),actor,"none","unresolved_safety_or_weather")
            wrong_state="clear" if state=="self" else "self"
            want_hold("bed_self_clear_identity_conflicts",m,single(m,p,replace(f,frame=replace(f.frame,
                           access=access(m,actor,stk,wrong_state)))))
            denied=replace(f,frame=replace(f.frame,access=access(m,actor,stk,state,False)))
            want_pattern("upstream_access_required_for_bed",m,single(m,p,denied),actor,"none","exact_upstream_own_bed_not_advised")
            for missing in (None,access(m,actor,stk,"unknown")):
                want_pattern("unresolved_current_bed_state_hold",m,single(m,p,replace(f,frame=replace(f.frame,access=missing))),
                             actor,"none","own_bed_current_state_unproven")
            for other,o in sorted(c.stock_homes.items()):
                if actor==other:
                    continue
                foreign=replace(p,kind="own_bed",place=o.bed,room=o.room_index)
                want_hold("every_other_private_bed_denied",m,single(m,foreign,f))

        for role in ("work","school"):
            for w,allowed in ((A.RoleWindow(800,801),True),(A.RoleWindow(799,801),True),(A.RoleWindow(800,800),False),
                    (A.RoleWindow(799,800),False),(A.RoleWindow(801,802),False),(A.RoleWindow(-1,801),False),
                    (A.RoleWindow(True,801),False),(A.RoleWindow(799,"801"),False),(A.RoleWindow(799,math.nan),False)):
                role_row=A.Presence(m,actor,role,role_window=w)
                s=single(m,role_row,intent(m,actor,tired=True),shelter=True)
                if allowed:
                    want_pattern("strict_current_work_school_window_blocks_home",m,s,actor,"none","typed_role_absent_from_home_fixture")
                    for p2 in (room(m,actor,"own_room"),room(m,actor,"own_bed"),
                               A.Presence(m,actor,"common_room",c.residents[actor].roster_home+"_sofa_a"),
                               A.Presence(m,actor,"school" if role=="work" else "work",role_window=w)):
                        for claim_pair in ((role_row,p2),(p2,role_row)):
                            r=want_hold("duty_and_second_occupancy_rejected_order_independent",m,replace(s,occupied=claim_pair))
                            ck("same_actor_conflict_reason",r.reason=="same_actor_multiple_occupancy_claims")
                    want_hold("offsite_has_no_local_room",m,replace(s,occupied=(replace(role_row,room=1),)))
                    want_hold("offsite_has_no_local_place",m,replace(s,occupied=(replace(role_row,place="work_fixture"),)))
                    want_hold("offsite_cannot_include_private_access",m,replace(s,intents=(intent(m,actor,P.Frame(m,access=access(m,actor,stk,"clear")),tired=True),)))
                else:
                    want_hold("role_stale_non_half_open_or_untyped",m,s)
        clear=room(m,actor)
        f=intent(m,actor,P.Frame(m,access=access(m,actor,stk,"clear")),tired=True)
        fresh=single(m,clear,f)
        for stale in (replace(m),replace(m,epoch=m.epoch+1),replace(m,second=m.second+1),moment(next(k for k in by_site if k!=m.site))):
            want_hold("stale_exact_scope_or_clock_rejected",stale,fresh)
            want_hold("stale_exact_scope_or_clock_rejected",m,replace(fresh,occupied=(replace(clear,moment=stale),)))
            want_hold("stale_exact_scope_or_clock_rejected",m,replace(fresh,intents=(replace(f,moment=stale),)))
            want_hold("stale_exact_scope_or_clock_rejected",m,replace(fresh,intents=(replace(f,frame=replace(f.frame,moment=stale)),)))
            want_hold("stale_exact_scope_or_clock_rejected",m,replace(fresh,intents=(replace(f,frame=replace(f.frame,access=replace(f.frame.access,moment=stale))),)))
        for bad in [replace(clear,kind="own_bed",room=True),replace(clear,room=1.0),replace(clear,room=None),
                    replace(clear,actor=actor.upper()),replace(clear,kind="HOME"),
                    replace(clear,place="historical_other_home"),replace(clear,role_window=A.RoleWindow(0,900))]:
            want_hold("typed_occupancy_or_alias_refused",m,replace(fresh,occupied=(bad,)))
        for bad in [replace(f,safe_now=1),replace(f,tired="true"),replace(f,wants_family_time=[]),
                    replace(f,family_other=actor),replace(f,frame=replace(f.frame,seen=P.SeenPlace(m,actor,"external",True))),
                    replace(f,frame=replace(f.frame,memory=P.Memory(places=(P.SeenPlace(m,actor,"external",True),)))),
                    replace(f,frame=replace(f.frame,access=replace(f.frame.access,unlocked_access_observed=1)))]:
            want_hold("typed_intent_nonlocal_memory_or_self_refused",m,replace(fresh,intents=(bad,)))
        for bad in [replace(fresh,occupied=list(fresh.occupied)),replace(fresh,intents=()),replace(fresh,shelter_needed=1)]:
            want_hold("typed_snapshot_refused",m,bad)
        r=evaluate(m,fresh,trace_focus=actor.upper())
        ck("unscoped_trace_focus_refused",r.status=="hold_snapshot" and r.trace is None and not r.decisions)
        want_hold("duplicate_identical_intent_not_deduplicated",m,replace(fresh,intents=(f,f)))
        want_hold("duplicate_identical_occupancy_not_deduplicated",m,replace(fresh,occupied=(clear,clear)))
        away=A.Presence(m,actor,"away_unknown")
        want_pattern("unknown_away_cannot_shelter_at_home_by_inference",m,single(m,away,intent(m,actor,tired=True),shelter=True),
                     actor,"none","local_home_presence_unproved")

    for actor in sorted(set(minority)|set(P.P023)):
        m=moment(c.residents[actor].site)
        for k in ("own_home","own_bed","common_room","work","school"):
            target=A.Presence(m,actor,k,"bog_infill_03" if k not in ("work","school") else None,
                              None,A.RoleWindow(700,901) if k in ("work","school") else None)
            r=want_hold("roster_only_minors_and_exact_p023_never_activate",m,single(m,target,intent(m,actor,tired=True)))
            ck("roster_only_refusal_not_job_or_pupil_confirmation",r.reason=="roster_only_or_nonlocal_occupancy")

    for site,houses in sorted(by_site.items()):
        m=moment(site)
        batches=[pair(m,*sorted(v)) for v in houses.values()]
        combined=A.Snapshot(m,False,tuple(p for b in batches for p in b.occupied),tuple(i for b in batches for i in b.intents))
        b=evaluate(m,combined)
        ck("disjoint_same_site_households_no_cross_suppression",len(b.decisions)==6 and
           all(d.pattern=="already_shared_room_family_observation" for d in b.decisions))
        for order in itertools.permutations(range(6)):
            if order[:2] not in ((0,1),(2,3),(4,5),(5,4),(4,0)):
                continue
            perm=replace(combined,occupied=tuple(combined.occupied[j] for j in order),
                         intents=tuple(combined.intents[j] for j in order[::-1]))
            ck("snapshot_order_never_chosen_as_a_tie_breaker",evaluate(m,perm)==b)
        first=batches[0]
        locus=first.occupied[0]
        waiting=first.occupied[1]
        r1,r2=(i.actor for i in first.intents)
        independent_rows=tuple(p for q in batches[1:] for p in q.occupied)
        independent_intents=tuple(i for q in batches[1:] for i in q.intents)
        for role in ("work","school"):
            off=A.Presence(m,r1,role,role_window=A.RoleWindow(798,801))
            si=intent(m,r1,tired=True,social=True,other=r2)
            oi=intent(m,r2,P.Frame(m,access=access(m,r2)),social=True,other=r1)
            mixed=A.Snapshot(m,False,(off,waiting,*independent_rows),(si,oi,*independent_intents))
            result=evaluate(m,mixed)
            ck("disjoint_homes_unaffected_by_blocked_work_or_school_pair",
               decision(result,r1).pattern==decision(result,r2).pattern=="none" and
               sum(d.pattern=="already_shared_room_family_observation" for d in result.decisions)==4)
            end=moment(site,m.second+1)
            old=replace(off,moment=end)
            want_hold("duty_at_exact_end_is_not_current_even_after_frame_repack",end,single(end,old,intent(end,r1,tired=True)))
            new=room(end,r1)
            rest=intent(end,r1,P.Frame(end,access=access(end,r1,c.stock_homes[r1],"clear")),tired=True)
            want_pattern("independent_fresh_own_room_end_of_window_without_teleport",end,single(end,new,rest),r1,
                         "own_bed_observation_eligible")
        new=room(m,r1)
        it=intent(m,r1,P.Frame(m,access=access(m,r1,c.stock_homes[r1],"clear")),tired=True,social=True,other=r2)
        expecting=intent(m,r2,P.Frame(m,access=access(m,r2)),social=True,other=r1)
        isolated=A.Snapshot(m,False,(new,waiting,*independent_rows),(it,expecting,*independent_intents))
        result=evaluate(m,isolated)
        ck("rest_already_home_and_other_households_keep_their_compatible_local_meetings",
           decision(result,r1).pattern=="own_bed_observation_eligible" and decision(result,r2).pattern=="none" and
           sum(d.pattern=="already_shared_room_family_observation" for d in result.decisions)==4)
        invalid=(replace(locus,moment=replace(m)),replace(waiting,place="outside_own_common"))
        negative=replace(first,occupied=invalid)
        ck("reordered_multiple_rejected_claims_keep_same_generic_disposition",
           evaluate(m,negative)==evaluate(m,replace(negative,occupied=invalid[::-1])))
        for b in batches:
            a,other=(v.actor for v in b.intents)
            q=evaluate(m,b)
            ck("all_exact_stock_households_pair",len(q.decisions)==2 and all(d.pattern=="already_shared_room_family_observation" for d in q.decisions))
            p1,p2=b.occupied
            i1,i2=b.intents
            r=want_hold("distinct_actors_same_exact_sofa_refused",m,replace(b,occupied=(p1,replace(p2,place=p1.place))))
            ck("contention_does_not_become_claim",r.reason=="same_exact_common_anchor_multiple_occupancies")
            for bad in (
                replace(p2,kind="own_home",place=c.residents[other].roster_home),room(m,other),
                replace(p2,kind="work",place=None,role_window=A.RoleWindow(0,1000)),
                replace(p2,kind="school",place=None,role_window=A.RoleWindow(0,1000))):
                r=want_hold("current_contact_vs_separate_typed_room_or_duty_conflict",m,replace(b,occupied=(p1,bad)))
                ck("conflict_prior_to_suggestion",r.reason in ("contact_conflicts_with_current_presence","private_or_contradictory_current_access"))
            for contact in (replace(i1.frame.contact,moment=replace(m)),replace(i1.frame.contact,invitation_to_meet_here=True),
                            replace(i1.frame.contact,observer=other),replace(i1.frame.contact,place=p2.place),
                            replace(i1.frame.contact,seen_together=1)):
                want_hold("invalid_exact_or_public_family_contact_refused",m,replace(b,intents=(replace(i1,frame=replace(i1.frame,contact=contact)),i2)))
            for contact in (None,replace(i1.frame.contact,visible=False),replace(i1.frame.contact,calm=False),
                            replace(i1.frame.contact,awake=False),replace(i1.frame.contact,distance_m=2.8),
                            replace(i1.frame.contact,distance_m=math.nan),replace(i1.frame.contact,distance_m=True),
                            replace(i1.frame.contact,distance_m=-1.),replace(i1.frame.contact,same_common_room=False)):
                r=evaluate(m,replace(b,intents=(replace(i1,frame=replace(i1.frame,contact=contact)),i2)))
                ck("upstream_requires_contemporary_clear_calm_awake_and_close_for_both",all(d.pattern=="none" for d in r.decisions))
            f=replace(i1.frame,other_access=replace(i1.frame.other_access))
            r=evaluate(m,replace(b,intents=(replace(i1,frame=f),i2)))
            ck("equal_value_but_not_same_other_access_record_fails_pair",all(d.pattern=="none" for d in r.decisions))
            wrong=next(i.actor for i in combined.intents if i.actor not in (a,other))
            want_hold("non_same_household_sibling_address_not_inferred",m,replace(b,intents=(replace(i1,family_other=wrong),i2)))
            rest=replace(i1,tired=True)
            r=evaluate(m,replace(b,intents=(rest,i2)))
            ck("no_social_fallback_when_existing_partner_needs_rest",all(d.pattern=="none" for d in r.decisions))

    m=moment("bogiston")
    w=pair(m,"bog_rustam","bog_mavluda")
    la,rb=w.intents
    for shelter,sl,sr,tl,tr,lw,rw in itertools.product((False,True,None),(False,True,None),(False,True,None),
              (False,True,None),(False,True,None),(False,True),(False,True)):
        left=replace(la,safe_now=sl,tired=tl,wants_family_time=lw)
        right=replace(rb,safe_now=sr,tired=tr,wants_family_time=rw)
        result=evaluate(m,replace(w,shelter_needed=shelter,intents=(left,right)))
        active=shelter is False and sl is True and sr is True and tl is False and tr is False and lw and rw
        for d,i in ((decision(result,left.actor),left),(decision(result,right.actor),right)):
            expected="already_shared_room_family_observation" if active else (
                      "shelter_already_in_own_home" if shelter is True and i.safe_now is True else "none")
            ck("combinatorial_per_partner_safety_weather_rest_precedence",d.pattern==expected)

    # One before/after control: the unchanged original can advise a greeting
    # to one observer; the batch additionally knows the partner needs rest.
    prior=P.decide(c,P.Request("greet",rb.actor,la.actor,w.occupied[1].place),rb.frame)
    proof=replace(w,intents=(replace(la,tired=True),rb))
    r=evaluate(m,proof,trace_focus=rb.actor)
    trace=r.as_record()["trace"]
    ck("one_local_before_after_trace_no_occupancy_change",
       prior.reason=="own_shared_room_greeting_fixture" and r.trace is not None and
       r.trace.before_presence_class==r.trace.after_presence_class=="common_room" and
       r.trace.reviewed_pattern=="none" and decision(r,rb.actor).reason=="both_current_local_family_members_must_be_available")
    try:
        proof.occupied[0].actor="mutated"
    except FrozenInstanceError:
        ck("immutable_snapshot_and_detached_output", True)
    else:
        raise RuntimeError("mutated fixture")
    copy=r.as_record(); copy["effects"]["may_enter"]=True
    ck("immutable_snapshot_and_detached_output",r.as_record()["effects"]["may_enter"] is False)
    ck("immutable_snapshot_and_detached_output",r==evaluate(m,proof,trace_focus=rb.actor))
    return {"before_prior_single_actor_fixture_advice":prior.reason,
            "after_conflict_envelope_reason":decision(r,rb.actor).reason,"trace":trace,
            "observed_occupancy_changed":False,"no_use_or_movement":True}, {
       "catalog_residents":len(c.residents),"stock_residents":len(c.stock_homes),"stock_homes":len(stock_homes),
       "source_minors_are_fictional_roster_hints_not_pupils":len(minority),"p023_people_unactivated":len(P.P023),
       "observed_or_confirmed_real_pupils_or_jobs":0,"real_current_occupancies_measured":0}


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--shared",type=Path,required=True)
    p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--stock-dir",type=Path,required=True)
    p.add_argument("--roster-dir",type=Path,required=True)
    a=p.parse_args()
    must(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    must(all(f.is_absolute() and f.resolve()==f for f in (a.shared,a.stock_git,a.stock_dir,a.roster_dir)),
         "direct exact source inputs")
    A,P,c,roster,pp=deps(a)
    trace,summary=compile_cases(A,P,c,roster)
    out={"schema":"orom.lr118.household-presence-source-replay/1","status":"PORTABLE_SOURCE_ONLY__NO_NATIVE_AUTHORITY",
         "pins":pp,"source_scope":summary,"one_scoped_before_after_trace":trace,
         "checks":dict(sorted(counts.items())),"assertion_count":sum(counts.values()),
         "all_effects_false":True,"no_writes_or_runtime_game":True,
         "no_actual_school_or_employment_or_occupancy_verified":True}
    print(json.dumps(out,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
