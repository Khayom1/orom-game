#!/usr/bin/env python3
"""Independent logical oracle for detached LR126 hire/transit information."""
from collections import Counter
from dataclasses import asdict,fields,replace,FrozenInstanceError
from hashlib import sha1,sha256
import importlib.util
from itertools import product
import json
from operator import setitem
from pathlib import Path
import sys
from types import MappingProxyType

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
SOURCE="eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf"
FIX="76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80"
OWNER="2aed6ee715ea7a3493eea49c9a150a5e0c33dc00"
OWNER_BLOB="aa94e918209e43b6ee9653d4a6bbe64ed39283ce"
OWNER_PIN="87dd47221026efe766841e4e43e61c06341bbeff05d9a803c14c697617cbb200"
OLD117="dbe31d80d93af7daa03a6aa5aa2fe2b167b060de"
MAN117="6e02f63a3b4b070bcd1b4c86de174d9e68ad724faeb27a66c34fdde78aecdfbb"
RES117="57591f7b0a0a7a09530fe216ade29ccb0511683e442f8b41b4c9713fbf158796"
MAN125="5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe"
RES125="85421eb8c800d80a72f113f0ffdd3f4214b1a97a5d259669b8cc8da7eca52df2"
CON125="a2d9e85e71cd7ca0d130a5ece0c1b85bdb7c5fb6c322294cd0b92bc3bff04158"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
PROPERTY="4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"
PFX="lr126:"
TX=PFX+"line:symbolic_taxi"; BUS=PFX+"line:symbolic_minibus"
AT=PFX+"operator:taxi_a"; AB=PFX+"operator:minibus_b"; AR=PFX+"operator:unassigned_c"
VT="lr125:vehicle:hire_taxi_01"; VB="lr125:vehicle:hire_minibus_01"
TA=PFX+"stop:taxi_a"; TB=PFX+"stop:taxi_b"; TC=PFX+"stop:taxi_c"
BA=PFX+"stop:bus_a"; BB=PFX+"stop:bus_b"; BC=PFX+"stop:bus_c"; BD=PFX+"stop:bus_d"
READY="fare_and_timetable_reference_only"


def need(x,why):
    if not x:raise ValueError(why)

def sha(b):return sha256(b).hexdigest()

def oid(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.resolve()==p.absolute() and p.stat().st_size<1_000_000,"direct exact fixture input")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"pin "+p.name)
    return b

def load():
    path=HERE/"hire_transit.py";read(path,SOURCE)
    s=importlib.util.spec_from_file_location("orom_lr126_hire_transit",path)
    m=importlib.util.module_from_spec(s);sys.modules[s.name]=m;s.loader.exec_module(m)
    owner=json.loads(read(HERE/"owner-pin-evidence.json",OWNER_PIN))
    need(owner["owner_commit"]==OWNER and owner["owner_ledger_blob"]==OWNER_BLOB and
         owner["owner_commit_changed_paths"]==["LIVE_REQUESTS.md"] and owner["owner_ledger_utf8_bytes"]==667302 and
         owner["owner_section_utf8_sha1"]=="ab9a9285216807f60cd78554592f1c74ea4efb51","exact owner request")
    p=SHARED/"orom-lr117-public-j2"/"author"
    before=json.loads(read(p/"freeze-manifest.json",MAN117))
    r=json.loads(read(p/"source-result.json",RES117))
    lr117=read(p/"driving_contract.py",m.LR117)
    need(before["files"]["tools/j2/lr117/driving_contract.py"]["sha256"]==m.LR117 and
         not any(r["authority"].values()) and r["stock_tree"]==TREE and
         r["source_pins"]["public90"]["product"]["commit"]==STOCK and
         r["totals"]["residents"]==159 and r["totals"]["adults_eligibility_unknown"]==84 and
         r["totals"]["under_18_ordinary_driving_ineligible"]==75 and
         r["totals"]["historical_total_across_visits_not_current"]==21,"old held transport facts")
    roster=read(SHARED/"orom-sc001-intake.UIJxcjCV/inputs/current.json",r["source_pins"]["later_roster"]["sha256"])
    prop=read(SHARED/"orom-sc001-intake.UIJxcjCV/inputs/property.json",r["source_pins"]["legacy_property"]["sha256"])
    need(oid(roster)==ROSTER and oid(prop)==PROPERTY and not r["composition_gate_inherited_verbatim"]["composition_compatible"]
         and r["composition_gate_inherited_verbatim"]["counts"]["property_linked_homes"]==11 and
         r["composition_gate_inherited_verbatim"]["counts"]["candidate_linked_homes"]==12,
         "existing property composition and dataset unchanged, no roles derived")
    census={}
    for village,rec in r["villages"].items():
        need(rec["service_type_assignment_records"]=={"minibus":0,"taxi":0} and
             rec["active_service_count_unknown"] and rec["authorized_driver_vehicle_records"]==0 and
             rec["service_vehicle_assignment_records"]==0,"historical roles not staffed service")
        census[village]={"historical_job_labels":rec["occupation_rows_not_driver_or_vehicle_counts"],
                         "actual_sources_assigning_taxi_or_minibus":0,"actual_service_availability":"UNKNOWN"}
    need({k:v["historical_job_labels"] for k,v in census.items()}=={
         "bogiston":{"minibus_service":0,"transport":0},
         "chashmasor":{"minibus_service":1,"transport":2},"sarband":{"minibus_service":1,"transport":2}},
         "original village role counts")
    own=SHARED/"orom-lr125-fictional-vehicle-identity"
    f=json.loads(read(own/"freeze-manifest.json",MAN125))
    q=json.loads(read(own/"source-replay.json",RES125))
    contacts=json.loads(read(own/"identity-lane-contract.json",CON125))
    lr125=read(own/"vehicle_identity.py",m.LR125)
    need(f["files"]["vehicle_identity.py"]["sha256"]==m.LR125 and
         q["boundaries"]["key_custody_consumed_changed_or_transfer"] is False and
         contacts["permit_custody_or_key_or_enter_or_start"] is False and
         set(contacts["stable_seed_refs"])==m.PERSONAL,
         "exact previous detached personal identity has no assignment or key authority")
    return m,m.predeclare_sources(lr117,lr125),census,read(HERE/"fictional_service_fixture.json",FIX)


class Trials:
    def __init__(self,m,src,raw):
        self.m=m;self.src=src;self.raw=raw
        self.fixture=m.load_service_fixture(raw,src)
        self.count=Counter();self.hist=Counter()
        self.permissions={x.name for x in fields(m.Info) if x.name.startswith("may_") or x.name=="actual_real_or_native_authority"}
        need(len(self.permissions)==9,"exact all nine no-action flags")
        self.samples={}
    def check(self,k,x):
        need(x,k);self.count[k]+=1
    def reject(self,k,action):
        try:action()
        except (self.m.Refusal,TypeError,FrozenInstanceError):
            self.check(k,True)
        else:raise ValueError(k+" unexpectedly accepted")
    def plan(self,group,index,**kwargs):
        p=json.loads(self.raw)
        p[group][index].update(kwargs)
        return self.m.load_service_fixture(self.m.sealed_doc(p),self.src)
    def requirements(self,mode,origin=None,destination=None,depart=None,party=2):
        m=self.m
        return m.Intent(TX if mode=="taxi" else BUS,
             origin or (TA if mode=="taxi" else BA),destination or (TC if mode=="taxi" else BD),
             depart if depart is not None else 540 if mode=="taxi" else 555,party)
    def cut(self,now,plan=None,frame=6):
        return self.m.Cut(plan or self.fixture,"lr126:scope:fictional_service_cut",1,frame,now)
    def observation(self,mode,c,phase="initial",afternoon=False,**kw):
        m=self.m
        taxi=mode=="taxi"
        template=dict(cut=c,phase=phase,line=TX if taxi else BUS,
                      duty=PFX+"duty:"+("taxi_" if taxi else "minibus_")+("afternoon" if afternoon else "morning"),
                      observed_operator=AT if taxi else AB,observed_vehicle=VT if taxi else VB,
                      observed_mode=mode,actor_state="ready_fixture",road_state="clear",weather_state="clear",
                      vehicle_state="clear",fare_version=5 if taxi else 6,demand_unit="pending_requests" if taxi else "waiting_people",
                      total_waiting=0,nominal_load=0)
        return m.Evidence(**(template|kw))
    def out(self,label,mode,want,*,q=None,cut=None,p=None,init=None,terminal=None,expect=None,**kw):
        m=self.m
        p=self.fixture if p is None else p
        q=self.requirements(mode) if q is None else q
        c=self.cut(510,p) if cut is None else cut
        a=self.observation(mode,c,**kw) if init is None else init
        b=replace(a,phase="terminal") if terminal is None else terminal
        r=m.inspect_hire(p,c,q,a,b)
        self.check(label,r.status==want and all(getattr(r,f) is False for f in self.permissions))
        d=asdict(r)
        self.check("no driver, key, path, person, account or payment resource disclosure",
                   set(d)-self.permissions=={"status","mode","departure_reference","limited_arrival_reference",
                      "fare_basis","fare_units","currency","anonymous_waiting_reference"})
        payload=tuple(d[k] for k in ("mode","departure_reference","limited_arrival_reference","fare_basis",
                                         "fare_units","currency","anonymous_waiting_reference"))
        if want!=READY:
            need(all(v is None for v in payload),"blocked case not supposed to quote, assign or leak stale info")
        else:
            need(payload==expect,label+" faulty expected tuple "+repr(payload))
        self.hist[want]+=1
        return d
    def ref(self,mode,d,a,f,w=0):
        return (mode,d,a,"fictional_per_trip_not_per_person" if mode=="taxi" else "fictional_flat_per_person",
                f,"orom_fixture_fare_units",w)
    def direct(self):
        m=self.m
        self.samples["taxi"]=self.out("taxi is per synthetic trip not per passenger", "taxi",READY,
                  q=self.requirements("taxi",party=4),expect=self.ref("taxi",540,563,8))
        self.out("taxi is per synthetic trip not per passenger","taxi",READY,q=self.requirements("taxi",party=1),
                 expect=self.ref("taxi",540,563,8))
        self.samples["minibus"]=self.out("minibus flattened fare per person and ordered timetable", "minibus",READY,
                  q=self.requirements("minibus",origin=BB,depart=563,party=3),
                  expect=self.ref("minibus",563,583,9,2),total_waiting=2,nominal_load=3)
        self.out("midroute boarding clock does not fabricate an entire new departure","minibus","hold_not_declared_departure",
                 q=self.requirements("minibus",origin=BB,depart=555))
        for mode,o,d in (("minibus",BD,BA),("minibus",BA,BA),("taxi",TC,TA),("taxi",TA,TA),("taxi",TA,BA),("minibus",BA,TC)):
            self.out("route order or foreign stop never invents transport",mode,"hold_not_declared_directed_order",
                     q=self.requirements(mode,origin=o,destination=d))
        for mode,q in (("minibus",self.requirements("minibus",depart=556)),("minibus",self.requirements("minibus",origin=BB,depart=562))):
            self.out("non-timetable bus departure even with ready evidence",mode,"hold_not_declared_departure",q=q)
        for ride in (self.requirements("taxi",depart=509),self.requirements("taxi",depart=631),
                     replace(self.requirements("taxi"),party=True),replace(self.requirements("taxi"),departure=540.0)):
            self.out("out of caller horizon, past, or malformed input cannot quote","taxi","hold_invalid_or_stale_request",q=ride)
        for mode,state in product(("taxi","minibus"),("away","break","unknown")):
            self.out("absence or break does not silently invent a substitute",mode,
                     "hold_staff_status_unknown" if state=="unknown" else "hold_reported_absence_or_break",actor_state=state)
        for mode in ("taxi","minibus"):
            self.out("observed actor unassigned won't replace a missing clinician or driver",mode,
                      "hold_observation_not_same_route_duty",observed_operator=AR)
            self.out("stale tariff version remains unavailable",mode,"hold_tariff_unknown_stale_or_outside_window",fare_version=9)
            wrong_unit="pending_requests" if mode=="minibus" else "waiting_people"
            self.out("passenger count and pending taxi calls have different units",mode,"hold_demand_or_load_unknown_or_wrong_unit",
                     demand_unit=wrong_unit)
            y=self.observation(mode,self.cut(510))
            self.out("a combined capture cannot impersonate two bookends",mode,"hold_stale_foreign_or_changed_bookends",
                     cut=y.cut,init=y,terminal=y)
            for mutate in ({"total_waiting":1},{"actor_state":"away"},{"fare_version":11},{"weather_state":"blocked"},
                           {"cut":replace(y.cut)},{"observed_vehicle":VB if mode=="taxi" else VT},{"nominal_load":1}):
                self.out("late mixed scope or state drift blanks the entire quote",mode,"hold_stale_foreign_or_changed_bookends",
                         cut=y.cut,init=y,terminal=replace(y,phase="terminal",**mutate))
            u=replace(y,observed_vehicle="lr125:vehicle:bogiston_01")
            self.out("personal recognition records are not service vehicle evidence",mode,"hold_stale_foreign_or_changed_bookends",
                     cut=y.cut,init=u)
        synthetic=replace(self.fixture,vehicles=MappingProxyType(dict(self.fixture.vehicles)))
        self.out("plain plan copy cannot replace immutable vehicle registry","taxi","hold_invalid_or_stale_request",p=synthetic)
        r=m.load_service_fixture(self.fixture.canonical_bytes,self.src)
        self.check("pure canonical reload preserves identity/reference but not native save",r is not self.fixture and r.digest==self.fixture.digest)
        self.out("reconstituted plan requires its exact fresh cut object","taxi","hold_invalid_or_stale_request",
                   p=r,cut=self.cut(510))
        self.out("reconstituted plan with fresh logical capture repeats reference only","taxi",READY,p=r,
                   expect=self.ref("taxi",540,563,8))
        p=self.cut(510)
        early=self.observation("taxi",p)
        later=replace(p,frame=p.frame+1)
        self.out("retained complete old bookends are not automatically reframed","taxi",
                 "hold_stale_foreign_or_changed_bookends",cut=later,init=early)
        self.out("the same caller-supplied detached evidence is deterministic, not a live clock","taxi",READY,
                 cut=p,init=early,expect=self.ref("taxi",540,563,8))
        self.out("expiry on correct tariff after exact origin time cannot be overridden","taxi",
                 "hold_tariff_unknown_stale_or_outside_window",p=self.plan("lines",0,
                 tariff={"version":5,"base":4,"per_segment":2,"effective":[480,562]}))
        adjacent=self.plan("duties",1,window=[660,900])
        self.out("an adjacent independent shift is not a conflict, but never an assignment","taxi",READY,
                 p=adjacent,q=self.requirements("taxi",depart=660),
                 cut=self.cut(659,adjacent),afternoon=True,expect=self.ref("taxi",660,683,8))
    def classification(self):
        for mode,index in (("taxi",0),("minibus",1)):
            for group,edits in (
              ("operators",[
                ({"role":"mechanic"},"hold_mode_role_or_credential"),({"eligibility":None},"hold_operator_eligibility_unknown"),
                ({"eligibility":False},"hold_operator_ineligible"),({"age":17,"eligibility":None},"hold_operator_ineligible"),
                ({"credential_state":"unknown"},"hold_mode_role_or_credential"),
                ({"credential_state":"denied"},"hold_mode_role_or_credential"),
                ({"credential_class":"minibus" if mode=="taxi" else "taxi"},"hold_mode_role_or_credential"),
                ({"credential_window":[480,552]},"hold_mode_role_or_credential")]),
              ("vehicles",[
                ({"service_certificate":"unknown"},"hold_mode_vehicle_or_certificate"),
                ({"service_certificate":"denied"},"hold_mode_vehicle_or_certificate"),
                ({"certificate_window":[480,552]},"hold_mode_vehicle_or_certificate"),
                ({"mode":"minibus" if mode=="taxi" else "taxi","seats":9 if mode=="taxi" else 4},"hold_mode_vehicle_or_certificate")])):
                for ed,state in edits:
                    self.out("distinct role/qualification/person/vehicle fit axes",mode,state,p=self.plan(group,index,**ed))
        # The full minibus run must fit, even when the queried sub-leg and caller clock appear in range.
        self.out("short minibus leg cannot ignore remainder of certified duty","minibus","hold_mode_vehicle_or_certificate",
                 p=self.plan("vehicles",1,certificate_window=[480,575]),
                 q=self.requirements("minibus",origin=BA,destination=BB,depart=555))
        self.out("taxi tariff validity covers entire hypothetical leg","taxi","hold_tariff_unknown_stale_or_outside_window",
                 p=self.plan("lines",0,tariff={"version":5,"base":4,"per_segment":2,"effective":[500,550]}))
        self.out("minibus tariff used for requested subleg not unrelated later stops","minibus",READY,
                 p=self.plan("lines",1,tariff={"version":6,"base":3,"per_segment":0,"effective":[555,563]}),
                 q=self.requirements("minibus",origin=BA,destination=BB,depart=555),expect=self.ref("minibus",555,563,6))
        for group,index,edit in (
           ("vehicles",0,{"id":"lr125:vehicle:bogiston_01"}),("vehicles",0,{"id":"lr125:vehicle:hire_"}),
           ("vehicles",0,{"id":"lr125:vehicle:hire_minibus_01"}),("vehicles",0,{"scope":"personal"}),
           ("vehicles",0,{"seats":5}),("vehicles",1,{"seats":5}),
           ("operators",0,{"id":"bog_aziz"}),("operators",0,{"age":15}),
           ("operators",0,{"credential_class":True}),("lines",1,{"departures":[495,500]}),
           ("lines",0,{"departures":[520]}),("lines",0,{"stops":[TA,TB,TA]}),
           ("lines",0,{"offsets":[0,10,10]}),("lines",0,{"tariff":{"version":5,"base":90,"per_segment":91,"effective":[480,900]}}),
           ("lines",1,{"tariff":{"version":6,"base":5,"per_segment":1,"effective":[480,900]}}),
           ("duties",0,{"actor":"sim117_driver"}),("duties",0,{"vehicle":"lr125:vehicle:bogiston_01"}),
           ("duties",1,{"window":[590,800]}),("duties",2,{"actor":AT}),("duties",2,{"vehicle":VT})):
            self.reject("typed role and fixture-only duty/vehicle/tariff collision guards",
                        lambda:self.plan(group,index,**edit))
        self.reject("exact prior bytes refuse substitution before execution",lambda:self.m.load_service_fixture(
                    self.raw,replace(self.src,lr125_bytes=b"raise RuntimeError('not executed')")))
        self.reject("immutable quoted plans carry no setter",lambda:setitem(self.fixture.vehicles,VT,self.fixture.vehicles[VB]))
    def periods(self):
        taxi_case={479:"hold_outside_entire_reference_run",480:READY,636:READY,637:READY,638:"hold_no_unique_full_shift_reference",
                   659:"hold_no_unique_full_shift_reference",660:"hold_no_unique_full_shift_reference",
                   719:"hold_no_unique_full_shift_reference",720:READY,876:READY,877:READY,878:"hold_outside_entire_reference_run",
                   899:"hold_outside_entire_reference_run",900:"hold_outside_entire_reference_run"}
        for minute,expected in taxi_case.items():
            self.out("exact full-leg open and duty boundaries are half-open","taxi",expected,afternoon=minute>=720,
                   q=self.requirements("taxi",depart=minute),cut=self.cut(minute-1),expect=self.ref("taxi",minute,minute+23,8))
        for begin,(i,j) in product((495,555,615,735,795,855),((0,1),(0,3),(1,2),(1,3),(2,3))):
            stops=(BA,BB,BC,BD);off=(0,8,19,28);d=begin+off[i];arr=begin+off[j]
            self.out("exact minibus symbolic sub-leg times from stated first-stop schedule","minibus",READY,
                     q=self.requirements("minibus",origin=stops[i],destination=stops[j],depart=d),cut=self.cut(d-1),
                     afternoon=begin>=720,expect=self.ref("minibus",d,arr,6))
        shortened=self.plan("duties",2,window=[480,640])
        self.out("whole minibus run remains HOLD when a short subleg looks inside shortened shift","minibus",
                 "hold_no_unique_full_shift_reference",p=shortened,cut=self.cut(610,shortened),
                 q=self.requirements("minibus",origin=BA,destination=BB,depart=615))
    def oracle(self):
        for mode,wait,load,party,weather in product(("taxi","minibus"),(None,0,1,5,12),(None,0,1,9,12,13),
                     (1,3,5,12,16),("clear","unknown","blocked")):
            capacity=4 if mode=="taxi" else 12
            if weather=="blocked":
                w="hold_reported_access_weather_or_vehicle_blocked"
            elif weather=="unknown":
                w="hold_access_weather_or_vehicle_unconfirmed"
            elif wait is None or load is None:
                w="hold_demand_or_load_unknown_or_wrong_unit"
            elif mode=="taxi" and (load>0 or wait>0):
                w="hold_taxi_preexisting_demand_or_use"
            elif load+party+(wait if mode=="minibus" else 0)>capacity:
                w="hold_nominal_capacity_or_demand_conflict"
            else:
                w=READY
            if mode=="taxi": quote=self.ref(mode,540,563,8,wait)
            else: quote=self.ref(mode,555,583,3*party,wait)
            self.out("independent demand, weather, nominal occupancy and party matrix",mode,w,
                 q=self.requirements(mode,party=party),total_waiting=wait,nominal_load=load,weather_state=weather,expect=quote)
    def run(self):
        self.direct();self.classification();self.periods();self.oracle()
        return {"test_assertions":sum(self.count.values()),"families":len(self.count),"families_counts":dict(self.count),
                "decisions":sum(self.hist.values()),"outcomes":dict(self.hist),"examples":self.samples,
                "all_9_action_flags_false":True,"canonical_fixture_fingerprint":self.fixture.digest}

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    m,e,source,raw=load()
    tested=Trials(m,e,raw).run()
    print(json.dumps({
       "schema":"orom.lr126.fictional-hire-transit-source-evidence/1",
       "status":"SYMBOLIC_TAXI_MINIBUS_FIT_SCHEDULE_DEMAND_FARE_REFERENCE_PASS__REAL_FLEET_RIGHTS_FISCAL_NATIVE_STOCK_HOLD",
       "pins":{"owner_LR126":OWNER,"owner_blob":OWNER_BLOB,"stock":STOCK,"tree":TREE,"roster":ROSTER,"property":PROPERTY,
             "LR117_exact_public_commit":OLD117,"LR117_manifest":MAN117,"LR117_inert_policy":m.LR117,
             "LR125_identity_manifest":MAN125,"LR125_identity_code":m.LR125,"LR125_opaque_boundary":CON125,
             "candidate":SOURCE,"fixture":FIX,"owner_pin":OWNER_PIN},
       "historical_taxonomy":source,
       "scope":{"synthetic_taxi_operators":1,"synthetic_minibus_operators":1,"synthetic_unassigned_operator":1,
                "hypothetical_dedicated_vehicle_count":2,"identity_from_personal_catalog":False,"actual_driver_or_vehicle_assignments":0,
                "current_service_availability_verified":False,"native_or_save_or_GPS_or_APK_or_external_fare":False,
                "purchases_or_currency_or_labor_payments_or_custody_or_fuel_effects":0,
                "read_only_symbolic_route_order_not_navigation":True,
                "J3_J4_road_stock_scene_fiscal_ledger_and_other_lanes_unchanged":True},"portable":tested},
       sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,IndexError,KeyError,AttributeError,TypeError,RuntimeError,OSError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

