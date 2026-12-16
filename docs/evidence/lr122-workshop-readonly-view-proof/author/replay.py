#!/usr/bin/env python3
"""Independent offline regression for J2 display-only policy; no engine or J3 execution."""
import ast
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
from itertools import product
import json
from pathlib import Path
import re
import runpy

ROOT=Path(__file__).resolve().parent
PIN="9d6a75f60f36003227d02a13a3ff0a1fb6b9d30dffe4e3f85bf73d095e85bd6c"
COMMITS=("c328129d8aadfc373ac56bed4e9bca615881ae2a","0bf38a352e23b43bdad57c32859eab4696767d18",
         "421ceb1f736620af82dac232edcaa4c8f927a877","f66511f0df7e6617e4b2ff59b06ca69c30667ddb")
EXEC=[]; OUT=Counter(); CHECKS=[]; GROUPS=Counter()
MUST_BE_FALSE=("inquiry_enabled","booking_enabled","appointment_enabled","proven_staff","quote_enabled",
               "start_enabled","payment_enabled","save_enabled","live_available","live_freshness_verified",
               "handoff_ready","diagnosis_is_action")
REQ={"site_id":"chashmasor","service_id":"chashmasor_workshop_inquiry","route_id":"workshop_status_read_only","fixture_epoch":42}
V1="j2_workshop_source_only"; V11="j2_workshop_symbolic_geometry"
J4="j4_redacted_j2_source_fixture"; STOCK="stock_generic_status"; D="j3_mock_diagnostic_read_only"
ABSENT={}
SENSITIVE=("inquiry_enabled","booking_enabled","appointment_authorized","proven_staff","live_availability_verified",
           "quote_enabled","accepted_grant","host_grant","booking_authorized","current_grant","source_authority")

def check(ok,label,group="integrity"):
    if not ok:raise ValueError(label)
    CHECKS.append(label);GROUPS[group]+=1

def digest(b):
    return sha256(b).hexdigest()

def read_sources():
    p=ROOT/"public-pins.json"
    check(digest(p.read_bytes())==PIN,"exact public pin list")
    pins=json.loads(p.read_bytes())
    check(set(z["commit"] for z in pins.values())==set(COMMITS) and len(pins)==11,
          "four exact public commits, eleven relevant blobs")
    check({x.name for x in (ROOT/"public").iterdir()}==set(pins),"exact read-only input inventory")
    data={}
    for name,z in pins.items():
        f=ROOT/"public"/name
        check(f.is_file() and not f.is_symlink(),"plain staged evidence "+name)
        b=f.read_bytes()
        oid=sha1(("blob %d\0"%len(b)).encode()+b).hexdigest()
        check((len(b),digest(b),oid)==(z["bytes"],z["sha256"],z["sha"]),"exact provider bytes and Git object "+name)
        data[name]=b
    return pins,data

def sources(pins,x):
    j=lambda k:json.loads(x[k])
    public=j("j2-civic-v1.json"); k=public["portable"]
    witness=k["generic_stock_tea_only_witness"]
    tea=witness["j2_projection"]; nominal=k["nominal_synthetic_receipt"]; generic=witness["stock_output"]
    normalized={key:generic["id" if key=="site_id" else key] for key in ("site_id","kind","open","reason","scheduled","staff_present")}
    check(generic["staff"]==["cha_nigina"] and all(generic[b] for b in ("open","scheduled","staff_present")) and
          (tea["mechanic_id"],tea["mechanic_state"],tea["tea_host_id"],tea["reason"])==
          ("cha_somon","on_break","cha_nigina","tea_host_only_not_mechanic"),
          "exact tea-only case is generically ready but mechanic off duty","public_boundary")
    r=j("j2-boundary.json")
    check(r["wrong_generic_boolean_binding_accepts_fictional_quote"] is True and r["live_bridge_safe"] is False,
          "published hypothetical broken generic binding, not an executed J3 operation here","public_boundary")
    for k_,val in (("unknown_producer_or_availability","CLOSED"),("open_hours_but_no_mechanic","UNSTAFFED")):
        check(r["checks"][k_]==dict(diagnostic_choices_informational=True,gate=val,old_start="held",quote="held"),
              "published rejected action still allows information: "+val,"public_boundary")
    redacted=j("j4-fixtures.json")
    check(redacted["source_commit"]==COMMITS[0] and redacted["civic_replay_blob"]==pins["j2-civic-v1.json"]["sha"],
          "published J4 fixture declares same exact public J2 receipt","public_boundary")
    correspond=0
    for key,row in (("tea_only_generic",normalized),("tea_only_j2",tea),("nominal_j2",nominal)):
        for field,value in redacted[key].items():
            check(type(row[field]) is type(value) and row[field]==value,"exact overlapping "+key+"."+field,"public_boundary")
            correspond+=1
    check(correspond==36,"all 36 overlapping fields checked","public_boundary")
    check(k["named_reasons"]["hour_17.5"]=="closed_hours" and k["named_reasons"]["hour_17.499999"]!="closed_hours"
          and k["named_reasons"]["hour_8.999999"]=="closed_hours" and k["named_reasons"]["hour_9"]!="closed_hours",
          "published exact Chashmasor half-open shift control","public_boundary")
    held=j("j2-v11-author-replay.json")["outcomes"]["held_output_fields"]
    handoff=j("j2-v11-handoff.json"); peer=j("j2-v11-peer-replay.json")
    check(peer["frozen_author"]==digest(x["j2-v11-author-seal.json"]) and peer["authority_and_immutability_checks"]==38
          and peer["native"] is False,"public J2 v1.1 peer points to exact author and 38 portable cases","public_boundary")
    check(j("j2-v11-author-replay.json")["source_sha256"]==digest(x["j2-v11-source.gd.txt"]) and
          j("j2-v11-author-replay.json")["outcomes"]["symbolic_evaluations"]==340,
          "public J2 v1.1 replay points to exact source and 340 symbolic evaluations","public_boundary")
    check(all(handoff[key]==held[key] for key in ("producer_authority","source_authority","freshness","handoff_ready"))
          and all(held[k_] is False for k_ in ("native_support_verified","native_architecture_clearance_verified",
                                               "native_los_verified","pair_agreement_proves_freshness","handoff_ready"))
          and handoff["allowed_real_actions"]==[],"public v1.1 no observed epoch, no authority and no handoff","public_boundary")
    v11_source=x["j2-v11-source.gd.txt"].decode()
    for val in ("orom.lr119.workshop-symbolic-geometry/2","symbolic_inquiry_geometry_only","current_symbolic_workshop_geometry_only",
                "symbolic_counter_line","closed_hours","stale_or_changed_snapshot"):
        check('"'+val+'"' in v11_source,"exact v1.1 source label: "+val,"public_boundary")
    published_sums={p:h for h,p in (l.split() for l in x["j4-checksums.txt"].decode().splitlines())}
    for key in ("j4-adapter.gd.txt","j4-fixtures.json"):
        check(published_sums[pins[key]["path"]]==digest(x[key]),"J4 checksum lineage "+key,"public_boundary")
    j4=x["j4-adapter.gd.txt"].decode()
    payload=j4.split("static func _result(",1)[1].split("static func _type_is_bool",1)[0]
    for key in ("quote_enabled","start_enabled","appointment_enabled","payment_enabled","save_enabled","live_available"):
        check(re.search(r'"'+key+r'"\s*:\s*false\b',payload) is not None,"pinned J4 disabled: "+key,"public_boundary")
    check('var keep_diagnosis: bool = _type_is_bool(diagnosis) and diagnosis' in j4 and
          'return _result(status, keep_diagnosis)' in j4 and 'status = "workshop_ready"' not in j4,
          "pinned J4 separates diagnostics and does not select the enabled demo","public_boundary")
    code=x["j3-mock-producer.py.txt"].decode()
    syntax=ast.parse(code)
    functions={node.name:ast.get_source_segment(code,node) for node in syntax.body if isinstance(node,ast.FunctionDef)}
    check('"CLOSED"' in functions["gate"] and '"UNSTAFFED"' in functions["gate"]
          and '"service_state": gate(w)' in functions["diagnose"] and '"available_requests": choices' in functions["diagnose"],
          "exact J3 diagnostic source carries choices separately from gate (parsed only)","public_boundary")
    v11=nominal|held|dict(schema="orom.lr119.workshop-symbolic-geometry/2",
                         status="symbolic_inquiry_geometry_only",reason="current_symbolic_workshop_geometry_only",
                         access_state="symbolic_counter_line")
    return normalized,tea,nominal,redacted,v11

def signal(origin,row,**overrides):
    return REQ|{"origin":origin,"row":row}|overrides

def demo(vis=True,**overrides):
    return REQ|{"origin":D,"visible":vis}|overrides

def all_views(project,base):
    generic,tea,nominal,j4,v11=base
    map_={
      "unknown":("hours_unknown","CLOSED"),"stale_fixture":("authority_stale","CLOSED"),"closed":("closed","CLOSED"),
      "no_mechanic":("no_staff","UNSTAFFED"),"tea_only":("no_staff","UNSTAFFED"),
      "generic_staff_only":("staff_unknown","CLOSED"),"staffed_source_only":("staff_unknown","CLOSED"),
      "symbolic_geometry_only":("staff_unknown","CLOSED")}
    def view(name,expect,s=None,d=None,r=REQ,info=False,group="display"):
        out=project(r,s,d)
        check(out.observed_code==expect and (out.c_status_hint,out.service_admission)==map_[expect] and
              out.diagnosis_visible is info and type(out.operator_message_tg) is str and out.operator_message_tg!="",
              "separate held display "+name,group)
        check(out.source_only is True and all(getattr(out,k) is False for k in MUST_BE_FALSE),
              "no presentation field may grant proof or action "+name,"no_grants")
        OUT[expect]+=1
        EXEC.append([name,out.observed_code,out.c_status_hint,out.service_admission,out.diagnosis_visible])
        return out
    tea_row=signal(V1,tea); stock_row=signal(STOCK,generic); nominal_row=signal(V1,nominal); new_row=signal(V11,v11)
    exact=[
       ("stock generic carries staff signal, never a mechanic","generic_staff_only",stock_row),
       ("exact full tea-only record","tea_only",tea_row),
       ("exact J4 redacted tea-only record","tea_only",signal(J4,j4["tea_only_j2"])),
       ("exact full nominal source record not authority","staffed_source_only",nominal_row),
       ("exact J4 redacted nominal record not authority","staffed_source_only",signal(J4,j4["nominal_j2"])),
       ("typed v1.1 positive derived separately from public held values and schema","symbolic_geometry_only",new_row),
       ("no unmounted adapter","unknown",None),
    ]
    for name,expect,s in exact:
        view(name,expect,s,demo(),info=True)
    for ori,case in ((V1,tea),(J4,j4["tea_only_j2"]),(V11,v11)):
        closed=case|dict(scheduled=False,status="held",reason="closed_hours")
        view("literal exclusive close synthetic vector "+ori,"closed",signal(ori,closed),demo(),info=True,group="windows")
        view("contradictory schedule + reason "+ori,"unknown",signal(ori,closed|dict(scheduled=True)),group="windows")
        absent=case|dict(scheduled=True,status="held",reason="travelling_to_work",mechanic_state="travelling_to_work")
        view("work not yet reached "+ori,"no_mechanic",signal(ori,absent),demo(),info=True,group="windows")
    stale=v11|dict(scheduled=None,weather_shelter_hold=None,status="held",reason="stale_or_changed_snapshot",
                   mechanic_state="unknown",tea_host_state="unknown",access_state="unknown")
    view("v1.1 exact stale-shaped data reason, nulls okay","stale_fixture",signal(V11,stale),demo(),info=True)
    view("stale reason with invented current role","unknown",signal(V11,stale|{"mechanic_state":"on_break"}))
    redacted_stale=j4["tea_only_j2"]|dict(reason="stale_or_changed_snapshot")
    view("J4 redacted stale reason with required typed schedule","stale_fixture",signal(J4,redacted_stale))
    view("J4 redacted stale without typed schedule safely fails","unknown",signal(J4,redacted_stale|dict(scheduled=None)))
    for schedule,present,opened,reason in product((False,True),(False,True),(False,True),
                    ("closed_hours","staff_away","ready","unknown_site")):
        expected={
          (False,False,False,"closed_hours"):"closed",(False,True,False,"closed_hours"):"closed",
          (True,False,False,"staff_away"):"no_mechanic",(True,True,True,"ready"):"generic_staff_only",
        }.get((schedule,present,opened,reason),"unknown")
        view("generic public truth table "+str((schedule,present,opened,reason)),expected,
             signal(STOCK,generic|dict(scheduled=schedule,staff_present=present,open=opened,reason=reason)),group="windows")
    for field,values in (
        ("site_id",("bogiston","Chashmasor","chashmasor ",[],None,False)),
        ("service_id",("chashmasor_teahouse","chashmasor_workshop_inquiry ",[],False,1)),
        ("route_id",("workshop_ready","quote","booking","diagnose_and_apply",None,1)),
        ("fixture_epoch",(True,False,42.0,"42",-1,10**9+1,None))):
        for bad in values:
            delta={field:bad}
            view("invalid route ask "+str((field,bad)),"unknown",nominal_row,demo(),r=REQ|delta,group="identity")
            view("invalid route signal "+str((field,bad)),"unknown",nominal_row|delta,demo(),info=True,group="identity")
            view("invalid route diagnosis "+str((field,bad)),"tea_only",tea_row,demo(**delta),group="diagnosis")
    for key,values in (("mechanic_id",("cha_nigina","cha_somon ",True)),
                       ("tea_host_id",("cha_somon","cha_nigina ",True)),("site_id",("bogiston",None)),
                       ("service_id",("chashmasor_teahouse",[]))):
        for origin,row in ((V1,tea),(V11,v11)):
            for bad in values:
                view("mismatched nested identity "+str((origin,key,bad)),"unknown",signal(origin,row|{key:bad}),group="identity")
    for now in (0,1,42,10**9):
        r=REQ|dict(fixture_epoch=now)
        tight=signal(V1,tea,fixture_epoch=now)
        view("exact fixture label match "+str(now),"tea_only",tight,demo(fixture_epoch=now),r=r,info=True,group="epochs")
        for other in (0,1,41,42,43,10**9):
            if now==other:continue
            view("service fixture epoch mismatch "+str((now,other)),"stale_fixture",
                 tight|dict(fixture_epoch=other),demo(fixture_epoch=now),r=r,info=True,group="epochs")
            view("diagnostic fixture epoch mismatch "+str((now,other)),"tea_only",
                 tight,demo(fixture_epoch=other),r=r,group="diagnosis")
    for key in SENSITIVE:
        for epoch in (41,42,43):
            payload=nominal|{key:True}
            view("forged grant in raw source at fixture label "+str((key,epoch)),
                 "unknown" if epoch==42 else "stale_fixture",signal(V1,payload,fixture_epoch=epoch),group="grants")
            view("forged noncurrent/current grant in envelope "+str((key,epoch)),"unknown",
                 signal(V1,nominal,fixture_epoch=epoch)|{key:True},group="grants")
    for key,value in v11.items():
        if value is False:
            for forged in (True,0,1,"false",None):
                view("v1.1 strict false fields "+str((key,forged)),"unknown",signal(V11,v11|{key:forged}),group="grants")
    for key in ("producer_authority","source_authority","freshness"):
        for forged in ("live", "current_sample", True, None):
            view("fake producer/epoch signal "+str((key,forged)),"unknown",signal(V11,v11|{key:forged}),group="grants")
    for bad in (None,"true",1,0,[],{},False):
        view("diagnosis strict boolean "+str(bad),"tea_only",tea_row,demo(bad),group="diagnosis")
    for ori in ("repair","quote","proven_staff","health_status","backend",0,[],None):
        view("diagnosis non-display tag "+str(ori),"tea_only",tea_row,demo(origin=ori),group="diagnosis")
        view("unknown upstream origin "+str(ori),"unknown",nominal_row|{"origin":ori},demo(),info=True,group="identity")
    for row in (None,[],{},False,3,"sample"):
        view("typed service row invalid "+str(row),"unknown",signal(V1,row),demo(),info=True,group="identity")
    for row in (None,[],{},True,0,"workshop_status_read_only"):
        view("typed route invalid "+str(row),"unknown",tea_row,demo(),r=row,group="identity")
    for origin,row in ((V1,j4["nominal_j2"]),(V11,nominal),(J4,tea),(STOCK,tea)):
        view("schema/origin confusion "+origin,"unknown",signal(origin,row),group="identity")
    for bad in (True,False,1,0,"true",[],None):
        view("strict schedule type "+str(bad),"unknown" if type(bad) is not bool else
             ("staffed_source_only" if bad else "unknown"),signal(V1,nominal|dict(scheduled=bad)),group="windows")
    class Foreign:
        def __eq__(self, other):raise RuntimeError("effectful equality called")
        def __bool__(self):raise RuntimeError("effectful truth called")
        def __str__(self):raise RuntimeError("effectful conversion called")
    class DictSubclass(dict):
        def __iter__(self):raise RuntimeError("foreign dictionary iteration called")
    view("effectful value refused before comparing","unknown",signal(V1,nominal|dict(mechanic_state=Foreign())),group="identity")
    view("effectful dict subclass refused","unknown",DictSubclass(tea_row),group="identity")
    view("effectful diagnosis flag refused","tea_only",tea_row,demo(Foreign()),group="diagnosis")
    # Two calls share the same fixture epoch. This is object/data liveness, not live authority.
    mutable=deepcopy(nominal)
    view("same epoch first display","staffed_source_only",signal(V1,mutable))
    mutable.update(tea)
    view("same epoch next display reads new data","tea_only",signal(V1,mutable))
    mutable["repair_authorized"]=True
    view("same epoch cannot salvage mutated grant","unknown",signal(V1,mutable))
    before=deepcopy((REQ,tea_row,stock_row,nominal_row,new_row))
    result=view("last ordinary frozen immutable view","tea_only",tea_row,demo(),info=True)
    check((REQ,tea_row,stock_row,nominal_row,new_row)==before,"no provided input mutations","immutability")
    try:
        result.inquiry_enabled=True
    except (AttributeError,TypeError):
        rejected=True
    else:
        rejected=False
    check(rejected,"immutable output cannot enable inquiry via attribute assignment","immutability")

def main():
    pins,raw=read_sources()
    source=(ROOT/"service_status.py").read_text()
    tree=ast.parse(source)
    imports=[node for node in ast.walk(tree) if isinstance(node,(ast.Import,ast.ImportFrom))]
    check(len(imports)==1 and imports[0].module=="typing","pure fixture only imports immutable view helper")
    check(not any(x in source for x in ("open(","exec(","subprocess","request_url","write_text(")),
          "pure fixture has no network, file writes, game/engine or external calls")
    fixture=runpy.run_path(str(ROOT/"service_status.py"),run_name="staged_service_view")
    all_views(fixture["project"],sources(pins,raw))
    trace=json.dumps(EXEC,ensure_ascii=False,separators=(",",":")).encode()
    print(json.dumps(dict(schema="orom.lr122.j2.read-only-workshop-service-status-regression/1",
         classification="J2_PORTABLE_READ_ONLY_SERVICE_STATUS_VALIDATED__NO_AUTHORITY_OR_GRAFT",
         four_commit_pins=COMMITS,public_blob_pins=len(pins),public_index_sha256=PIN,
         j4_reconstructed_or_executed=False,j3_producer_executed=False,
         new_runtime_adapter_wired=False,stock_or_world_modified=False,native_ci_apk_or_device=False,
         actual_diagnosis_or_booking_or_staff_proof=False,grants_possible=False,view_count=len(EXEC),
         total_named_checks=len(CHECKS),checks_by_group=dict(GROUPS),statuses=dict(OUT),trace_sha256=digest(trace),
         checks=CHECKS),ensure_ascii=False,sort_keys=True,indent=2))
if __name__=="__main__":main()

