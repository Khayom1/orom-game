#!/usr/bin/env python3
"""Exact source derivation, separate service proof bridges, and family week replay."""
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
S=ROOT.parent
sys.path.insert(0,str(ROOT))
import derive_source_catalog as D
import family_routine as F

OWNER="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
OWNER_BLOB="269a52aa96b71bce4f921a20123344a445683d71"
GARDEN_PUBLIC="b89bf2a6"
GARDEN=S/"orom-lr118-home-garden-public-j2"
BAKERY=S/"orom-lr118-bakery-v131-public-j2"
SCHOOL=S/"orom-lr118-school-v11-public-j2"
HOUSE=S/"orom-lr118-household-public-j2"
PRESENCE=S/"orom-lr118-household-presence-public-j2"
SC001=S/"orom-sc001-intake.UIJxcjCV/inputs/property.json"
GIT=S/"orom-lr102-inventory-peer/work/orom.bare"
SOURCE=[]
DIRECT=[]
GRID=Counter()
READ=F.Weather(0,250,100,"dry",False)
slots=F.UseSlots("fixture_available","fixture_available","fixture_available")
FREE="fixture_verified"
CLEAR="clear_or_same"
Said="bog_said"
Zebo="bog_zebo"
RUST="bog_rustam"
MAV="bog_mavluda"


def must(ok,label):
    if not ok:raise ValueError(label)


def check(tab,label,ok):
    must(ok and label not in tab,label)
    tab.append(label)


def exact(path,pin):
    must(path.is_file() and path.resolve()==path,"exact regular source "+str(path))
    b=path.read_bytes()
    must(sha256(b).hexdigest()==pin,"source digest "+str(path))
    return b


def git(*args):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1",
       "GIT_CONFIG_COUNT":"1","GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never","GIT_NO_LAZY_FETCH":"1",
       "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    return subprocess.check_output(["/usr/bin/git","--no-replace-objects","--git-dir",str(GIT),*args],env=env,timeout=12)


def module(path,pin,n):
    exact(path,pin)
    s=importlib.util.spec_from_file_location(n,path)
    m=importlib.util.module_from_spec(s)
    sys.modules[n]=m;s.loader.exec_module(m)
    return m


def sources():
    def ev(l,v):check(SOURCE,l,v)
    raw=D.read_pins()
    ev("exact public #90 stock head and tree",git("rev-parse",D.STOCK+"^{tree}").decode().strip()==D.TREE and D.STOCK==F.STOCK)
    for n,b in raw.items():
        if n=="roster":continue
        f="game/"+n;oid=D.PINS[n][2]
        ev("independent immutable local stock byte and Git blob "+f,
           b==git("cat-file","blob",D.STOCK+":"+f) and
           git("ls-tree",D.STOCK,"--",f).decode().strip()==f"100644 blob {oid}\t{f}")
    r=json.loads(raw["roster"])
    refs=json.loads(exact(S/"orom-lr106-resident-routine-v2/handoff/source-lock.json",
           "3415457038a965e16121a379963d6c13b258f45acee0315d50333dca898de19d"))
    d=refs["related_source_inputs"]["roster"]
    ev("two preceding exact views bind roster to authoritative a627ebdb without stock body claim",
       d["public_commit"]==D.ROSTER and d["git_blob"]==D.ROSTER_BLOB==F.ROSTER and
       d["sha256"]==D.PINS["roster"][1] and raw["roster"]==exact(S/"orom-sc001-intake.UIJxcjCV/inputs/current.json",d["sha256"]))
    cat=exact(ROOT/"exact-family-catalog.json",F.CATALOG_SHA)
    parsed=json.loads(cat)
    ev("offline reproducible exact intermediate catalog, no placement edits",D.wire(D.derive(raw))==cat)
    old=json.loads(exact(HOUSE/"source-replay.json","bf8598ed7a0d1af026569971ebf9cfc2ce4deb7c50a0620400080dca5030f4ab"))
    hpeer=json.loads(exact(HOUSE/"independent-replay.json","b3c9bfbdd9ed82582608c40d604a27fed4df798084ac5049a5e356ad0da08fc9"))
    exact(HOUSE/"SHA256SUMS","3a6dbdedf5bd8b053ad6bda1f74557d95e27b78f297ccbbffb6d8290ff8e9263")
    hold=json.loads(exact(PRESENCE/"author/freeze-manifest.json","798d823bd80d9d573ff1d434129ad9a2dae524b45bdbcbeba145f3bce2cedca1"))
    exact(PRESENCE/"peer/replay-IB.json","07e8530419c95b0ccff446886677f076465e5df04164f1634b2949a4fc94f30a")
    ev("exact independent and authored household scopes unchanged; no cloned runtime graph",not hpeer["runtime_accepted"] and
       hpeer["source_receipt"]==sha256(exact(HOUSE/"source-replay.json","bf8598ed7a0d1af026569971ebf9cfc2ce4deb7c50a0620400080dca5030f4ab")).hexdigest() and
       old["checks"]["roster_only_no_loaned_bed"]==141 and not any(old["effects"].values()))
    fs=F.sealed_catalog(cat)
    adults=[x for h in fs.houses.values() for x in h.adults]
    depend=[(h,x) for h in fs.houses.values() for x in h.paper]
    roster_by={h["id"]:h for h in r["households"]}
    ev("source beds unique, three exact homes each district; p023 and 141 roster-only persons have no body or bed added",
       len(fs.houses)==9 and len(adults)==len({a.bed for a in adults})==18 and
       Counter(h.site for h in fs.houses.values())=={"sarband":3,"bogiston":3,"chashmasor":3} and
       not any("p023" in x for x in fs.houses) and parsed["global_roster_people"]==159)
    for i,h in enumerate(fs.houses.values()):
        f=roster_by[h.family]
        for x in h.adults:
            ev("exact stable adult own bed "+x.identity, f["home_binding"]["home_id"]==h.home and
               x.bed==h.home+"_bed_"+str(x.slot) and x.age>=18 and
               x.roster_label==next(p["day_role"] for p in f["members"] if p["id"]==x.identity))
        for x in h.paper:
            mates=set(a.identity for a in h.adults)
            valid=sorted({a for kind,a,b in f["family_edges"] if kind in ("parent_of","guardian_of") and
                         b==x.identity and a in mates}) if x.role=="paper_child" else sorted({
                         b for kind,a,b in f["family_edges"] if kind=="parent_of" and a==x.identity and b in mates})
            mon=next(y for y in f["members"] if y["id"]==x.identity)
            ev("only exact direct fictional family role for "+x.identity+" "+x.role,
               tuple(valid)==x.direct_allowed_adults and ("legacy_profile" not in mon) and
               mon["age_years"]==x.age and mon["life_stage"] in ("child","adolescent","elder"))
    ev("role counts all executable adults vs paper dependents in the grounded homes",len(depend)==19 and
       Counter(d.role for _,d in depend)=={"paper_child":16,"paper_elder":3} and all(len(x.direct_allowed_adults)>0 for _,x in depend))
    base=raw["rural_life.gd"].decode()
    ev("weekly household chores are a proposal, not existing #90 cooking/cleaning or stock role assignment",
       "hour>=6.6 and hour<8.1" in base and "hour>=12.1 and hour<13.4" in base and "hour>=18.3 and hour<19.6" in base and
       'float(value.hunger)>.57' in base and '"pantry":8,"capacity":12' in base and
       'int(family.pantry)>0' in base and "family.pantry=int(family.pantry)-1" in base and
       all(v not in base.split("const ACTIVITIES: Array=",1)[1].splitlines()[0] for v in ("cook","clean","school","animal")))
    gm=json.loads(exact(GARDEN/"author/freeze-manifest.json","d7bcf93270327c0eb4c9514363f6e5158df5dcaab7385c92a26af97cddb3542d"))
    gi=json.loads(exact(GARDEN/"peer/independent-garden-result.json","527a3b2e98059a6258a77f19f0294bad2def8214b0c9531d30c7ba1aabf94f13"))
    ev(" exact garden b89bf2a6 public checkpoint (parent pointer); locally read exact source and independent receipts",
       gm["files"]["garden_routine.py"]["sha256"]==F.GARDEN and gm["native_actor_travel_farm_rights_and_livestock"] is False and
       gi["pins"]["author_manifest"]=="d7bcf93270327c0eb4c9514363f6e5158df5dcaab7385c92a26af97cddb3542d")
    bm=json.loads(exact(BAKERY/"author/freeze-manifest.json","cfdcd784d8af8c664d42de00645ace9f98d83e34332eba8fd85527a38b534a68"))
    exact(BAKERY/"peer/independent-result.json","adb92744b60aeaf3f84a83b5169bd798265516609d4017af24e7adf0886ee9fa")
    ev("separate bakery staff and customer checkpoint never confers actual work, stock or order",
       bm["files"]["bakery_pilot.py"]["sha256"]==F.BAKERY and not bm["actual_producer_or_services_authorized"])
    school=json.loads(exact(SCHOOL/"author/handoff.NON_RUNNABLE.json","a9031a4cf9566a70815bde1de95e911976efef2fc0dac53a57b5493f2a419400"))
    exact(SCHOOL/"peer/peer-replay.json","91b46ea49f1e0002688ce2f3de465b0d143c0e134df56c858852ac11ba02a5e1")
    prop=json.loads(exact(SC001,"d3a11f3432cdccb264792b711feea256a6a91410eaf3f84e284a8b335a8d3087"))
    ev("School remains zero attendance/staff; SC001 unmapped and no actual ownership for family scheduler",
       school["real_attendance_or_staff_assignment"]==0 and school["native_mount_continue_lan_and_actual_school"]=="HOLD" and
       prop["stats"]["verified_land_parcels"]==prop["stats"]["verified_lr060_owned_animals"]==0 and
       prop["stats"]["households"]==40 and not prop["promotion"]["ready"])
    return fs,module(GARDEN/"author/garden_routine.py",F.GARDEN,"exact_prior_garden"),module(
       BAKERY/"author/bakery_pilot.py",F.BAKERY,"exact_prior_bakery"),{"old_household_manifest_summary_keys":sorted(hold),
       "source_homes":9,"stock_adults":18,"paper_children":16,"paper_elders":3,"actual_extra_roles":0,
       "read_only_other_scope_sha256":{"household_peer":"b3c9bfbdd9ed82582608c40d604a27fed4df798084ac5049a5e356ad0da08fc9",
       "garden_source":F.GARDEN,"bakery_source":F.BAKERY,"SC001":"d3a11f3432cdccb264792b711feea256a6a91410eaf3f84e284a8b335a8d3087"}}


def stamp(h,d=0,t=615,frame=7,epoch=11):
    return F.Stamp(F.STOCK,F.ROSTER,F.SCOPE,h.family,h.site,h.home,epoch,d,t,frame)


def frame(h,d=0,t=615,wx=READ,uses=slots,**kwargs):
    s=stamp(h,d,t,frame=kwargs.get("frame",7),epoch=kwargs.get("epoch",11))
    a=tuple(F.Adult(s,k.identity,k.age,k.stock_role,h.home,"common",h.common[i],FREE,CLEAR,
            "available",25,30,600) for i,k in enumerate(h.adults))
    return F.Frame(s,a,wx,uses,(),())


def actor_edit(o,i,**kwargs):
    rows=list(o.adults);rows[i]=rows[i]._replace(**kwargs)
    return o._replace(adults=tuple(rows))


def place(o,i,kind,key):
    return actor_edit(o,i,place_kind=kind,anchor=key)


def proof(o,person,kind,target,source,state,site=None):
    return o._replace(duties=o.duties+(F.Duty(o.stamp,person,kind,site or o.stamp.site,target,source,state),))


def demands(o,h,person,kind,**kwargs):
    q=F.PaperCare(o.stamp,person,h.home,kind,"same_home_common_fixture",h.home+"_common_room_fixture","check_in_requested")
    return o._replace(demands=o.demands+(q._replace(**kwargs),))


def valid_result(r):
    return r.world_status==F.HOLD and r.effect_flags==()


def plan(C,m,o,end=None):
    r=F.choose(C,m,o,o if end is None else end)
    must(valid_result(r),"family preview leaked a real effect")
    return r


def kinds(r):
    return tuple(x.decision for x in r.slots)


def claim(C,m,o,x):
    return F.fixture_completion(C,m,o,o,x)


def apply(C,m,o,acks):
    r=F.settle(C,m,o,o,acks)
    must(valid_result(r),"toy ledger leaked a real effect")
    return r


def eq(label,truth):
    check(DIRECT,label,truth)


def narrow_before_after(C):
    h=C.houses["bog_family_02"]
    m=F.new_ledger(C,h.family,11,0,2,1,4)
    o=frame(h,t=465)
    o=actor_edit(actor_edit(o,0,hunger=80),1,hunger=80)
    saved=m
    r=plan(C,m,o)
    eq("Two adults one portion, ordinary breakfast fairness produces one meal and one virtual prep, never a double allocation",
       Counter(kinds(r))=={"meal":1,"cook":1} and m==saved and not r.effect_flags and all(x.existing_anchor in h.common for x in r.slots))
    a,b=r.slots
    run=apply(C,m,o,(claim(C,m,o,a),claim(C,m,o,b)))
    n=run.ledger
    eq("Confirmed synthetic transition preserves shared food total minus one eaten serving, raw→prepared separate",
       (m.raw,m.prepared,m.dirty)==(2,1,4) and (n.raw,n.prepared,n.dirty)==(1,1,4) and
       n.raw+n.prepared==m.raw+m.prepared-1 and sorted(k for _,k in run.virtual_completions)==["cook","meal"])
    none=apply(C,m,o,()).ledger
    eq("No hypothetical completion advances only pure cursor, no automatic modeled resource change",
       (none.raw,none.prepared,none.dirty)==(m.raw,m.prepared,m.dirty) and none.last_slot==o.stamp.minute//15 and none.loads==m.loads)
    eq("Same game slice explicitly spent cannot consume twice in the projected ledger",
       apply(C,n,o,(claim(C,m,o,a),)).state=="stale_epoch_spent_slice_or_unobserved_day_gap")
    later=frame(h,t=480);later=actor_edit(actor_edit(later,0,hunger=80),1,hunger=80)
    eq("Using older same-looking confirmation cannot be applied to fresh slice ordinal",
       apply(C,n,later,(claim(C,m,o,a),)).state=="invalid_synthetic_confirmation")
    eq("Mutating paired schedule or weather recomputes no plan before settlement",
       F.settle(C,m,o,o._replace(weather=None),(claim(C,m,o,a),)).state=="capture_changed_or_unpaired")
    eq("Report not scoped to correct adult anchor cannot settle",
       apply(C,m,o,(claim(C,m,o,a)._replace(anchor=h.yard),)).state=="unmatched_synthetic_completion_no_resource_change")
    eq("One adult cannot settle two completions for same time slice",
       apply(C,m,o,(claim(C,m,o,a),claim(C,m,o,a))).state=="invalid_synthetic_confirmation")
    eq("Externally forged completion proof string or copied frame stamp gives no projected change",
       all(apply(C,m,o,(x,)).state=="invalid_synthetic_confirmation" for x in
           (claim(C,m,o,a)._replace(proof="live"),claim(C,m,o,a)._replace(stamp=F.Stamp(*o.stamp)))))
    empty=F.new_ledger(C,h.family,11,0,1,0,4)
    r=plan(C,empty,o)
    eq("No serving materializes from someone else's same-slice cooking",
       Counter(kinds(r))=={"cook":1,"hold_no_current_prepared_portion":1})
    rr=apply(C,empty,o,tuple(claim(C,empty,o,x) for x in r.slots if x.decision=="cook")).ledger
    eq("One new projected portion becomes available only for next source slice",
       (rr.raw,rr.prepared)==(0,1) and kinds(plan(C,rr,later)).count("meal")==1)
    foodless=F.new_ledger(C,h.family,11,0,0,0,4)
    rr=plan(C,foodless,o)
    eq("Empty virtual food holds both meals without inventing supply order or shopping",kinds(rr)==("hold_no_current_prepared_portion",)*2)
    for i in (0,1):
        x=actor_edit(o,i,fatigue=75)
        z=plan(C,m,x)
        eq("Fatigued stock adult retains a rest claim above ordinary household labor "+str(i),
           z.slots[i].decision=="rest" and z.slots[i].existing_anchor==h.common[i])
    return {"source_prior_pantry_check_already_exists":True,"starting_toy_ledger":(m.raw,m.prepared,m.dirty),
            "after_make_and_one_eat":(n.raw,n.prepared,n.dirty),"no_same_slot_new_serving":True}


def relational(C):
    n=0
    for h in C.houses.values():
        m=F.new_ledger(C,h.family,11,0,3,2,0)
        # Two grounded adults already in their own common room with quiet needs.
        o=frame(h,t=643)
        people={x.identity:x for x in h.paper}
        for x in h.paper:
            q=demands(o,h,x.identity,x.role)
            r=plan(C,m,q)
            key="paper_child_check_in" if x.role=="paper_child" else "paper_elder_help"
            good=[p for p in r.slots if p.decision==key]
            eq("Exact direct same-home paper-care only "+x.identity,len(good)==1 and good[0].paper_subject==x.identity
                and good[0].actor in x.direct_allowed_adults and r.held_demands==0 and x.identity not in {v.actor for v in r.slots})
            n+=1
            for v,k in (("unseen","paper_presence"),("away","paper_presence"),("declined","willingness"),
                        ("unconfirmed","willingness")):
                rr=plan(C,m,demands(o,h,x.identity,x.role,**{k:v}))
                eq("No request/presence cannot be invented for "+x.identity+" "+v,key not in kinds(rr) and rr.held_demands==1)
            eq("No private room switch for paper dependent "+x.identity,
               plan(C,m,demands(o,h,x.identity,x.role,common_room_projection=h.home+"_foreign_room")).reasons=="malformed_ownership_or_detached_snapshot")
            eq("No role promotion for paper minor/elder "+x.identity,
               plan(C,m,actor_edit(o,0,identity=x.identity,age=x.age)).reasons=="malformed_ownership_or_detached_snapshot")
            ineligible=[i for i,a in enumerate(h.adults) if a.identity not in x.direct_allowed_adults]
            if ineligible:
                rr=q
                for i,a in enumerate(h.adults):
                    if a.identity in x.direct_allowed_adults:rr=actor_edit(rr,i,priority="busy")
                z=plan(C,m,rr)
                eq("Partner not inferred as adult child's elder-care delegate "+x.identity,
                   key not in kinds(z) and z.held_demands==1)
            q=demands(q,h,x.identity,x.role)
            eq("Duplicate same dependent report rejected "+x.identity,
               plan(C,m,q).reasons=="malformed_ownership_or_detached_snapshot")
        if len(people)>=2:
            x,y=tuple(people.values())[:2]
            q=demands(demands(o,h,x.identity,x.role),h,y.identity,y.role)
            v=plan(C,m,q)
            eq("Single advisory care slot no duplicate cross-house assignment in "+h.family,
               sum(k.startswith("paper_") for k in kinds(v))==1 and v.held_demands==1)
    eq("All homes contribute only grounded paper care, all 19 exact dependents replayed",n==19)
    return n


def bridge_garden(C,g):
    h=C.houses["bog_family_02"]
    m=F.new_ledger(C,h.family,11,0,3,1,0)
    for i,key in enumerate((Said,Zebo)):
        row=g.GROWERS[key]
        s=g.Stamp(g.STOCK,g.ROSTER_BLOB,g.ANCHORS_BLOB,g.SCOPE,g.SITE,g.HOME,12,31,0)
        a=g.Actor(key,g.SITE,g.FAMILY,g.HOME,row.age,row.role_stock,"garden","no_higher_priority_reported",.6)
        t=g.Access(row.work_goal,g.POINTS[row.work_goal],True,False,True,"fixture_supported",(),"fixture_clear",
                   "not_needed","free_or_same_actor")
        input_g=g.Observation(s,a,599,"none_reported",g.Weather(0.,.1,.1,False,"dry"),t)
        before=g.choose("household_garden",input_g,input_g)
        eq("Exact garden #90 published helper confirms reference shape, not labor for "+key,
           before.state=="retain_reported_own_garden_reference" and before.source_goal==row.work_goal and before.actual_effects==())
        o=place(frame(h,t=599),i,"garden",row.work_goal)
        q=proof(o,key,"own_home_garden",row.work_goal,F.GARDEN,before.state)
        eq("Bridge accepts exact existing own garden output only as a no-harvest continuation "+key,
           plan(C,m,q).slots[i].decision=="preserve_own_garden_reference_no_harvest")
        for label,v,why in (
            ("closed",proof(place(frame(h,t=708),i,"garden",row.work_goal),key,"own_home_garden",row.work_goal,F.GARDEN,before.state),"hold_external_unverified_role_window_or_receipt"),
            ("bad pin",proof(o,key,"own_home_garden",row.work_goal,"f"*64,before.state),"hold_external_unverified_role_window_or_receipt"),
            ("bad site",proof(o,key,"own_home_garden",row.work_goal,F.GARDEN,before.state,"chashmasor"),"hold_external_scope_or_separate_venue_mismatch"),
            ("storm",q._replace(weather=READ._replace(approaching=True)),"hold_external_or_garden_exposure_unknown_or_unsafe"),
            ("role marker only",o,"hold_external_or_garden_duty_without_separate_current_proof")):
            eq("Own garden separate "+key+" "+label,plan(C,m,v).slots[i].decision==why)
        x=plan(C,m,q).slots[i]
        eq("Garden continuation cannot generate a confirmed harvest or slot write "+key,
           apply(C,m,q,(claim(C,m,q,x),)).state=="invalid_synthetic_confirmation")
    r=GARDEN/"peer/independent-garden-result.json"
    return {"published_exact_source":F.GARDEN,"peer_digest":sha256(r.read_bytes()).hexdigest(),"synthetic_only":True}


def bridge_bakery(C,b):
    sample=json.loads(exact(S/"orom-lr118-bakery-service-pilot-v1.3/example-fixture.json",
                        "4fe1d09e402fe5f50767d3be476afb0b375cf39703f54252f3d71112c0dbea7e"))
    m=b.fixture_context(sample["context"]["epoch"],sample["context"]["tick"],sample["context"]["tag"])
    sample["staff"][MAV]={"id":MAV,"site":"bogiston","venue":"bogiston_service","job":"shopkeeper","family":"bog_family_01",
                          "home":"bog_home_01","activity":"work","goal":"bogiston_assistant","arrived":True,
                          "position":[-218.2,34.02,826.4]}
    replies=iter(((m,b.BEFORE_PHASE,sample),(m,b.AFTER_PHASE,deepcopy(sample))))
    observed=b.SnapshotAdapter().read(m,lambda:next(replies))
    eq("Exact previously frozen bakery v1.3.1 emits only inert matching staff and queue shape",
       observed["two_fixture_reads_agreed"] and not observed["actual_freshness_verified"] and
       observed["producer_authority"]=="HOLD_NO_NATIVE_PRODUCER" and
       observed["staff_post_ids"]==[RUST,MAV] and
       observed["customer_queue"]["items"][0]["state"]=="ready_for_dry_handoff_review")
    h=C.houses["bog_family_01"]
    m2=F.new_ledger(C,h.family,11,0,3,1,0)
    for i,key,goal in ((0,RUST,"bogiston_staff"),(1,MAV,"bogiston_assistant")):
        o=place(frame(h,t=600),i,"bakery",goal)
        q=proof(o,key,"bakery_work",goal,F.BAKERY,observed["staff"][key]["sample_state"]+"_in_fixture")
        eq("Prior exact personnel receipt remains existing post, cannot authorize work or commuter plan "+key,
           plan(C,m2,q).slots[i].decision=="preserve_existing_bakery_post_reference" and not plan(C,m2,q).effect_flags)
        eq("Role swap or closed receipt never creates neighboring boilerplate shift "+key,
           plan(C,m2,q._replace(duties=(q.duties[0]._replace(
            target="bogiston_assistant" if i==0 else "bogiston_staff"),))).slots[i].decision=="hold_external_scope_or_separate_venue_mismatch")
    o=place(frame(C.houses["bog_family_02"],t=600),0,"bakery","bogiston_counter")
    p=proof(o,Said,"bakery_customer","bogiston_counter",F.BAKERY,observed["customer_queue"]["items"][0]["state"])
    m3=F.new_ledger(C,"bog_family_02",11,0,0,0,0)
    v=plan(C,m3,p)
    eq("Shop route not auto assigned, positive existing in-room shopper has no purchase or restored household pantry",
       v.slots[0].decision=="existing_bakery_customer_reference_no_purchase" and m3.raw==0 and m3.prepared==0)
    eq("Autonomous shopping is not created by an empty pantry at home", "existing_bakery_customer_reference_no_purchase" not in
       kinds(plan(C,m3,frame(C.houses["bog_family_02"],t=600))))
    eq("Existing customer synthetic output cannot confirm a purchase or import pantry",apply(C,m3,p,(claim(C,m3,p,v.slots[0]),)).ledger is None)
    return {"pinned_public_bakery":F.BAKERY,"stock_staff_slots_from_exact_source":observed["staff_post_ids"],"actual_effects":0}


def rejection(C):
    h=C.houses["bog_family_02"]; m=F.new_ledger(C,h.family,11,0,3,1,1)
    a=frame(h)
    for label,bad in (
       ("wrong age",actor_edit(a,0,age=18)),("role names are not source jobs",actor_edit(a,0,role="orchard_work")),
       ("other home",actor_edit(a,0,home="bog_home_03")),("paper elder cannot be adult",actor_edit(a,0,identity="bog_family_02_n01")),
       ("bog_infill_03 historical",actor_edit(a,0,home="bog_infill_03")),("report of other person's room",place(a,0,"own_bed",h.adults[1].bed)),
       ("second adult at same common sofa",place(a,1,"common",h.common[0])),
       ("invalid clock slice",a._replace(stamp=a.stamp._replace(minute=1440))),
       ("foreign stock pin",a._replace(stamp=a.stamp._replace(stock="foreign"))),
       ("malformed weather",a._replace(weather=READ._replace(rain_milli=True))),
       ("manual permissions",a._replace(slots=slots._replace(prep="live_authorized"))),
       ("duplicate staff declarations",proof(proof(a,Said,"field","farm","0"*64,"draft"),Said,"field","farm","0"*64,"draft"))):
        out=plan(C,m,bad)
        eq("Household bad evidence "+label,out.reasons in ("malformed_ownership_or_detached_snapshot","contradictory_exclusive_current_anchor") and not out.slots)
    for k,why in (("school","school"),("field","farm"),("orchard","orchard"),("animal","animal"),
                  ("clinic","clinic"),("workshop","workshop")):
        p=proof(a,Said,k,why,"f"*64,"draft")
        eq("No separate current authority for "+k,plan(C,m,p).slots[0].decision=="hold_no_mapped_current_assignment_for_"+k)
    for f,i in ((a._replace(weather=None),0),(actor_edit(a,0,hunger=26),1),
                (a._replace(slots=slots._replace(cleaning="unknown")),2)):
        eq("Late same-frame snapshot field change refuses any earlier plan "+str(i),plan(C,m,a,f).reasons=="capture_changed_or_unpaired")
    s=F.Stamp(*a.stamp);t=a._replace(stamp=s,adults=tuple(x._replace(stamp=s)for x in a.adults))
    eq("Identical textual stamps in distinct objects do not pretend an atomic owned read",plan(C,m,a,t).reasons=="capture_changed_or_unpaired")
    eq("Unobserved skipped days cannot create plans or credits",plan(C,m,frame(h,d=2)).reasons=="stale_epoch_spent_slice_or_unobserved_day_gap")
    eq("Generation mismatch cannot spend previous toy household state",plan(C,m,frame(h,epoch=12)).reasons=="stale_epoch_spent_slice_or_unobserved_day_gap")
    eq("Actual own-bed slot typed, occupied own bed not available, no forced path",
       plan(C,m,actor_edit(place(a,0,"own_bed",h.adults[0].bed),0,occupancy="occupied",fatigue=90)).slots[0].decision
       =="hold_unknown_current_access_or_priority")
    eq("Weather-safe ordinary indoor work can continue, but yard does not imply sheltered motion",
       plan(C,m,place(a._replace(weather=READ._replace(surface="wet")),1,"yard",h.yard)).slots[1].decision
       =="hold_yard_exposure_without_moving")
    eq("No actual bed sharing even reciprocal partner at exactly existing house",
       plan(C,m,place(a,0,"own_bed",h.adults[1].bed)).reasons=="malformed_ownership_or_detached_snapshot")


def discrete_days(C):
    aggregate=Counter(); exact_runs={}
    for h in C.houses.values():
        m=F.new_ledger(C,h.family,11,0,8,2,8)
        prep=eaten=cleaned=0; act_total=Counter(); people=Counter()
        initial_food=m.raw+m.prepared
        for day in range(14):
            for j,minute in enumerate((315,450,570,735,945,1110,1290)):
                o=frame(h,d=day,t=minute,frame=7+day*7+j,
                        wx=READ._replace(rain_milli=125,surface="wet") if day%3==1 else READ)
                if minute in (315,1290):
                    for i,p in enumerate(h.adults):
                        o=actor_edit(place(o,i,"own_bed",p.bed),i,fatigue=79,hunger=27)
                if minute in (450,735,1110):
                    o=actor_edit(actor_edit(o,0,hunger=82 if day%2==0 else 59),1,hunger=82 if day%2 else 59)
                if minute==945 and h.paper:
                    q=h.paper[day%len(h.paper)]
                    o=demands(o,h,q.identity,q.role)
                v=plan(C,m,o)
                must(v.reasons=="two_adult_proposal_only","consecutive toy day failed "+h.family)
                chosen=tuple(claim(C,m,o,x) for x in v.slots if x.decision in F.DOMESTIC)
                out=apply(C,m,o,chosen)
                n=out.ledger
                must(n is not None and 0<=n.raw<=12 and 0<=n.prepared<=12 and n.raw+n.prepared<=12 and
                     0<=n.dirty<=16 and n.last_slot>m.last_slot,"bounded successive family accounting")
                must(all(a.actor in {x.identity for x in h.adults} for a in v.slots),"new actor claimed")
                for k,l in out.virtual_completions:
                    act_total[l]+=1;people[k]+=int(l=="clean");aggregate[l]+=1
                    prep+=l=="cook";eaten+=l=="meal";cleaned+=l=="clean"
                m=n
        must((m.raw+m.prepared)==initial_food-eaten and prep==8-m.raw and cleaned==8-m.dirty and
             m.week==1 and m.day==13 and eaten<=initial_food and sum(people.values())==cleaned,
             "no manufactured food or backlog in 14 days")
        exact_runs[h.family]={"selected_only_stock_adults":tuple(a.identity for a in h.adults),
               "toy_before":[8,2,8],"toy_after":[m.raw,m.prepared,m.dirty],
               "confirmed_virtual_counts":dict(act_total),"no_effects":True}
    eq("14-day sequence for every stock home only permits a finite food and household chores budget",
       len(exact_runs)==9 and aggregate["meal"]>0 and aggregate["rest"]==9*14*4 and
       aggregate["paper_child_check_in"]>0 and aggregate["paper_elder_help"]>0)
    h=C.houses["bog_family_02"];m=F.new_ledger(C,h.family,11,0,0,0,8);clean=Counter()
    for day in range(8):
        o=frame(h,d=day,t=580)
        r=plan(C,m,o)
        actor=next(x for x in r.slots if x.decision=="clean")
        clean[actor.actor]+=1
        m=apply(C,m,o,(claim(C,m,o,actor),)).ledger
        must(m.clean_day==day,"rollover cleaning accounted in explicit fixture")
    eq("Equal workload rotates across two adults while crossing weekly accounting reset",clean=={Said:4,Zebo:4} and
       m.week==1 and sorted(x.unpaid for x in m.loads)==[0,1] and m.dirty==0)
    for day,expected in ((4,False),(5,True),(6,True),(7,False)):
        m=F.new_ledger(C,h.family,11,day,0,0,1)
        eq("Defined proposal-only weekday/weekend clean slot "+str(day),("clean" in kinds(plan(C,m,frame(h,d=day,t=520))))==expected)
    return {"houses":9,"days_each":14,"per_home_fixture_slices":98,"total":882,"virtual_actions":dict(aggregate),
            "equal_load_8_day_projection":dict(clean),"per_household":exact_runs}


def fixed_grid(C):
    n=0
    for h,p1,p2,h1,h2,t,w in product(C.houses.values(),range(3),range(3),range(2),range(2),
                                   (467,580,945,1290),(READ,READ._replace(surface="wet"),None)):
        # Independently count total allowed meal and rest claims under the same
        # known-room proof. Chores/care may be held but cannot escape resource.
        m=F.new_ledger(C,h.family,11,0,p1,p2,1)
        o=frame(h,t=t,wx=w)
        o=actor_edit(actor_edit(o,0,hunger=79 if h1 else 22,fatigue=75 if t==1290 else 30),1,
                     hunger=78 if h2 else 22,fatigue=75 if t==1290 else 30)
        r=plan(C,m,o)
        v=kinds(r)
        if t==1290:
            must(v==("rest","rest"),"rest may not be replaced by either weather, hunger or labor")
        else:
            must(v.count("meal")==min(p2,h1+h2),"one household stock portion per meal with two reports")
            must(v.count("cook")<=1 and v.count("clean")<=1,"single-capacity shared household domestic slots")
            if "cook" in v:must(p1>0,"prep without raw prototype input")
        must(len(r.slots)==2 and all(x.actor in {y.identity for y in h.adults} for x in r.slots),"extra inferred adult")
        GRID.update(v);n+=1
    eq("Independent family meal/priority matrix exact finite scenarios",n==9*3*3*2*2*4*3)
    return {"cases":n,"counts":dict(GRID)}


def main():
    c,g,b,s=sources()
    pair=narrow_before_after(c)
    p=relational(c)
    garden=bridge_garden(c,g)
    bakery=bridge_bakery(c,b)
    rejection(c)
    week=discrete_days(c)
    grid=fixed_grid(c)
    data={"schema":"orom.lr125.detached-household-daily-weekly-routine-replay/1",
          "owner_LR125_commit":OWNER,"owner_LR125_blob":OWNER_BLOB,"source_provenance":s,"source_evidence_count":len(SOURCE),"source_evidence":SOURCE,
          "directed_cases":len(DIRECT),"directed_checks":DIRECT,"grounded_paper_candidate_cases":p,
          "modeled_lower_before_after":pair,"verified_separate_detached_garden":garden,"verified_separate_detached_bakery":bakery,
          "hypothetical_multi_day_household_trials":week,"resource_contention_matrix":grid,
          "actual_real_people_or_work_school_attendance_stock_crop_livestock_medical_activity":False,
          "world_runtime_device_game_save_J3_J4_APK_CI_or_release":False,"independent_review_this_cut":None}
    print(json.dumps(data,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
