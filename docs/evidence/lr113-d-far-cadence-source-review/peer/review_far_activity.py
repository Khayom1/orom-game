#!/usr/bin/env python3
"""Independent portable review of the frozen far-decision helper, no engine."""
import argparse
from hashlib import sha1,sha256
import json, math, re, runpy, subprocess
from pathlib import Path

MAN="138eb6f2746645ccc350132ca82cc2f6771cdc31ab87acbebed192c3e67f5c7d"
REC="f1dce650ae1070d43c12b1ee46d9eaf65707b087cc2412ccaff7ff6d94dd78d3"
ROUTE="8aa426eb585b4726a5f6ed914715aa3a49782785ff2da3b58652bdcb3f45e976"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
CHOICE="game/lr113_far_activity_budget/far_activity_decision.gd"
STOCK=("rural_life","rural_layout","rural_profiles","rural_anchors","rural_residents","climate","rural_delivery","main")
ROLE={"baker":"staff","mechanic":"staff","shopkeeper":"assistant","tea_host":"assistant"}
CHECKS=[]

def demand(ok,label):
    if not ok:raise ValueError(label)

def mark(label,ok):
    demand(ok,label);CHECKS.append(label)

def h(x):
    return sha256(x).hexdigest()

def oid(kind,raw):
    return sha1(("%s %d\0"%(kind,len(raw))).encode()+raw).hexdigest()

def git(repo,*args):
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(repo),*args],
          check=True,timeout=10,capture_output=True,
          env={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
               "GIT_ALLOW_PROTOCOL":"","GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}).stdout

def freeze(p,digest):
    raw=(p/"freeze-manifest.json").read_bytes()
    demand(h(raw)==digest,"freeze digest")
    inventory=json.loads(raw)["files"]
    actual={str(f.relative_to(p)) for f in p.rglob("*") if f.is_symlink() or f.is_file()}
    demand(actual==set(inventory)|{"freeze-manifest.json"},"freeze inventory")
    for k,v in inventory.items():
        f=p/k
        demand(not f.is_symlink() and f.is_file(),"regular files only")
        raw=f.read_bytes()
        demand((len(raw),h(raw))==(v["bytes"],v["sha256"]),"frozen contents "+k)
    return len(inventory)

def status_oracle(key,e):
    if key not in e.sites:
        return dict(open=False,reason="unknown_site")
    site=e.sites[key]
    bakery=site.service=="bakery"
    scheduled=(6.5<=e.hour<16.5) if bakery else (9<=e.hour<17.5)
    staff=[]
    for _,row in e.records.items():
        if row.site!=key or row.job not in ROLE:continue
        goal=key+"_"+ROLE[row.job]
        if row.activity=="work" and row.arrived and row.goal==goal and row.position.distance_to(e.anchors[key].goals[goal].at)<.65:
            staff.append(str(row.id))
    present=bool(staff)
    return dict(id=key,kind=site.service,name=site.service_name,open=scheduled and present,
                scheduled=scheduled,staff_present=present,staff=staff,stock=int(e.services[key].stock),
                capacity=int(e.services[key].capacity),hours="06:30–16:30" if bakery else "09:00–17:30",
                reason="ready" if scheduled and present else "staff_away" if scheduled else "closed_hours")

def static(a,s):
    life=s["rural_life"]; f=lambda name:a["func"](life,name)
    calls=set(re.findall(r'\b(\w+)\(',f("choose_activity").split("service_status(value.site).open")[1]))
    mark("only primitive conversions, Dictionary.get and pure schedule between exact stock probes",
         calls=={"int","float","str","bool","get","scheduled_open"})
    status=f("service_status")
    mark("full source census's only writes are local flag and output list",
         "staffed=true;staff_ids.append(str(value.id))" in status and
         not re.search(r'\b(value|records|services|sites|families|anchors)\.[\w.]+\s*=(?!=)',status))
    mark("schedule function itself just reads hour and typed site dictionary",
         f("scheduled_open").strip()=='return hour>=6.5 and hour<16.5 if sites[id].service=="bakery" else hour>=9.0 and hour<17.5')
    mark("source constructs plain dictionaries and normal Vector3 pose; disk decoding excludes objects",
         'var records: Dictionary={}' in life and 'records[str(profile.id)]={"id":str(profile.id),'
         in life and '"job":str(profile.job)' in life and 'var at: Vector3=home.yard+Vector3' in life
         and '"position":at,"velocity":Vector3.ZERO' in life and 'get_var(false)' in life)
    mark("full census remains outside far chooser in later consumption, phone/inspection, foreground, delivery",
         'service_status(value.site).open and int(service.stock)>0' in f("_step_activity") and
         'var status:=service_status(id)' in f("_perform_service") and 'shops[id]=service_status(id)' in life
         and 'manager.service_status(site_id)' in s["rural_residents"]
         and s["rural_delivery"].count('life.service_status("bogiston")')==3)
    mark("stock synchronous mutations between actors are real, so a per-frame or per-actor batch is not equivalent",
         f("_simulate_step").index("_advance_far(value,delta)")<f("_simulate_step").index("_step_activity(value,delta)")
         and "service.stock=int(service.stock)-amount" in f("_step_activity"))
    mark("stock cadence and near chooser remain separate from the unmounted helper",
         "const STEP:=0.5" in life and "while _step_accumulator>=STEP and count<4:" in f("_process")
         and f("_process").index("if _replica:return")<f("_process").index("_simulate_step(STEP)")
         and "manager.choose_activity(manager.live_record(resident),self)" in s["rural_residents"])
    roles={m[1]:(m[2],m[3]) for m in re.finditer(r'\{"id":"([^"]+)","name":"[^"]+","site":"([^"]+)".*?"job":"([^"]+)"',s["rural_profiles"])}
    expected={"bog_rustam":("bogiston","baker"),"bog_mavluda":("bogiston","shopkeeper"),
              "cha_somon":("chashmasor","mechanic"),"cha_nigina":("chashmasor","tea_host")}
    mark("literal authored roles are not generic actor-name or actual service claims",
         len(roles)==12 and {k:roles[k] for k in expected}==expected)
    return sorted(calls)

def count_receipt(q):
    expected={
     "closed_double_probe":((2,2,24,24,4,8),(1,0,0,0,0,0)),
     "open_empty_stock_double_probe":((2,2,24,24,4,6),(1,0,0,0,0,0)),
     "open_unstaffed_double_probe":((2,2,24,24,0,8),(1,1,12,12,0,0)),
     "open_threshold_equal_double_probe":((2,2,24,24,2,8),(1,1,12,12,1,0)),
     "open_first_staff_single_probe":((1,1,12,12,2,3),(1,1,12,1,1,0)),
     "open_second_staff_single_probe":((1,1,12,12,1,3),(1,1,12,2,1,0)),
     "weather_prior_to_shop":((0,0,0,0,0,0),(0,0,0,0,0,0))}
    tested={}
    for key,pair in expected.items():
        rec=q["fixed_workloads"]["fixed_cases"][key]; op=[]
        for path,entry in (("stock","stock_service_status"),("candidate","candidate__bakery_may_shop")):
            data=rec[path]
            keys=(entry,"record_array_materializations","record_refs_materialized","record_visits",
                  "staff_position_distance_checks",path+"_scheduled_open")
            op.append(tuple(data.get(k,0) for k in keys))
        mark("record work includes failed probe, copies and scans separately: "+key,tuple(op)==pair)
        tested[key]=op
    g=q["dynamic_grid"]; m=g["stock_operations"]; n=g["candidate_operations"]
    skipped=m["stock_service_status"]-n["candidate__bakery_may_shop"]
    blocked=n["candidate__bakery_may_shop"]-n["record_array_materializations"]
    ready=4*m["stock_service_status"]-(m["stock_scheduled_open"]-n["candidate_scheduled_open"])
    mark("grid identities for failed reuse, hour/stock guard and three-vs-four status hours calls",
         (skipped,blocked,ready)==(1244,9024,2828) and sum(g["activity_counts"].values())==240240
         and m["stock__night"]==n["candidate__night"] and m["stock__shelter"]==n["candidate__shelter"]
         and m["route_empty_reads"]==n["route_empty_reads"])
    mark("grid total refs materialized exceeds candidate visited refs; never count as a CPU measure",
         m["record_refs_materialized"]==m["record_visits"]==12*m["record_array_materializations"]==155808 and
         n["record_refs_materialized"]==12*n["record_array_materializations"]==32592 and n["record_visits"]==14972)
    return dict(ordered_fixed_categories=["census_or_bool_entries","array_materializations","ref_copies","visits",
                 "distance_checks","full_schedule_calls_excludes_candidate_inline_guard"],
                fixed=tested,duplicate_failed_queries_removed=skipped,early_guards_no_array=blocked,
                full_status_ready_including_zero_stock=ready,complete_cpu_instruction_total=False)

def exercise(a,s,c):
    f=a["func"]; comp=a["compile_fragment"]; life=s["rural_life"]
    effects=static(a,s)
    p,meta,co=a["parse_model_sources"](s,lambda label,ok:demand(ok,label))
    D,V,A,Gstr,F=(a[k] for k in ("D","V","A","Gstr","FixedRange"))
    old,new,advance=a["engines"](life,c)
    schedule=comp(f(life,"scheduled_open"),"ctx,id",("hour","sites"))
    original=comp(f(life,"service_status"),"ctx,id",("records","sites","services","anchors","scheduled_open"))
    narrowed=comp(f(c,"_bakery_may_shop"),"id,hour,records,services,anchors")
    def fresh(**edits):
        v,e=a["fixture"](p,meta,co,**({"hour":11.95,"stock":5,"pantry":0}|edits))
        v.hunger=.75
        return v,e
    def full(e,key="bogiston"):
        ctx=D(e);ctx.scheduled_open=lambda sid:schedule(ctx,sid)
        value=original(ctx,key)
        demand(value==status_oracle(key,e),"independent full source status oracle")
        return value
    def probe(e):
        return narrowed("bogiston",e.hour,e.records,e.services,e.anchors)
    windows=0
    for edge in (6.5,16.5):
        for hour in (math.nextafter(edge,-math.inf),edge,math.nextafter(edge,math.inf)):
            for stock,staff in ((9,"both"),(0,"both"),(9,"none"),(-1,"both")):
                v,e=fresh(hour=hour,stock=stock,staff=staff)
                result=full(e)
                live=6.5<=hour<16.5 and staff=="both"; expect=live and stock>0
                mark("exact bakery open/empty/staff hour adjacency "+str((hour,stock,staff)),
                     result["open"]==live and result["staff_present"]==(staff=="both") and probe(e)==expect
                     and old(v,e)==new(v,e)==("shop" if expect else "walk"))
                windows+=1
    _,e=fresh(staff="both",stock=0)
    mark("full status ready with two staff and zero stock while far boolean remains false",
         full(e)["open"] and full(e)["reason"]=="ready" and full(e)["stock"]==0 and not probe(e))
    e.hour=16.5;closed=full(e)
    mark("full status closed keeps IDs, hours and capacity but far still false",
         not closed["open"] and closed["staff"]==["bog_rustam","bog_mavluda"] and
         closed["reason"]=="closed_hours" and closed["hours"]=="06:30–16:30" and "capacity" in closed and not probe(e))
    mark("full stock public unknown-site status shape",full(e,"unknown")==dict(open=False,reason="unknown_site"))
    v,e=fresh(site="chashmasor",staff="both",hour=9)
    mark("public workshop exact opening retains independent roles and far chooser never shops there",
         full(e,"chashmasor")["staff"]==["cha_somon","cha_nigina"] and full(e,"chashmasor")["open"] and
         full(e,"chashmasor")["hours"]=="09:00–17:30" and old(v,e)==new(v,e)!="shop")
    e.hour=17.5
    mark("public workshop exact closing remains separate",not full(e,"chashmasor")["open"])
    tested_roles=[]
    for role in (*ROLE,"garden","household","unknown"):
        for site in ("bogiston","chashmasor"):
            for correct,arrived,working in ((True,True,True),(False,True,True),(True,False,True),(True,True,False)):
                _,e=fresh()
                kind=ROLE.get(role,"staff")
                goal="bogiston_"+(kind if correct else ("assistant" if kind=="staff" else "staff"))
                e.records.bog_rustam.update(site=site,job=role,goal=goal,arrived=arrived,activity="work" if working else "shelter",
                                            position=e.anchors.bogiston.goals[goal].at)
                expect=site=="bogiston" and role in ROLE and correct and arrived and working
                mark("role/site/goal/arrival/work fixture "+str((role,site,correct,arrived,working)),
                     (full(e)["staff"]==["bog_rustam"])==expect and probe(e)==expect)
                tested_roles.append(expect)
    distances=[]
    for actor,kind in (("bog_rustam","staff"),("bog_mavluda","assistant")):
        tests=[]
        for axis in range(3):
            for sign in (-1,1):
                for d in (math.nextafter(.65,-math.inf),.65,math.nextafter(.65,math.inf)):
                    pos=[0,0,0]; pos[axis]=sign*d; tests.append((pos,d<.65))
        tests.extend([((.39,.39,.32),True),((.4,.4,.35),False),((.59,0,.29),False)])
        for pos,expect in tests:
            _,e=fresh()
            goal="bogiston_"+kind
            e.anchors.bogiston.goals[goal].at=V(0,0,0)
            e.records[actor].update(goal=goal,activity="work",arrived=True,position=V(*pos))
            mark("strict 3D .65 staff radius "+str((actor,pos)),probe(e)==expect and full(e)["staff_present"]==expect)
            distances.append(expect)
    _,e=fresh(staff="both")
    e.records.bog_rustam.trip_active=True
    mark("staff census has no invented direct trip flag exclusion",full(e)["staff"]==["bog_rustam","bog_mavluda"] and probe(e))
    for actor in ("bog_rustam","bog_mavluda"):e.records[actor].update(trip_active=True,goal="",arrived=False)
    mark("stock trip-cleared goal and arrival fields reject worker eligibility",not full(e)["open"] and not probe(e))

    v,e=fresh(staff="none")
    events=[
        ("not ready","walk",lambda:None),
        ("worker present","shop",lambda:e.records.bog_rustam.update(
            goal="bogiston_staff",activity="work",arrived=True,position=e.anchors.bogiston.goals.bogiston_staff.at)),
        ("anchor moved","walk",lambda:e.anchors.bogiston.goals.bogiston_staff.update(at=V(0,0,0))),
        ("pose followed anchor","shop",lambda:e.records.bog_rustam.update(position=V(0,0,0))),
        ("sold out","walk",lambda:e.services.bogiston.update(stock=0)),
        ("shelter preempts","shelter",lambda:e.update(rain=math.nextafter(.08,math.inf))),
        ("night preempts","night_rest",lambda:e.update(hour=22.3)),
        ("later supply and weather change","shop",lambda:(e.update(hour=11.95,rain=.08),e.services.bogiston.update(stock=5))),
        ("pantry now preferred","meal",lambda:e.families[v.family].update(pantry=1)),
        ("worker leaves","walk",lambda:(e.families[v.family].update(pantry=0),e.records.bog_rustam.update(arrived=False))),
    ]
    t=e.clock_seconds
    for name,expect,mutate in events:
        mutate()
        mark("fresh dependencies at identical clock "+name,e.clock_seconds==t and old(v,e)==new(v,e)==expect)
    another,_=fresh(actor="bog_madina")
    e.families[another.family].pantry=0
    mark("same-frame new far actor reevaluates shared state",old(another,e)==new(another,e)=="walk")

    class EffectfulNonStockDistance(F):
        def __init__(self):
            super().__init__(.65001);self.calls=0
        def distance_to(self,point):
            self.calls+=1
            return self.fixed if self.calls==1 else 0.
    def effect(method):
        v,e=fresh()
        foreign=EffectfulNonStockDistance()
        e.records.bog_rustam.update(position=foreign,arrived=True,activity="work",goal="bogiston_staff")
        return method(v,e),foreign.calls
    old_effect=effect(old); new_effect=effect(new)
    mark("outside contract: synthetic effectful distance distinguishes two stock probes from one",
         old_effect==("shop",2) and new_effect==("walk",1))
    v,e=fresh(staff="both")
    del e.services.bogiston["capacity"]
    try:
        old(v,e)
    except KeyError:
        invalid="projection_missing_public_capacity"
    else:
        invalid="no_error"
    mark("outside contract: missing initial public capacity is not native equivalence",
         invalid=="projection_missing_public_capacity" and new(v,e)=="shop")

    weather=0
    for i,edge in enumerate((.08,.73,.55)):
        for value in (math.nextafter(edge,-math.inf),edge,math.nextafter(edge,math.inf)):
            parts=[0.,0.,0.];parts[i]=value
            v,e=fresh(staff="both");e.update(rain=parts[0],wind=parts[1],fog=parts[2])
            mark("exact shelter check adjacency "+str((i,value)),old(v,e)==new(v,e)==("shelter" if value>edge else "shop"))
            weather+=1
    new_night=comp(f(c,"_night"),"value,profile_by_id,hour")
    stock_night=comp(f(life,"_night"),"ctx,value",("hour","profile_by_id"))
    for actor in ("bog_zebo","bog_rustam","bog_mavluda"):
        v,e=fresh(actor=actor)
        model=p[actor].model%3
        for edge,sunset in ((5.6+model*.15,False),(21+model*.12,True)):
            for value in (math.nextafter(edge,-math.inf),edge,math.nextafter(edge,math.inf)):
                e.hour=value; expect=value>=edge if sunset else value<edge
                mark("staggered night exact adjacency "+str((actor,edge,value)),
                     stock_night(e,v)==new_night(v,e.profile_by_id,e.hour)==expect)
                weather+=1
    cadence=0
    for actor in ("bog_zebo","bog_mavluda","bog_rustam"):
        for l in ("early","exact","late"):
            for trip,live in ((False,False),(False,True),(True,False),(True,True)):
                v,e=fresh(actor=actor,staff="both");now=e.clock_seconds
                v.update(next_decision={"early":math.nextafter(now,math.inf),"exact":now,"late":math.nextafter(now,-math.inf)}[l],
                         trip_active=trip,activity="shop",goal=Gstr("bogiston_counter"),
                         route=A([V(1,0,0)],kind="route") if live else A(kind="route"),plan_until=now)
                calls=[]
                def observed(q,method):
                    calls.append(q.id)
                    return method(q,e)
                x,y=D(v),D(v)
                i=advance(D(e,choose_activity=lambda r:observed(r,old)),x,.5)
                j=advance(D(e,choose_activity=lambda r:observed(r,new)),y,.5)
                due=not trip and l!="early"
                mark("exact decision due, trip and retained route "+str((actor,l,trip,live)),
                     i==j and x==y and len(calls)==(2 if due else 0)
                     and (not due or i["requested_new_goal"]==(not live))
                     and y.next_decision==(now+2+(p[actor].model%3)*.12 if due else v.next_decision))
                cadence+=1
    return dict(window_cases=windows,role_eligible_vs_tested=[sum(tested_roles),len(tested_roles)],
                geometry_inside_vs_tested=[sum(distances),len(distances)],weather_night_cases=weather,cadence_cases=cadence,
                same_timestamp_events=[(a,b) for a,b,_ in events],inter_probe_calls=effects,
                nonstock_effect_fixture=[old_effect,new_effect],nonstock_malformed_fixture=[invalid,"shop"])

def main():
    cli=argparse.ArgumentParser()
    for key in ("author","git","route"):cli.add_argument("--"+key,type=Path,required=True)
    o=cli.parse_args()
    mark("exact five sealed author files and source receipt",freeze(o.author,MAN)==5 and h((o.author/"source-replay.json").read_bytes())==REC)
    route_n=freeze(o.route,ROUTE)
    mark("distinct prior route freeze in full",route_n>0)
    q=json.loads((o.author/"source-replay.json").read_bytes())
    raw=git(o.git,"cat-file","commit",BASE);tree=git(o.git,"cat-file","tree",TREE)
    mark("independent Git commit and tree object rehash",oid("commit",raw)==BASE and oid("tree",tree)==TREE
         and raw.splitlines()[0]==("tree "+TREE).encode())
    stock={}
    for key in STOCK:
        raw=git(o.git,"cat-file","blob",BASE+":game/"+key+".gd")
        mark("exact stock blob "+key,[oid("blob",raw),h(raw)]==q["stock_evidence_pins"][key])
        stock[key]=raw.decode()
    a=runpy.run_path(str(o.author/"qa/compare_far_activity.py"),run_name="projection_in_peer")
    out=exercise(a,stock,(o.author/CHOICE).read_text())
    mark("reverified freezes after all controls",freeze(o.author,MAN)==5 and freeze(o.route,ROUTE)==route_n)
    ops=count_receipt(q)
    print(json.dumps(dict(schema="orom.lr113-d.far-activity-portable-independent-review/1",
        finding="PORTABLE_PURE_FAR_SCOPE_CONFIRMED__NATIVE_PROFILE_AND_GRAFT_HOLD",
        author_manifest=MAN,author_receipt=REC,stock=BASE,stock_tree=TREE,prior_route_manifest=ROUTE,
        author_counts=[q["named_checks"],q["dynamic_grid"]["cases"],q["cadence_prefix"]["cases"]],
        independent_named_checks=len(CHECKS),checks=CHECKS,evidence=out,operation_ledger=ops,
        safe_scope="authored complete primitive dictionaries and synchronous same-call reads; no cross-call caching",
        held=["native typing/engine precision","actual CPU and FPS/mobile profiling","authorized integration and all runtime effects"],
        native_started=False,stock_or_world_modified=False,actual_world_or_user_data_seen=False,engine_admission=False),
        ensure_ascii=False,sort_keys=True,indent=2))
if __name__=="__main__":main()

