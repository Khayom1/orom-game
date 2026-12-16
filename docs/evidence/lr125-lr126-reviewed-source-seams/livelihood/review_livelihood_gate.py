#!/usr/bin/env python3
"""Independent fixture-only LR126 Bakery/Garden source compatibility controls."""
from collections import Counter
from copy import deepcopy
from dataclasses import replace
from hashlib import sha256
import importlib.util
from itertools import product
import json,math
from pathlib import Path
import subprocess,sys

HERE=Path(__file__).resolve().parent
A=HERE.parent/"orom-lr126-livelihood-compatibility-gate"
MAN="93da09fa8b0e839e9ced0c26a48e13108bf9b73c6315938801b8bd9ad17df153"
REC="cd34df21f478a4a9b742d732453d8b323c70b941e6a9b491fb63934d7418575e"
CODE="475e796797d2b209a60b513022474ccd50a7fa20610226c43938d88039531a36"
HARNESS="6d5546c6e7053b2dd2e2bfa72598fff386ae25b05a29f00fe6de4a36fe33d24a"
PUB="621bba98ab62fc42d8f4c7ea9180fcac579e5ae7380622c8907526d4a71a5bd2"
BAKERS=("bog_rustam","bog_mavluda")
GROWERS=("bog_said","bog_zebo")
OK="both_detached_current_evidence_streams_align"
CUT="no_exact_supported_actor_site_home_role_and_cut"
LOCAL="local_current_pair_missing_or_foreign"
LOCAL_HELD="local_livelihood_reference_held_or_unpaired"
G_PAIR="prior_garden_current_pair_or_context_missing_or_foreign"
G_SHAPE="prior_garden_observation_missing_or_foreign"
G_VETO="prior_garden_cover_weather_footing_route_or_activity_veto"
B_PAIR="prior_bakery_current_pair_or_context_missing_or_foreign"
B_HELD="prior_bakery_current_post_weather_access_or_stock_held"
B_SHIFT="prior_bakery_individual_shift_closed_even_if_venue_open"
KEYS={"schema","status","reason","branch","local_reference_under_its_own_rules",
      "earlier_source_captured","earlier_source_reason","effects"}

def need(v,r):
    if not v:raise ValueError(r)

def sha(b):return sha256(b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.absolute()==p.resolve() and p.stat().st_size<1_000_000,"direct exact local input")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"SHA "+p.name)
    return b

def setup():
    m=json.loads(read(A/"freeze-manifest.json",MAN));r=read(A/"source-replay.json",REC)
    files={n:{"bytes":(A/n).stat().st_size,"sha256":sha(read(A/n,v["sha256"]))} for n,v in m["files"].items()}
    need(files==m["files"] and set(files)|{"freeze-manifest.json","SHA256SUMS"}=={x.name for x in A.iterdir()} and
         {f:h for h,f in (n.split("  ") for n in read(A/"SHA256SUMS").decode().splitlines())}==
         {k:f["sha256"] for k,f in files.items()}|{"freeze-manifest.json":MAN} and
         m["source_only"] and not m["native_started"],"closed frozen author inventory")
    p=json.loads(read(HERE/"public-peer-rehash.json",PUB))
    c=read(A/"reviewed-public-custody.json")
    old=json.loads(c)
    need(p["commit"]==m["exact_reviewed_selection"]==old["exact_public_commit"] and len(p["files"])==8 and
         all(x.startswith(p["source_prefix"]) for x in p["files"]) and p["public_by_commit_bytes"]==old["public_by_commit_bytes"]
         and sum(y["bytes"] for y in p["public_by_commit_bytes"])==68143,"direct independently rehashed exact public source set")
    prog=A/"verify_livelihood_cross_source_gate.py"
    read(prog,HARNESS)
    mode="-IOB" if sys.flags.optimize else "-IB"
    x=subprocess.run([sys.executable,mode,str(prog)],cwd=A,capture_output=True,check=True,timeout=50)
    need(x.stdout==r and not x.stderr,"original same-mode replay including earlier exact reviewed receipts")
    spec=importlib.util.spec_from_file_location("lr126_fixture_livelihood_gate_author_helpers",prog)
    z=importlib.util.module_from_spec(spec);sys.modules[spec.name]=z;spec.loader.exec_module(z)
    L,B,G,X,C=z.exact(read(A/"livelihood_cross_source_gate.py",CODE),c)
    return L,B,G,X,C,p,files,z

class Trials:
    def __init__(self,l,b,g,x,c):
        self.l=l;self.b=b;self.g=g;self.x=x;self.c=c;self.counts=Counter();self.reasons=Counter();self.windows={}
    def cut(self,who,minute):
        l,b,g,x,c=self.l,self.b,self.g,self.x,self.c
        person=c.people[who];post=(c.posts if who in BAKERS else c.garden)[who]
        s=l.Stamp(l.STOCK,l.ROSTER,l.OWNER,l.SCHEMA,who,post.venue,post.source_role,131,903,minute)
        p=b.fixture_context(224,32801,"fixture_independent_post") if who in BAKERS else (
                g.Stamp(g.STOCK,g.ROSTER_BLOB,g.ANCHORS_BLOB,g.SCOPE,g.SITE,g.HOME,502,281,17))
        t=x.Cut(x.SCHEMA,"fixture_livelihood_peer_126",who,person.site,person.home,post.venue,post.source_role,minute,s,p)
        condition=l.Conditions(s,"open_fixture",5,407,191,"dry","available",721,"mild_fixture",True,702)
        v=l.Snapshot(s,condition,l.Qualification(s,post.qualification_reference,"reviewed_fixture_only"),
             l.Arrival(s,post.post,"work" if who in BAKERS else "garden",0,"arrived_fixture","clear_fixture"),
             l.Permission(s,post.qualification_reference,"allow_local_fixture_reference"),l.Supply(s,7) if who in BAKERS else None)
        if who in BAKERS:
            a=b.ADULTS[who]
            staff={"id":who,"site":b.SITE,"venue":b.VENUE,"job":a.job,"home":a.home,"family":a.family,
                    "activity":"work","goal":a.goal,"arrived":True,"position":list(a.position)}
            prev={"schema":b.SCHEMA,"stock":b.STOCK,"roster_sha256":b.ROSTER_SHA256,"routine_sha256":b.ROUTINE_SHA256,
                 "context":dict(zip(("owner","site","venue","profile","epoch","tick","tag"),b.seal(p))),
                 "minute":minute,"weather":{"rain":.005,"wind":.407,"fog":.191},"site_access":"fixture_ready",
                 "stock_ready":7,"incoming":0,"staff":{k:staff if k==who else None for k in BAKERS},
                 "queue":[],"supply":None,"route_origin":None}
        else:
            a=g.GROWERS[who]
            actor=g.Actor(who,g.SITE,g.FAMILY,g.HOME,a.age,a.role_stock,"garden","no_higher_priority_reported",.702)
            access=g.Access(a.work_goal,g.POINTS[a.work_goal],True,False,True,"fixture_supported",(),
                            "fixture_clear","same_home_witnessed_open","free_or_same_actor")
            prev=g.Observation(p,actor,minute,"none_reported",g.Weather(.005,.407,.191,False,"dry"),access)
        return t,v,prev

    def local(self,cut,begin,end=None):
        x=self.x
        return x.LocalSample(cut,x.BEFORE,begin),x.LocalSample(cut,x.TERMINAL,self.l.Snapshot(*begin) if end is None else end)

    def prior(self,cut,begin,end=None):
        x=self.x
        if cut.actor in BAKERS:
            b=self.b._canonical_snapshot(begin)[0]
            t=b if end is None else self.b._canonical_snapshot(end)[0]
            return x.BakerySample(cut,x.BEFORE,cut.prior_token,b),x.BakerySample(cut,x.TERMINAL,cut.prior_token,t)
        return x.GardenSample(cut,x.BEFORE,begin),x.GardenSample(cut,x.TERMINAL,self.g.Observation(*begin) if end is None else end)

    def result(self,k,cut,loc,prior,why,older=None,paired=None):
        r=self.x.evaluate(self.c,cut,*loc,*prior)
        q=r.as_record()
        need(set(q)==KEYS and set(q["effects"])==set(self.x.EFFECTS) and len(q["effects"])==10 and
             not any(z is not False for z in q["effects"].values()) and r.effect_flags==(),k)
        need(r.reason==why and r.status==("eligible_for_further_fixture_review" if why==OK else "hold"),
             (k,cut.actor,cut.minute,r,why))
        if older is not None:
            need(r.earlier_source_reason==older,k+" prior reason")
        if paired is not None:
            need(r.earlier_source_captured is paired,k+" prior capture")
        if why==OK:
            need(r.local_reference_under_its_own_rules is True and r.earlier_source_captured is True,k+" two-sided evidence")
        encoded=json.dumps(q)
        need(not any(tag in encoded for tag in (*BAKERS,*GROWERS,"bogiston_service","bog_home_02","bogiston_staff",
                                                "bogiston_assistant","route_xyz","bread_stock")),"no detailed record leak")
        self.counts[k]+=1
        self.reasons[r.reason]+=1
        return r

    def assess(self,k,cut,v,p,why,older=None,paired=None):
        return self.result(k,cut,self.local(cut,v),self.prior(cut,p),why,older,paired)

    def clocks(self):
        expected_shifts={BAKERS[0]:(450,975),BAKERS[1]:(540,990)}
        for who in BAKERS:
            start,last=expected_shifts[who]
            need(self.b.HOURS==(390,990) and self.b.ADULTS[who].routine_minutes==(start,last),
                 "literal independently recorded venue and employee windows")
            ok=0;open_but_not_shift=0
            for t in range(1440):
                cut,v,p=self.cut(who,t)
                own=start<=t<last
                venue=390<=t<990
                reason=(OK if own else B_SHIFT) if venue else LOCAL_HELD
                # Counterexample is separated: old Bakery venue itself sees stale staff but doesn't
                # attest their individual window; LR126 local post can still look ready then.
                if t in (390,start-1,start,last-1,last,989,990):
                    pure=self.b.assess(cut.prior_token,p)
                    need(pure["service"]["scheduled"] is venue and pure["staff"][who]["inside_separate_routine_window"] is own,
                         "separate exact original status")
                    need((self.l.evaluate(self.c,v,v).disposition=="fixture_reference_only")==venue,
                         "legacy broad venue classifier remains source-only positive")
                self.assess("whole game day venue is not the individual worker shift",cut,v,p,reason,
                            paired=venue)
                ok+=int(own);open_but_not_shift+=int(venue and not own)
            self.windows[who]={"venue_window":[390,990],"individual_window":[start,last],
                "inclusive_start_exclusive_end_minutes":ok,"venue_open_but_person_shift_closed_minutes":open_but_not_shift}
        for who,t in product(GROWERS,(0,484,485,486,487,706,707,708,709,839,840,841,958,959,960,961,1439)):
            cut,v,p=self.cut(who,t)
            self.assess("garden 17 early/late/off and own optional time edges",
                        cut,v,p,OK if 486<=t<708 or 840<=t<960 else LOCAL_HELD)

    def millimetres(self):
        l,b,g=self.l,self.b,self.g
        for who,axis,sign,group in product((*BAKERS,*GROWERS),range(3),(-1,1),range(6)):
            cut,v,p=self.cut(who,600)
            limit=650 if who in BAKERS else 480
            offset=(limit/1000-.002,limit/1000-.0012,limit/1000-.0004,
                    limit/1000,limit/1000+.0004,limit/1000+.002)[group]
            origin=b.ADULTS[who].position if who in BAKERS else g.POINTS[g.GROWERS[who].work_goal]
            pos=list(origin);pos[axis]+=sign*offset
            mm=math.ceil(math.dist(pos,origin)*1000)
            if who in BAKERS:
                p=deepcopy(p);p["staff"][who]["position"]=pos
            else:
                p=p._replace(access=p.access._replace(foot=tuple(pos)))
            honest=v._replace(arrival=v.arrival._replace(distance_mm=mm))
            self.assess("conservative millimetre signed xyz boundary vs raw earlier radius",cut,honest,p,
                        OK if mm<limit else LOCAL_HELD)
            if math.dist(pos,origin)<limit/1000:
                fake=v._replace(arrival=v.arrival._replace(distance_mm=min(mm-1,limit-1)))
                self.assess("rounded-down witness cannot make a near-looking post compatible",cut,fake,p,
                 "bakery_local_and_prior_cover_different_current_facts" if who in BAKERS else
                 "garden_local_and_prior_cover_different_current_facts")
        for who in BAKERS:
            case,v,p=self.cut(who,600)
            for stocks,oldstock in ((3,3),(24,24),(3,7),(4,3),(0,7),(7,0)):
                vv=v._replace(supply=v.supply._replace(available_units=stocks))
                q=deepcopy(p);q["stock_ready"]=oldstock
                expect=LOCAL_HELD if stocks==0 else B_HELD if oldstock==0 else (
                        OK if stocks==oldstock else "bakery_local_and_prior_cover_different_current_facts")
                self.assess("current independent ready quantity matching prior agreed stock",case,vv,q,expect)

    def gardens(self):
        g=self.g
        for who,weather_kind,pose,action in product(GROWERS,("dry","approach","unknown_weather","unknown_ground","wet","unsafe"),
                      ("correct","foot_blocked","foot_unknown","walking","no_arrival","covered"),
                      ("garden","idle","shelter","conversation")):
            cut,v,p=self.cut(who,600); gp=g.GROWERS[who]
            weather={"dry":p.weather,"approach":p.weather._replace(approaching=True),"unknown_weather":None,
                     "unknown_ground":p.weather._replace(surface="unknown"),"wet":p.weather._replace(surface="wet"),
                     "unsafe":p.weather._replace(fog=math.nextafter(.55,math.inf))}[weather_kind]
            a=p.access
            if pose=="covered":
                a=a._replace(anchor=gp.cover_goal,foot=g.POINTS[gp.cover_goal],seated=True)
            elif pose in ("foot_blocked","foot_unknown"):
                a=a._replace(ground_claim="blocked" if pose=="foot_blocked" else "unknown")
            elif pose=="walking":a=a._replace(prior_route_empty=False)
            elif pose=="no_arrival":a=a._replace(arrived=False)
            if pose=="correct" and weather_kind in ("approach","wet","unsafe"):
                a=a._replace(segment_ids=(gp.work_goal,*g.YARD_TO_COVER[gp.cover_goal]))
            if pose=="covered" and weather_kind=="dry":
                a=a._replace(segment_ids=tuple(reversed(g.YARD_TO_COVER[gp.cover_goal]))+(gp.work_goal,))
            changed=p._replace(actor=p.actor._replace(sampled_activity=action),access=a,weather=weather)
            want=OK if (weather_kind,pose,action)==("dry","correct","garden") else G_VETO
            self.assess("current gardening only under coherent posture/weather/activity calendar",cut,v,changed,want,paired=True)
        for who in GROWERS:
            cut,v,p=self.cut(who,600);gp=g.GROWERS[who]
            for mandatory in ("unknown","blocked"):
                a=p.access._replace(ground_claim=mandatory)
                self.assess("nominal local pose plus actual earlier uncertain footing still vetoes",
                            cut,v,p._replace(access=a),G_VETO,"hold_current_actor_pose_or_local_owner")
            p=p._replace(weather=p.weather._replace(approaching=True))
            at=p.access._replace(anchor=gp.cover_goal,foot=g.POINTS[gp.cover_goal],seated=True)
            sheltered=p._replace(actor=p.actor._replace(sampled_activity="shelter"),access=at)
            self.assess("already in own cover no garden authorization or anchor forwarded",cut,v,sheltered,G_VETO,"stay_at_own_covered_reference")
            a=p.access._replace(segment_ids=(gp.work_goal,*g.YARD_TO_COVER[gp.cover_goal]))
            self.assess("complete exact own cover path still cannot grant gardening",cut,v,p._replace(access=a),G_VETO,"own_cover_reference_no_chores")
            self.assess("uncertain coming weather and unsafe exposed surface no inference",cut,v,
                        p._replace(weather=p.weather._replace(surface="unknown")),G_VETO,"hold_unknown_weather_or_surface")

    def jurisdiction(self):
        l,b,g,x=self.l,self.b,self.g,self.x
        for who in (*BAKERS,*GROWERS):
            cut,v,p=self.cut(who,600)
            local=self.local(cut,v);old=self.prior(cut,p)
            self.result("identical retained samples only re-evaluate toy fixture, no live freshness",cut,local,old,OK,paired=True)
            for edit in ({"site":"sarband"},{"role":"mechanic"},{"home":"bog_home_03"},{"minute":601},{"schema":"fixture_later_v2"},
                         {"fixture":"unscoped"}):
                self.result("unsupported or mixed scope blanks every role",replace(cut,**edit),local,old,CUT,paired=False)
            nc=replace(cut)
            self.result("exact Cut equal-shaped clone not implicitly rebound",nc,local,old,LOCAL,paired=False)
            # Rewrap the views with newer validated objects without changing the internal observation stamps.
            new_local_stamp=l.Stamp(*cut.local_stamp)
            wc=replace(cut,local_stamp=new_local_stamp)
            bridge_local=(replace(local[0],cut=wc),replace(local[1],cut=wc))
            self.result("stale inner local receipt cannot pass a new equal-shaped token",wc,bridge_local,old,LOCAL,paired=False)
            for day in (-1,1):
                nc=replace(cut)
                fresh_local=(replace(local[0],cut=nc),replace(local[1],cut=nc))
                stale_prior=old if day==1 else (replace(old[0],cut=nc),old[1])
                self.result("stale outer prior receipt blocks even though both local views agree",nc,fresh_local,stale_prior,
                            B_PAIR if who in BAKERS else G_PAIR,paired=False)
            stale_l=l.Snapshot(*v)._replace(conditions=v.conditions._replace(fatigue_milli=719))
            self.result("late locally safe semantic disagreement is not a positive",cut,self.local(cut,v,stale_l),old,LOCAL_HELD,paired=False)
            # Permitted local facts do not rescue a changed earlier observation with a current Cut.
            if who in BAKERS:
                prior_mut=deepcopy(p);prior_mut["weather"]["rain"]=.006
                self.result("two individually possible but differing earlier bakery bookends",cut,local,self.prior(cut,p,prior_mut),
                            "prior_bakery_terminal_payload_changed",paired=False)
                self.assess("late weather mismatch compared with exact divided milli units",cut,v,prior_mut,
                            "bakery_local_and_prior_cover_different_current_facts",paired=True)
                corrupt=list(old);corrupt[1]=replace(old[1],context=b.Context(*b.seal(cut.prior_token)))
                self.result("old bakery source context equal values still not the declared token",cut,local,tuple(corrupt),B_PAIR,paired=False)
            else:
                prior_mut=p._replace(weather=p.weather._replace(fog=.192))
                self.result("two individually possible but differing earlier garden bookends",cut,local,self.prior(cut,p,prior_mut),
                            "prior_garden_terminal_payload_changed",paired=False)
                self.assess("late weather mismatch compared with exact divided milli units",cut,v,prior_mut,
                            "garden_local_and_prior_cover_different_current_facts",paired=True)
                foreign=p._replace(stamp=g.Stamp(*p.stamp))
                self.result("old garden source context equal values still not the declared token",cut,local,self.prior(cut,p,foreign),G_SHAPE,paired=False)
                self.assess("garden newer explicit no voluntary work remains held on original fixture",cut,
                            v._replace(conditions=v.conditions._replace(volunteers=False)),p,LOCAL_HELD,paired=False)

    def run(self):
        self.clocks();self.millimetres();self.gardens();self.jurisdiction()
        return {"cases":sum(self.counts.values()),"families":len(self.counts),"counts":dict(self.counts),
                "status_reasons":dict(self.reasons),"exact_bakery_clock_distinction":self.windows,
                "valid_further_fixture_review_only":self.reasons[OK],"actual_effect_flags_all_false":10}

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    L,B,G,X,C,p,files,z=setup()
    trial=Trials(L,B,G,X,C).run()
    print(json.dumps({
      "schema":"orom.lr126.livelihood-compatibility-independent/1",
      "status":"PASS_EXACT_DETACHED_TWO_SOURCE_REFERENCE_ONLY__STAFFING_GARDEN_ACTUAL_AND_NATIVE_HELD",
      "pins":{"author_manifest":MAN,"author_receipt":REC,"candidate_source":CODE,"author_files":files,
              "reviewed_public_commit":p["commit"],"independent_public_rehash":PUB,"named_public_bytes":68143,
              "bakery_exact":z.B_SHA,"garden_exact":z.G_SHA,"original_source_manifest":z.MANIFEST,"original_peer_manifest":z.PEER_MANIFEST},
      "independent":trial,
      "bounds":{"no_actual_work_or_staff_or_supply_or_permission":True,"no_pose_or_route_or_producer_authentication":True,
                "bare_venue_open_does_not_imply_earlier_individual_shift":True,
                "separately_held_garden_cover_never_work":True,"native_UI_J3_stock_save_public_writes_ci_apk":False}},
      sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,AttributeError,RuntimeError,IndexError,KeyError,OSError,subprocess.SubprocessError) as x:
        print("HOLD:",x,file=sys.stderr);raise SystemExit(2)

