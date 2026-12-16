#!/usr/bin/env python3
"""Independent LR-118 source-only review; test inputs are fabricated pure game fixtures."""
from collections import Counter
from hashlib import sha1, sha256
import argparse
import ast
import importlib.util
from itertools import product
import json
import math
from pathlib import Path
import re
import subprocess
import sys

MAN="d7bcf93270327c0eb4c9514363f6e5158df5dcaab7385c92a26af97cddb3542d"
REC="7695158fd7846ebfd0025ca2606f234f2dd7594eae99c5ee49def3c689fb833e"
PURE="daebe08d676298d135c010d6a5f98f29d87002dfd1957ef9b1027033aad06279"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROSTER="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
PROP="4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"
LIV="e6593dbb357aca9cd6a8f8cc46b5906c104cafcd7dbca980efb5508b25470bba"
LIV_REC="862b0b31911e84e83c3ba21cf2beae001ebbaa5bc1c75d032b92de51bc72bac4"
LIV_HAND="271f799df7d3669dbd908fdf8aca4b78f60c6efa12f834e1ccd2a69c06fbc292"
SID="bogiston"
HOME="bog_home_02"
FAMILY="bog_family_02"
ACTORS=("bog_said","bog_zebo")

def need(ok, label):
    if not ok:
        raise ValueError(label)

def sha(b):
    return sha256(b).hexdigest()

def oid(k,b):
    return sha1(k.encode()+f" {len(b)}\0".encode()+b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.absolute()==p.resolve() and p.stat().st_size<2_000_000,"file "+str(p))
    b=p.read_bytes()
    need(h is None or sha(b)==h,"hash "+p.name)
    return b

def git(db,*args):
    x=subprocess.run(["/usr/bin/git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(db),*args],
       env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1",
            "GIT_OPTIONAL_LOCKS":"0","GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0"},
       capture_output=True,check=True,timeout=12)
    return x.stdout

def load(base):
    a=base/"orom-lr118-farm-routine-v1"
    m=json.loads(read(a/"freeze-manifest.json",MAN))
    r=read(a/"source-replay.json",REC)
    selected={f:read(a/f,v["sha256"]) for f,v in m["files"].items()}
    need({n:len(v) for n,v in selected.items()}=={n:i["bytes"] for n,i in m["files"].items()} and
         sum(map(len,selected.values()))==m["bytes_excluding_manifest"] and
         set(selected)|{"freeze-manifest.json"}=={p.name for p in a.iterdir()},"byte-exact closure")
    hand=json.loads(selected["handoff.NON_RUNNABLE.json"])
    need(hand["scope_home"]==HOME and hand["scope_household"]==FAMILY and
         not hand["native_mounted_or_current_actor_attested"] and
         hand["actually_added_workers_jobs_fields_plot_rights_or_routes"]==0 and
         not hand["actual_livestock_harvest_crops_or_production"] and hand["J3_LR123_not_consumed_or_edited"],
         "handoff governs source only")
    author=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(a/"verify_garden_routine.py")],
                         check=True,capture_output=True,timeout=30,cwd=a)
    need(author.stdout==r and not author.stderr,"author prior package exact rerun")
    source=read(a/"garden_routine.py",PURE)
    tree=ast.parse(source)
    imports=[(x.module,tuple(i.name for i in x.names)) for x in tree.body if isinstance(x,ast.ImportFrom)]
    need(imports==[("math",("dist","isfinite")),("types",("MappingProxyType",)),
                   ("typing",("NamedTuple","TypeAlias"))] and
        not any(isinstance(x,(ast.Import,ast.Global,ast.Nonlocal,ast.AsyncFunctionDef)) for x in ast.walk(tree))
        and not set(re.findall(r"\b(open|eval|exec|getattr|setattr|print|spawn|subprocess|FileAccess|Engine)\s*\(",source.decode())),
        "source is local pure data and computation, no effect API")
    module=importlib.util.spec_from_file_location("lr118_current_frozen_garden",a/"garden_routine.py")
    g=importlib.util.module_from_spec(module); sys.modules[module.name]=g; module.loader.exec_module(g)
    return g,m["files"],hand

def clauses(src,name):
    a=re.search(r"(?m)^(?:static )?func "+re.escape(name)+r"\(",src)
    need(a is not None,"function "+name)
    return re.split(r"(?m)^(?:static )?func ",src[a.start():])[1]

def parse_stock(base,g):
    db=base/"orom-lr102-inventory-peer/work/orom.bare"
    commit=git(db,"cat-file","commit",STOCK)
    tree=git(db,"cat-file","tree",TREE)
    need(oid("commit",commit)==STOCK and oid("tree",tree)==TREE and commit.startswith(f"tree {TREE}\n".encode()),"exact public stock")
    s={}
    files={}
    for n in ("rural_profiles","rural_life","rural_layout","rural_anchors","village_resident"):
        key=f"game/{n}.gd"; b=git(db,"cat-file","blob",f"{STOCK}:{key}")
        o=oid("blob",b)
        need(git(db,"ls-tree",STOCK,"--",key).decode().strip()==f"100644 blob {o}\t{key}","stock blob identity")
        files[n]={"oid":o,"sha256":sha(b)}
        s[n]=b.decode()
    roles={}
    for v in ACTORS:
        ln=next(row for row in s["rural_profiles"].splitlines() if f'"id":"{v}"' in row)
        fields=dict(re.findall(r'"([^"]+)":"([^"]*)"',ln))
        no=int(re.search(r'"model":(\d+)',ln)[1])
        target=("_garden","_sofa_a") if no%2==0 else ("_garden_b","_sofa_b")
        roles[v]={"role":fields["job"],"home":fields["home"],"family":fields["family"],"site":fields["site"],
                  "local_goal":HOME+target[0],"local_cover":HOME+target[1],"model":no}
        x=g.GROWERS[v]
        need((x.role_stock,x.work_goal,x.cover_goal,x.model)==(fields["job"],HOME+target[0],HOME+target[1],no) and
             (fields["home"],fields["family"],fields["site"])==(HOME,FAMILY,SID),"strict home routing identity")
    raw=read(base/"orom-lr106-housing-chekal/inputs/roster.v1.json",
             "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298")
    history=base/"orom-sc001-intake.UIJxcjCV/inputs"
    need(oid("blob",raw)==ROSTER and raw==read(history/"current.json"),"historical roster, not today")
    data=json.loads(raw)["households"]
    chosen=[x for x in data if x["id"]==FAMILY]
    need(len(chosen)==1 and chosen[0]["home_binding"]=={"state":"existing_home","home_id":HOME},"exact historical home")
    all_home=chosen[0]["members"]
    occupants={p["id"]:(p["age_years"],p["day_role"]) for p in all_home}
    need(occupants[ACTORS[0]]==(44,"orchard_work") and occupants[ACTORS[1]]==(40,"gardening") and
         sorted(x[0] for k,x in occupants.items() if k not in ACTORS)==[10,15,72],"household roster does not supply live presence")
    labels=Counter((home["site_id"],p["day_role"]) for home in data for p in home["members"]
                   if p["day_role"] in ("orchard_work","gardening"))
    need(sum(labels.values())==20 and labels[(SID,"orchard_work")]==7 and labels[(SID,"gardening")]==5,
         "farm labels are not work assignments")
    pr=read(history/"property.json","d3a11f3432cdccb264792b711feea256a6a91410eaf3f84e284a8b335a8d3087")
    need(oid("blob",pr)==PROP,"property exact historical identity")
    props=json.loads(pr)
    need(len(props["households"])==40 and
         all(h["land"]["parcel_ids"]==[] and h["land"]["state"]=="unmapped_no_rights_claim" for h in props["households"])
         and props["stats"]["planned_livestock_animals"]==48 and props["stats"]["candidate_livestock_households"]==12 and
         not props["stats"]["verified_lr060_owned_animals"] and not props["stats"]["verified_land_parcels"] and not props["promotion"]["ready"],
         "property and livestock remain unpromoted")
    lm=base/"orom-lr106-livestock-v2.1"
    pm=base/"orom-lr106-livestock-v2.1-peer"
    l=json.loads(read(lm/"freeze-manifest.json",LIV))
    lv=json.loads(read(lm/"site-handoff.NON_RUNNABLE.json",LIV_HAND))
    peer=json.loads(read(pm/"independent-livestock-v21.json",LIV_REC))
    need(l["entries"]["site-handoff.NON_RUNNABLE.json"]["sha256"]==LIV_HAND and
         peer["candidate_manifest_sha256"]==LIV and peer["native_herd_or_enclosure_count"]==0 and
         (lv["owner_household"],lv["home"],lv["caretaker"])==("bog_family_03","bog_home_03","bog_aziz") and
         not lv["may_mount"] and not lv["actually_live_owned_animals"] and not lv["actual_any_save_write"] and
         not any(lv["required_native_receipts"].values()),"old goat archive untouched and not adopted")
    life=s["rural_life"]; policy=clauses(life,"choose_activity"); choose=clauses(life,"choose_goal")
    windows=re.search(r'\(\(hour>=(\d+\.\d+) and hour<(\d+\.\d+)\) or \(hour>=(\d+\.\d+) and hour<(\d+\.\d+)\)\)',policy)
    all_mins=tuple(round(float(x)*60) for x in windows.groups())
    need(all_mins==(486,708,840,960) and "str(value.job) in [\"garden\",\"household\"]" in policy and
         'if value.job=="garden" or float(value.wander)>.35:return "garden"' in policy and
         '_garden" if int(profile_by_id[value.id].model)%2==0 else "_garden_b"' in choose,
         "stock exact window/interest/role policy")
    shelter=clauses(life,"_shelter")
    need(shelter.strip()=='_shelter() -> bool:return rain>.08 or wind>.73 or fog>.55' and
         policy.index('if _shelter():return "shelter"')<policy.index('return "garden"'),"strict stock climate thresholds")
    geo=s["rural_anchors"]
    matcher=r'\{"id":"(orchard|farm|meadow)","name":"[^"]+","position":Vector3\(([-\d,]+)\),"kind":"(orchard|farm|pasture)"\}'
    markers={m[0]:{"xyz":list(map(int,m[1].split(","))),"kind":m[2]} for m in re.findall(matcher,s["rural_layout"])}
    need(markers=={"orchard":{"xyz":[-405,29,720],"kind":"orchard"},"farm":{"xyz":[-350,29,690],"kind":"farm"},
                   "meadow":{"xyz":[380,79,1380],"kind":"pasture"}},"exact point markers")
    home=tuple(map(float,re.search(r'"id":"bog_home_02","name":"[^"]+","center":Vector2\(([-\d.]+),([-\d.]+)\)',s["rural_layout"]).groups()))
    vc=tuple(map(float,re.search(r'"id":"bogiston","name":"[^"]+","center":Vector2\(([-\d.]+),[-\d.]+\),"level":([-\d.]+)',s["rural_layout"]).groups()))
    positive=home[0]>vc[0]
    house=geo.split("var transform:=frame(site,site.community)",1)[0]
    tokens={"yard":r'"yard":transform\*',"garden":r'var garden:=transform\*',
      "garden_b":r'id\+"_garden_b",transform\*',"entry":r'\["entry",',"hall":r'\["hall",',
      "sofa_hall":r'\["sofa_hall",',"sofa_a":r'\["sofa_a",',"sofa_b":r'\["sofa_b",'}
    coords={}
    for suffix,tok in tokens.items():
        x,y,z=map(float,re.search(tok+r'Vector3\(([-\d.]+),([-\d.]+),([-\d.]+)\)',house).groups())
        coords[HOME+"_"+suffix]=(home[0]+z,vc[1]+y,home[1]-x) if positive else (home[0]-z,vc[1]+y,home[1]+x)
    need(coords==dict(g.POINTS) and 'Basis(Vector3.UP,-PI/2 if center.x<site.center.x else PI/2)' in geo,
         "literal current own-home anchors resolved independently")
    edge_tags=set()
    for a,b in re.findall(r'\["([a-z_]+)","([a-z_]+)"\]',house):
        if a in tokens and b in tokens:
            edge_tags.add(tuple(sorted([a,b])))
    for tag in ("garden","garden_b"):
        need(f'_link(result,id+"_{tag}",outdoor)' in house,"local graph garden line")
        edge_tags.add(tuple(sorted([tag,"yard"])))
    for tag in ("sofa_a","sofa_b"):
        need(re.search(r'\["'+tag+r'",Vector3\([^\)]*\),true,"sofa_hall"\]',house) is not None,"local stock seat edge")
        edge_tags.add(tuple(sorted([tag,"sofa_hall"])))
    edges={tuple(HOME+"_"+p for p in edge) for edge in edge_tags}
    need(len(edges)==7 and "global_position.distance_to(destination) < (0.06 if has_seat else 0.48)" in s["village_resident"]
         and "Anchors.route(anchors[value.site],value.position,str(goal.id))" in life,"stock actual caller not replaced")
    return {"files":files,"actors":roles,"home_other_roster_ages":[10,15,72],"live_presence_inferred":False,
            "land_all_40_unmapped":True,"historical_planned_animals_48_active_farm_0":True,"markers":markers,
            "window_minutes":list(all_mins),"edges":sorted(edges),
            "existing_lot_source_lengths_metres":{v:round(math.dist(coords[HOME+"_yard"],coords[r["local_goal"]]),8) for v,r in roles.items()}}

class Tests:
    def __init__(self,g,focus):
        self.g=g
        self.focus=focus
        self.results=Counter()
        self.kinds=Counter()
        self.world_holds=0
        self.paths=set()
        self.captured=set()
        self.edges={tuple(e) for e in focus["edges"]}
        self.dry=g.Weather(0.,0.,0.,False,"dry")
        self.S=g.Stamp(g.STOCK,g.ROSTER_BLOB,g.ANCHORS_BLOB,g.SCOPE,SID,HOME,8,150,11)

    def own(self,who,at,route,minute=512,wander=.9,state="idle",weather=False,closure="none_reported",stamp=None):
        g=self.g; x=g.GROWERS[who]
        actor=g.Actor(who,SID,FAMILY,HOME,x.age,x.role_stock,state,"no_higher_priority_reported",wander)
        k={"yard":g.YARD,"garden":x.work_goal,"cover":x.cover_goal}[at]
        access=g.Access(k,g.POINTS[k],True,at=="cover",True,"fixture_supported",route,"fixture_clear","same_home_witnessed_open","free_or_same_actor")
        return g.Observation(self.S if stamp is None else stamp,actor,minute,closure,self.dry if weather is False else weather,access)

    def path(self,who,fromwhere,to):
        g=self.g; target=g.GROWERS[who]
        y=g.YARD
        toseat=(y,g.ENTRY,g.HALL,g.SOFA_HALL,target.cover_goal)
        if (fromwhere,to)==("yard","garden"): return (y,target.work_goal)
        if (fromwhere,to)==("garden","yard"): return (target.work_goal,y)
        if (fromwhere,to)==("yard","cover"): return toseat
        if (fromwhere,to)==("garden","cover"): return (target.work_goal,)+toseat
        if (fromwhere,to)==("cover","garden"): return tuple(reversed(toseat))+(target.work_goal,)
        return ()

    def eval(self,group,a,expect,goal=None,path=(),*,b=False,task="household_garden"):
        g=self.g
        c=a if b is False else b
        got=g.choose(task,a,c)
        need(got==g.Result(g.HOLD,expect,goal,path,()) and got.actual_effects==(),"unexpected "+group+" "+str(got))
        self.results[group]+=1
        self.kinds[got.state]+=1
        self.world_holds+=1
        if path:
            need(path==(c.access.segment_ids) and path[0]==c.access.anchor and path[-1]==goal and
                 all(tuple(sorted([x,y])) in self.edges for x,y in zip(path,path[1:])),"every emitted edge original")
            self.paths.add(path)
        return got

    def full_days(self):
        g=self.g
        for k,interest,minute in product(ACTORS,
              (math.nextafter(.35,-math.inf),.35,math.nextafter(.35,math.inf)),range(1440)):
            x=self.own(k,"yard",self.path(k,"yard","garden"),minute,wander=interest)
            active=(486<=minute<708 or 840<=minute<960)
            if not active:
                self.eval("full_day_signed_interest",x,"outside_garden_window_or_paused")
            elif k==ACTORS[1] and interest<=.35:
                self.eval("full_day_signed_interest",x,"household_garden_interest_below_stock_gate")
            else:
                self.eval("full_day_signed_interest",x,"start_own_garden_reference",g.GROWERS[k].work_goal,x.access.segment_ids)

    def weather_cartesian(self):
        g=self.g
        def around(c):
            return [math.nextafter(c,-math.inf),c,math.nextafter(c,math.inf)]
        for who,loc,ra,wi,fo,adv,surf in product(ACTORS,("yard","garden","cover"),around(.08),around(.73),around(.55),
                                                  (False,True),("dry","wet","unknown")):
            own=g.GROWERS[who]
            # A pause and outside-hours condition coexist with the exact weather witnesses.
            weather=g.Weather(ra,wi,fo,adv,surf)
            to_cover=(adv or surf=="wet" or ra>.08 or wi>.73 or fo>.55)
            dst="cover" if to_cover else "yard" if loc=="garden" else "garden"
            route=self.path(who,loc,dst)
            x=self.own(who,loc,route,minute=708,weather=weather,closure="pause_reported")
            if surf=="unknown":
                self.eval("weather_nextafter_and_pause",x,"hold_unknown_weather_or_surface")
            elif to_cover and loc=="cover":
                self.eval("weather_nextafter_and_pause",x,"stay_at_own_covered_reference",own.cover_goal)
            elif to_cover:
                self.eval("weather_nextafter_and_pause",x,"own_cover_reference_no_chores",own.cover_goal,route)
            elif loc=="garden":
                self.eval("weather_nextafter_and_pause",x,"leave_garden_to_own_yard_reference",g.YARD,route)
            else:
                self.eval("weather_nextafter_and_pause",x,"outside_garden_window_or_paused")

    def precise_pose(self):
        g=self.g
        for who,loc,axis,side,step in product(ACTORS,("yard","garden","cover"),range(3),(-1,+1),(-1,0,+1)):
            want="garden" if loc!="garden" else "cover"
            route=self.path(who,loc,want)
            x=self.own(who,loc,route,weather=self.dry._replace(surface="wet") if want=="cover" else self.dry)
            maxdist=.06 if loc=="cover" else .48
            coord=list(x.access.foot)
            aim=coord[axis]+side*maxdist
            if step:
                aim=math.nextafter(aim,math.inf if side*step>0 else -math.inf)
            coord[axis]=aim
            a=x.access._replace(foot=tuple(coord))
            v=x._replace(access=a)
            inside=math.dist(tuple(coord),x.access.foot)<maxdist
            ore=g.GROWERS[who]
            if not inside:
                self.eval("signed_origin_pose_xyz_and_nextafter",v,"hold_current_actor_pose_or_local_owner")
            elif loc=="yard":
                self.eval("signed_origin_pose_xyz_and_nextafter",v,"start_own_garden_reference",ore.work_goal,route)
            elif loc=="cover":
                self.eval("signed_origin_pose_xyz_and_nextafter",v,"resume_own_garden_reference",ore.work_goal,route)
            else:
                self.eval("signed_origin_pose_xyz_and_nextafter",v,"own_cover_reference_no_chores",ore.cover_goal,route)

    def contradictory(self):
        g=self.g
        for who,phase in product(ACTORS,("close_from_plot","wet_from_plot","dry_return","wet_yard","start_yard")):
            loc,dst= {"close_from_plot":("garden","yard"),"wet_from_plot":("garden","cover"),
                      "dry_return":("cover","garden"),"wet_yard":("yard","cover"),"start_yard":("yard","garden")}[phase]
            route=self.path(who,loc,dst)
            wx=self.dry._replace(surface="wet") if "wet" in phase else self.dry
            x=self.own(who,loc,route,minute=708 if "close" in phase else 707,weather=wx)
            candidates=set()
            for i in range(len(route)):
                candidates.add(route[:i]+route[i+1:])
                for other in g.POINTS:
                    if other!=route[i]:
                        candidates.add(route[:i]+(other,)+route[i+1:])
            for y in sorted(candidates):
                edit=x._replace(access=x.access._replace(segment_ids=y))
                self.eval("every_one_step_route_deletion_and_substitution",edit,"hold_segment_not_bound_or_blocked")
            for status in ("blocked","unknown"):
                both=x._replace(access=x.access._replace(ground_claim=status,segment_claim=status,door_claim=status,
                                                        cover_claim="unknown"))
                self.eval("combined_physically_unproved_fail_closed",both,"hold_current_actor_pose_or_local_owner")
                proof=x._replace(access=x.access._replace(segment_claim=status))
                self.eval("one_capture_path_mismatch",x,"fixture_capture_changed",b=proof)

    def absences_and_mutation(self):
        g=self.g
        k=ACTORS[0]; x=self.own(k,"yard",self.path(k,"yard","garden"))
        absent=(None,(),{},x._replace(actor=None),x._replace(actor=()),x._replace(access=None),
                x._replace(actor=x.actor._replace(identity="bog_family_02_n01",age=72)),
                x._replace(actor=x.actor._replace(identity="bog_family_02_n02",age=15)),
                x._replace(actor=x.actor._replace(identity="bog_family_02_n03",age=10)),
                x._replace(actor=x.actor._replace(identity="bog_aziz",household="bog_family_03",home="bog_home_03")),
                x._replace(minute=10**1000),x._replace(actor=x.actor._replace(wander=10**1000)),
                x._replace(weather=self.dry._replace(wind=10**1000)))
        for y in absent:
            self.eval("absent_nonmember_or_malformed",y,"invalid_detached_fixture")
            self.eval("absent_nonmember_or_malformed",x,"invalid_detached_fixture",b=y)
        for y in ("walk","tea","phone"):
            self.eval("ordinary_stock_activities_unsupported_still_hold",x._replace(actor=x.actor._replace(sampled_activity=y)),
                      "invalid_detached_fixture")
        dry_controls=(x._replace(weather=self.dry._replace(rain=math.nextafter(0.,math.inf))),
                      x._replace(weather=self.dry._replace(wind=math.nextafter(0.,math.inf))),
                      x._replace(weather=self.dry._replace(fog=math.nextafter(0.,math.inf))),
                      x._replace(weather=self.dry._replace(approaching=True)),
                      x._replace(weather=self.dry._replace(surface="wet")),
                      x._replace(access=x.access._replace(arrived=False)),x._replace(access=x.access._replace(seated=True)),
                      x._replace(access=x.access._replace(prior_route_empty=False)),
                      x._replace(access=x.access._replace(ground_claim="unknown")),
                      x._replace(access=x.access._replace(foot=(x.access.foot[0],math.nextafter(x.access.foot[1],math.inf),x.access.foot[2]))),
                      x._replace(actor=x.actor._replace(wander=math.nextafter(x.actor.wander,math.inf))),
                      x._replace(actor=x.actor._replace(sampled_activity="garden")),
                      x._replace(stamp=g.Stamp(*x.stamp)))
        for y in dry_controls:
            self.eval("capture_delta_even_if_same_stamp_or_near_float",x,"fixture_capture_changed",b=y)
            self.eval("capture_delta_even_if_same_stamp_or_near_float",y,"fixture_capture_changed",b=x)

        for who,loc,wx in product(ACTORS,("yard","cover","garden"),
                (self.dry,self.dry._replace(surface="wet"),self.dry._replace(approaching=True),None)):
            x=self.own(who,loc,(),weather=wx)
            for task,reason in (("orchard","landmark_without_mapped_worker_plot_or_route"),("farm","landmark_without_mapped_worker_plot_or_route"),
                                ("meadow","pasture_landmark_without_household_access_or_rights"),
                                ("livestock","separate_historical_livestock_caretaker_proposals_held"),
                                ("pasture","unknown_or_outside_task"),("goat_care","unknown_or_outside_task"),
                                ("plant_manipulation","unknown_or_outside_task")):
                self.eval("authority_never_promoted_by_task_role_or_weather",x,reason,task=task)

    def continuity_limits(self):
        g=self.g
        for who in ACTORS:
            x=g.GROWERS[who]
            old=self.own(who,"yard",self.path(who,"yard","garden"),minute=707,stamp=self.S)
            newstamp=self.S._replace(frame=self.S.frame+1,day=self.S.day+1)
            newer=self.own(who,"yard",self.path(who,"yard","garden"),minute=708,stamp=newstamp)
            self.eval("newer_and_held_identical_earlier_pair",newer,"outside_garden_window_or_paused")
            self.eval("newer_and_held_identical_earlier_pair",old,"fixture_capture_changed",b=newer)
            cp=old._replace()
            need(cp is not old and cp.stamp is old.stamp and cp==old,"two distinct retained wrapper objects")
            self.eval("newer_and_held_identical_earlier_pair",old,"start_own_garden_reference",x.work_goal,old.access.segment_ids,b=cp)
            r=self.own(who,"cover",self.path(who,"cover","garden"),state="idle")
            self.eval("dry_idle_is_caller_pattern_not_history",r,"resume_own_garden_reference",x.work_goal,r.access.segment_ids)
            stop=r._replace(actor=r.actor._replace(sampled_activity="shelter"))
            self.eval("dry_idle_is_caller_pattern_not_history",stop,"hold_shelter_not_released_in_fixture")
            self.eval("dry_idle_is_caller_pattern_not_history",stop,"fixture_capture_changed",b=r)
            # Unknown closure does not imply garden; wet + independently witnessed path is still cover only.
            y=self.own(who,"garden",self.path(who,"garden","cover"),closure="unknown",weather=self.dry._replace(approaching=True))
            self.eval("closure_unknown_during_weather_and_presence",y,"own_cover_reference_no_chores",x.cover_goal,y.access.segment_ids)
            self.eval("closure_unknown_during_weather_and_presence",y._replace(weather=self.dry),"hold_unknown_work_pause")
            self.eval("closure_unknown_during_weather_and_presence",y._replace(weather=self.dry._replace(surface="unknown",approaching=True)),
                      "hold_unknown_weather_or_surface")
            self.eval("closure_unknown_during_weather_and_presence",y._replace(access=y.access._replace(arrived=False)),
                      "hold_current_actor_pose_or_local_owner")

    def run(self):
        self.full_days()
        self.weather_cartesian()
        self.precise_pose()
        self.contradictory()
        self.absences_and_mutation()
        self.continuity_limits()
        need(self.world_holds==sum(self.results.values()) and self.world_holds>9000 and len(self.paths)==10,
             "test inputs, source-only output, exact own routes and both home members")
        return {"named_case_families":len(self.results),"novel_case_counts":dict(self.results),
                "exercise_total":self.world_holds,"distinct_emitted_paths":sorted(self.paths),
                "all_results_world_hold":True,"actual_effects":0,"classification_counts":dict(self.kinds)}

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--shared",type=Path,required=True)
    ax=ap.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    base=ax.shared.absolute()
    g,files,hand=load(base)
    stock=parse_stock(base,g)
    case=Tests(g,stock).run()
    print(json.dumps({
      "schema":"orom.lr118.farm-routine-independent-offline/1",
      "status":"SCOPED_SOURCE_REFERENCE_PASS__CURRENT_ACTOR_MOVEMENT_WORK_PROPERTY_LIVESTOCK_NATIVE_HOLD",
      "pins":{"author_manifest":MAN,"author_receipt":REC,"author_files":files,"stock":STOCK,"stock_tree":TREE,
              "roster_blob":ROSTER,"sc001_property_blob":PROP,"prior_goat_manifest":LIV,"prior_goat_receipt":LIV_REC,
              "prior_goat_handoff":LIV_HAND,"separately_public_connector_checked_owner_ledger":{
                  "owner":hand["owner_LR118"],"blob":hand["owner_blob"],"ack":hand["owner_ack_J2"],
                  "utf8_blob_bytes":497078,"section_utf8_sha1":"a885f58fcd49de51a4e39ad7c68ba7bc93b6698b"}},
      "evidence":stock,"tests":case,
      "boundaries":{"no_live_movement_or_work":True,"no_actual_farm_or_pasture_rights":True,
                    "no_livestock_or_goat_adoption":True,"no_role_population_inventory_field_or_plot_creation":True,
                    "no_saved_game_or_scene_or_other_lane_read_or_edited":True,
                    "two_equal_old_captures_have_no_current_freshness_authority":True,
                    "dry_idle_seated_fixture_is_not_shelter_release_transition_proof":True,
                    "conditional_route_is_graph_data_only_not_clearance_or_actuation":True,
                    "some_ordinary_stock_report_strings_fall_outside_narrow_fixture_vocabulary_remain_HOLD":True,
                    "stock_and_old_priors_unedited":True,"native_runs":0,"APK_runs":0}},
      ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False))

if __name__=="__main__":
    try:
        main()
    except (ValueError,OSError,TypeError,KeyError,IndexError,AttributeError,RuntimeError,subprocess.SubprocessError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

