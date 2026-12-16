#!/usr/bin/env python3
"""Exact-source portable cadence, priority and same-call staffed-query replay."""
import argparse
import ast
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
from itertools import product
import json
import math
import re
import subprocess
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/"game/lr113_far_activity_budget/far_activity_decision.gd"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="28580bf13c9eeb0cde495abd7f51ccd08a826682"
INBOX="1ab48711d973cef776fe35777722405a4612895a"
ROUTE_PEER_QUEUE="8aa426eb585b4726a5f6ed914715aa3a49782785ff2da3b58652bdcb3f45e976"
FILES={
    "rural_life":("cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5","db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea"),
    "rural_layout":("9365c7a890a4db64a0b497e1300f4cdf64c15c48","f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
    "rural_profiles":("8b47994b494d00da86306b1e89550546bb50d8bc","e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d"),
    "rural_anchors":("a5edddadcb965966cfd486ade0e2e18bea0a62e7","d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08"),
    "rural_residents":("f0db6ae43a335579b6c07f6d4d44a64e78c687b1","4760bed04cb7bfe7011d234ec24eb2ba0040ee641784252d6f36463713532ccb"),
    "climate":("28babaa56050cd980c0193b3f90814d1a31a1b64","6c177549d3e2004066764ea86ede50e613f72d62ec7f8024168d9dd80e46adb0"),
    "rural_delivery":("242cc3622c59d7f7ae65f09fd4eb2fc17ad49e4e","f1ada50e0d319feb1bc8a0d0c35d946c3ae40e799aef01ba3fb7091cde2f61b8"),
    "main":("19cb08a8cc8efce90be8ea46e725f059da5745bc","214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28"),
}
PARSER={
    "gdscript.lark":"0d006ffdce0eec4c47f6356c215445fd142029d694e9245614ed8803fcd9d2e5",
    "gdscript_indenter.py":"c20fdc6197d4e413ed1f3dd38641bda6059230900b395d8b973e4e33daa1ac07",
}
ENV_NAMES=("clock_seconds","hour","rain","wind","fog","records","families","sites","services","anchors","profile_by_id")
ATH_ARGS="value,records,sites,families,services,anchors,profile_by_id,hour,rain,wind,fog,clock_seconds"
PROFILES=None
SITE_META=None
ACTIVE=None
NUM=r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"

def need(ok,label):
    if not ok:
        raise ValueError(label)

def h(x):
    return sha256(x).hexdigest()

def git_hash(kind,x):
    return sha1(f"{kind} {len(x)}\0".encode()+x).hexdigest()

def read(p):
    need(p.is_file() and not p.is_symlink() and 0<p.stat().st_size<1024*1024,"input is not bounded regular file")
    return p.read_bytes()

def git(db,*a):
    env={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
         "GIT_ALLOW_PROTOCOL":"","GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    r=subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(db),*a],
                     env=env,check=True,capture_output=True,timeout=10).stdout
    need(len(r)<1024*1024,"unexpected source result")
    return r

def func(s,name):
    m=re.search(r"(?ms)^(?:static )?func "+name+r"\((.*?)\) -> \w+:(.*?)(?=^(?:static )?func |\Z)",s)
    need(m is not None,"function missing "+name)
    body=m[2].rstrip()
    return body.lstrip("\n")+"\n" if body.startswith("\n") else "\t"+body+"\n"

def says(s,*tokens):
    at=0
    for t in tokens:
        found=s.find(t,at)
        if found<0:
            return False
        at=found+len(t)
    return True

def exact_source(db,candidate,prior,parserdir,mark):
    old=read(prior/"freeze-manifest.json")
    mark("prior far-route author freeze held exactly",h(old)==ROUTE_PEER_QUEUE)
    prior_meta=json.loads(old)
    for key,r in prior_meta["files"].items():
        b=read(prior/key)
        mark("earlier separate far-route source unchanged "+key,(len(b),h(b))==(r["bytes"],r["sha256"]))
    raw=git(db,"cat-file","commit",BASE);tr=git(db,"cat-file","tree",TREE)
    mark("exact public90 baseline commit and tree",git_hash("commit",raw)==BASE and git_hash("tree",tr)==TREE
         and raw.startswith(("tree "+TREE+"\n").encode()))
    s={}
    for logical,(oid,sha) in FILES.items():
        p="game/"+logical+".gd"
        data=git(db,"cat-file","blob",BASE+":"+p)
        mark("exact public raw "+logical,git_hash("blob",data)==oid and h(data)==sha
             and git(db,"rev-parse",BASE+":"+p).decode().strip()==oid)
        s[logical]=data.decode()
    rl=s["rural_life"];after=func(candidate,"choose_activity");old_choice=func(rl,"choose_activity")
    base_rules=["conversa","flee","yield","night_rest","shelter","meal","shop","meal","home_rest","home_rest",
                "work","family_time","garden","shop","tea","home_rest","phone","walk"]
    outcomes=lambda n:re.findall(r'return "([^"]+)"',n)
    mark("all 18 return sites and ordered priority preserved",
         outcomes(old_choice)==outcomes(after) and len(outcomes(after))==18 and outcomes(after)[1:]==base_rules[1:])
    reduced=after.replace("_night(value,profile_by_id,hour)","_night(value)").replace(
        "_shelter(rain,wind,fog)","_shelter()").replace("scheduled_open(value.site,sites,hour)","scheduled_open(value.site)")
    stock_bakery='if sites[value.site].service=="bakery" and service_status(value.site).open and int(services[value.site].stock)>0:return "shop"'
    stock_pantry='if sites[value.site].service=="bakery" and int(families[value.family].pantry)<3 and service_status(value.site).open and int(services[value.site].stock)>0:return "shop"'
    reduced=re.sub(r"\n\t# A checked true result returns immediately,.*?\n\tvar rejected_bakery := false\n", "\n", reduced,flags=re.S)
    reduced=reduced.replace('\t\tif sites[value.site].service=="bakery":\n'
                            '\t\t\tif _bakery_may_shop(value.site,hour,records,services,anchors):return "shop"\n'
                            '\t\t\trejected_bakery=true','\t\t'+stock_bakery)
    reduced=re.sub(r'\tif not rejected_bakery and sites\[value.site\].service=="bakery".*?return "shop"',
                   "\t"+stock_pantry,reduced,flags=re.S)
    compact=lambda x:[l for l in x.splitlines() if l.strip()]
    mark("identical non-shop priority predicates after explicit contextual argument lowering",compact(reduced)==compact(old_choice))
    for fn in ("_night","_shelter","scheduled_open"):
        mark("byte-exact weather/night/schedule predicate "+fn,func(candidate,fn)==func(rl,fn))
    stock_status=func(rl,"service_status")
    narrowed=func(candidate,"_bakery_may_shop")
    staff_start='\tfor value: Dictionary in records.values():'
    head=lambda text:text[text.index(staff_start):].split("\n\t\t\t",1)[0]
    mark("same literal staff site/job/arrived/mapped-position tests",head(stock_status)==head(narrowed))
    mark("guard is exact bakery half-open hours and strictly positive stock",
         'not (hour>=6.5 and hour<16.5) or int(services[id].stock)<=0' in narrowed and
         re.search(r'\bif sites\[value.site\]\.service=="bakery":',after) is not None and
         'not rejected_bakery and sites[value.site].service=="bakery"' in after)
    peers=git(db,"grep","-n","-F","choose_activity(",BASE,"--","game/rural_life.gd","game/rural_residents.gd").decode().splitlines()
    mark("stock both callers known, candidate is scoped to distant only",len(peers)==3 and
         "var wanted:=choose_activity(value)" in func(rl,"_advance_far") and
         "return manager.choose_activity(manager.live_record(resident),self)" in func(s["rural_residents"],"select_activity"))
    mark("0.5s step/four cap, climate and save gate retained and disconnected",
         "const STEP:=0.5" in rl and says(func(rl,"_process"),"if _replica:return","_step_accumulator+=delta",
             "while _step_accumulator>=STEP and count<4:","_sync_near()","_simulate_step(STEP)","if _save_clock>=40.0:",
             "if save_enabled:save_memory()") and "if not near:_advance_far(value,delta)" in func(rl,"_simulate_step"))
    mark("exact trip early return, due clock and retained route priorities are untouched",
         says(func(rl,"_advance_far"),'value.get("trip_active",false)','if clock_seconds>=float(value.next_decision):',
              'clock_seconds+2.0+float(int(profile_by_id[value.id].model)%3)*.12','var wanted:=choose_activity(value)',
              'var continuing: bool=not value.route.is_empty()', 'if not continuing and', 'choose_goal(value,wanted)',
              'Anchors.route('))
    mark("weather source original, no local weather change or cross-frame cache",
         all(x in func(rl,"apply_conditions") for x in ('float(value.get("rain",rain))','float(value.get("wind",wind))',
             'float(value.get("fog",fog))','simulation.apply_conditions(value)')) and
         not re.search(r"(?m)^(?:var|@onready|signal|func _process)\b",candidate))
    positive_code="\n".join(l.split("#",1)[0] for l in candidate.splitlines())
    mark("proposed helper no state writes/callbacks/route/floor/UI/autonomy hooks",
         not re.search(r"\b(load|instantiate|add_child|_process|rpc|FileAccess|Time|Engine|set_process|emit_signal|move_and_slide)\b|\.call\(",positive_code) and
         not re.search(r"\b(?:value|records|services|families|anchors|sites)\[[^\]]+\]\s*=(?!=)|value\.\w+\s*=(?!=)",positive_code))
    for key,d in PARSER.items():
        mark("exact external standalone grammar bytes "+key,h(read(parserdir/"gdtoolkit/parser"/key))==d)
    sys.path.insert(1,str(parserdir))
    from lark import Lark
    from gdtoolkit.parser.gdscript_indenter import GDScriptIndenter
    p=Lark.open(str(parserdir/"gdtoolkit/parser/gdscript.lark"),parser="lalr",start="start",
                postlex=GDScriptIndenter(),maybe_placeholders=False,cache=False,regex=True)
    mark("standalone syntax parse only (no Godot type checking)",p.parse(candidate+"\n").data=="start")
    return s,peers

def tick(name,n=1):
    if ACTIVE is not None:
        ACTIVE[name]+=n

class A(list):
    def __init__(self,seq=(),kind=""):
        super().__init__(seq);self.kind=kind
    def is_empty(self):
        if self.kind=="route":
            tick("route_empty_reads")
        return not self
    def __iter__(self):
        for row in super().__iter__():
            if self.kind=="staff_scan":
                tick("record_visits")
            yield row
class D(dict):
    def __init__(self,*a,kind="",**kw):
        super().__init__(*a,**kw);self.kind=kind
    def __getattr__(self,key):
        if key.startswith("__"):
            raise AttributeError(key)
        return self[key]
    def __setattr__(self,key,value):
        if key=="kind" or key.startswith("__"):
            object.__setattr__(self,key,value)
        else:
            self[key]=value
    def values(self):
        if self.kind=="records":
            tick("record_array_materializations")
            tick("record_refs_materialized",len(self))
            return A(super().values(),kind="staff_scan")
        return super().values()
    def has(self,key):
        return key in self
class Gstr(str):
    def is_empty(self):
        return not self
class V:
    def __init__(self,x,y,z):
        self.x,self.y,self.z=x,y,z
    def __add__(self,other):
        return V(self.x+other.x,self.y+other.y,self.z+other.z)
    def __mul__(self,val):
        return V(val*self.x,val*self.y,val*self.z)
    def distance_to(self,other):
        tick("staff_position_distance_checks")
        return math.dist((self.x,self.y,self.z),(other.x,other.y,other.z))
    def __eq__(self,other):
        return isinstance(other,V) and (self.x,self.y,self.z)==(other.x,other.y,other.z)
V.UP=V(0,1,0)
class FixedRange(V):
    def __init__(self,dist):
        super().__init__(0,0,0);self.fixed=dist
    def distance_to(self,point):
        tick("staff_position_distance_checks")
        return self.fixed
class Box:
    def __init__(self,inside):
        self.inside=inside
    def has_point(self,_):
        tick("home_bounds_checks")
        return self.inside

class Literals(ast.NodeTransformer):
    def visit_List(self,n):
        if not isinstance(n.ctx,ast.Load):
            return n
        self.generic_visit(n)
        return ast.copy_location(ast.Call(ast.Name("A",ast.Load()),[n],[]),n)
    def visit_Dict(self,n):
        self.generic_visit(n)
        return ast.copy_location(ast.Call(ast.Name("D",ast.Load()),[n],[]),n)

def compile_fragment(body,args,context=(),extras=None):
    b=re.sub(r"\\\n\s*"," ",body)
    b=re.sub(r"(?m)^(\t+)var (\w+)\s*:\s*[\w\[\]]+\s*=\s*",r"\1\2 = ",b)
    b=re.sub(r"(?m)^(\t+)var (\w+)\s*:=\s*",r"\1\2 = ",b)
    b=re.sub(r"(?m)^(\t+)for (\w+): \w+ in ",r"\1for \2 in ",b)
    b=b.replace(" as AABB","")
    b=re.sub(r"\b(false|true|null)\b",lambda q:{"false":"False","true":"True","null":"None"}[q[1]],b)
    if context:
        b=re.sub(r"(?<![\w.])("+"|".join(sorted(context,key=len,reverse=True))+r")\b",r"ctx.\1",b)
    root=ast.parse("def run("+args+"):\n"+b)
    root=Literals().visit(root);ast.fix_missing_locations(root)
    allowed={"float","bool","str","int","clampf","maxf","D","A","_night","_shelter","scheduled_open","_bakery_may_shop"}
    attrs=set(context)|{"get","is_empty","has","values","distance_to","append","has_point"}
    for n in ast.walk(root):
        need(not isinstance(n,(ast.Import,ast.ImportFrom,ast.Global,ast.Nonlocal,ast.Try,ast.With,ast.While)),
             "unexpected projection control flow")
        if isinstance(n,ast.Call):
            v=n.func
            need((isinstance(v,ast.Name) and v.id in allowed) or (isinstance(v,ast.Attribute) and v.attr in attrs),
                 "unexpected projection call "+ast.dump(v))
        if isinstance(n,ast.Attribute):
            need(not n.attr.startswith("__"),"reflective test input")
    env={"__builtins__":{"float":float,"bool":bool,"str":Gstr,"int":int},
         "D":D,"A":A,"Vector3":V,"maxf":max,"clampf":lambda x,lo,hi:max(lo,min(x,hi))}
    env.update(extras or {})
    exec(compile(root,"<exact bounded distant activity fragment>","exec"),env)
    return env["run"]

def timed(fn):
    global ACTIVE
    old=ACTIVE;ACTIVE=Counter()
    try:
        result=fn()
        return result,dict(sorted(ACTIVE.items()))
    finally:
        ACTIVE=old

def engines(stock,candidate):
    callbacks=("_night","_shelter","scheduled_open","service_status")
    cscope=ENV_NAMES+callbacks
    old_pure={key:compile_fragment(func(stock,key),args,cscope) for key,args in (
        ("_night","ctx,value"),("_shelter","ctx"),("scheduled_open","ctx,id"),("service_status","ctx,id"))}
    old=compile_fragment(func(stock,"choose_activity"),"ctx,value",cscope)
    new_pure={key:compile_fragment(func(candidate,key),args) for key,args in (
        ("_night","value,profile_by_id,hour"),("_shelter","rain,wind,fog"),("scheduled_open","id,sites,hour"),
        ("_bakery_may_shop","id,hour,records,services,anchors"))}
    def counted(key,e,fc,args):
        tick(e+"_"+key)
        return fc(*args)
    wrapped={k:lambda *args,key=k:counted(key,"candidate",new_pure[key],args) for k in new_pure}
    new=compile_fragment(func(candidate,"choose_activity"),ATH_ARGS,extras=wrapped)
    def old_choose(v,env):
        ctx=D(env)
        for key in old_pure:
            ctx[key]=lambda *args,k=key:counted(k,"stock",old_pure[k],(ctx,*args))
        return old(ctx,v)
    def new_choose(v,env):
        return new(v,*[env[k] for k in ATH_ARGS.split(",")[1:]])
    prefix=func(stock,"_advance_far").split("\t\t\tvar goal:=choose_goal",1)[0]
    need(prefix.endswith("\n"),"exact pre-route prefix end")
    prefix+=('\t\t\treturn {"requested_new_goal":true,"wanted":wanted}\n'
             '\t\treturn {"requested_new_goal":false,"wanted":wanted}\n'
             '\treturn {"requested_new_goal":false,"wanted":null}\n')
    progress=compile_fragment(prefix,"ctx,value,delta",ENV_NAMES+("choose_activity",))
    return old_choose,new_choose,progress

def parse_model_sources(s,mark):
    people=re.findall(r'\{"id":"([^"]+)","name":"[^"]+","site":"([^"]+)","home":"([^"]+)","family":"([^"]+)".*?"model":(\d+).*?"job":"([^"]+)"',s["rural_profiles"])
    p={k:D(id=k,site=site,home=home,family=family,model=int(model),job=job)
       for k,site,home,family,model,job in people}
    mark("exact 12 actors / 2 country sites / job and household identity",len(p)==12 and Counter(v.site for v in p.values())=={"bogiston":6,"chashmasor":6})
    layout=re.search(r"(?ms)^const VILLAGES := \[(.*?)^\]",s["rural_layout"])[1]
    metas={}
    pattern=r'\{"id":"([^"]+)","name":"[^"]+","center":Vector2\(([^()]+)\),"level":('+NUM+r'),"region":Rect2i\(([^()]+)\),\s*"homes":\[(.*?)\],\s*"community":Vector2\(([^()]+)\),"service":"([^"]+)","service_name":"([^"]+)"'
    for k,c,level,region,homes,community,service,name in re.findall(pattern,layout,re.S):
        floats=lambda q:tuple(map(float,q.split(",")))
        metas[k]=D(center=floats(c),level=float(level),region=floats(region),
                   community=floats(community),service=service,service_name=name,
                   homes={home:floats(q) for home,q in re.findall(r'\{"id":"([^"]+)","name":"[^"]+","center":Vector2\(([^()]+)\)',homes)})
    mark("exact source bakery vs workshop classification",{k:v.service for k,v in metas.items()}=={
        "bogiston":"bakery","chashmasor":"workshop"})
    a=s["rural_anchors"]
    coords={}
    for name in ("staff","assistant"):
        m=re.search(r'\["'+name+r'",Vector3\(([^()]+)\)\]',a)
        need(m is not None,"exact staff anchor")
        coords[name]=tuple(map(float,m[1].split(",")))
    mark("actual staffing anchors rooted in stock horizontal layout",coords=={"staff":(-4.,.02,4.55),"assistant":(-2.4,.02,2.8)}
         and "Basis(Vector3.UP,-PI/2 if center.x<site.center.x else PI/2)" in a)
    return p,metas,coords

def plaza(site,loc):
    x,z=site.community;a,b,c=loc
    sign=-1 if x<site.center[0] else 1
    return V(x+sign*c,site.level+b,z-sign*a)

def fixture(profiles,metas,coords,site="bogiston",actor=None,hour=11.93,staff="none",stock=5,pantry=3):
    chosen=actor or ("bog_zebo" if site=="bogiston" else "cha_sitora")
    meta=profiles[chosen]
    need(meta.site==site,"fixture actor/site mismatch")
    family=D({r.family:D(pantry=pantry) if r.family==meta.family else D(pantry=6) for r in profiles.values()})
    services=D({k:D(stock=stock if k==site else 7,capacity=24) for k in metas})
    anchors=D({k:D(goals=D({k+"_"+role:D(at=plaza(doc,xyz)) for role,xyz in coords.items()}),
                     homes=D({key:D(indoor_bounds=Box(False)) for key in doc.homes})) for k,doc in metas.items()})
    records=D(kind="records")
    for k,r in profiles.items():
        records[k]=D(id=k,site=r.site,job=r.job,home=r.home,family=r.family,activity="walk",goal="",
                     arrived=False,position=V(1,1,1))
    test_staff=[r for r in profiles.values() if r.site==site and r.job in ("baker","shopkeeper","mechanic","tea_host")]
    if staff!="none":
        choose=[test_staff[1]] if staff=="second" else test_staff if staff=="both" else [test_staff[0]]
        for q in choose:
            worker=records[q.id]
            target=site+("_staff" if q.job in ("baker","mechanic") else "_assistant")
            worker.update(activity="shelter" if staff=="rest" else "work",
                          goal=target+"_wrong" if staff=="wrong_goal" else target,
                          arrived=staff!="not_arrived",position=anchors[site].goals[target].at)
            if staff=="equal":
                worker.position=FixedRange(.65)
            if staff=="above":
                worker.position=FixedRange(math.nextafter(.65,math.inf))
            if staff=="below":
                worker.position=FixedRange(math.nextafter(.65,-math.inf))
            if staff=="far":
                worker.position=worker.position+V(.81,.05,-.1)
            if staff=="vertical":
                worker.position=worker.position+V(0,.66,0)
    v=D(id=chosen,site=site,job=meta.job,family=meta.family,home=meta.home,alarm=.2,route=A(kind="route"),
        hunger=.36,fatigue=.2,social=.15,wander=.5,home_need=.3,activity="walk",seated=False,arrived=False,
        position=V(1,1,1),goal="",plan_until=250.,next_decision=200.,trip_active=False)
    env=D(clock_seconds=201.,hour=hour,rain=.01,wind=.28,fog=.12,records=records,families=family,
          sites=D(metas),services=services,anchors=anchors,profile_by_id=D(profiles))
    return v,env

def serial(value):
    if isinstance(value,V):
        f=[value.x,value.y,value.z]
        if isinstance(value,FixedRange):
            f.append(value.fixed)
        return f
    if isinstance(value,Box):
        return {"inside_fixture":value.inside}
    raise TypeError(type(value))

def fixed_workloads(old,new,prof,sites,coords,mark):
    patterns=[
      ("closed_double_probe","bogiston",17.91,"both",9,0,{"hunger":.61},"walk"),
      ("open_empty_stock_double_probe","bogiston",11.95,"both",0,0,{"hunger":.61},"walk"),
      ("open_unstaffed_double_probe","bogiston",11.95,"none",9,0,{"hunger":.61},"walk"),
      ("open_threshold_equal_double_probe","bogiston",11.95,"equal",9,0,{"hunger":.61},"walk"),
      ("open_threshold_above","bogiston",11.95,"above",9,0,{"hunger":.61},"walk"),
      ("open_threshold_just_below","bogiston",11.95,"below",9,0,{"hunger":.61},"shop"),
      ("open_staff_wrong_goal","bogiston",11.95,"wrong_goal",9,0,{"hunger":.61},"walk"),
      ("open_staff_not_arrived","bogiston",11.95,"not_arrived",9,0,{"hunger":.61},"walk"),
      ("open_staff_y_outside_exact_sphere","bogiston",11.95,"vertical",9,0,{"hunger":.61},"walk"),
      ("open_first_staff_single_probe","bogiston",11.95,"both",9,0,{"hunger":.61},"shop"),
      ("open_second_staff_single_probe","bogiston",11.95,"second",9,0,{"hunger":.61},"shop"),
      ("later_pantry_only_probe","bogiston",11.95,"both",9,1,{},"shop"),
      ("meal_prior_to_shop","bogiston",11.95,"both",9,2,{"hunger":.61},"meal"),
      ("weather_prior_to_shop","bogiston",11.95,"both",9,0,{"hunger":.61,"fog":.65},"shelter"),
      ("exact_rain_threshold","bogiston",11.95,"both",9,0,{"hunger":.61,"rain":.08},"shop"),
      ("still_holding_rest_before_late_shop","bogiston",11.95,"both",9,1,{"activity":"home_rest","fatigue":.39},"home_rest"),
      ("high_alarm_prior_to_shop","bogiston",11.95,"both",9,0,{"hunger":.8,"alarm":.62},"flee"),
      ("not_a_bakery","chashmasor",11.95,"both",9,0,{"hunger":.61},"walk"),
    ]
    r={}
    for name,site,hour,staff,stock,pantry,edits,expect in patterns:
        v,e=fixture(prof,sites,coords,site=site,hour=hour,staff=staff,stock=stock,pantry=pantry)
        for k,x in edits.items():
            (e if k in ("rain","wind","fog") else v)[k]=x
        stable=json.dumps([v,e],default=serial,sort_keys=True,ensure_ascii=False)
        a,m=timed(lambda:old(v,e)); b,n=timed(lambda:new(v,e))
        mark("fixed stock decision label: "+name,a==b==expect and json.dumps([v,e],default=serial,sort_keys=True,ensure_ascii=False)==stable)
        r[name]={"decision":a,"stock":m,"candidate":n,"inputs":{"site":site,"hour":hour,"staff_state":staff,
                              "stock":stock,"pantry":pantry,"priority_overrides":edits}}
    for name in ("closed_double_probe","open_empty_stock_double_probe","open_unstaffed_double_probe","open_threshold_equal_double_probe"):
        before=r[name]["stock"]; after=r[name]["candidate"]
        visits=0 if name in ("closed_double_probe","open_empty_stock_double_probe") else 12
        mark("removes only same-call scanning of "+name,
             before.get("record_visits")==24 and after.get("record_visits",0)==visits
             and before.get("stock_service_status")==2 and after.get("candidate__bakery_may_shop")==1)
    mark("with correct first staff candidate stops scan while old status collects both",
         r["open_first_staff_single_probe"]["stock"]["record_visits"]==12 and
         r["open_first_staff_single_probe"]["candidate"]["record_visits"]==1 and
         r["open_first_staff_single_probe"]["stock"]["staff_position_distance_checks"]==2 and
         r["open_first_staff_single_probe"]["candidate"]["staff_position_distance_checks"]==1)
    mark("held weather still checks shelter not a service in either path",
         r["weather_prior_to_shop"]["stock"]["stock__shelter"]==r["weather_prior_to_shop"]["candidate"]["candidate__shelter"]==1 and
         "record_visits" not in r["weather_prior_to_shop"]["stock"] and "record_visits" not in r["weather_prior_to_shop"]["candidate"])
    totals={}
    for repeat in (1,12,60,120):
        stock=Counter();cand=Counter()
        for name in r:
            for _ in range(repeat):
                stock.update(r[name]["stock"]);cand.update(r[name]["candidate"])
        totals[str(repeat)]={"fixture_cases":len(r)*repeat,"stock":dict(sorted(stock.items())),"candidate":dict(sorted(cand.items()))}
    return {"fixed_cases":r,"repeated_workload_only_not_frequency_prediction":totals}

def grid(old,new,prof,sites,coords,mark):
    edges=[0.,5.6,5.75,5.9,6.5,6.6,8.1,9.0,11.8,12.1,13.4,14.,16.,16.5,17.5,18.3,19.6,21.,21.12,21.24,24.]
    hours=sorted({max(0.,min(math.nextafter(x,d),24.)) for x,d in product(edges,(-math.inf,math.inf))}|set(edges)|
                 {11.95,13.9,16.9,17.91,20.9})
    quiet=(.01,.28,.12)
    moods=[quiet,(.08,.28,.12),(math.nextafter(.08,math.inf),.28,.12),
           (.01,.73,.12),(.01,math.nextafter(.73,math.inf),.12),
           (.01,.28,.55),(.01,.28,math.nextafter(.55,math.inf)),(.25,.85,.7)]
    samples=(
      ("walk",{}),("social",{"social":.51}),("phone",{"wander":.20}),("fatigue",{"fatigue":.59}),
      ("rest_continue",{"activity":"home_rest","fatigue":.39}),("meal_continue",{"activity":"meal","seated":True,"fatigue":.39}),
      ("fatigue_urgent",{"fatigue":.80}),("food",{"food_carried":1}),("hunger",{"hunger":.61}),
      ("conversation",{"conversation_until":202}),("flee",{"alarm":.64}),
      ("yield",{"sees_player":True,"player_distance":.45,"personal_space":1.4}),
      ("walking_conflict",{"sees_player":True,"player_distance":.45,"personal_space":1.4,"route":A([V(0,0,0)],kind="route")}),
    )
    roles=[("bogiston","bog_zebo"),("bogiston","bog_rustam"),("bogiston","bog_mavluda"),("bogiston","bog_said"),
           ("chashmasor","cha_sitora"),("chashmasor","cha_somon"),("chashmasor","cha_nigina")]
    schedule=Counter();before=Counter();after=Counter();trace=sha256();n=0
    for (site,actor),hour,weather,((_,edit),state) in product(roles,hours,moods,product(samples,
                        [("none",4,0),("both",4,0),("second",1,2),("both",0,0),("rest",4,7)])):
        staff,stock,pantry=state
        v,e=fixture(prof,sites,coords,site=site,actor=actor,hour=hour,staff=staff,stock=stock,pantry=pantry)
        e.update(rain=weather[0],wind=weather[1],fog=weather[2]);v.update(edit)
        x,mc=timed(lambda:old(v,e));y,md=timed(lambda:new(v,e))
        need(x==y,"distant activity changed "+str((site,actor,hour,weather,staff,stock,pantry,edit,x,y)))
        schedule[x]+=1;before.update(mc);after.update(md);n+=1
        trace.update((actor+"|"+str(hour)+"|"+x+"\n").encode())
    mark("deterministic hours/weather grid hits every exact activity label",
         n>20_000 and set(schedule)=={"conversation","flee","yield","night_rest","shelter","meal","shop",
                                      "home_rest","work","family_time","garden","tea","phone","walk"})
    mark("grid leaves weather checks unchanged and never invents staffed scans",
         before["stock__shelter"]==after["candidate__shelter"] and before["record_visits"]>after["record_visits"])
    return {"cases":n,"activity_counts":dict(sorted(schedule.items())),
            "stock_operations":dict(sorted(before.items())),"candidate_operations":dict(sorted(after.items())),
            "same_order_trace_sha256":trace.hexdigest()}

def freshness(old,new,prof,sites,coords,mark):
    v,e=fixture(prof,sites,coords,hour=11.95,stock=2,pantry=0,staff="both")
    v["hunger"]=.7
    records=e.records
    actual=[]
    def event(name,change,expect):
        change()
        x,y=old(v,e),new(v,e)
        need(x==y==expect,"new authoritative input not seen within next independent invocation "+name)
        actual.append([name,x])
    event("initial current worker",lambda:None,"shop")
    event("same simulated timestamp stock depleted",lambda:e.services.bogiston.update(stock=0),"walk")
    event("same timestamp stock replenished",lambda:e.services.bogiston.update(stock=2),"shop")
    event("first worker removed from active service, later worker remains",lambda:records.bog_rustam.update(arrived=False),"shop")
    event("also remove second current worker",lambda:records.bog_mavluda.update(arrived=False),"walk")
    event("now make second current worker arrive",lambda:records.bog_mavluda.update(arrived=True),"shop")
    event("same timestamp doors close per fixed hour",lambda:e.update(hour=16.5),"walk")
    event("same timestamp next incoming weather now shelters",lambda:e.update(fog=.60),"shelter")
    event("weather clears and hour open",lambda:e.update(fog=.2,hour=11.95),"shop")
    event("authoritative household pantry becomes full enough",lambda:e.families[v.family].update(pantry=1),"meal")
    event("per-call stale availability never adopted",lambda:e.families[v.family].update(pantry=0),"shop")
    mark("independent call reads current stock, staff, hour, weather and pantry even at the same clock",len(actual)==11)
    return actual

def cadence(old,new,run,prof,sites,coords,mark):
    controls=0
    trace=sha256()
    for actor,scheduled,at_home,seated,trip,route_live in product(
        ("bog_zebo","bog_rustam","bog_said","cha_sitora","cha_somon","cha_nigina"),
        ("absolute_not_due","due_equal","due_after"),(False,True),(False,True),(False,True),(False,True)):
        v,e=fixture(prof,sites,coords,site=prof[actor].site,actor=actor,staff="both",pantry=0,hour=11.95)
        v.update(trip_active=trip,activity="home_rest" if seated else "walk",seated=seated,
                 arrived=seated,hunger=.61,goal="prior_waypoint" if route_live else "",
                 next_decision={"absolute_not_due":e.clock_seconds+math.ulp(e.clock_seconds),
                                "due_equal":e.clock_seconds,"due_after":e.clock_seconds-.001}[scheduled],
                 route=A([V(2,1,1)],kind="route") if route_live else A(kind="route"))
        e.anchors[v.site].homes[v.home]["indoor_bounds"]=Box(at_home)
        a,b=deepcopy(v),deepcopy(v)
        def execute(q,method):
            local=D(e)
            local["choose_activity"]=lambda current:method(current,e)
            return run(local,q,.5)
        old_result,cx=timed(lambda:execute(a,old))
        new_result,cy=timed(lambda:execute(b,new))
        need(old_result==new_result and a==b,"stock cadence or resulting prefix changed")
        if trip:
            need(old_result is None and a==v and not cx and not cy,"trip early-return cadence changed")
        elif scheduled=="absolute_not_due":
            need(old_result["wanted"] is None and a["next_decision"]==v["next_decision"] and
                 not cx.get("stock__night") and not cy.get("candidate__night"),"not-due decision became due")
        else:
            need(old_result["wanted"] is not None and a["next_decision"]==
                 e.clock_seconds+2.0+float(prof[actor].model%3)*.12,"decision time changed")
            if route_live:
                need(not old_result["requested_new_goal"] and a.route==v.route,"retained route changed before goal")
        trace.update((json.dumps([old_result,a["next_decision"],a["fatigue"],a["wander"],a["home_need"],a["alarm"]],
                                 sort_keys=True,separators=(",",":"))+"\n").encode())
        controls+=1
    mark("stock prefix cadence preserves trip refusal, due/retained route/plan comparisons, state needs step",controls==288)
    return {"cases":controls,"exact_prefix_only_then_goal_boundary":True,"input_step":.5,"same_prefix_trace_sha256":trace.hexdigest()}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for x in ("stock-git","parser-dir","prior-route"):
        p.add_argument("--"+x,type=Path,required=True)
    opts=p.parse_args()
    checks=[]
    def mark(label,ok):
        need(ok,label)
        checks.append(label)
    b=read(SRC);candidate=b.decode()
    source,screen=exact_source(opts.stock_git,candidate,opts.prior_route,opts.parser_dir,mark)
    prof,sites,coords=parse_model_sources(source,mark)
    old,new,step=engines(source["rural_life"],candidate)
    summary=fixed_workloads(old,new,prof,sites,coords,mark)
    g=grid(old,new,prof,sites,coords,mark)
    hist=freshness(old,new,prof,sites,coords,mark)
    prefix=cadence(old,new,step,prof,sites,coords,mark)
    mark("earlier route manifest still exact after this disjoint evaluation",
         h(read(opts.prior_route/"freeze-manifest.json"))==ROUTE_PEER_QUEUE)
    print(json.dumps({"schema":"orom.lr113-D.far-decision-weather-cadence-source-only/1",
      "classification":"PORTABLE_PURE_DISTANT_DECISION_REDUCTION__NATIVE_AND_INTEGRATION_HOLD",
      "owner_LR122":OWNER,"owner_inbox_blob":INBOX,"stock":BASE,"stock_tree":TREE,"stock_evidence_pins":FILES,
      "distinct_prior_route_candidate_unchanged_sha256":ROUTE_PEER_QUEUE,"candidate_sha256":h(b),
      "exact_stock_shared_function_occurrences":screen,"named_checks":len(checks),"checks":checks,
      "dynamic_grid":g,"fixed_workloads":summary,"same_clock_freshness_witness":hist,"cadence_prefix":prefix,
      "source_rural_actors":len(prof),"source_site_count":len(sites),"simulation_catchup_cap":4,
      "intended_model_scope":"one pure far activity inference call at existing cadence; staffing and stock use live inputs of the current call only",
      "no_persistent_memo_or_cross_actor_batches":True,
      "no_action_priority_or_weather_meaning_changed":True,"near_route_or_visibility_or_arrival_or_role_or_save_changed":False,
      "native_device_or_Godot_session_executed":False,"performance_timing_or_fps_measured":False,
      "world_or_private_save_touched":False,"engine_typecheck_passed":False,"external_changes_made":False,
      "duplicate_route_author_edit":False,"graft_installed":False,"purchased_compute_or_credentials_used":False},
      sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))
if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,KeyError,OSError,RuntimeError,SyntaxError,AttributeError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2)
