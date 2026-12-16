#!/usr/bin/env python3
"""Independent LR125 social v1.1 consent, ledger, expiry and offer probes."""
from collections import Counter
from dataclasses import replace
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
A=HERE.parent/"orom-lr125-social-intelligence-v1.1"
OLD=HERE.parent/"orom-lr125-social-intelligence"
ROAD=HERE.parent/"orom-lr125-social-intelligence-peer"
MAN="83f942209625891f59df51a9b78067a5f224a278de634a28825f4536a99458ad"
REC="c682f73190a2e40288cf68f359f66336805bd4685ea2a5f30a6274e2698c142f"
POL="42daf1ae562c230c40770106adc91e308c052bb4517d515770687097995ff43b"
HAR="85439a679037fcd70c8a646d926934e63a8dce18f3606cbc45914332f6e9aa2e"
OLD_MAN="1705e96940080d9240bbd233e6a9ccd831fef9998755fa984e4ebeb67eb1ecd0"
OLD_RES="e0f00a6f52143b0f83ff6d70ad31a20f1989e3f2ade4c2858c8df3e72c501cb4"
ROAD_MAN="5d7f25ff5b391571fcd4a62fdaaad34bbf91763aaffa200c8da74c6361462d3e"
ROAD_RES="58b278ba6464ca5de7628bb990230910d5404a8d82ff61711a8a7b9614fe65eb"
OWN="navruz"
HOST="mehrona"
PEER="farhod"
HOME="tea_yard_0_0"
AWAY="tea_yard_1_0"

def need(ok,why):
    if not ok:raise ValueError(why)

def sha(b):return sha256(b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.absolute()==p.resolve() and p.stat().st_size<1_000_000,"direct exact prior file")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"preimage "+p.name)
    return b

def freeze(root,manifest,hash_):
    raw=read(root/manifest,hash_)
    m=json.loads(raw)
    fs={p:{"bytes":(root/p).stat().st_size,"sha256":sha(read(root/p,f["sha256"]))} for p,f in m["files"].items()}
    need(fs==m["files"] and set(fs)|{"SHA256SUMS",manifest}=={f.name for f in root.iterdir()} and
         {p:k for k,p in (l.split("  ") for l in read(root/"SHA256SUMS").decode().splitlines())}==
         {p:f["sha256"] for p,f in fs.items()}|{manifest:hash_},"prior freeze closure "+root.name)
    return m

def load():
    m=freeze(A,"freeze-manifest.json",MAN)
    original=freeze(OLD,"freeze-manifest.json",OLD_MAN)
    peer=freeze(ROAD,"peer-manifest.json",ROAD_MAN)
    mode="-IOB" if sys.flags.optimize else "-IB"
    for directory,script,result,pin in ((A,"verify_social_intelligence.py","source-replay.json",REC),
                                       (ROAD,"peer_social_intelligence.py","peer-replay.json",ROAD_RES)):
        out=subprocess.run([sys.executable,mode,str(directory/script)],cwd=directory,capture_output=True,
                           check=True,timeout=45)
        need(out.stdout==read(directory/result,pin) and not out.stderr,"current and former peer byte-for-byte mode "+str(directory.name))
    one=read(A/"verify_social_intelligence.py",HAR)
    need(one and read(OLD/"source-replay.json",OLD_RES) and m["source_only"] is True and m["no_privilege"] and
         peer["zero_actual_game_native_or_external_effects"] is True and original["no_privilege"] is True,
         "unchanged exact ownership and native hold")
    sp=importlib.util.spec_from_file_location("orom_lr125_v11_author_read_only_evidence",A/"verify_social_intelligence.py")
    mod=importlib.util.module_from_spec(sp);sys.modules[sp.name]=mod;sp.loader.exec_module(mod)
    P,H,O,c=mod.exact(read(A/"social_intelligence.py",POL),read(A/"public-source-custody.json",m["files"]["public-source-custody.json"]["sha256"]))
    old=mod.mod("orom_independent_old_exact_social",mod.lineage())
    need(P.EFFECTS==old.EFFECTS and len(c.residents)==159 and len(c.stock_homes)==18 and
         len({v.household for v in c.stock_homes.values()})==9 and P.PATH_ROWS==old.PATH_ROWS,
         "unchanged source scope, illustrative paths and zero effects")
    return P,H,c,old,m["files"],peer["finding_counts"]

class Driver:
    def __init__(self,P,H,c):
        self.P=P;self.H=H;self.c=c;self.cases=Counter();self.outputs=Counter()
    def now(self,t,**extra):
        return self.H.Moment(**({"fixture":"fixture_independent_peer_l125","epoch":19,"second":t,"site":"sarband"}|extra))
    def begin(self):
        r=self.P.start(self.c,self.now(0),OWN)
        need(r is not None,"exact adult source home actor admitted for detached work")
        return r
    def slice(self,t,where=HOME,goal="observe",with_whom=None,destination=None,**n):
        m=self.now(t)
        n=self.P.Need(**({"moment":m,"actor":OWN,"safe":True,"weather":"clear","tired":False,
                        "duty":"clear","available_until":min(t+20000,self.P.MAX),"walk_budget_m":250,
                        "tone":"reserved","social_interest":True}|n))
        witnessed=None if where is None else self.H.SeenPlace(m,OWN,where,True)
        return self.P.Slice(m,n,goal,with_whom,destination if destination is not None else where,witnessed)
    def contact(self,q,other=PEER,**ed):
        return self.H.Contact(**({"moment":q.moment,"observer":OWN,"other":other,"place":q.seen.place,
                                "distance_m":1.8,"visible":True,"calm":True,"awake":True,
                                "seen_together":True}|ed))
    def pair(self,q,flags=(True,True,True),other=PEER):
        return self.P.Pair(q.moment,OWN,other,q.seen.place,*flags)
    def update(self,q,event,kind,left=(True,True,True),right=(True,True,True),other=PEER):
        x=self.contact(q,other,introduction="introduced" if kind=="remember_introduction" else None)
        return replace(q,observed=self.P.Event(q.moment,event,kind,x,self.pair(q,left,other)),
                       pair=self.pair(q,right,other))
    def ride(self,q,offer,inbound=False):
        return self.P.Path(q.moment,OWN,offer,"sarband_yard_back" if inbound else "sarband_yard_out",
                           AWAY if inbound else HOME,HOME if inbound else AWAY,self.P.PATH_SCHEMA,"current_fixture_clear")
    def offer(self,q,i,other=HOST,**e):
        p=self.P.Offer(q.moment,i,other,OWN,AWAY,"ordinary_visit",q.moment.second-34,q.moment.second+1000,True)
        return replace(p,**e)
    def offer_slice(self,t,i,spot=AWAY,**ed):
        q=self.slice(t,spot,"accept_invitation",HOST,AWAY,**ed)
        return replace(q,offer=self.offer(q,i),contact=self.contact(q,HOST,invitation_to_meet_here=True),
                       pair=self.pair(q,other=HOST),inbound=self.ride(q,i,True))
    def act(self,group,prior,q,reason=None,label=None,*,keep=False):
        p=self.P;r=p.evaluate(self.c,q.moment,prior,q)
        x=r.advice.as_record()
        need(set(x)=={"schema","disposition","reason","label","public_place","effects"} and
             set(x["effects"])==set(p.EFFECTS) and all(v is False for v in x["effects"].values()) and
             (x["public_place"] is None or x["public_place"] in self.c.public_places) and
             (x["label"],x["disposition"])==(label,"hold" if label is None else "information_only"),group+": "+str(x))
        need(reason is None or x["reason"]==reason,group+" wanted "+str(reason)+" got "+x["reason"])
        if label is None:
            need(x["public_place"] is None,group+" redacted hold")
        if keep:
            need(r.ledger is prior,group+" entire ledger changed")
        self.cases[group]+=1
        self.outputs[x["reason"]]+=1
        return r
    def learned(self):
        l=self.begin()
        t=self.update(self.slice(30021),12,"remember_introduction")
        r=self.act("nonempty detached prior assembled from genuine current fixture",l,t,"no_social_action_from_observation_alone")
        need(r.ledger.event_cursor==12 and self.P.know(self.c,r.ledger,t.moment,OWN,PEER).trust==1,
             "known initial fixture prior")
        return r.ledger
    def return_ticket(self,base=32100,eid=53,prior=None):
        p=self.P
        l=self.begin() if prior is None else prior
        q=self.slice(base,HOME,"accept_invitation",HOST,AWAY)
        q=replace(q,offer=self.offer(q,eid),outbound=self.ride(q,eid),inbound=self.ride(q,eid,True))
        dep=self.act("independent return-ticket construction",l,q,"typed_illustrative_paths_no_dispatch","consider_public_visit_with_return")
        need(dep.ledger.offer_cursor==eid and dep.ledger.visit.phase=="outbound_advice","outbound advice only")
        q=self.slice(base+118,AWAY,with_whom=HOST)
        q=replace(q,contact=self.contact(q,HOST,invitation_to_meet_here=True),pair=self.pair(q,other=HOST))
        seen=self.act("independent return-ticket construction",dep.ledger,q,"witnessed_public_arrival_not_assignment","public_visit_already_observed")
        q=self.slice(base+119,AWAY,"return_home")
        q=replace(q,inbound=self.ride(q,eid,True))
        r=self.act("independent return-ticket construction",seen.ledger,q,"exact_known_public_return_path_fixture_only","consider_return_home")
        need(r.ledger.visit.not_before==base+241 and r.ledger.visit.deadline==base+841 and
             r.ledger.visit.phase=="homebound_advice" and r.ledger.offer_cursor==eid,
             "typed illustrative ticket no real transport")
        return r.ledger

    def arbitrate_pairs(self):
        l=self.learned()
        one=(True,True,True)
        flags=tuple(product((False,True),repeat=3))
        for kind,ev,seen in product(("remember_introduction","respectful_conversation","declined_contact"),flags,flags):
            q=self.update(self.slice(30425),44,kind,ev,seen)
            if kind!="declined_contact" and ev!=one:
                why="observation_pair_not_current_and_reciprocal"
            elif ev!=seen:
                why="independent_current_consent_missing_or_conflicting"
            elif kind=="declined_contact" and ev[:2]!=(True,False):
                why="decline_witness_requires_own_intent_and_explicit_other_no"
            else:
                why=None
            r=self.act("complete two-record boolean reciprocity oracle against nonempty trust",l,q,
                       reason=why or "no_social_action_from_observation_alone",keep=why is not None)
            tr=self.P.know(self.c,r.ledger,q.moment,OWN,PEER).trust
            want=1 if why is not None or kind=="remember_introduction" else 2 if kind=="respectful_conversation" else 0
            need(tr==want and (r.ledger.event_cursor==12 if why is not None else r.ledger.event_cursor==44),
                 "old structurally valid ledger unchanged, new simultaneous trustworthy inputs only")
        q=self.update(self.slice(30425),44,"respectful_conversation")
        for bad in (q.observed.pair,None,replace(q.pair,actor_willing=1),replace(q.pair,other_available=0),
                    replace(q.pair,other_available=None),replace(q.pair,place=AWAY),replace(q.pair,other=HOST),
                    replace(q.pair,actor=HOST)):
            self.act("same moment missing aliased mistyped or wrong actor/place pair cannot learn",l,replace(q,pair=bad),
                     "independent_current_consent_missing_or_conflicting",keep=True)
        for change in ({"moment":replace(q.moment)},{"moment":self.now(30424)},{"moment":self.now(30426)},
                       {"moment":self.now(30425,epoch=20)},{"moment":self.now(30425,site="bogiston")}):
            self.act("other observation moment not re-titled by edge carrier",l,replace(q,pair=replace(q.pair,**change)),
                     "late_or_misbound_packet_component",keep=True)
            self.act("event inner pair moment not re-titled by outer event",l,
                     replace(q,observed=replace(q.observed,pair=replace(q.observed.pair,**change))),
                     "observation_pair_not_current_and_reciprocal",keep=True)
        for field,value in (("target",HOST),("place",AWAY),("contact",replace(q.observed.contact,awake=False)),
                            ("contact",replace(q.observed.contact,distance_m=2.0)),
                            ("contact",replace(q.observed.contact,invitation_to_meet_here=True))):
            self.act("parallel focal contact not same as learning observation",l,replace(q,**{field:value}),
                     "independent_current_observation_conflicts_with_learning",keep=True)
        self.act("coherent distinct Pair and equal optional contact stay permissible in toy",l,
                 replace(q,contact=replace(q.observed.contact)),"no_social_action_from_observation_alone")

    def refusal_fence(self):
        l=self.learned()
        neg=(True,False,True)
        t=31211
        q=self.update(self.slice(t),51,"declined_contact",neg,neg)
        d=self.act("explicit other unwilling records a bounded refusal",l,q,"no_social_action_from_observation_alone")
        r=d.ledger
        end=t+self.P.REFUSAL_PAUSE
        need(r.event_cursor==51 and r.memory[0].pause_until==end and r.memory[0].level==0,"exact explicit refusal")
        for dt,event in product((1,19,self.P.REFUSAL_PAUSE-1,self.P.REFUSAL_PAUSE,self.P.REFUSAL_PAUSE+1),(1,12,50,51)):
            q=self.update(self.slice(t+dt),event,"declined_contact",neg,neg)
            self.act("stale or repeated refusal id cannot renew blocked boundary",r,q,"stale_or_invalid_observation",keep=True)
        for time,e,expected in ((t+1,60,"conversation_cannot_infer_relationship_or_override_boundary"),
                                (end-1,60,"conversation_cannot_infer_relationship_or_override_boundary"),
                                (end,60,"no_social_action_from_observation_alone"),
                                (end+1,60,"no_social_action_from_observation_alone")):
            q=self.update(self.slice(time),e,"respectful_conversation")
            actual=self.act("new affirmative conversation cannot override active refusal, resumes at exact boundary",
                            r,q,expected,keep=time<end)
            need(actual.ledger.memory[0].pause_until==end and actual.ledger.event_cursor==(51 if time<end else 60),"bounded pause not extended")
        q=self.update(self.slice(end+31),62,"declined_contact",neg,neg)
        r2=self.act("explicit new unwilling observation can extend boundary without action",r,q,"no_social_action_from_observation_alone").ledger
        need(r2.event_cursor==62 and r2.memory[0].pause_until==end+31+self.P.REFUSAL_PAUSE,
             "new explicit refusal real update in toy only")
        self.act("old retained packet fails entire time cut before consent",r2,q,"invalid_stale_foreign_or_duplicate_packet",keep=True)

    def expiry_matrix(self):
        l=self.learned()
        prior=self.return_ticket(prior=l)
        v=prior.visit
        for t,spot,goal,state in product((v.not_before-1,v.not_before,v.deadline-1,v.deadline,v.deadline+1,v.deadline+43),
                 (HOME,AWAY,None),("observe","return_home"),("ready","unknown","storm","rest","duty")):
            kwargs={"ready":{},"unknown":{"safe":None},"storm":{"weather":"storm"},
                    "rest":{"tired":True},"duty":{"duty":"care"}}[state]
            q=self.slice(t,spot,goal,**kwargs)
            label=None
            if state!="ready":
                why={"unknown":"safety_or_weather_requires_hold_no_detour","storm":"weather_before_route_or_social",
                     "rest":"rest_or_unknown_energy_before_social","duty":"current_obligation_or_unknown_availability"}[state]
            elif t>v.deadline:
                why="expired_homebound_ticket_retired_no_arrival_attribution"
            elif spot!=HOME:
                why="homebound_requires_new_arrival_observation"
            elif t<v.not_before:
                why="early_return_claim_conflicts_with_typed_travel_clock"
            else:
                why="already_observed_home_site_public_anchor"
                label="return_arrival_observed"
            out=self.act("isolated pre/at/post expiry, home/away/absent and independent safety oracle",prior,q,why,label)
            want_visit=None if t>v.deadline or label is not None else v
            need(out.ledger.visit==want_visit and out.ledger.offer_cursor==prior.offer_cursor and
                 out.ledger.event_cursor==prior.event_cursor and out.ledger.memory==prior.memory and
                 out.advice.public_place==(HOME if label else None),"no false arrival, consumed notice or consent changed")
        for spot in (HOME,AWAY,None):
            t=v.deadline+1
            q=self.update(self.slice(t,spot if spot is not None else HOME),89,"respectful_conversation")
            # A contradictory pair must preserve old object in its entirety, even bookkept expiry.
            q=replace(q,pair=replace(q.pair,other_available=False))
            hold=self.act("contradiction preserves time, expiring ticket and entire prior ledger",prior,q,
                          "independent_current_consent_missing_or_conflicting",keep=True)
            clean=self.slice(t+1,spot)
            ret=self.act("next independently valid cut performs old ticket retirement without attribution",hold.ledger,
                         clean,"expired_homebound_ticket_retired_no_arrival_attribution")
            need(ret.ledger.visit is None and ret.ledger.offer_cursor==53,"no stale attribution")
        if prior.memory:
            # Expired acquaintance would ordinarily disappear; contradiction must not commit that incidental trim either.
            t=max(prior.memory[0].last_good,prior.memory[0].learned_at)+self.P.FAMILIAR_TTL+13
            q=self.update(self.slice(t),92,"remember_introduction",right=(True,False,True))
            self.act("disagreement does not consume lazy memory trimming or expired old ticket",
                     prior,q,"independent_current_consent_missing_or_conflicting",keep=True)

    def offers(self):
        l=self.learned()
        prior=self.return_ticket(prior=l)
        t=40111
        for i in (1,52,53,54,57):
            q=self.offer_slice(t,i)
            if i<=53:
                r=self.act("expired ticket cannot revive an older/equal consumed invitation",prior,q,
                           "addressed_current_public_offer_unproven_or_already_used")
                need(r.ledger.offer_cursor==53 and r.ledger.visit is None,"old offer still spent")
            else:
                r=self.act("fresh independent addressed public offer can be considered on same expiry cut",prior,q,
                           "current_reciprocal_public_meet_without_occupancy_authority","public_visit_already_observed")
                need(r.ledger.offer_cursor==i and r.ledger.visit.offer_id==i and r.ledger.visit.phase=="arrived_observed" and
                     r.ledger.event_cursor==prior.event_cursor,"separate offer cursor, no native movement")
        for j in (1,12):
            q=self.offer_slice(t,59)
            # A stale learning Event may coexist with a fresh Offer; the old packet cannot consume the offer.
            # Keep the same public contact person/focus instead of introducing a contradictory target.
            z=self.contact(q,HOST,introduction="introduced",invitation_to_meet_here=True)
            q=replace(q,observed=self.P.Event(q.moment,j,"remember_introduction",z,replace(q.pair)),contact=z)
            self.act("stale event sequence never partially consumes a fresh same-cut invitation",prior,q,
                     "stale_or_invalid_observation",keep=True)
        q=self.offer_slice(t,59,tired=True)
        out=self.act("retire expired trip but hold new offer if requester tired",prior,q,"rest_or_unknown_energy_before_social")
        need(out.ledger.visit is None and out.ledger.offer_cursor==53,"fresh offer not consumed by priorities")
        ready=self.offer_slice(t+1,59)
        self.act("fresh notice remains available for next valid clarified cut",out.ledger,ready,
                 "current_reciprocal_public_meet_without_occupancy_authority","public_visit_already_observed")

    def old_evidence(self,old):
        driver=Driver(old,self.H,self.c)
        v=driver.return_ticket(32200,75)
        q=driver.slice(v.visit.deadline+1,HOME)
        late=driver.act("old independent reproduction falsely credited late public arrival",v,q,
                        "already_observed_home_site_public_anchor","return_arrival_observed")
        need(late.ledger.visit is None and late.ledger.offer_cursor==75,"old non-current arrival result")
        prior=driver.begin()
        t=31111
        q=driver.update(driver.slice(t,with_whom=PEER,goal="greet"),91,"remember_introduction",right=(True,False,True))
        q=replace(q,contact=driver.contact(q,PEER))
        qv=driver.act("old independent reproduction conflicting willingness incorrectly advanced trust",prior,q,
                       "both_available_willing_local_people_required")
        need(qv.ledger.event_cursor==91 and old.know(self.c,qv.ledger,q.moment,OWN,PEER).trust==1,"old defect observed")
        new=self.return_ticket(32200,75)
        self.act("new exact cut suppresses genuinely late currently observed anchor attribution",new,
                 self.slice(new.visit.deadline+1,HOME),"expired_homebound_ticket_retired_no_arrival_attribution")
        p=self.begin()
        q=self.update(self.slice(t,with_whom=PEER,goal="greet"),91,"remember_introduction",right=(True,False,True))
        q=replace(q,contact=self.contact(q,PEER))
        self.act("new exact cut suppresses contradictory learned observation",p,q,
                 "independent_current_consent_missing_or_conflicting",keep=True)
        return dict(driver.cases)

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    p,h,c,old,fs,past=load()
    t=Driver(p,h,c)
    oldcounts=t.old_evidence(old)
    t.arbitrate_pairs()
    t.refusal_fence()
    t.expiry_matrix()
    t.offers()
    print(json.dumps({
      "schema":"orom.lr125.social-intelligence-v1.1-independent/1",
      "status":"ACCEPT_SCOPED_CURRENT_PAIR_AND_FINITE_RETIREMENT_ONLY__LIVE_CONSENT_MOVEMENT_AND_OCCUPANCY_HELD",
      "pins":{"author_v11_manifest":MAN,"author_v11_receipt":REC,"author_v11_files":fs,"old_author_manifest":OLD_MAN,
              "old_author_receipt":OLD_RES,"old_road_peer_manifest":ROAD_MAN,"old_road_peer_receipt":ROAD_RES,
              "l118_household":p.HOUSEHOLD,"l118_presence":p.OCCUPANCY,"owner":p.OWNER,"stock":h.STOCK,"roster":h.ROSTER},
      "novel":{"families":len(t.cases),"checks":dict(t.cases),"exact_trials":sum(t.cases.values()),
               "all_returned_effect_flags_false":len(p.EFFECTS),"reply_reason_histogram":dict(t.outputs)},
      "old_road_findings_in_exact_immutable_receipt":past,"old_version_independent_recreated_controls":oldcounts,
      "limits":{"same_values_in_separately_allocated_objects_not_authentic_producers":True,
                "no_expired_ticket_arrival_location_or_success_inference":True,
                "prior_illust_public_path_names_only":True,"native_game_real_consent_or_private_home_available":False,
                "stock_or_author_or_LR126_or_production_edits":False}},
      ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,OSError,AttributeError,KeyError,RuntimeError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2)

