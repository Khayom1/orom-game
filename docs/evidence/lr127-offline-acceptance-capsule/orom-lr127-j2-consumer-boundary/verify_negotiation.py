#!/usr/bin/env python3
"""Standalone LR127 J2-only negotiation test, never uses or acquires a J3 environment."""
from collections import Counter
from dataclasses import asdict,replace
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
CODE="706e0a11cf554888ceba42518f7e73e4452bea478558063efba3a4380dba794f"
PIN="50e1192fb5fdaea827a98cdd94c0dfd3c71c75536d75726c8c93540591668cea"
P_ID="0d146d45d8418d06f5c5ba87c2af4ea17638d614a81c24c94a63072b74921350"
P_KEY="66c8bb74e2071fc189164d420701b3b7327ff4c4d0342690c20453db30579d7e"
P_HIRE="a7572124467d991fd3e0fffc7a2ba875a394b88d9dd2414d8fffea1f687fef14"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
READY="detached_fixture_reference_only"
KEY_STATE="independent_personal_owner_key_fixture_match"
HIRE_STATE="independent_dedicated_hire_schedule_fixture_match"
P0,P1,P2,TX,MB=("lr125:vehicle:"+x for x in ("bogiston_01","bogiston_02","chashmasor_01","hire_taxi_01","hire_minibus_01"))


def need(t,why):
    if not t:raise ValueError(why)

def sha(b):return sha256(b).hexdigest()

def read(p,exact=None):
    need(p.is_file() and p.resolve()==p.absolute() and p.stat().st_size<1_000_000,"exact local source path")
    b=p.read_bytes()
    need(exact is None or sha(b)==exact,"exact preimage "+p.name)
    return b

def encode(o):
    return (json.dumps(o,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False)+"\n").encode("ascii")

def setup():
    py=HERE/"consumer_negotiation.py";read(py,CODE)
    spec=importlib.util.spec_from_file_location("lr127_j2_detached_consumer",py)
    m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m)
    ip=SHARED/"orom-lr125-fictional-vehicle-identity"
    kp=SHARED/"orom-lr125-fictional-vehicle-key-custody"
    hp=SHARED/"orom-lr126-fictional-hire-transit"
    manifests=[json.loads(read(x/"freeze-manifest.json",k)) for x,k in
               ((ip,m.ID_FREEZE),(kp,m.KEY_FREEZE),(hp,m.HIRE_FREEZE))]
    for root,manifest in zip((ip,kp,hp),manifests):
        for name,c in manifest["files"].items():
            need(len(read(root/name,c["sha256"]))==c["bytes"],"prior immutable author closure")
    ir=json.loads(read(SHARED/"orom-lr125-fictional-vehicle-identity-root-peer/peer-replay.json",P_ID))
    kr=json.loads(read(SHARED/"orom-lr125-fictional-key-root-peer/peer-replay.json",P_KEY))
    hr=json.loads(read(SHARED/"orom-lr126-hire-root-peer/independent-route-result.json",P_HIRE))
    need(ir["identity_manifest"]==m.ID_FREEZE and not ir["actual_authority"] and ir["matched_only_synthetic_owner_vehicle_id_pairs"]==3 and
         kr["author_manifest"]==m.KEY_FREEZE and not kr["actual_vehicle_control"] and not kr["live_cas_or_Orom_save"],
         "reviewed identity and key custody never create authorities")
    need(hp.name=="orom-lr126-fictional-hire-transit" and manifests[2]["real_service_assignments_active_or_authorized"]==0 and
         read(hp/"source-replay.json",manifests[2]["files"]["source-replay.json"]["sha256"]) and type(hr) is dict,
         "exact reviewed hire no real fleet")
    lane4=json.loads(read(ip/"source-replay.json",manifests[0]["files"]["source-replay.json"]["sha256"]))
    need(lane4["stock_history_only"]["historical_38_across_visits_never_concurrent"]==21 and
         len(lane4["stock_history_only"]["historical_four_stock_vehicle_ids"])==4,"historical facts untouched, unused by negotiator")
    p=json.loads(read(HERE/"pins.fixture.json",PIN));pins=m.FixturePins(**p)
    files=[read(HERE/n,hash_) for n,hash_ in (
          ("producer_artifact.fixture.json",pins.artifact_sha),("manifest.fixture.json",pins.manifest_sha),
          ("compatibility.fixture.json",pins.mapping_sha),("independent_j2_witness.fixture.json",pins.witness_sha),
          ("immutable_baseline.fixture.json",m.BASE_SHA))]
    lr117=read(SHARED/"orom-lr117-public-j2/author/driving_contract.py",m.LR117)
    review=m.bind_local_reviews(lr117,read(ip/"vehicle_identity.py",m.LR125_ID),read(ip/"fictional_catalog.json",m.CAT_SHA),
                                read(kp/"key_custody.py",m.LR125_KEY),read(hp/"hire_transit.py",m.LR126),
                                read(hp/"fictional_service_fixture.json",m.HIRE_FIX_SHA),files[-1])
    need(set(review.owners_and_keys)=={P0,P1,P2} and len(review.base)==5 and len(review.hire_references)==4,
         "fixture scope exact five illustrative reference identifiers, not a fleet census")
    return m,review,pins,files[:4]


class Matrix:
    def __init__(self,m,r,p,b):
        self.m=m;self.r=r;self.p=p
        self.art,self.man,self.ix,self.wit=b
        self.counts=Counter();self.status=Counter();self.examples={}
        self.raw, self.links,self.claim=json.loads(self.man),json.loads(self.ix),json.loads(self.wit)
    def inspect(self,family,reason,*,art=True,man=True,ix=True,wit=True,pins=True,expected=None):
        m=self.m
        data=m.negotiate_fixture(self.r,self.p if pins is True else pins,self.art if art is True else art,
                      self.man if man is True else man,self.ix if ix is True else ix,self.wit if wit is True else wit)
        rec=asdict(data)
        effect={k for k in rec if k.startswith("may_") or k=="live_manifest_admission"}
        need(data.status==reason and len(effect)==7 and all(rec[k] is False for k in effect) and
             tuple(rec["missing_for_real"])==m.MISSING_FOR_REAL,"status or actual action "+family+" "+actual_text(data))
        if expected is None:
            need(not data.rows and reason!=READY,"failed stage must return blank, never cached mapping")
        else:
            computed={r.stable_vehicle_reference:(r.intended_consumer_kind,r.owner_key_reference_state,
                       r.eligibility_reference_state,r.hire_assignment_reference_state) for r in data.rows}
            need(computed==expected and len(data.rows)==5 and reason==READY,"exact classification summary")
        serialized=json.dumps(rec,ensure_ascii=True)
        need("lr125:key:" not in serialized and "lr125:actor:" not in serialized and "lr126:operator:" not in serialized and
             "lr127:j3demo:" not in serialized,"no keys, actors, employee, route or physical object leaked in output")
        self.counts[family]+=1;self.status[data.status]+=1
        return rec
    def alter(self,producer=None,mapping=None,witness=None):
        """Generate an independently labelled test mutation, not a live retag."""
        b=encode(self.raw if producer is None else producer)
        mc=dict(self.links if mapping is None else mapping)
        if mapping is None:
            mc["producer_manifest_sha"]=sha(b)
        a=encode(mc)
        w=dict(self.claim if witness is None else witness)
        if witness is None:
            w["producer_manifest_sha"]=sha(b)
            w["compatibility_sha"]=sha(a)
        o=encode(w)
        return {"man":b,"ix":a,"wit":o,"pins":replace(self.p,manifest_sha=sha(b),mapping_sha=sha(a),witness_sha=sha(o))}
    def knobs(self):
        def item(k,o="unknown",e="unknown",h="unknown"):return (k,o,e,h)
        base={k:item("personal" if k in (P0,P1,P2) else "dedicated_hire") for k in (P0,P1,P2,TX,MB)}
        accepted=base|{P0:item("personal",KEY_STATE),P1:item("personal",KEY_STATE,"fictional_explicit_negative"),
                       TX:item("dedicated_hire",h=HIRE_STATE)}
        self.examples["exact_predeclared_toy_advisory"]=self.inspect("exact positive fixture",READY,expected=accepted)
        self.examples["no_independent_witness_all_unknown"]=self.inspect("base catalog never supplies omitted claims",
                     READY,wit=None,pins=replace(self.p,witness_sha=None),expected=base)
        d=json.loads(self.wit);d["owners"]=[];d["eligibility"]=[];d["hire"]=[]
        self.inspect("present empty independent witness still proves none",READY,expected=base,**self.alter(witness=d))
        a=json.loads(self.wit)
        a["owners"].append({"vehicle":P2,"actor":"lr125:actor:fixture_owner_c","key":"lr125:key:fixture_key_c"})
        a["eligibility"].append({"vehicle":P2,"actor":"lr125:actor:fixture_owner_c","state":True})
        a["hire"].append({"vehicle":MB,"duty":"lr126:duty:minibus_afternoon","line":"lr126:line:symbolic_minibus",
                          "operator":"lr126:operator:minibus_b","mode":"minibus"})
        self.inspect("previously omitted synthetic positive requires its separate evidence",READY,
                     expected=accepted|{P2:item("personal",KEY_STATE,"fictional_explicit_positive"),
                                        MB:item("dedicated_hire",h=HIRE_STATE)},**self.alter(witness=a))
        self.inspect("identical retained toy is deterministic but not a live observation",READY,expected=accepted)
        self.inspect("missing promised independent witness will not downgrade an asserted proof", "hold_missing_or_mismatched_j2_witness",wit=None)
        self.inspect("unrequested witness cannot be activated by supplied bytes",
                     "hold_witness_not_independently_predeclared",pins=replace(self.p,witness_sha=None))
        self.inspect("no approval capsule from arbitrary caller","hold_no_independent_fixture_pins",pins=None)
        self.inspect("wrong proof digest","hold_missing_or_mismatched_j2_witness",pins=replace(self.p,witness_sha="0"*64))
        for val in ("orom.j3.unknown.fleet/1","orom.lr127.fixture-only-opaque-producer/2",True,None):
            raw=dict(self.raw,schema=val)
            self.inspect("actual or unsupported producer schema rejected even under toy digest","hold_unreviewed_actual_J3_schema",
                         **self.alter(producer=raw))
        self.inspect("unknown producer artifact not an accepted source snapshot","hold_producer_artifact_pin_mismatch",
                     art=b"different synthetic bytes")
        self.inspect("unreviewed manifest bytes do not travel on old pin","hold_producer_manifest_pin_mismatch",
                     man=encode(dict(self.raw,revision=8)))
        self.inspect("unreviewed mapping bytes do not travel on old pin","hold_missing_or_unpinned_mapping",ix=self.ix+b"\n")
        for name,value in (("world","Sarbande"),("owner","bog_aziz"),("current_fleet_count",21),("generation","C6"),
                           ("assignment",True),("actual_service_open",True),("j4_port","none")):
            self.inspect("unsupported outer fields cannot claim current fleet service scope","hold_unknown_producer_fields",
                         **self.alter(producer=dict(self.raw,**{name:value})))
        for slot,name,value in product((0,3),("paint","alias","plate","parked_at","key_shape","model","hardware","capacity","body"),
                                       ("synthetic_unknown",)):
            raw=json.loads(self.man);raw["instances"][slot][name]=value
            self.inspect("no inference from aliases, position, hardware, plate, color, shape or size",
                         "hold_unknown_producer_instance_fields",**self.alter(producer=raw))
        for name,val in (("epoch",True),("revision",0),("scope","lr127:world:other"),("source","lr127:source:other"),
                         ("artifact_sha","0"*64)):
            self.inspect("wrong source/time context refuses entire toy cut","hold_wrong_producer_envelope",
                         **self.alter(producer=dict(self.raw,**{name:val})))
        for name,val in (("epoch",20),("revision",8),("producer_manifest_sha","f"*64)):
            self.inspect("old mapping cannot be carried to another producer content cut","hold_wrong_mapping_cut",
                         **self.alter(mapping=dict(self.links,**{name:val})))
        for name,val in (("epoch",20),("revision",8),("producer_manifest_sha","f"*64),("compatibility_sha","b"*64)):
            self.inspect("independent witness must be same exact source and mapping cut",
                         "hold_j2_witness_other_cut",**self.alter(witness=dict(self.claim,**{name:val})))
        # Re-encoding identical opaque references in a new ordered list does not derive a new identity.
        x=json.loads(self.man);x["instances"].reverse()
        v=json.loads(self.ix);v["entries"].reverse()
        v["producer_manifest_sha"]=sha(encode(x))
        self.inspect("inert reordering after independent pin and no underlying ID change",
                     READY,expected=accepted,**self.alter(producer=x,mapping=v))
        for idx,diff in product(range(5),("omit_manifest","omit_mapping","reincarnation","pretend_new_id","kind_cross","same_kind_swap")):
            ma=json.loads(self.man); mp=json.loads(self.ix)
            if diff=="omit_manifest":ma["instances"].pop(idx);mp["entries"].pop(idx);expect="hold_mapping_or_manifest_incomplete"
            if diff=="omit_mapping":mp["entries"].pop(idx);expect="hold_mapping_or_manifest_incomplete"
            if diff=="reincarnation":ma["instances"][idx]["incarnation"]=2;mp["entries"][idx]["incarnation"]=2;expect="hold_unknown_or_remapped_immutable_identity"
            if diff=="pretend_new_id":
                ma["instances"][idx]["instance"]="lr127:j3demo:"+"0"*24
                mp["entries"][idx]["instance"]=ma["instances"][idx]["instance"]
                expect="hold_unknown_or_remapped_immutable_identity"
            if diff=="kind_cross":
                k="dedicated_hire" if idx<3 else "personal";ma["instances"][idx]["kind"]=k;mp["entries"][idx]["kind"]=k
                expect="hold_unknown_or_remapped_immutable_identity"
            if diff=="same_kind_swap":
                j=1 if idx==0 else 0 if idx<3 else (4 if idx==3 else 3)
                mp["entries"][idx]["vehicle"],mp["entries"][j]["vehicle"]=mp["entries"][j]["vehicle"],mp["entries"][idx]["vehicle"]
                expect="hold_unknown_or_remapped_immutable_identity"
            mp["producer_manifest_sha"]=sha(encode(ma))
            self.inspect("independent identity cannot remap omit or assign new incarnation",expect,
                         **self.alter(producer=ma,mapping=mp))
        b=json.loads(self.man);b["instances"][0]=dict(b["instances"][1])
        self.inspect("duplicate producer ID not merged","hold_invalid_or_duplicate_opaque_instance",**self.alter(producer=b))
        b=json.loads(self.ix);b["entries"].insert(0,dict(b["entries"][0]))
        self.inspect("duplicate instance compatibility never collapses by alias","hold_mapping_duplicate_or_not_one_to_one",
                     **self.alter(mapping=b))
        b=json.loads(self.ix);b["entries"][1]["vehicle"]=b["entries"][0]["vehicle"]
        self.inspect("distinct instances cannot share one consumer vehicle even with a new content pin",
                     "hold_mapping_duplicate_or_not_one_to_one",**self.alter(mapping=b))
        for duplicate in (b'{"schema":"toy","schema":"other"}',b'[]',b'{"schema":NaN}'):
            self.inspect("malformed or untyped manifests fail before any potentially old positive","hold_unknown_or_malformed_producer"
                         if duplicate!=b'[]' else "hold_unreviewed_actual_J3_schema",man=duplicate,
                         pins=replace(self.p,manifest_sha=sha(duplicate)))
        for index,names in ((0,("owner","custodian","driver","borrower","active_capacity")),(4,("owner","staff_count","can_start","vehicle_ai"))):
            for n in names:
                x=json.loads(self.ix);x["entries"][index][n]=True
                self.inspect("mapping may not supply apparent operator or access metadata","hold_unknown_mapping_edge_fields",
                             **self.alter(mapping=x))
        for group,field,val,expect in (
           ("owners","actor","lr125:actor:fixture_owner_b","hold_wrong_owner_key_vehicle_binding"),
           ("owners","key","lr125:key:fixture_key_b","hold_wrong_owner_key_vehicle_binding"),
           ("owners","key","toy_a_key_shape","hold_wrong_owner_key_vehicle_binding"),
           ("owners","vehicle",TX,"hold_wrong_owner_key_vehicle_binding"),
           ("owners","vehicle","bogiston_pickup","hold_wrong_owner_key_vehicle_binding"),
           ("eligibility","state",0,"hold_wrong_or_unknown_explicit_eligibility_binding"),
           ("eligibility","state",True,"hold_wrong_or_unknown_explicit_eligibility_binding"),
           ("eligibility","actor","lr125:actor:fixture_owner_a","hold_wrong_or_unknown_explicit_eligibility_binding"),
           ("eligibility","vehicle",P0,"hold_wrong_or_unknown_explicit_eligibility_binding"),
           ("eligibility","vehicle",P2,"hold_wrong_or_unknown_explicit_eligibility_binding"),
           ("hire","vehicle",P0,"hold_wrong_or_foreign_dedicated_hire_assignment"),
           ("hire","vehicle",MB,"hold_wrong_or_foreign_dedicated_hire_assignment"),
           ("hire","line","lr126:line:symbolic_minibus","hold_wrong_or_foreign_dedicated_hire_assignment"),
           ("hire","operator","lr126:operator:unassigned_c","hold_wrong_or_foreign_dedicated_hire_assignment"),
           ("hire","mode","minibus","hold_wrong_or_foreign_dedicated_hire_assignment")):
            wi=json.loads(self.wit);wi[group][0][field]=val
            self.inspect("witness mismatch not inherited from same plate role or seat",expect,**self.alter(witness=wi))
        for k in self.claim["sources"]:
            x=json.loads(self.wit);x["sources"][k]="a"*64
            self.inspect("wrong independently reviewed version not accepted","hold_wrong_j2_source_links",**self.alter(witness=x))
        for k,why in (("owners","hold_wrong_owner_key_vehicle_binding"),
                      ("eligibility","hold_wrong_or_unknown_explicit_eligibility_binding"),
                      ("hire","hold_wrong_or_foreign_dedicated_hire_assignment")):
            x=json.loads(self.wit);x[k].append(dict(x[k][0]))
            self.inspect("duplicate independent claims never create authority",why,**self.alter(witness=x))
        bad=json.loads(self.wit);bad["owners"]=[] 
        self.inspect("standalone eligibility cannot be used to infer an owner key",
                     "hold_wrong_or_unknown_explicit_eligibility_binding",**self.alter(witness=bad))
        for k in ("owners","eligibility","hire"):
            no=json.loads(self.wit);no[k][0]["current_verified_in_game"]=True
            self.inspect("witness closed fields disallow native authority",
                          {"owners":"hold_invalid_owner_witness_fields","eligibility":"hold_invalid_eligibility_fields",
                           "hire":"hold_invalid_hire_witness_fields"}[k],**self.alter(witness=no))
        return {"control_families":len(self.counts),"controls":dict(self.counts),"total_cases":sum(self.counts.values()),
                "classification_counts":dict(self.status),"examples":self.examples,"effect_flags_all_false":7,
                "accepted_real_caller_count":0}

def actual_text(d):
    return str((d.status,len(d.rows)))

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"require -IB or -IOB")
    m,r,p,x=setup()
    stats=Matrix(m,r,p,x).knobs()
    print(json.dumps({
      "schema":"orom.lr127.j2-consumer-fixture-negotiation-evidence/1",
      "status":"DETACHED_J2_FIXTURE_REFERENCES_ONLY__ACTUAL_J3_SCHEMA_MIGRATION_AND_ACCESS_HELD",
      "pins":{"owner_lr127":"757eb5434166654449dc61034b00a911a39a969e","stock_anchor_readonly":STOCK,
              "local_reviewed_125_identity":m.ID_FREEZE,"local_reviewed_125_custody":m.KEY_FREEZE,
              "local_reviewed_126_hire":m.HIRE_FREEZE,"identity_peer":P_ID,"custody_peer":P_KEY,"hire_peer":P_HIRE,
              "baseline":m.BASE_SHA,"code":CODE,"fixture_pin_document":PIN},
      "current_held_fields":list(m.MISSING_FOR_REAL),"tests":stats,
      "boundaries":{"J3_assignment_implemented":False,"published_actual_J3_manifest_assumed":False,
                    "prior_21_are_historical_visits_not_input_or_live_objects":True,
                    "no_recovery_or_real_model_or_hardware_research":True,
                    "producer_scope_authentication_real_clock_or_migration_not_proven":True,
                    "identity_owner_and_key_independent_of_perception":True,"no_actual_keys_external_access_or_charges":True,
                    "protected_stock_J3_J4_NATIVE_CI_APK_or_public_state_mutated":False}},
      sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,AttributeError,KeyError,IndexError,RuntimeError,OSError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

