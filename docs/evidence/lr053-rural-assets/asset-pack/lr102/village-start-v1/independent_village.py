#!/usr/bin/env python3
"""Independent source/static peer for LR-098/LR-102. No engine, Git process, or live save."""
import argparse, ast, hashlib, itertools, json, math, re, struct, sys
from pathlib import Path

HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="d8eed3e95dd37abbb869b0a371568a380a96ec4b"
SITES=[("sarband","village","Ёҳғанд",(0,6.5,154),None,"village_doors"),
       ("bogiston","bogiston","Чикал",(-250,34,800),0,"rural_world.doors.bogiston"),
       ("chashmasor","chashmasor","Дебланд",(280,92,1530),1,"rural_world.doors.chashmasor")]
FILES={"game/phone_ui.gd","game/rural_layout.gd","game/settlement.gd","game/village_layout.gd"}
def verify(p,why):
    if not p: raise ValueError(why)
def sha(x): return hashlib.sha256(x).hexdigest()
def blob(x): return hashlib.sha1(f"blob {len(x)}\0".encode()+x).hexdigest()
def tx(root,p): return (root/p).read_text()
def select(pat,t):
    m=re.search(pat,t,re.M)
    verify(m is not None,pat)
    return m[1]
def block(src,name):
    return select(r"^(?:static )?func "+name+r"\([^\n]*\n((?:[ \t][^\n]*\n|\n)+)",src).rstrip("\n")
def ahead(text,*terms):
    start=-1
    for term in terms:
        start=text.find(term,start+1)
        verify(start>=0,"expected source ordering at "+term)

def independent_patch(content,base):
    out={}; items=content.splitlines(keepends=True); i=0
    while i<len(items):
        f=select(r"^--- a/(\S+)\n$",items[i]); i+=1
        verify(items[i]==f"+++ b/{f}\n" and f not in out and f in FILES,"diff path")
        i+=1; old=base[f].splitlines(keepends=True); new=[]; offset=0
        while i<len(items) and not items[i].startswith("--- "):
            h=re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@.*\n",items[i])
            verify(h is not None,"unified hunk header "+items[i])
            o,oc,n,nc=(int(h[g] or 1) for g in range(1,5))
            verify(o>=offset+1,"hunk order")
            new.extend(old[offset:o-1]); offset=o-1
            verify(n==len(new)+1,"hunk destination")
            i+=1; co=cn=0
            while i<len(items) and items[i][0] in (" ","+","-") and not items[i].startswith("--- "):
                lead=items[i][0]; line=items[i][1:]
                if lead in (" ","-"):
                    verify(line==old[offset],"hunk preimage "+f); offset+=1; co+=1
                if lead in (" ","+"): new.append(line); cn+=1
                i+=1
            verify((co,cn)==(oc,nc),"hunk lengths")
        new.extend(old[offset:]); out[f]="".join(new)
    verify(set(out)==FILES,"exact four modified historical files")
    return out

def without_labels(name,src):
    # Ignore actual labels, the label-only preload and only the equivalent sign rendering parameters.
    src=re.sub(r'^const VillageIdentity = preload\([^\n]+\)\n','',src,flags=re.M)
    if name.endswith(("village_layout.gd","rural_layout.gd")):
        src=re.sub(r'("name"|"service_name"):(?:"[^"\n]+"|VillageIdentity\.[A-Z_]+)',r'\1:__DISPLAY__',src)
    if name.endswith("settlement.gd"):
        src=re.sub(r"^var site_name := .+$","var site_name := __DISPLAY__",src,flags=re.M)
        src=re.sub(r'^\tModel\.sign_text\(node,Vector3\(0,2\.\d+,-5\.34\),.+,\.\d+,DARK\)$',
                   "\tModel.sign_text(node,__LABEL_RENDER_CONTEXT_ONLY__)",src,flags=re.M)
    if name.endswith("phone_ui.gd"):
        src=re.sub(r'"Деҳаҳо"|"Хизматрасонии деҳаҳо"',"__SECTION__",src)
        src=re.sub(r'"Боғистон" if id=="bogiston" else "Чашмасор"|VillageIdentity\.display_name\(id\)',"__DISPLAY__",src)
    return src

def symbolic_policy(src,fn,env):
    body=block(src,fn)
    # Evaluate only the very narrow immutable expression grammar; no source exec.
    parsed=ast.parse("def f():\n"+body).body[0]
    def e(x):
        if isinstance(x,ast.Name): return env[x.id]
        if isinstance(x,ast.Constant): return x.value
        if isinstance(x,ast.BoolOp):
            return all(e(k) for k in x.values) if isinstance(x.op,ast.And) else any(e(k) for k in x.values)
        if isinstance(x,ast.UnaryOp) and isinstance(x.op,ast.Not): return not e(x.operand)
        if isinstance(x,ast.Compare) and len(x.ops)==1:
            a,b=e(x.left),e(x.comparators[0]); op=x.ops[0]
            if isinstance(op,ast.Eq):return a==b
            if isinstance(op,ast.NotEq):return a!=b
        raise ValueError(ast.dump(x))
    def seq(nodes):
        for n in nodes:
            if isinstance(n,ast.If):
                value=seq(n.body if e(n.test) else n.orelse)
                if value is not None:return value
            elif isinstance(n,ast.Return):return e(n.value)
            else: raise ValueError(ast.dump(n))
    return seq(parsed.body)

def rst(v):return struct.unpack("<f",struct.pack("<f",v))[0]
def blend(a,b,t): return a+(b-a)*t
def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)))
    return t*t*(3-2*t)
def ground(x,z,level=6.5):
    waterline=1.1+.58*math.sin(.47*x)+.18*math.sin(1.12*x)+.82*math.sin(.091*x)
    d=z-waterline
    beach=max(-3.6,min(.82,.119*d+.074*min(d+2.5,0)))
    swale=.017*math.sin(1.7*x+.8*z)+.012*math.sin(.67*x-1.65*z)
    upland=smooth(8,34,z)*(1.92+.56*math.sin(.16*x)+.44*math.sin(.21*z))
    dune=smooth(26,53,z)*(2.55+1.5*math.sin(.063*x+.088*z)+.66*math.cos(.23*z-.08*x))
    pad=(1-smooth(15.8,19,abs(x+5)))*(1-smooth(5,8,abs(z-21)))
    track=abs(math.hypot(max(abs(x)-62,0),z-44.5)-32)
    road=.95+smooth(14,73,z)*(2.97+1.5*math.sin(.059*x))+.032*math.sin(.88*x+.7*z)
    rolling=blend(beach+swale+upland+dune,road,.82*(1-smooth(2.8,5.8,track)))
    rim=smooth(94,121,abs(x))*smooth(-12,15,z)+smooth(86,123,z)
    hills=12+4.3*math.sin(.073*x+.105*z)+1.1*math.sin(.43*x+.181*z)
    original=blend(rolling+rim*hills,1.62,pad)
    if z<=74:return original
    settlement=(1-smooth(40,54,abs(x)))*smooth(88,116,z)*(1-smooth(198,216,z))
    approach=(1-smooth(3.5,8,abs(x)))*smooth(74,80,z)*(1-smooth(114,122,z))
    result=blend(blend(original,level,settlement),blend(3.92,level,smooth(76,116,z)),approach)
    return blend(result,6.5+smooth(198,216,z)*.7,(1-smooth(3.3,10.3,abs(x)))*smooth(190,198,z))

def grid(x,z):
    col,row=math.floor(x/24),math.floor(z/24)
    nx=60 if abs(col*24+12)<25 else 20
    nz=60 if row==0 else 24 if row==-1 else 16 if row<5 else 10
    u,v=int((x-col*24)*nx/24),int((z-row*24)*nz/24)
    xs=[rst(24*col+24*a/nx) for a in (u,u+1)]; zs=[rst(24*row+24*b/nz) for b in (v,v+1)]
    a,b,c,d=[(x0,rst(ground(x0,z0)),z0) for z0 in zs for x0 in xs]
    return (a,b,d),(a,d,c)
def tri_point(tri,x,z):
    a,b,c=tri
    cross=lambda ax,az,bx,bz:ax*bz-az*bx
    area=cross(b[0]-a[0],b[2]-a[2],c[0]-a[0],c[2]-a[2])
    u=cross(x-a[0],z-a[2],c[0]-a[0],c[2]-a[2])/area
    v=cross(b[0]-a[0],b[2]-a[2],x-a[0],z-a[2])/area
    if min(u,v,1-u-v)<-1e-5:return None
    e=[b[i]-a[i] for i in range(3)]; f=[c[i]-a[i] for i in range(3)]
    n=(e[2]*f[1]-e[1]*f[2],e[0]*f[2]-e[2]*f[0],e[1]*f[0]-e[0]*f[1])
    n_y=n[1]/math.hypot(*n)
    return a[1]+u*e[1]+v*f[1],n_y
def support(x,z):
    r=[v for t in grid(x,z) if (v:=tri_point(t,x,z)) is not None]
    verify(bool(r),"no triangular support")
    return max(r,key=lambda s:s[0])
def path_points(route):
    for p,q in zip(route,route[1:]):
        n=math.ceil(math.dist(p,q)/0.03)
        for k in range(n+1):
            yield tuple(blend(a,b,k/n) for a,b in zip(p,q))
def rect_gap(x,z,rect):
    x0,z0,x1,z1=rect
    return math.hypot(max(x0-x,x-x1,0),max(z0-z,z-z1,0))
def seg_gap(p,a,b):
    d=tuple(y-x for x,y in zip(a,b))
    scale=max(0,min(1,sum((t-x)*y for t,x,y in zip(p,a,d))/sum(y*y for y in d)))
    return math.dist(p,tuple(x+scale*y for x,y in zip(a,d)))
def geometry(src,policy,contract):
    shore=src["game/shore.gd"]; rural=src["game/rural_layout.gd"]; sett=src["game/settlement.gd"]
    ahead(shore,'func height(', 'smoothstep(40.0,54.0,absf(x))','smoothstep(88.0,116.0,z)','smoothstep(198.0,216.0,z)',
          'smoothstep(114.0,122.0,z)','smoothstep(190.0,198.0,z)')
    ahead(shore,"a, a+1, a+width+1, a, a+width+1, a+width","root.set_meta(\"orom_shore_terrain\",true)",
          "60 if absf(x+12) < 25 else 20","16 if row<5 else 10","ground.create_trimesh_collision()")
    verify("return Shore.height(x,z)" in rural and "(at.x,at.z)):return true" in src["game/world_stream.gd"],"original ground authority")
    x,z=map(float,select(r"^const START_XZ := Vector2\(([^)]+)\)",policy).split(","))
    pn=lambda k:float(select(r"^const "+k+r" := ([.0-9]+)$",policy))
    radius=pn("GUARD_RADIUS"); h=pn("STANDING_HEIGHT")
    verify(radius>0.29 and h==1.74 and x==-8.75 and z==154.0,"expected source probe")
    actual,norm=support(x,z)
    verify(actual==6.5 and norm==1 and pn("START_SUPPORT_Y")==actual and
           [x,round(actual+pn("START_FOOT_LIFT"),6),z]==contract["candidate_new_boot"]["feet_xyz"],"exact support and lift")
    corners=[(x+i,z+j) for i,j in itertools.product((-6,0,6),repeat=2)]
    verify(all(support(a,b)==(6.5,1.0) for a,b in corners),"flat 6m legacy grid")
    # Ground sources known from stock. Conservative boxes are larger horizontally
    # than shell, garden fence/trunks and outdoor benches, after quarter-turn.
    ahead(sett,"node.rotation.y = -PI/2 if center.x<site_center.x else PI/2",
          "Vector3(side*8.35,0,-11.7)","Vector3(.28,2.2,.28)","Vector3(x,0,-10.1)")
    rocks=src["game/main.gd"]
    verify("rng.randf_range(-1.5,82.0)" in rocks and "diameter*0.44" in rocks and
           "Vector4(9, 30, 0.9, 0.8)" in src["game/nature.gd"],"site-specific legacy shore prop ranges")
    centers=[(-26,132),(26,132),(-26,174),(26,174)]
    plots=[(cx-14,cz-10,cx+14,cz+10) for cx,cz in centers]
    vehicles=[(-17,132),(-17,174)]
    stream_text=select(r"(?s)^const STREAM := \[(.*?)\]\nconst BASE_LANDMARKS",rural)
    stream=[(float(a),float(c)) for a,b,c in re.findall(r"Vector3\(([-.0-9]+),([-.0-9]+),([-.0-9]+)\)",stream_text)]
    verify(len(stream)==20,"stock stream chain")
    output={}
    east=[(x,z),(0,154)]
    def branch(delta):
        hinge=154+28*delta
        return [(x,z),(-10,154+6*delta),(-10,hinge),
                *[(-10*math.cos(math.pi*i/72),hinge+delta*10*math.sin(math.pi*i/72)) for i in range(1,37)],
                (0,205 if delta>0 else 108)]
    for k,path in (("center",east),("north",branch(+1)),("south",branch(-1))):
        p=list(path_points(path)); supports=[support(a,b) for a,b in p]
        margin=min(rect_gap(a,b,r) for a,b in p for r in plots)-radius-.01501
        cars=min(math.dist(q,v) for q in p for v in vehicles)-3.25-radius-.01501
        water=min(seg_gap(q,a,b) for q in p for a,b in zip(stream,stream[1:]))-1.65-radius-.01501
        deepest=min(s[0] for s in supports); worst=max(math.degrees(math.acos(min(1.,s[1]))) for s in supports)
        verify(margin>1.6 and cars>3 and water>80 and worst<4 and deepest>6,"independent source paths")
        output[k]={"length_m":round(sum(math.dist(a,b) for a,b in zip(path,path[1:])),5),
                   "samples_3cm":len(p),"min_ground_height_m":round(deepest,7),"max_sampled_slope_deg":round(worst,5),
                   "minimum_static_guard_gap_m":round(margin,6),"parked_vehicle_guard_gap_m":round(cars,6),
                   "stream_guard_gap_m":round(water,6)}
    negatives={
        "legacy_water_rocks_exclusion_is_nontrivial":support(0,0)[0]<6.,
        "near_house_plot_control":rect_gap(-22,132,plots[0])<=radius,
        "movable_collider_at_spawn_requires_native_block":rect_gap(x,z,(x-.08,z-.08,x+.08,z+.08))<=radius,
        "near_scope_boundary_requires_native_handoff":not (-120+6<x<120-6 and -24+6<213<216-6)}
    verify(all(negatives.values()),"geometry control")
    return {"world_feet_xyz":[x,round(actual+pn("START_FOOT_LIFT"),6),z],
            "actual_floor_y_m":actual,"source_triangle_normal_y":norm,
            "physical_xz_cell_triangles":grid(x,z),"six_metre_plateau_grid_probes":len(corners),
            "static_controlled_paths":output,"negative_controls":negatives,
            "active_physics_or_dynamic_agents_tested":False}


def scalar_storage(adapter):
    """Replay actual accepted narrow GDScript bodies over inert metadata; no filesystem save payloads."""
    env={}
    for k in ("CHECKPOINT_NAME","CHECKPOINT_ROOT","LEGACY_LIFE_MEMORY","LEGACY_VILLAGE_MEMORY"):
        env[k]=select(r'^const '+k+r' := "([^"]+)"$',adapter)
    constants=set(env)
    methods={"get","open","list_dir_begin","copy","append","get_next","lower","current_is_dir","is_link",
             "list_dir_end","dir_exists","file_exists"}
    py_allowed=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.Expr,ast.If,ast.For,ast.While,ast.Return,
                ast.Name,ast.Load,ast.Store,ast.Constant,ast.Call,ast.Attribute,ast.Compare,ast.Add,ast.BinOp,ast.Mod,
                ast.NotEq,ast.Eq,ast.Gt,ast.AugAssign,ast.In,ast.NotIn,ast.UnaryOp,ast.Not,ast.BoolOp,ast.And,ast.Or,ast.Assign,ast.List)
    def translated(name,args):
        body=block(adapter,name)
        body=re.sub(r"(?m)^(\s*)var (\w+)(?:: \w+)?\s*:?=\s*",r"\1\2 = ",body)
        body=re.sub(r"\b([A-Za-z_]+)\.is_empty\(\)",r"empty(\1)",body)
        body=body.replace('str(checkpoint.get("_disk_error")).is_empty()', 'empty(str(checkpoint.get("_disk_error")))')
        body=re.sub(r"\.duplicate\(\)",".copy()",body)
        body=body.replace(".to_lower()",".lower()").replace("pending is Dictionary","isinstance(pending,dict)")
        body=re.sub(r"\b(null|true|false)\b",lambda m:{"null":"None","true":"True","false":"False"}[m[1]],body)
        t=ast.parse(f"def {name}({args}):\n"+body)
        for n in ast.walk(t):
            verify(isinstance(n,py_allowed),("unexpected static AST node",ast.dump(n)))
            if isinstance(n,ast.Call) and isinstance(n.func,ast.Name):
                verify(n.func.id in {"_checkpoint_name","empty","range","str","isinstance"},"unapproved metadata scalar")
            if isinstance(n,ast.Attribute):
                verify(n.attr in methods|{"include_hidden","include_navigational"},"unapproved metadata field "+n.attr)
        return t
    current={}; traces=[]
    class Checkpoint:
        def __init__(self,path,disk="",blocked=False,pending=None):
            self.data={"path":path,"_disk_error":disk,"_restore_blocked":blocked,"_pending":{} if pending is None else pending}
        def get(self,key):return self.data.get(key)
    class Dir:
        include_hidden=False
        include_navigational=False
        @staticmethod
        def open(path):
            verify(path=="user://","noncanonical mock save path")
            traces.append("open_metadata_root")
            return Dir() if current["open_ok"] else None
        def list_dir_begin(self):
            verify(self.include_hidden and self.include_navigational,"metadata alias filtering before list")
            traces.append("begin_metadata_listing")
            self.i=iter(current["rows"])
            return 0 if current["list_ok"] else 71
        def list_dir_end(self):
            traces.append("end_metadata_listing")
        def get_next(self):
            self.at=next(self.i,"")
            return self.at
        def current_is_dir(self):return current["kinds"].get(self.at)=="dir"
        def is_link(self,p):return current["kinds"].get(p)=="link"
        def dir_exists(self,p):return current["kinds"].get(p)=="dir"
        def file_exists(self,p):return current["kinds"].get(p) in {"file","special","link"}
    class Files:
        @staticmethod
        def file_exists(path):
            verify(path.startswith("user://") and "/" not in path[7:],"unsafe file probe")
            return current["kinds"].get(path[7:]) in {"file","link"}
    env.update(__builtins__={},empty=lambda x:not bool(x),str=str,range=range,isinstance=isinstance,
               dict=dict,DirAccess=Dir,FileAccess=Files,OK=0)
    for nm,args in (("_checkpoint_name","path,mode"),("_slot_status","checkpoint,mode")):
        code=translated(nm,args)
        exec(compile(code,f"review-source-{nm}","exec"),env)
    cases=0
    def assert_case(expect,path,mode,*,rows=None,kinds=None,open_ok=True,list_ok=True,disk="",blocked=False,pending=None):
        nonlocal cases
        current.clear(); traces.clear()
        kinds=kinds or {}; current.update(rows=tuple(rows if rows is not None else [".","..",*kinds]),
            kinds={".":"dir","..":"dir",**kinds},open_ok=open_ok,list_ok=list_ok)
        r=env["_slot_status"](Checkpoint(path,disk,blocked,pending),mode)
        verify(r==expect,(r,expect,path,mode,kinds,rows,open_ok,list_ok))
        if list_ok and "begin_metadata_listing" in traces:
            verify(traces.count("begin_metadata_listing")==traces.count("end_metadata_listing")==1,"single complete directory stream")
        cases+=1
    default="OROM-world-v2.save"
    clean_names=[default]+[f"OROM-world-v2-slot-{i:02}.save" for i in range(1,9)]
    odd_names=["",default.upper(),"../../"+default,"folder/"+default,"OROM-world-v2-slot-00.save",
               "OROM-world-v2-slot-09.save","OROM-world-v2-slot-1.save","OROM-world-v2-slot-01.save.tmp"]
    for mode,name in itertools.product(("default","create_distinct_new_slot","continue_selected","bad"),clean_names+odd_names):
        allowed=(mode=="default" and name==default) or (mode=="create_distinct_new_slot" and name in clean_names[1:]) or (
                 mode=="continue_selected" and name in clean_names)
        assert_case("empty" if allowed else "unknown","user://"+name,mode)
    for name,mode in ((default,"default"),(clean_names[1],"create_distinct_new_slot"),(clean_names[3],"continue_selected")):
        root="user://"+name
        for suffix,kind in itertools.product((""," .unused",".bak",".tmp",".rejected"),("file","link","dir","special")):
            if suffix==" .unused": expect="empty"
            elif kind!="file":expect="preserve"
            else:expect="checkpoint" if suffix in ("",".bak") else "preserve"
            assert_case(expect,root,mode,kinds={name+suffix:kind})
            if suffix!=" .unused":
                assert_case("preserve",root,mode,kinds={(name+suffix).swapcase():kind})
        assert_case("unknown",root,mode,list_ok=False)
        assert_case("unknown",root,mode,open_ok=False)
        assert_case("unknown",root,mode,rows=[".",".."],kinds={name:"file"})
        assert_case("unknown",root,mode,rows=["."])
        assert_case("unknown",root,mode,rows=[".",".."]+[f"unrelated-{i}" for i in range(4096)])
        assert_case("preserve",root,mode,disk="interrupted_world_save")
        assert_case("preserve",root,mode,blocked=True)
        assert_case("preserve",root,mode,pending={"old":"PRESERVE_OPAQUE"})
    for sidecar in (env["LEGACY_LIFE_MEMORY"],env["LEGACY_VILLAGE_MEMORY"]):
        assert_case("preserve","user://"+default,"default",kinds={sidecar:"file"})
        assert_case("preserve","user://"+default,"default",kinds={sidecar.swapcase():"file"})
        assert_case("empty","user://"+clean_names[1],"create_distinct_new_slot",kinds={sidecar:"file"})
    return cases

def main():
    ap=argparse.ArgumentParser(); ap.add_argument("--package",required=True,type=Path); ap.add_argument("--stock",required=True,type=Path)
    a=ap.parse_args()
    def snapshot():
        return {str(p.relative_to(a.package)):sha(p.read_bytes()) for p in sorted(a.package.rglob("*")) if p.is_file()}
    frozen=snapshot()
    contract=json.loads(tx(a.package,"handoff/contract.json"))
    hist=contract["historical_source"]; req=contract["request"]
    verify(hist["head"]==HEAD and hist["tree"]==TREE and hist["not_current"] and
           req["owner_transfer_commit"]==OWNER and contract["production_ready"] is False and contract["native"] is False,
           "source-only fingerprints")
    locks=json.loads(tx(a.package,"handoff/stock-source-lock.json"))
    if "source" in locks:
        verify(locks["commit"]==HEAD and locks["tree"]==TREE,"bounded public source lock")
        locks={row["path"]:row["sha"] for row in locks["source"]}
    elif "files" in locks: locks=locks["files"]
    verify(isinstance(locks,dict),"source blob lock")
    src={}
    for p,entry in locks.items():
        if not p.endswith((".gd",".tscn",".godot")):continue
        raw=(a.stock/p).read_bytes()
        if isinstance(entry,dict):
            expected=entry.get("blob",entry.get("oid",entry.get("git_blob")))
        else: expected=entry
        verify(blob(raw)==expected,"independent pristine stock Git frame "+p)
        src[p]=raw.decode()
    verify(len(src)>=37,"locked historical source files")
    identity=tx(a.package,"game/village_identity.gd")
    policy=tx(a.package,"game/village_start_policy.gd")
    adapter=tx(a.package,"game/village_start_adapter.gd"); guide=tx(a.package,"handoff/INTEGRATION.md")
    verify([(m["site"],m["phone_point"],m["display"],tuple(m["position"]),m["rural_lan_index"],m["save_storage"])
           for m in contract["mapping"]]==SITES,"owner locale / stable IDs, coordinates, order")
    for key,title in zip(("SARBAND","BOGISTON","CHASHMASOR"),[x[2] for x in SITES]):
        verify(select(r'^const '+key+r' := "([^"]+)"$',identity)==title,"exact Unicode spelling")
    transformed=independent_patch(tx(a.package,"handoff/labels-only.patch"),src)
    for p,x in transformed.items():
        verify(without_labels(p,x)==without_labels(p,src[p]),"non-presentation delta in "+p)
        verify(blob(src[p].encode())==contract["preimages"][p],"historical overlay preimage")
    verify('"id":"village", "name":VillageIdentity.SARBAND, "position":Vector3(0,LEVEL,154)' in transformed["game/village_layout.gd"],
           "first existing phone marker")
    for oldslot in ['"id":"bogiston"','"id":"chashmasor"']:
        verify(oldslot in transformed["game/rural_layout.gd"],"existing rural IDs")
    ahead(src["game/rural_world.gd"],"for i in Rural.VILLAGES.size():","Rural.VILLAGES[i].id","func door_at","Rural.VILLAGES[site_index].id")
    ahead(src["game/world_save.gd"],'\"village_doors\":village_doors','func _finish_restore','value.player.position+Vector3.UP*.06',
          'game.player.yaw=float(value.player.yaw)','value.village_doors.size()','game.rural_world.receive_state')
    verify('OROM-world-v2.save' in src["game/world_save.gd"] and 'version!=2' in src["game/world_save.gd"],"unchanged checkpoint protocol")
    matrix={}
    for intent,role,slot in itertools.product(("new","continue","resume","","NEW"),
          ("offline","hosting","connecting","connected","error",""),("empty","checkpoint","preserve","unknown","")):
        got=symbolic_policy(policy,"decision",dict(intent=intent,role=role,slot=slot))
        by_role={"hosting":"lan_host_owned","connecting":"lan_guest_owned","connected":"lan_guest_owned"}
        if role in by_role: expected=by_role[role]
        elif role!="offline": expected="hold_unknown_authority"
        elif intent not in {"new","continue"}: expected="hold_unknown_intent"
        elif slot not in {"empty","checkpoint","preserve"}:expected="hold_unknown_storage"
        else:expected={("continue","checkpoint"):"checkpoint_owned",("continue","empty"):"no_checkpoint",
                       ("new","empty"):"probe_new_spawn",("new","checkpoint"):"hold_existing_checkpoint"}.get(
                        (intent,slot),"hold_preserve_checkpoint")
        verify(got==expected,("scalar",intent,role,slot,got,expected))
        matrix[got]=matrix.get(got,0)+1
    for a1,b1,c1 in itertools.product([False,True],repeat=3):
        expected=["wait_ground","hold_bad_support","hold_occupied","place_once"][next((i for i,z in enumerate((a1,b1,c1)) if not z),3)]
        verify(symbolic_policy(policy,"evidence_decision",dict(terrain_ready=a1,physical_support=b1,volume_clear=c1))==expected,
               "independent ground evidence decision")
    rt=block(adapter,"start_from_locked_boot"); slot=block(adapter,"_slot_status")
    ahead(rt,'Policy.decision(intent, role, "unknown")','if early != "hold_unknown_storage":','return early',"_slot_status",
          "if plan != \"probe_new_spawn\":","return plan","Engine.is_in_physics_frame()",
          "space.intersect_ray","_has_legacy_terrain","space.intersect_shape","_slot_status",
          "_placed = true","player.global_position = at")
    verify(rt.count("player.global_position =")==1 and "FileAccess.open(" not in adapter and
           "DirAccess.rename" not in adapter and "save_now(" not in adapter,"no persistence mutation seam")
    locksrc=block(adapter,"lock_resident_sidecar_before_attach")
    lockcheck=block(adapter,"has_checkpoint_only_resident_storage")
    ahead(locksrc,"actor.is_inside_tree()","actor.is_node_ready()","actor.get_parent()","res://game/living_world.gd",
          'actor.set("save_enabled", false)',"_locked_life = actor","res://game/village_residents.gd",
          'actor.set("save_enabled", false)',"_locked_village = actor")
    verify(all(t in lockcheck for t in ('game.get("life") == _locked_life','game.get("village") == _locked_village',
          '_locked_life.get("save_enabled") == false','_locked_village.get("save_enabled") == false')),
          "actual game resident sidecar owner identity")
    ahead(rt,"return early","has_checkpoint_only_resident_storage(game)","_slot_status",
          "space.intersect_shape","_slot_status","has_checkpoint_only_resident_storage(game)","_placed = true")
    observed={
        "sidecars_before_attach_and_same_instances_rechecked":True,
        "scoped_native_handoff_required":True,
        "metadata_api_can_hide_a_late_readdir_error":True,
        "directory_list_can_open_failure_as_empty":not bool(re.search(r"list_dir_begin\(\)\s*!=\s*OK",slot)),
        "no_reserved_link_refusal":"is_link(" not in slot,
        "legacy_duplicate_sidecars_lock_contract":all(k in guide for k in ("LivingWorld","VillageResidents","orom-life.cfg","OROM-village.json")),
        "requires_controls_disabled_before_probe":bool(re.search(r'controls\.get\("enabled"\)',rt)),
        "checkpoint_writer_under_offline_authority":'checkpoint.get("enabled") != false' in rt,
        "role_and_slot_repeat_before_motion":rt.count("_slot_status")>=2 and rt.count('lan.get("state")')>=2}
    def scope_ok():
        return not observed["directory_list_can_open_failure_as_empty"] and not observed["no_reserved_link_refusal"] and all(
            observed[k] for k in ("legacy_duplicate_sidecars_lock_contract","requires_controls_disabled_before_probe",
                                  "checkpoint_writer_under_offline_authority","role_and_slot_repeat_before_motion"))
    storage_cases=scalar_storage(adapter)
    g=geometry(src,policy,contract)
    verify(frozen==snapshot(),"candidate changed during verification")
    result={"state":"PASS_INDEPENDENT_SOURCE_NATIVE_HOLD" if scope_ok() else "HOLD_VILLAGE_GUARDS",
            "public_historical_head":HEAD,"public_historical_tree":TREE,
            "owner_transfer_commit":OWNER,"latest_recorded_owner_cut":req["latest_observed_ledger_commit"],
            "locked_public_source_files":len(src),"reviewed_files_sha256":frozen,
            "owner_mapping":[{"stable_site":m[0],"stable_phone_tag":m[1],"display_exact":m[2],"world_marker":m[3],
                              "rural_wire_index":m[4],"save_key":m[5]} for m in SITES],
            "independent_scalar_role_intent_slot_combinations":sum(matrix.values()),"scalar_state_counts":matrix,
            "scalar_physics_evidence_combinations":8,"independent_directory_control_count":storage_cases,"startup_guard_observations":observed,
            "source_geometry":g,"native":False,"no_private_j1_assets_or_checkpoints":True,
            "not_executed":["godot","scene/runtime","owner data","LAN network","exports/APK","CI","PR"]}
    print(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2))
if __name__=="__main__": main()
