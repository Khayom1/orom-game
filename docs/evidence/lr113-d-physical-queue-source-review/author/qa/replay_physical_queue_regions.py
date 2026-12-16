#!/usr/bin/env python3
"""Exact-source inert WorldStream demand/queue workload replay. No engine or project."""
import argparse
import ast
from collections import Counter
from copy import deepcopy
from functools import cmp_to_key
from hashlib import sha1,sha256
from itertools import product
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys
from types import SimpleNamespace as NS

ROOT=Path(__file__).resolve().parents[1]
CANDIDATE=ROOT/"game/lr113_stream_queue_budget/physical_queue_region.gd"
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
LR122="28580bf13c9eeb0cde495abd7f51ccd08a826682"
INBOX="1ab48711d973cef776fe35777722405a4612895a"
PREVIOUS={"route":"8aa426eb585b4726a5f6ed914715aa3a49782785ff2da3b58652bdcb3f45e976",
          "weather":"138eb6f2746645ccc350132ca82cc2f6771cdc31ab87acbebed192c3e67f5c7d"}
STOCK={
    "world_stream":("0ec8e897c6fb3c7a369306ac3473b4e7e3e6530c","2a56e325dcd5108c51394f37bce8a72851a43f61dcdec29d5cfdc6d98c9b1351"),
    "rural_layout":("9365c7a890a4db64a0b497e1300f4cdf64c15c48","f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
    "main":("19cb08a8cc8efce90be8ea46e725f059da5745bc","214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28"),
    "rural_world":("6dc6f21990b3c9e2a0fe49745487c31dc82390ba","658e9e269c67af5609816e1ea7d176612109f9740927d8b5dd035edf35d9b746"),
}
PARSER={"gdscript.lark":"0d006ffdce0eec4c47f6356c215445fd142029d694e9245614ed8803fcd9d2e5",
        "gdscript_indenter.py":"c20fdc6197d4e413ed1f3dd38641bda6059230900b395d8b973e4e33daa1ac07"}
LIMITS={"CELL_SIZE":64.0,"PHYSICS_RADIUS":80.0,"MIDDLE_RADIUS":192.0,"VIEW_RADIUS":384.0,
        "RETAIN_MARGIN":16.0,"UNLOAD_DELAY_MS":1800,"RECONCILE_MS":220,"MAX_OBSERVERS":8,"MAX_PINS":4,
        "MAX_CELLS":384,"MAX_PHYSICS_CELLS":240,"MAIN_BUDGET_US":2000}
MEMBERS=("_job","_queue","_desired","_final","_cells","_unload_queue","_pins","_observers","_backdrop",
         "_backdrop_last_seen","_last_reconcile","Time","_metrics","_request_region","_cover","_remove_backdrop",
         "_cell_rect","_distance")
NUM=r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"
ACTIVE=None
REAL_BITS=64

def need(ok,label):
    if not ok:
        raise ValueError(label)

def digest(b):
    return sha256(b).hexdigest()

def oid(k,b):
    return sha1(f"{k} {len(b)}\0".encode()+b).hexdigest()

def read(p):
    need(p.is_file() and not p.is_symlink() and 0<p.stat().st_size<1024*1024,"inexact local source")
    return p.read_bytes()

def git(db,*a):
    env={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
         "GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    r=subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(db),*a],
                     env=env,check=True,capture_output=True,timeout=10).stdout
    need(len(r)<1024*1024,"unexpected Git source amount")
    return r

def in_order(s,*fragments):
    offset=0
    for item in fragments:
        pos=s.find(item,offset)
        if pos<0:
            return False
        offset=pos+len(item)
    return True

def fn(s,name,indent=""):
    q=re.search(r"(?ms)^"+indent+r"(?:static )?func "+re.escape(name)+r"\(.*?\) -> [\w\[\]]+:(.*?)(?=^"+indent+r"(?:static )?func |^class |\Z)",s)
    need(q is not None,"missing source structure "+name)
    b=q[1].strip("\n").rstrip()
    if indent:
        b="\n".join(l[len(indent):] if l.startswith(indent) else l for l in b.splitlines())
    return b+"\n"

def facts(a, candidate,mark):
    for k,value,p in (("route",PREVIOUS["route"],a.prior_route),("weather",PREVIOUS["weather"],a.prior_weather)):
        m=read(p/"freeze-manifest.json")
        mark("untouched earlier peer-scope author manifest "+k,digest(m)==value)
        for name,x in json.loads(m)["files"].items():
            raw=read(p/name)
            mark("untouched "+k+" author bytes "+name,(len(raw),digest(raw))==(x["bytes"],x["sha256"]))
    commit=git(a.stock_git,"cat-file","commit",BASE);tree=git(a.stock_git,"cat-file","tree",TREE)
    mark("exact public #90 Git tree and commit",oid("commit",commit)==BASE and oid("tree",tree)==TREE and
         commit.startswith(("tree "+TREE+"\n").encode()))
    sources={}
    for k,(expect_id,expect_hash) in STOCK.items():
        path="game/"+k+".gd";raw=git(a.stock_git,"cat-file","blob",BASE+":"+path)
        mark("pinned stock raw "+path,oid("blob",raw)==expect_id and digest(raw)==expect_hash and
             git(a.stock_git,"rev-parse",BASE+":"+path).decode().strip()==expect_id)
        sources[k]=raw.decode()
    s=sources["world_stream"]
    for k,n in LIMITS.items():
        value=re.search(r"(?m)^const "+k+r":=("+NUM+r")$",s)
        mark("same stock context constant "+k,value is not None and float(value[1])==n)
    mark("original 2 m LOD0 grid unchanged and no coarser coverage",
         'const GRID_STEPS:=[2.0,4.0,8.0,32.0]' in s and
         'var step:float=GRID_STEPS[int(job.lod)]' in fn(s,"build","\t"))
    part=fn(s,"parts","\t")
    mark("stock left/right/top/bottom order used by builders not replaced",
         in_order(part,"if not rect.has_area()","rect.intersection(Rural.LEGACY_BOUNDS)","if not overlap.has_area()",
                  "overlap.position.x>rect.position.x","overlap.end.x<rect.end.x","overlap.position.y>rect.position.y",
                  "overlap.end.y<rect.end.y","return result") and "var regions:=parts(job.rect)" in fn(s,"build","\t"))
    original=fn(s,"_request_region")
    proposed=fn(candidate,"contribute_physical")
    normalized=proposed[proposed.index("\tvar a:="):proposed.rfind("\treturn true")].replace(
        "not _exposes_streamed_area(rect)","MeshBuilder.parts(rect).is_empty()")
    mark("only same Boolean predicate replaced; contributions/merge/order byte-identical",normalized==original)
    for k in ("cell_for","_cell_rect","_distance"):
        mark("unchanged stock geometry helper "+k,fn(s,k)==fn(candidate,k))
    mark("candidate only accepts valid synchronous physical contribution and does not alter caller on inapplicability",
         in_order(proposed,"if not physical or visible","wanted.is_read_only()","not at.is_finite()",
                  "not is_finite(radius)","radius<0.0 or radius>PHYSICS_RADIUS","Rural.BOUNDS.has_point","return false",
                  "var a:=","wanted[cell]") and proposed.rstrip().endswith("return true"))
    mark("no stock scheduler, state, signal, native stage or renderer moved into candidate",
         not re.search(r"(?m)^var |Thread|PhysicsServer|RenderingServer|Asset|FileAccess|Engine|request_region\b|\.emit\(|_queue\s*=|_serial",
                       "\n".join(x.split("#",1)[0] for x in candidate.splitlines())))
    r=fn(s,"_reconcile")
    mark("original observer/pin order, sort tie, caps, desired and queue order captured",
         in_order(r,"_pins=_pins.filter","_request_region(wanted,_observers[0],VIEW_RADIUS,false,true)",
             "for at in _observers:_request_region(wanted,at,PHYSICS_RADIUS,true,false)",
             "for pin in _pins:_request_region(wanted,pin.at,float(pin.radius),true,false)","for cell in _cells:",
             "var ordered:Array=wanted.values()", "a.cell.x<b.cell.x", "a.cell.y<b.cell.y", "_desired.clear()",
             "_desired.size()>=MAX_CELLS","physics_count>=MAX_PHYSICS_CELLS","_queue.clear()",
             "if not _job.is_empty() and _job.cell==cell:continue","if not _final.is_empty() and _final.cell==cell:continue",
             "last_physical)<UNLOAD_DELAY_MS","_queue.append(request.duplicate())"))
    process=fn(s,"_process");stage=fn(s,"_finalize_one_stage")
    mark("single worker, native checks and per-stage edge/load lifecycle not repurposed",
         in_order(process,"wait_to_finish","if accepted","MAIN_BUDGET_US","while not _queue.is_empty()",
                  "_desired.has(request.cell)","_serial+=1","Thread.new()","Thread.PRIORITY_LOW",
                  "while not _unload_queue.is_empty()", "_remove_cell(cell)") and
         in_order(stage,"var obsolete","_discard_final","_make_capacity","_remove_cell(cell)","Engine.get_physics_frames()",
                  "chunk_ready.emit"))
    mark("stock ready area preserves legacy geometry, strict next frame and working body gates",
         in_order(fn(s,"is_ground_ready"),"_legacy(","_cells.has","record.physics","is_instance_valid(record.body)",
                  "Engine.get_physics_frames()>int(record.ready_frame)") and
         "for part in MeshBuilder.parts(rect)" in fn(s,"is_area_ready") and
         in_order(fn(s,"shutdown"),"_closing=true","wait_to_finish","_job.clear()","_queue.clear()","_desired.clear()"))
    mark("original async result contains serial but stale admission checks actual tuple", '\"serial\":job.serial' in fn(s,"build","\t") and
         'int(_desired[output.cell].lod)==int(output.lod) and bool(_desired[output.cell].physics)==bool(output.physics)' in process)
    for k,pin in PARSER.items():
        mark("exact standalone grammar file "+k,digest(read(a.parser_dir/"gdtoolkit/parser"/k))==pin)
    sys.path.insert(1,str(a.parser_dir))
    from lark import Lark
    from gdtoolkit.parser.gdscript_indenter import GDScriptIndenter
    parser=Lark.open(str(a.parser_dir/"gdtoolkit/parser/gdscript.lark"),parser="lalr",start="start",
                     postlex=GDScriptIndenter(),maybe_placeholders=False,cache=False,regex=True)
    mark("disconnected candidate grammatical syntax passes (not engine typecheck)",
         parser.parse(candidate+"\n").data=="start")
    return sources

def inc(k,n=1):
    if ACTIVE is not None:
        ACTIVE[k]+=n

def clip(v):
    return float(v) if REAL_BITS==64 else struct.unpack("<f",struct.pack("<f",v))[0]

class V3:
    __slots__=("x","y","z")
    def __init__(self,x,y,z):
        inc("vector3_values")
        self.x,self.y,self.z=clip(x),clip(y),clip(z)
    def __add__(self,other):
        return V3(self.x+other.x,self.y+other.y,self.z+other.z)
    def __sub__(self,other):
        return V3(self.x-other.x,self.y-other.y,self.z-other.z)
    def is_finite(self):
        return all(math.isfinite(x) for x in (self.x,self.y,self.z))
    def distance_squared_to(self,other):
        return sum(clip(x-y)**2 for x,y in zip((self.x,self.y,self.z),(other.x,other.y,other.z)))
V3.ZERO=V3(0,0,0)

class I2:
    __slots__=("x","y")
    def __init__(self,x,y):
        inc("vector2i_values")
        self.x,self.y=int(x),int(y)
    def __eq__(self,other):
        return isinstance(other,I2) and (self.x,self.y)==(other.x,other.y)
    def __hash__(self):
        return hash((self.x,self.y))

class V2:
    __slots__=("x","y")
    def __init__(self,x,y=None):
        inc("vector2_values")
        if y is None: x,y=x.x,x.y
        self.x,self.y=clip(x),clip(y)
    def __add__(self,other):
        return V2(self.x+other.x,self.y+other.y)
    def __sub__(self,other):
        return V2(self.x-other.x,self.y-other.y)
    def __mul__(self,n):
        return V2(self.x*n,self.y*n)
    def distance_to(self,other):
        inc("radius_distance_calculations")
        a,b=clip(self.x-other.x),clip(self.y-other.y)
        return clip(math.sqrt(clip(clip(a*a)+clip(b*b))))
    def length_squared(self):
        return clip(clip(self.x*self.x)+clip(self.y*self.y))
    def __eq__(self,other):
        return isinstance(other,V2) and (self.x,self.y)==(other.x,other.y)
V2.ONE=V2(1,1)

class R:
    __slots__=("position","size")
    def __init__(self,x,y=None,w=None,z=None):
        inc("rect2_values_constructed")
        if w is not None:
            x,y=V2(x,y),V2(w,z)
        self.position,self.size=x,y
    @property
    def end(self):
        return self.position+self.size
    def has_area(self):
        inc("rectangle_area_checks")
        return self.size.x>0 and self.size.y>0
    def has_point(self,p):
        inc("world_bounds_checks")
        return self.position.x<=p.x<self.end.x and self.position.y<=p.y<self.end.y
    def intersection(self,q):
        inc("rect_intersections")
        lo=V2(max(self.position.x,q.position.x),max(self.position.y,q.position.y))
        hi=V2(min(self.end.x,q.end.x),min(self.end.y,q.end.y))
        return R(0,0,0,0) if lo.x>=hi.x or lo.y>=hi.y else R(lo,hi-lo)
    def __eq__(self,q):
        return isinstance(q,R) and self.position==q.position and self.size==q.size
    def repr(self):
        return [self.position.x,self.position.y,self.size.x,self.size.y]

class A(list):
    def __init__(self,seq=()):
        inc("array_instances")
        super().__init__(seq)
    def is_empty(self):
        return not self
    def size(self):
        return len(self)
    def append(self,v):
        inc("array_appends")
        super().append(v)
    def pop_front(self):
        inc("queue_pops")
        return self.pop(0)
    def filter(self,selector):
        inc("filter_array_materializations")
        return A(x for x in self if selector(x))
    def sort_custom(self,callback):
        inc("sort_invocations")
        def cmp(a,b):
            inc("sort_predicate_entries")
            return -1 if callback(a,b) else 1 if callback(b,a) else 0
        self.sort(key=cmp_to_key(cmp))

class D(dict):
    def __init__(self,*a,readonly=False,**kw):
        inc("dictionary_instances")
        object.__setattr__(self,"readonly",readonly)
        super().__init__(*a,**kw)
    def __getattr__(self,key):
        if key.startswith("__"):
            raise AttributeError(key)
        return self[key]
    def __setattr__(self,k,v):
        if k=="readonly" or k.startswith("__"):
            object.__setattr__(self,k,v)
        else:
            self[k]=v
    def __getitem__(self,key):
        inc("dictionary_indices")
        return super().__getitem__(key)
    def get(self,k,default=None):
        inc("dictionary_gets")
        return super().get(k,default)
    def has(self,key):
        inc("dictionary_memberships")
        return key in self
    def is_read_only(self):
        return self.readonly
    def clear(self):
        inc("clear_operations")
        super().clear()
    def size(self):
        return len(self)
    def is_empty(self):
        return not self
    def values(self):
        inc("value_array_materializations")
        return A(super().values())
    def keys(self):
        inc("key_array_materializations")
        return A(super().keys())
    def duplicate(self):
        inc("dictionary_duplicates")
        return D(self)

def equal_approx(a,b):
    if a==b:
        return True
    return abs(a-b)<max(.00001,.00001*abs(a))

def serial(o):
    if isinstance(o,I2):
        return [o.x,o.y]
    if isinstance(o,V3):
        return [o.x,o.y,o.z]
    if isinstance(o,R):
        return o.repr()
    raise TypeError(type(o))

def metered(f):
    global ACTIVE
    p=ACTIVE
    ACTIVE=Counter()
    try:
        result=f()
        return result,dict(sorted(ACTIVE.items()))
    finally:
        ACTIVE=p

class Literals(ast.NodeTransformer):
    def visit_Dict(self,node):
        self.generic_visit(node)
        return ast.copy_location(ast.Call(ast.Name("D",ast.Load()),[node],[]),node)
    def visit_List(self,node):
        if not isinstance(node.ctx,ast.Load):
            return node
        self.generic_visit(node)
        return ast.copy_location(ast.Call(ast.Name("A",ast.Load()),[node],[]),node)

def compile_part(source,args,scope=(),extra=None):
    s=re.sub(r"\\\n\s*"," ",source)
    s=re.sub(r"(?m)^(\t+)var (\w+)\s*:\s*[\w\[\]]+\s*=\s*",r"\1\2 = ",s)
    s=re.sub(r"(?m)^(\t+)var (\w+)\s*:=\s*",r"\1\2 = ",s)
    s=re.sub(r"(?m)^(\t+)for (\w+):\s*\w+\s+in ",r"\1for \2 in ",s)
    s=re.sub(r"\b(\w+) is (Dictionary|Array|Vector3)",r"isinstance(\1,\2)",s)
    s=re.sub(r"func\(([\w,]+)\):return ",r"lambda \1: ",s)
    s=re.sub(r"\b(null|true|false)\b",lambda m:{"null":"None","true":"True","false":"False"}[m[1]],s)
    if scope:
        s=re.sub(r"(?<![\w.])("+"|".join(sorted(scope,key=len,reverse=True))+r")\b",r"ctx.\1",s)
    tree=ast.parse("def run("+args+"):\n"+s)
    tree=Literals().visit(tree);ast.fix_missing_locations(tree)
    nset={"float","int","bool","range","maxi","mini","maxf","minf","ceili","floori","clampf","is_finite",
          "is_equal_approx","isinstance","is_instance_valid","D","A","Vector2","Vector3","Vector2i","Rect2",
          "cell_for","_cell_rect","_distance","_exposes_streamed_area"}
    aset=set(scope)|{"has","get","size","is_empty","is_read_only","is_finite","values","keys","append","clear",
                    "duplicate","filter","pop_front","sort_custom","has_area","has_point","intersection","distance_to",
                    "get_ticks_usec","get_ticks_msec","get_physics_frames","parts","distance_squared_to","length_squared"}
    for t in ast.walk(tree):
        need(not isinstance(t,(ast.Try,ast.Import,ast.ImportFrom,ast.Global,ast.Nonlocal,ast.With)),
             "out of portable fragment control flow")
        if isinstance(t,ast.Call):
            f=t.func
            need((isinstance(f,ast.Name) and f.id in nset) or (isinstance(f,ast.Attribute) and f.attr in aset),
                 "unexpected source projection call "+ast.dump(f))
        if isinstance(t,ast.Attribute):
            need(not t.attr.startswith("__"),"reflection denied")
    ctx={"__builtins__":{"int":int,"float":float,"bool":bool,"range":range,"isinstance":isinstance},
         **LIMITS,"Vector2":V2,"Vector3":V3,"Vector2i":I2,"Rect2":R,"Dictionary":D,"Array":A,
         "A":A,"D":D,"is_finite":math.isfinite,"is_instance_valid":lambda x:x is not None,"is_equal_approx":equal_approx,
         "minf":min,"maxf":max,"mini":min,"maxi":max,"ceili":math.ceil,"floori":math.floor,
         "clampf":lambda x,a,b:max(a,min(b,x))}
    ctx.update(extra or {})
    exec(compile(tree,"<exact bounded WorldStream source fragment>","exec"),ctx)
    return ctx["run"]

def numbers(s):
    return tuple(float(x) for x in re.findall(NUM,s))

def atlas(s):
    layout=s["rural_layout"]
    bound=re.search(r"(?m)^const BOUNDS := Rect2\(([^()]+)\)$",layout)
    legacy=re.search(r"(?m)^const LEGACY_BOUNDS := Rect2\(([^()]+)\)$",layout)
    need(bound is not None and legacy is not None,"pinned original region constants")
    places={}
    for m in re.finditer(r'\{"id":"([^"]+)","name":"[^"]+","center":Vector2\(([^()]+)\),"level":('+NUM+r')',layout):
        x,z=numbers(m[2]);places[m[1]]=(x,float(m[3]),z)
    need(set(places)=={"bogiston","chashmasor"},"exact two source rural centers")
    return NS(BOUNDS=R(*numbers(bound[1])),LEGACY_BOUNDS=R(*numbers(legacy[1])),centers=places)

def build_tools(editions,candidate,geo):
    stock=editions["world_stream"]
    pure={"Rural":geo}
    base_parts=compile_part(fn(stock,"parts","\t"),"rect",extra=pure)
    def parts(r):
        inc("legacy_parts_calls")
        p=base_parts(r)
        inc("parts_array_references",len(p))
        return p
    pure["MeshBuilder"]=NS(parts=parts)
    args={"cell_for":"at","_cell_rect":"cell","_distance":"rect,point"}
    for k,signature in args.items():
        pure[k]=compile_part(fn(stock,k),signature,extra=pure)
    pred=compile_part(fn(candidate,"_exposes_streamed_area"),"rect",extra=pure)
    def has_area(r):
        inc("allocationless_predicates")
        return pred(r)
    pure["_exposes_streamed_area"]=has_area
    before=compile_part(fn(stock,"_request_region"),"wanted,at,radius,physical,visible",extra=pure)
    after=compile_part(fn(candidate,"contribute_physical"),"wanted,at,radius,physical,visible",extra=pure)
    observer=fn(stock,"set_observers").replace("for i in accepted.size():","for i in range(accepted.size()):")
    obs=compile_part(observer,"ctx,values",MEMBERS+("_last_reconcile",),extra=pure)
    rec=fn(stock,"_reconcile")
    run=compile_part(rec,"ctx",MEMBERS)
    stage=fn(stock,"_process")
    completion="\tvar accepted:=false\n"+stage.split("\t\tvar accepted:=false\n",1)[1].split("\t\tif accepted:",1)[0]
    completion="\n".join(x[1:] if x.startswith("\t\t") else x for x in completion.splitlines())+"\n\treturn accepted\n"
    complete=compile_part(completion,"ctx,output",MEMBERS,extra=pure)
    start=stage.split("\t\twhile not _queue.is_empty():\n",1)[1].split("\t\t\t_serial+=1",1)[0]
    start="\twhile not _queue.is_empty():\n"+"\n".join(l[1:] for l in start.splitlines())+"\n\t\treturn request\n\treturn null\n"
    pop=compile_part(start,"ctx",MEMBERS,extra=pure)
    ready=compile_part(fn(stock,"is_ground_ready"),"ctx,at",("_configured","_cells","_legacy","cell_for","Engine"),extra=pure)
    legacy=compile_part(fn(stock,"_legacy"),"at",extra=pure)
    # Timers are inert fixture inputs, not measured elapsed wall time.
    return NS(before=before,after=after,parts=parts,has_area=has_area,observers=obs,rebuild=run,
              complete=complete,pop=pop,cell_rect=pure["_cell_rect"],cell_for=pure["cell_for"],
              distance=pure["_distance"],ready=ready,legacy=legacy)

def request_shape(items):
    return [(k.x,k.y,float(v.priority),int(v.lod),bool(v.physics),bool(v.visible),v.rect.repr()) for k,v in items.items()]

def queue_shape(items):
    return [(v.cell.x,v.cell.y,float(v.priority),int(v.lod),bool(v.physics),bool(v.visible),v.rect.repr()) for v in items]

def split_ready_cells(draft,parts):
    result=[]
    for k,v in draft.items():
        if v.physics:
            fragments=parts(v.rect)
            need(fragments,"physical request has no worker extent")
            result.append((k.x,k.y,int(v.lod),[rect.repr() for rect in fragments]))
            need(v.lod==0,"physical geometry is not exact source LOD0")
    return result

def context(epoch, cfg, tools, candidate=False, synth=None):
    z=NS(now=epoch,_pins=deepcopy(cfg["pins"]),_cells=deepcopy(cfg["cells"]),_job=deepcopy(cfg["job"]),
          _final=deepcopy(cfg["final"]),_observers=A(),_desired=D(),_queue=A(),_unload_queue=A(cfg["unload"]),
          _backdrop_last_seen=cfg["backdrop_seen"],_backdrop=cfg["backdrop"],_last_reconcile=-10000,
          _metrics=D(queue_peak=0,reconcile_max_ms=0.),
          logs={"cover":[],"backdrop":[],"logical_region_order":[]},physical_attempts=0,declines=0)
    tools.observers(z,cfg["observers"])
    z._distance=tools.distance
    z.Time=NS(get_ticks_usec=lambda:0,get_ticks_msec=lambda:z.now)
    z._cell_rect=tools.cell_rect
    z._cover=lambda k,v:z.logs["cover"].append((k.x,k.y,bool(v)))
    z._remove_backdrop=lambda:z.logs["backdrop"].append("stock_discard")
    def contribute(wanted,at,radius,physical,visible):
        z.logs["logical_region_order"].append((at.x,at.y,at.z,radius,physical,visible))
        if synth is not None:
            if not wanted:
                wanted.update(deepcopy(synth))
            return
        if candidate and physical and not visible:
            z.physical_attempts+=1
            if tools.after(wanted,at,radius,physical,visible):
                return
            z.declines+=1
        tools.before(wanted,at,radius,physical,visible)
    z._request_region=contribute
    return z

def states(x, tools):
    return {"desired":request_shape(x._desired),"queue":queue_shape(x._queue),
            "coverage_lod0_seam_parts":split_ready_cells(x._desired,tools.parts),
            "resident_after": [(k.x,k.y,int(v.last_wanted),int(v.last_physical),bool(v.visual.visible))
                               for k,v in x._cells.items()],
            "unload":[(k.x,k.y) for k in x._unload_queue],"logical_events":x.logs,"active_pins":[
                (v.at.x,v.at.z,float(v.radius),int(v.expires)) for v in x._pins],
            "old_worker_unchanged":x._job,"old_final_unchanged":x._final,
            "observer_order":[(v.x,v.y,v.z) for v in x._observers],
            "queue_peak":x._metrics.queue_peak,"reconcile_epoch":x._last_reconcile}

def config(walks,pins=(),cells=None,job=None,final=None,unload=(),seen=0,backdrop=None):
    return {"observers":A(walks),"pins":A(pins),"cells":cells if cells is not None else D(),
            "job":job if job is not None else D(),"final":final if final is not None else D(),
            "unload":list(unload),"backdrop_seen":seen,"backdrop":backdrop}

def resident_cells(draft,now):
    made=D()
    for index,(cell,row) in enumerate(draft.items()):
        if index%3!=0:
            continue
        made[cell]=D(lod=row.lod,physics=row.physics,visual=D(visible=False),last_physical=now-(893 if index%2 else 1900),
                     last_wanted=now-6,node=D(),body=D(),ready_frame=13)
    return made

def previous_fixtures(tools,geo):
    b=V3(*geo.centers["bogiston"]);ch=V3(*geo.centers["chashmasor"])
    a=V3(-121,12,214);edge=V3(767.75,115,2151.75)
    prior=context(1500,config([b]),tools)
    tools.rebuild(prior)
    loaded=resident_cells(prior._desired,1550)
    for record in loaded.values():
        record.last_wanted=1500
    old_job=next((r for r in prior._queue if r.physics),D(cell=tools.cell_for(b),lod=0,physics=True))
    late_job=D(cell=old_job.cell,lod=0,physics=True)
    out=[
        ("ordinary_bogiston",1800,config([b])),
        ("ordinary_chashmasor",1900,config([ch])),
        ("western_legacy_boundary",2000,config([a],pins=[D(at=V3(-116.0,11,209),radius=64.,expires=2150)])),
        ("eastern_legacy_boundary",2200,config([V3(117,8,212)],pins=[D(at=V3(121.0,11,216),radius=64.,expires=2300)])),
        ("inside_legacy_radius_zero_pin",2400,config([V3(0,7,0)],pins=[D(at=V3(0,7,0),radius=0.,expires=2500)])),
        ("at_exact_internal_grid_and_radius",2500,config([V3(-720,10,808)],pins=[D(at=V3(-720,10,808),radius=64.,expires=2600)])),
        ("near_world_exclusive_end",2500,config([edge],pins=[D(at=V3(767.75,115,2151.75),radius=0.,expires=2700)])),
        ("fast_travel_before_unload_hysteresis",2700,config([ch],cells=loaded,job=late_job,unload=[old_job.cell])),
        ("fast_travel_after_unload_hysteresis",3401,config([ch],cells=loaded,job=late_job,unload=[old_job.cell])),
        ("revisit_old_region_and_keep_retained_physics",2700,config([b],cells=loaded,job=late_job,final=D(cell=tools.cell_for(b),lod=0,physics=True))),
        ("stale_pin_expires_exactly",3100,config([ch],pins=[
            D(at=b,radius=64.,expires=3100),
            D(at=V3(400,75,1400),radius=32.,expires=3101)])),
        ("simulated_every_observer_and_pin_budget",3300,config(
            [b,ch,a,V3(-730,12,0),V3(510,91,831),V3(-190,65,1240),V3(756,119,2140),
             V3(-415,16,229),V3(300,25,423)],
            pins=[D(at=V3(x,50,z),radius=q,expires=t) for x,z,q,t in [
                (-700,400,60.,3410),(744,500,64.,3412),(-700,1900,43.,3413),(714,1930,24.,3400)]])),
        ("no_observers_old_backdrop",3400,config([],cells=loaded,seen=10)),
        ("only_zero_radius_new_pin",2682,config([],pins=[D(at=V3(-221,40,776),radius=0.,expires=2800)])),
        ("observer_duplicate_distance_and_bounds",730,config(
            [b,V3(b.x+7.8,9,b.z),V3(b.x+8.0,9,b.z),V3(768.,0,400),V3(math.nan,0.,780),ch])),
    ]
    return out

def pure_cases(tools,geo,mark):
    coords_x=(-768.,-241.,-184.,-121.,-120.,-119.,-104., -3.,119.,120.,121.,639.,767.75)
    coords_z=(-24.,-23.999,0.,64.,154.,215.,216.,216.01,776.,800.,1530.,2151.75)
    widths=(0.,.031,1.,2.,63.,64.,80.,130.)
    n=0;different=0
    for x,y,w,h in product(coords_x,coords_z,widths,widths):
        rect=R(x,y,w,h)
        expected=bool(tools.parts(rect))
        observed=tools.has_area(rect)
        need(expected==observed,"legacy predicate changed support coverage")
        different+=expected
        n+=1
    mark("independent geometry predicate sampled on zero/edge/inside/overlap world rectangles",n==9984 and 0<different<n)
    statuses=[]
    guards=(
        ("visual",V3(100,7,221),384.,False,True,False),
        ("mixed",V3(100,7,221),80.,True,True,False),
        ("nonfinite_at",V3(math.nan,7,221),80.,True,False,False),
        ("nonfinite_radius",V3(100,7,221),math.inf,True,False,False),
        ("negative_radius",V3(100,7,221),-.001,True,False,False),
        ("over_physical_radius",V3(100,7,221),80.01,True,False,False),
        ("outside_source_bounds",V3(768,7,220),70.,True,False,False),
        ("read_only_caller",V3(100,7,221),80.,True,False,True),
    )
    for label,at,r,p,v,locked in guards:
        identity=I2(10,20);w=D({identity:D(cell=identity,lod=1,physics=False,visible=True)},readonly=locked)
        previous=dict(w)
        answer,c=metered(lambda:tools.after(w,at,r,p,v))
        need(answer is False and dict(w)==previous,"unsafe early fallback "+label)
        statuses.append({"case":label,"candidate_applies":answer,"candidate_left_draft_exact":True,
                        "whole_fallback_source_separately_applied_when_wellformed":label in {"visual","mixed","over_physical_radius","outside_source_bounds"}})
        if label in {"visual","mixed","over_physical_radius","outside_source_bounds"}:
            baseline,c1=metered(lambda: (lambda d:(tools.before(d,at,r,p,v),request_shape(d)))(D()))
            def accepted_or_stock():
                d=D()
                if not tools.after(d,at,r,p,v):
                    tools.before(d,at,r,p,v)
                return request_shape(d)
            result,c2=metered(accepted_or_stock)
            need(result==baseline[1] and c2.get("legacy_parts_calls")==c1.get("legacy_parts_calls"),
                 "fallback failed original exact stock request")
    mark("8 out-of-scope no-write holds and 4 complete supported original fallbacks",len(statuses)==8)
    return {"geometry_rectangles":n,"positive_stock_exposed":different,"guards":statuses}

def stale_probe(tools,d1,d2,mark):
    need(queue_shape(d1._queue)==queue_shape(d2._queue),"bad initial queue shape for stale tests")
    need(len(d1._queue)>=4,"need enough pure queued requests")
    accepted=[]
    checks=("missing first","first LOD differs","first shape bit differs","same tuple old serial",
            "only stale entries","preserve second when first no longer exists")
    for mode in checks:
        def run(original):
            box=NS(_queue=deepcopy(original._queue),_desired=deepcopy(original._desired),_backdrop=None,_observers=A([V3.ZERO]))
            q=box._queue[0]
            old=D(cell=q.cell,lod=q.lod,physics=q.physics,serial=-9400)
            if mode in ("missing first","preserve second when first no longer exists"):
                del box._desired[q.cell]
            elif mode=="first LOD differs":
                box._desired[q.cell].lod=int(q.lod)+1
            elif mode=="first shape bit differs":
                box._desired[q.cell].physics=not q.physics
            elif mode=="only stale entries":
                box._desired.clear()
            c=tools.complete(box,old)
            chosen=tools.pop(box)
            return (c,None if chosen is None else (chosen.cell.x,chosen.cell.y,chosen.lod,chosen.physics),len(box._queue))
        p=run(d1);q=run(d2)
        need(p==q,"changed stale queue or completion behavior "+mode)
        if mode in ("missing first","first LOD differs","first shape bit differs","only stale entries","preserve second when first no longer exists"):
            need(not p[0],"mismatched stale completion accepted")
        if mode=="only stale entries":
            need(p[1] is None and p[2]==0,"stale old queue exhausted")
        if mode=="same tuple old serial":
            need(p[0],"stock semantics changed: same tuple result does not compare serial")
        accepted.append({"adverse_case":mode,"stock_equals_candidate":True,"stock_completion_accepted":p[0],
                         "selected_job_preview":p[1],"left_queue_size":p[2]})
    mark("stock result/dispatch rejects stale missing/LOD/physics while existing same-tuple serial behavior preserved",len(accepted)==6)
    return accepted

def ready_cases(tools,geo,mark):
    x,y,z=geo.centers["bogiston"]
    point=V3(x,y,z)
    cell=tools.cell_for(point)
    cases=[
        ("not configured despite body",True,17,19,True,False,False),
        ("same physics frame not yet ready",True,17,17,True,True,False),
        ("older physics frame not yet ready",True,17,16,True,True,False),
        ("one subsequent physics frame ready",True,17,18,True,True,True),
        ("no actual body despite desired cell",True,17,18,False,True,False),
        ("visual-only body not sufficient",False,17,18,True,True,False),
    ]
    out=[]
    for label,phys,stored,frame,present,configured,expected in cases:
        simulated=D({cell:D(physics=phys,body=object() if present else None,ready_frame=stored)})
        c=NS(_configured=configured,_cells=simulated,_legacy=tools.legacy,cell_for=tools.cell_for,
             Engine=NS(get_physics_frames=lambda:frame))
        good=tools.ready(c,point)
        need(good is expected,"stock readiness gate changed "+label)
        out.append([label,good])
    c=NS(_configured=True,_cells=D(),_legacy=tools.legacy,cell_for=tools.cell_for,
         Engine=NS(get_physics_frames=lambda:999))
    need(not tools.ready(c,point) and tools.ready(c,V3(0,0,0)) and not tools.ready(c,V3(math.nan,0,0)),
         "cell missing, legacy or nonfinite stock readiness"
         )
    mark("six strict ready-frame/body cases and three absent/legacy/nonfinite controls remain original",len(out)==6)
    return {"typed_body_frame_probe":out,"other_ready_controls":3,"native_body_or_support_claimed":False}


def caps_case(tools,mark):
    hits=D()
    for i in list(range(415))[::-1]:
        cell=I2(i//34,i%34)
        hits[cell]=D(cell=cell,rect=tools.cell_rect(cell),lod=0 if i<300 else 2,
                     physics=i<300,visible=i>=300,priority=63. if i<300 else 1000.)
    a=context(2500,config([V3(0,8,300)]),tools,synth=hits)
    b=context(2500,config([V3(0,8,300)]),tools,candidate=True,synth=hits)
    tools.rebuild(a);tools.rebuild(b)
    keys=[(r.cell.x,r.cell.y) for r in a._desired.values()]
    mark("artificial saturation: 240 physical cap, retained lexical ties and candidate-free stock behavior",
         keys==[(r.cell.x,r.cell.y) for r in b._desired.values()] and len(a._desired)==355 and
         sum(x.physics for x in a._desired.values())==240 and keys[:240]==sorted(keys[:240]))
    full=D()
    for i in list(range(425))[::-1]:
        cell=I2(i//34,i%34)
        full[cell]=D(cell=cell,rect=tools.cell_rect(cell),lod=1,physics=False,visible=True,priority=999.)
    a=context(2800,config([V3(0,8,300)]),tools,synth=full)
    b=context(2800,config([V3(0,8,300)]),tools,candidate=True,synth=full)
    tools.rebuild(a);tools.rebuild(b)
    mark("artificial saturation: stock 384 total limit and tie order still exact",
         len(a._desired)==384 and request_shape(a._desired)==request_shape(b._desired)
         and queue_shape(a._queue)==queue_shape(b._queue))
    return {"analogous_separate_fixed_artificial_rows_used":True,"physics_cap":240,"total_cap":384,
            "not_actual_world_demand_table_size":True}

def profile(a,s,c,bits,mark):
    global REAL_BITS
    REAL_BITS=bits
    geo=atlas(s);tools=build_tools(s,c,geo)
    fixtures=previous_fixtures(tools,geo)
    overall=[]
    traces=[]
    for label,epoch,d in fixtures:
        before=context(epoch,d,tools)
        after=context(epoch,d,tools,candidate=True)
        _,m=metered(lambda:tools.rebuild(before))
        _,n=metered(lambda:tools.rebuild(after))
        check=states(before,tools)
        compared=states(after,tools)
        need(check==compared,"changed cell order, queue, LOD0 rectangles or callbacks "+label)
        removed=m.get("legacy_parts_calls",0)-n.get("legacy_parts_calls",0)
        need(removed==n.get("allocationless_predicates",0)>=0,
             "only actual physical-area predicate calls may be removed")
        need(m.get("array_instances",0)-n.get("array_instances",0)==removed,
             "additional arrays or incorrect eliminated allocation accounting")
        need(m.get("radius_distance_calculations",0)==n.get("radius_distance_calculations",0) and
             m.get("sort_predicate_entries",0)==n.get("sort_predicate_entries",0) and
             m.get("dictionary_instances",0)==n.get("dictionary_instances",0) and
             m.get("dictionary_duplicates",0)==n.get("dictionary_duplicates",0),
             "scope changed distance work, sorting, dictionary decisions or queued copies")
        need(not after.declines,"unexpected candidate fallback for bounded exact caller")
        prior_k=check["coverage_lod0_seam_parts"]
        evidence=digest(json.dumps(check,default=serial,sort_keys=True,allow_nan=False).encode())
        overall.append({"sample":label,"logical_now_ms":epoch,"wanted_final":len(before._desired),
                        "queued":len(before._queue),"physics_LOD0_cells":len(prior_k),"physics_LOD0_ordered_parts":sum(len(p[3]) for p in prior_k),
                        "parts_arrays_avoided":removed,"exact_state_and_queue_sha256":evidence,
                        "source_fallback_at_physical_input":after.declines,"full_stock_work":m,"full_candidate_work":n})
        if label=="ordinary_bogiston":
            traces=stale_probe(tools,before,after,lambda k,v:mark(k+" f"+str(bits),v))
    totals={}
    for label,m in (("full_stock_work",Counter()),("full_candidate_work",Counter())):
        for r in overall:
            m.update(r[label])
        totals[label]=dict(sorted(m.items()))
    mark("every fixed logical fixture preserves observations, LOD0 extents, queue and effect order f"+str(bits),
         len(overall)==15 and all(x["source_fallback_at_physical_input"]==0 for x in overall))
    label=lambda k,v:mark(k+" f"+str(bits),v)
    marks=pure_cases(tools,geo,label)
    caps=caps_case(tools,label)
    readiness=ready_cases(tools,geo,label)
    return {"numeric_projection_bits":bits,"fixed_logical_samples":overall,"pooled_workload_not_runtime_frequency":totals,
            "stale_observation_cases":traces,"pure_predicate_and_guards":marks,"synthetic_caps":caps,"original_ready_frame_checks":readiness}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for label in ("stock-git","prior-route","prior-weather","parser-dir"):
        p.add_argument("--"+label,required=True,type=Path)
    a=p.parse_args()
    b=read(CANDIDATE);candidate=b.decode()
    checks=[]
    def mark(label,ok):
        need(ok,label)
        checks.append(label)
    stock=facts(a,candidate,mark)
    replay=[profile(a,stock,candidate,bits,mark) for bits in (32,64)]
    mark("frozen distinct CPU author manifests still exact at end",
         digest(read(a.prior_route/"freeze-manifest.json"))==PREVIOUS["route"] and
         digest(read(a.prior_weather/"freeze-manifest.json"))==PREVIOUS["weather"])
    r={"schema":"orom.lr113-D.world-stream-queue-input-source-budget/1",
       "classification":"SOURCE_ONLY_LOD0_WANTED_COVERAGE_AND_ORDER_PARITY__NATIVE_READINESS_INTEGRATION_APK_HOLD",
       "owner_LR122":LR122,"inbox_blob":INBOX,"stock":BASE,"stock_tree":TREE,"stock_texts":STOCK,
       "unrelated_prior_frozen_author_manifests":PREVIOUS,"candidate_sha256":digest(b),
       "named_check_count":len(checks),"named_checks":checks,
       "portable":replay,"coverage_grid_step_m":2.0,"actual_terrain_or_cover_or_reload_changed":False,
       "stock_unchanged":True,"disconnected_not_wired":True,"source_guard_has_no_tick_cache":True,
       "no_game_native_or_device_or_FPS":True,"no_real_profile_saves_apk_purchase_PR_or_remote_writes":True,
       "observability":"source Rect2 boolean and synchronous inert demand. Array counts are interpreted containers, Rect2 counts value constructions; no native time, materialization, render, CPU percentage or collision result."}
    print(json.dumps(r,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))
if __name__=="__main__":
    try:main()
    except (RuntimeError,ValueError,TypeError,KeyError,AttributeError,SyntaxError,OSError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2)
