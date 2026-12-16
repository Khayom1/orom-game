#!/usr/bin/env python3
"""Detached LR-113-D v1.1 lifecycle and whole-route replay. No Godot."""
import argparse
import ast
from collections import Counter
import hashlib
import importlib.util
import itertools
import json
import math
from pathlib import Path
import re
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
ARCHIVE_DIR="orom-lr113-mobile-npc-scheduling-budget"
PEER_DIR=ARCHIVE_DIR+"-peer"
ARCHIVE_MANIFEST="8aa426eb585b4726a5f6ed914715aa3a49782785ff2da3b58652bdcb3f45e976"
ARCHIVE_POLICY="3244b879e0b06cd590015384798fa5353847f1d72f6bb61976006581c60bbeaf"
ARCHIVE_RESULT="1cc480c625c37d7f1978fe36a56cfa048e0698f7751135770667b702e6f3a0cd"
PEER_SUMS="c22c8250e108f1f6f14083e17a94790adfb59b4adb60249ecd3706a061256242"
PEER_RESULT="e08377ba208f37a7c84390765583513af35dcf2099e46756007f4404faa89dcf"
PEER_SCRIPT="a9907bd8292b96255b84cdb51cf20c86f1ce5045d42cff12472271e8b426139b"
POLICY="7792fd2c0bc5df6306434b5499c30558b627f85b7b28c293d3d4ed55cf67251e"
RENDER_MANIFEST="c6af4594a13e2a4bc362a722705f4277df0e92985f82a79f5a6ff2de823fd5c8"
SITE_IDS=("bogiston","chashmasor")
CUT="\tif first.is_empty(): return result"
LIMITS={"MAX_ARCS":512,"MAX_NODES":128}
MEMBERS=("_generations","_same_topology","_retire","_current_generation","_valid_readonly_graph",
         "_build_buffers","_intact_buffers","freeze_graph_copy")
METHOD_PARAMS={
    "_same_topology":"self,record,data","_retire":"self,record",
    "declare_generation":"self,site_id,previous,data,reseed=False",
    "invalidate_generation":"self,site_id,generation","_current_generation":"self,site_id,generation,data",
    "freeze_graph_copy":"self,data","_valid_readonly_graph":"self,data","_build_buffers":"self,data,generation",
    "_intact_buffers":"self,record","prepare_generation":"self,site_id,generation,data",
    "route":"self,site_id,generation,live_data,origin,goal_id",
}

def need(ok,msg):
    if not ok:
        raise ValueError(msg)

def sha(b):
    return hashlib.sha256(b).hexdigest()

def read(path,digest=None):
    need(path.is_file() and path.absolute()==path.resolve() and path.stat().st_size<2_000_000,"noncanonical file "+str(path))
    b=path.read_bytes()
    need(digest is None or sha(b)==digest,"unexpected preimage "+str(path))
    return b

def module(path,digest,name):
    read(path,digest)
    spec=importlib.util.spec_from_file_location(name,path)
    obj=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=obj
    spec.loader.exec_module(obj)
    return obj

def evidence(args):
    args.candidate=args.shared/ARCHIVE_DIR
    pd=args.shared/PEER_DIR
    read(args.candidate/"freeze-manifest.json",ARCHIVE_MANIFEST)
    old_body=read(args.candidate/"game/lr113_far_route_budget/far_route_budget.gd",ARCHIVE_POLICY)
    read(args.candidate/"source-replay.json",ARCHIVE_RESULT)
    frozen_peer=read(pd/"independent-npc-budget-result.json",PEER_RESULT)
    sums=read(pd/"SHA256SUMS",PEER_SUMS)
    for line in sums.decode().splitlines():
        h,n=line.split("  ")
        need(Path(n).name==n,"old peer direct canonical path")
        read(pd/n,h)
    old_peer=module(pd/"review_npc_budget.py",PEER_SCRIPT,"lr113_npc_original_peer")
    read(args.shared/"orom-lr113-mobile-render-budget-source/freeze-manifest.json",RENDER_MANIFEST)
    m,prior,prior_result=old_peer.load(args)
    need(prior.encode()==old_body,"raw original helper from archived peer")
    _,exact,census=old_peer.stock(args,m,prior_result)
    need(json.loads(frozen_peer)["verified_stock_paths"]==census,"source scope checksum")
    need(prior_result["named_check_count"]==42 and sum(t["simulated_queries"] for t in prior_result["measurements"])==2228,
         "prior author round remains unchanged")
    return m,old_peer,prior,prior_result,exact,census

def lower(m,body,params,namespace):
    # Limited grammar lower for this digest-pinned, grammar-parsed detached source.
    body=re.sub(r"\\\n\s*"," ",body)
    body=re.sub(r"\bfrom\b","origin",body)
    body=re.sub(r"(?m)^(\t+)var (\w+)\s*:\s*[\w\[\]]+\s*=\s*",r"\1\2 = ",body)
    body=re.sub(r"(?m)^(\t+)var (\w+)\s*:=\s*",r"\1\2 = ",body)
    body=re.sub(r"(?m)^(\t+)for (\w+): \w+ in ",r"\1for \2 in ",body)
    body=body.replace("RefCounted.new()","Cap()")
    body=body.replace("pending.sort_custom(func(a,b): return costs[a]<costs[b])","pending.sort(key=lambda item: costs[item])")
    body=body.replace(".pop_front()",".pop(0)").replace("result.push_front(","result.insert(0,")
    body=re.sub(r"(?m)^(\t+)record\.(retired|snapshot|cache)=",r'\1record["\2"]=',body)
    body=re.sub(r"\b(\w+) is int\b",r"is_gd_int(\1)",body)
    body=re.sub(r"\b(\w+) is (Dictionary|Array|String|Vector3|PackedVector3Array|PackedFloat64Array)\b",r"isinstance(\1,\2)",body)
    tokens={"true":"True","false":"False","null":"None"}
    body=re.sub(r"\b(true|false|null)\b",lambda v:tokens[v[1]],body)
    body=re.sub(r"(?<![\w.])("+"|".join(sorted(MEMBERS,key=len,reverse=True))+r")\b",r"self.\1",body)
    tree=ast.parse("def run("+params+"):\n"+body)
    tree=m.SyntheticLiterals().visit(tree)
    ast.fix_missing_locations(tree)
    allowed=set("Cap PackedVector3Array PackedFloat64Array maxf clampf float range is_finite is_same is_gd_int isinstance D A S".split())
    attrs=set(MEMBERS)|set("size has get is_empty is_read_only is_finite length_squared distance_squared_to dot append clear distance_to sort pop insert make_read_only".split())
    for item in ast.walk(tree):
        need(not isinstance(item,(ast.Import,ast.ImportFrom,ast.Try,ast.With,ast.Global,ast.Nonlocal,ast.Delete)),"unsupported statements")
        if isinstance(item,ast.Attribute):
            need(not item.attr.startswith("__"),"reflective source")
        if isinstance(item,ast.Call):
            callee=item.func
            need((isinstance(callee,ast.Name) and callee.id in allowed) or (isinstance(callee,ast.Attribute) and callee.attr in attrs),
                 "unmodeled call "+ast.dump(callee))
    env=dict(namespace)
    exec(compile(tree,"<pinned generation-only source projection>","exec"),env)
    return env["run"]

def runtime(m,src):
    class PackedVector3Array(m.A):
        def __init__(self,values=()):
            super().__init__(values,kind="packed_vec3")
    class PackedFloat64Array(m.A):
        def __init__(self,values=()):
            super().__init__(values,kind="packed_f64")
    class Cap:
        def __init__(self):
            m.tick("logical_token.allocate")
    def same(a,b):
        m.tick("identity.compare")
        return a is b
    def level_int(a):
        return type(a) is int
    namespace={"__builtins__":{"range":range,"float":float,"isinstance":isinstance},
               "INF":math.inf,"D":m.D,"A":m.A,"S":m.S,"Dictionary":m.D,"Array":m.A,"String":str,
               "Vector3":m.V,"maxf":max,"clampf":lambda x,a,b:max(a,min(x,b)),"is_finite":math.isfinite,
               "is_same":same,"is_gd_int":level_int,"SITE_IDS":SITE_IDS,"PackedVector3Array":PackedVector3Array,
               "PackedFloat64Array":PackedFloat64Array,"Cap":Cap,**LIMITS}
    class Fixture:
        def __init__(self):
            self._generations=m.D()
    for name,args in METHOD_PARAMS.items():
        setattr(Fixture,name,lower(m,m.func(src,name),args,namespace))
    route=m.func(src,"route")
    Fixture.seed=lower(m,route[:route.index(CUT)]+"\treturn first,second,projection,best\n",METHOD_PARAMS["route"],namespace)
    return Fixture,PackedVector3Array,PackedFloat64Array

def source_checks(args,m,policy,stock,old_policy,mark):
    text=policy.decode()
    m.parser_proof(args.parser_dir,text,mark)
    mark("registrable sites exactly match two source villages",tuple(m.scan_sites(stock["rural_layout"]))==SITE_IDS and
         'const SITE_IDS := ["bogiston","chashmasor"]' in text)
    life=stock["rural_life"]
    mark("only detached far seed under unchanged stock far gating",
         "#90" not in m.func(text,"route") and "if not near:_advance_far(value,delta)" in m.func(life,"_simulate_step") and
         "Anchors.route(anchors[value.site],value.position,str(goal.id))" in m.func(life,"_advance_far"))
    mark("original readonly copy and validation byte-identical",
         all(m.func(text,k)==m.func(old_policy,k) for k in ("freeze_graph_copy","_valid_readonly_graph")))
    o=m.func(stock["rural_anchors"],"route");a=m.func(text,"route")
    mark("same complete Dijkstra and waypoints byte-for-byte",o[o.index(CUT):]==a[a.index(CUT):])
    mark("same edge order, cutoff, and f64 scalar storage",
         all(x in text for x in ("for a: String in nodes:","for b: String in edges[a]:","if a>b: continue",
             "maxf(.001,span.length_squared())","if distance<best:","PackedFloat64Array()",
             "(from-start).dot(span)/denominators[index]")))
    mark("source has no engine mount, timer, callback, asset, viewport, or save use",
         not re.search(r"\b(add_child|create_timer|set_process|FileAccess|ResourceLoader|load|preload|instantiate|Engine|PhysicsServer3D|Time|rpc|get_viewport|await|call_deferred)\b",
                       "\n".join(xs.split("#",1)[0] for xs in text.splitlines())))
    mark("retirement clears cache and snapshot and never rewrites the stock graph",
         all(x in m.func(text,"_retire") for x in ("record.retired=true","record.snapshot=null","record.cache=null")) and
         not re.search(r"(?m)^\s*(data|live_data|nodes\[\w+\]|edges\[\w+\])\s*=",m.func(text,"declare_generation")))
    mark("generation identity before topology check; same exact site code in preparation and query",
         m.ordered(m.func(text,"_current_generation"),"_generations.get(site_id)","is_same(generation,record.token)",
         "_same_topology(record,data)","_retire(record)") and
         "_current_generation(site_id,generation,data)" in m.func(text,"prepare_generation") and
         "_current_generation(site_id,generation,live_data)" in a)
    return sha(o[o.index(CUT):].encode())

def lifecycle(m,F,Pv,Pd,old_full,old_builder,old_copy,mark):
    V=m.V;S=m.S;D=m.D;A=m.A
    a,b=SITE_IDS
    q=V(.5,34,0);goal=S("c")
    def live(end=3):
        return m.graph({"a":V(0,34,0),"b":V(3,34,0),"c":V(3,34,end)},
                       {"a":["b"],"b":["a","c"],"c":["b"]},readonly=False,inner=False,ro_lists=False)
    def ready(reg,site,g,prior=None,reseed=False):
        t=reg.declare_generation(site,prior,g,reseed)
        need(t is not None and reg.prepare_generation(site,t,g),"authorized model registration")
        return t
    def fallback(reg,t,graph,point=q,target=goal,site=a):
        checked=reg.route(site,t,graph,point,target)
        return (checked if checked is not None else old_full(graph,point,target)),checked is None
    reg=F();current=live();no=object()
    mark("unregistered or unknown site and fresh/unsupplied capability never reads or mints on route",
         reg.route(a,None,current,q,goal) is None and reg.route("missing",no,current,q,goal) is None and
         not reg.prepare_generation(a,no,current) and not reg.invalidate_generation(a,no) and
         reg.declare_generation(a,no,current) is None and reg.declare_generation("missing",None,current) is None and
         reg.declare_generation(a,None,current,True) is None and len(reg._generations)==0)
    token=reg.declare_generation(a,None,current)
    mark("pending token is not a route and falls back to exact current stock",
         token is not None and fallback(reg,token,current)==(old_full(current,q,goal),True))
    mark("first preparation succeeds under the offered per-site token",
         reg.prepare_generation(a,token,current))
    record=reg._generations[a];cache=record.cache;prior_snapshot=record.snapshot
    prior=reg.route(a,token,current,q,goal)
    mark("permitted route equals stock and identity/read-only state is unchanged",
         prior==old_full(current,q,goal) and prior and tuple(prior[-1].p)==(3.0,34.0,3.0) and
         not current.is_read_only() and not current.nodes.is_read_only() and not current.edges["a"].is_read_only())
    stable=[]
    for width,height in ((2340,1080),(1280,720),(1080,2340)):
        (_,yes),ops=m.measured(lambda:(reg.declare_generation(a,token,current),reg.prepare_generation(a,token,current)))
        stable.append([width,height])
        need(yes and record.cache is cache and record.snapshot is prior_snapshot and
             reg.declare_generation(a,token,current) is token and reg.route(a,token,current,q,goal)==prior and
             not any(k.endswith(".allocate") or k=="span_length_squared" for k in ops),"stable same generation no duplicate setup")
    mark("stable repeated activation/preparation creates no duplicate token, copy or prepared geometry",
         len(stable)==3 and reg.declare_generation(a,None,current) is None and reg._generations[a] is record)
    second=live(6); t2=ready(reg,b,second); foreign=F(); tx=ready(foreign,a,current)
    token_probes=(None,no,"bogiston",7,True,A([token]),A([token,t2]),D({"one":token,"two":t2}),t2,tx)
    for x in token_probes:
        different=live(9)
        need(reg.route(a,x,different,q,goal) is None and not reg.prepare_generation(a,x,different) and
             not reg.invalidate_generation(a,x) and reg.declare_generation(a,x,different) is None and
             reg.route(a,token,current,q,goal)==prior and reg.route(b,t2,second,q,goal)==old_full(second,q,goal),
             "wrong/foreign/plural token cannot mint/retire or damage either site")
    mark("wrong, cross-registry, cross-site, multiple and absent token controls fail before identity invalidation",len(token_probes)==10)
    # Recreate the exact v1 old retained snapshot; demonstrate v1.1 does
    # not make the false claim that a private in-place mutation is observable.
    old_ref=old_copy(current);old=old_builder()
    need(old.prepare(old_ref) and old.way(old_ref,q,goal)==prior,"old single snapshot control")
    mark("explicit before-write invalidation retires same-root old route and cache synchronously",
         reg.invalidate_generation(a,token) and record.retired and record.cache is None and record.snapshot is None and
         reg.route(a,token,current,q,goal) is None and not reg.prepare_generation(a,token,current) and
         reg.declare_generation(a,token,current) is None and not reg.invalidate_generation(a,token))
    current.nodes[S("c")]=V(3,34,4)
    current.nodes[S("d")]=V(4,34,4)
    current.edges[S("c")].append(S("d"))
    current.edges[S("d")]=A([S("c")])
    fresh=old_full(current,q,goal)
    mark("old source fallback reproduced and v1.1 held even if given old capability and old frozen handle",
         old.way(old_ref,q,goal)==prior and tuple(fresh[-1].p)==(3.0,34.0,4.0) and
         reg.route(a,token,old_ref,q,goal) is None and reg.route(a,token,prior_snapshot,q,goal) is None and
         fallback(reg,token,current)==(fresh,True))
    fresh_token=reg.declare_generation(a,token,current,True)
    mark("explicit same-root reseed mints fresh token only; preparation adopts changed current deep snapshot",
         fresh_token is not None and fresh_token is not token and reg.route(a,fresh_token,current,q,goal) is None and
         reg.prepare_generation(a,fresh_token,current) and reg.route(a,fresh_token,current,q,goal)==fresh and
         reg._generations[a].snapshot is not prior_snapshot and
         not reg.invalidate_generation(a,token) and reg.declare_generation(a,token,old_ref,True) is None and
         reg.route(b,t2,second,q,goal)==old_full(second,q,goal))
    fresh_record=reg._generations[a]
    new_root=live(5)
    new_token=reg.declare_generation(a,fresh_token,new_root)
    mark("direct topology replacement immediately retires old cache before preparing the next root",
         new_token is not None and new_token is not fresh_token and fresh_record.retired and fresh_record.cache is None and
         reg.route(a,fresh_token,current,q,goal) is None and reg.route(a,new_token,new_root,q,goal) is None and
         reg.prepare_generation(a,new_token,new_root) and reg.route(a,new_token,new_root,q,goal)==old_full(new_root,q,goal))
    # No external owner authority: an omitted in-place notification cannot
    # be inferred from three still-identical Dictionary backing stores.
    unannounced=live(); u=F(); ut=ready(u,a,unannounced)
    uold=u.route(a,ut,unannounced,q,goal)
    unannounced.nodes[S("c")]=V(3,34,8)
    mark("unsignaled same-identity mutation documents the unresolved owner notification boundary",
         u.route(a,ut,unannounced,q,goal)==uold and old_full(unannounced,q,goal)!=uold)
    fixed=ready(u,a,unannounced,ut,True)
    need(u.route(a,ut,unannounced,q,goal) is None and u.route(a,fixed,unannounced,q,goal)==old_full(unannounced,q,goal),
         "observable reseed resolves supported caller model only")
    for key in ("root","nodes","edges"):
        g=live();f=F();t=ready(f,a,g);r=f._generations[a];snapshot=r.snapshot
        # Equal contents still do not have the same backing identity.
        changed=live() if key=="root" else g
        if key!="root":
            g[key]=D(g[key])
        mark("correct token plus unexpected "+key+" identity retires record and does not accept its prior snapshot",
             f.route(a,t,changed,q,goal) is None and r.retired and r.cache is None and f.route(a,t,g,q,goal) is None and
             f.route(a,t,snapshot,q,goal) is None and not f.prepare_generation(a,t,g))
        nt=ready(f,a,changed,t)
        need(nt is not t and f.route(a,nt,changed,q,goal)==old_full(changed,q,goal) and f.route(a,t,g,q,goal) is None,
             "refresh after measured identity mismatch")
    # Prepare-side mismatch must retire before any prior route becomes visible.
    g=live();f=F();t=f.declare_generation(a,None,g)
    mark("pending preparation against another graph identity retires and cannot be resumed using the old root",
         not f.prepare_generation(a,t,live()) and f._generations[a].retired and
         not f.prepare_generation(a,t,g) and f.route(a,t,g,q,goal) is None)
    # One known site can have a bad current graph without harming the other.
    form=live();form.edges["b"].pop()
    healthy=reg._generations[b].cache
    rejected=reg.declare_generation(a,new_token,form)
    mark("refresh of asymmetric topology retires before publish and keeps the other site operational",
         rejected is not None and not reg.prepare_generation(a,rejected,form) and
         reg._generations[a].cache is None and reg._generations[a].snapshot is None and
         reg.route(a,new_token,new_root,q,goal) is None and reg._generations[b].cache is healthy)
    form.edges["b"].append(S("c"))
    mark("corrected topology is still blocked until explicit new generation and revalidation",
         not reg.prepare_generation(a,rejected,form) and reg.declare_generation(a,rejected,form) is None)
    reset=ready(reg,a,form,rejected,True)
    mark("clean repaired generation stages and routes normally",reg.route(a,reset,form,q,goal)==old_full(form,q,goal))
    # A complete nonfinite span and partially built normal edge never publish
    # or reactivate another epoch's cache.
    if m.PRECISION==64:
        overflow=live(1e200)
        fail=reg.declare_generation(a,reset,overflow)
        mark("secondary packed span overflow never publishes partial buffers and previous generation remains retired",
             fail is not None and not reg.prepare_generation(a,fail,overflow) and
             reg._generations[a].snapshot is None and reg._generations[a].cache is None and
             reg.route(a,reset,form,q,goal) is None and reg.route(a,fail,overflow,q,goal) is None)
    graph=live();r=F();t=ready(r,a,graph);current_slot=r._generations[a]
    empties=((q,S("missing")),(V(math.nan,34,0),goal))
    mark("ordinary no-goal and nonfinite-origin results remain valid empty outputs, not fallback",
         all(fallback(r,t,graph,point,target)==(old_full(graph,point,target),False)==([],False)
             for point,target in empties) and not current_slot.retired)
    isolated=m.graph({"a":V(0,34,0)},{"a":[]},readonly=False,inner=False,ro_lists=False)
    ti=ready(r,b,isolated)
    mark("zero legitimate seeds gives stock empty and does not fail buffer shape",fallback(r,ti,isolated,q,S("a"),b)==([],False))
    mark("wrong capability triggers fallback even if stock itself returns empty",fallback(r,no,graph,q,S("missing"))==([],True))
    # A true privileged memory/direct caller bypass is outside the design.
    mismatch=[]
    def inject(label,change,via_prepare=False):
        g=live();f=F();cross=F();t=ready(f,a,g);peer_t=ready(cross,b,g)
        other=cross._generations[b].cache
        slot=f._generations[a];good=slot.cache
        change(slot,good,other)
        if via_prepare:
            result=not f.prepare_generation(a,t,g)
        else:
            result=f.route(a,t,g,q,goal) is None
        need(result and slot.retired and slot.cache is None and slot.snapshot is None and
             f.route(a,t,g,q,goal) is None and not f.prepare_generation(a,t,g) and
             cross.route(b,peer_t,g,q,goal)==old_full(g,q,goal),"invalid injected private buffer "+label)
        mismatch.append(label)
    def replace(slot,cache,extra,remove=None,lock=True):
        d=D(cache)
        if remove is not None: del d[remove]
        for k,v in extra.items(): d[k]=v
        if lock:d.make_read_only()
        slot["cache"]=d
    inject("truncate_packed_start",lambda s,c,_:c.starts.pop())
    inject("truncate_packed_span",lambda s,c,_:c.spans.pop(),True)
    inject("truncate_denominator",lambda s,c,_:c.denominators.pop())
    inject("simulated_internal_end_index_loss",lambda s,c,_:list.pop(c.end_ids))
    inject("simulated_internal_begin_index_loss",lambda s,c,_:list.pop(c.begin_ids))
    inject("all_five_shortened_preserves_mutual_lengths",lambda s,c,_:(
        list.clear(c.end_ids),list.clear(c.begin_ids),c.starts.clear(),c.spans.clear(),c.denominators.clear()))
    inject("wrong_denominator_type_same_length",lambda s,c,_:replace(s,c,{"denominators":Pv(c.denominators)}))
    inject("wrong_start_type_same_length",lambda s,c,_:replace(s,c,{"starts":A(c.starts)}))
    inject("wrong_container_type",lambda s,c,_:s.__setitem__("cache",A([c])))
    inject("unfrozen_bundle",lambda s,c,_:replace(s,c,{},lock=False))
    inject("wrong_identifier_array_mutability_same_length",lambda s,c,_:replace(s,c,{"begin_ids":A(c.begin_ids)}))
    inject("missing_header",lambda s,c,_:replace(s,c,{},remove="count"))
    inject("wrong_scalar_buffer_missing",lambda s,c,_:replace(s,c,{},remove="denominators"))
    inject("boolean_count_not_an_int_variant",lambda s,c,_:replace(s,c,{"count":True}))
    inject("over_bound_count",lambda s,c,_:replace(s,c,{"count":257}))
    inject("wrong_epoch_stamp",lambda s,c,o:replace(s,c,{"token":o.token}))
    inject("wrong_snapshot_same_length",lambda s,c,o:replace(s,c,{"graph":o.graph}))
    inject("wrong_whole_cache_same_length",lambda s,c,o:s.__setitem__("cache",o))
    # These controls bypass the closed bundle API and replace its stamped
    # snapshot coherently to test the graph type/read-only boundary directly.
    def bad_snapshot(slot,cache,snapshot):
        slot["snapshot"]=snapshot
        replace(slot,cache,{"graph":snapshot})
    inject("coherently_missing_internal_snapshot",lambda s,c,_:bad_snapshot(s,c,None))
    inject("coherently_writable_internal_snapshot",lambda s,c,_:bad_snapshot(s,c,D(c.graph)))
    mark("wrong and truncated cache challenges return null, retire once and never yield false empty or projected index fault",len(mismatch)==20)
    return {"original_old_frozen_endpoint":prior[-1].p,"updated_current_stock_endpoint":fresh[-1].p,
            "registered_stale_frozen_handle_routes_after_rotation":0,"wrong_capability_values":len(token_probes),
            "modeled_private_buffer_controls":mismatch,"ordinary_empty_has_no_fallback":True,
            "same_identity_unsignaled_in_place_edit_remains_owner_responsibility":True,
            "synthetic_window_size_not_a_generation":stable}

def budget(m,p,F,stock,prior_receipt,old_seed,old_full,mark):
    sites=m.scan_sites(stock["rural_layout"]);roster=m.scan_profile(stock["rural_profiles"])
    result={}
    for bits,site in itertools.product((32,64),SITE_IDS):
        m.PRECISION=bits
        g=m.full_graph(site,sites[site],stock["rural_anchors"])
        f,constructed=m.measured(F)
        t,register=m.measured(lambda:f.declare_generation(site,None,g))
        ok,prepare=m.measured(lambda:f.prepare_generation(site,t,g))
        need(ok,"fixture exact stock graph lowered and prepared")
        record=f._generations[site];cache=record.cache
        need(len(g.nodes)==80 and len(cache.starts)==79 and all(cache.denominators[i]>=.001 for i in range(79)),
             "exact 80/79 and positive span clamps")
        need(list(zip(cache.begin_ids,cache.end_ids))==[(a,b) for a in g.nodes for b in g.edges[a] if a<=b],
             "authored original node and adjacency insertion orientation")
        rolling=hashlib.sha256()
        cases=m.fixed_queries(g)
        for at,goal in cases:
            x=old_seed(g,at,goal); y=f.seed(site,t,g,at,goal)
            n=f.route(site,t,g,at,goal)
            need(x==y and old_full(g,at,goal)==n,"complete parity")
            rolling.update((json.dumps((x[0],x[1],x[2].p,x[3],tuple(v.p for v in n)),
               sort_keys=True,allow_nan=False,separators=(",",":"))+"\n").encode())
        previous=next(x for x in prior_receipt["measurements"] if x["portable_float_bits"]==bits)["per_site"][site]
        need(rolling.hexdigest()==previous["full_route_and_seed_vector_sha256"] and len(cases)==previous["exact_portable_case_count"],
             "fixed cases unchanged exact previous receipt digest")
        home=[(g.nodes[m.S(home+"_yard")],m.S(site+"_counter")) for _,which,home,_ in roster if which==site]
        measures={}
        for count in (1,2,6,12,24):
            picked=[home[i%len(home)] for i in range(count)]
            old,stockops=m.measured(lambda:[old_full(g,at,to) for at,to in picked])
            new,readops=m.measured(lambda:[f.route(site,t,g,at,to) for at,to in picked])
            _,seedstock=m.measured(lambda:[old_seed(g,at,to) for at,to in picked])
            _,seednew=m.measured(lambda:[f.seed(site,t,g,at,to) for at,to in picked])
            full=p.combine(constructed,register,prepare,readops)
            need(old==new and old and stockops["array.sort_calls"]==readops["array.sort_calls"] and
                 stockops["vector_distance_to_sqrt"]==readops["vector_distance_to_sqrt"] and
                 stockops["span_length_squared"]==count*79 and full["span_length_squared"]==79 and
                 "span_length_squared" not in readops and
                 seedstock["projection_distance_squared"]==seednew["projection_distance_squared"]==count*79 and
                 readops["identity.compare"]>=count*6,"full unchanged route parity plus whole setup and guards")
            measures[str(count)]={"stock_seed":seedstock,"candidate_seed":seednew,"stock_complete":stockops,
                "candidate_steady_complete":readops,"candidate_including_initial_registration_copy_validation_and_pack":full}
        result[f"{site}/{bits}"]={"fixed_full_routes_and_seed_pairs":len(cases),
             "prior_equal_canonical_route_seed_sha256":rolling.hexdigest(),"registry_setup":constructed,"register":register,
             "prepare":prepare,"one_registration_per_fixed_batch":True,"measures":measures}
    mark("all 2228 archived routes plus seed projections exactly identical by corpus digest under f32/f64",sum(v["fixed_full_routes_and_seed_pairs"] for v in result.values())==2228)
    return result

def precision_probes(m,p,F,old_seed,old_full,DA,mark):
    fields={}
    for bits in (32,64):
        m.PRECISION=bits
        for shift,keys,axis in itertools.product((0.,2**-26,2**-22,-2**-26,-2**-22),
            (("a","b","c","d"),("c","d","a","b"),("b","d","a","c"),("d","b","c","a")),(1,2)):
            a=[0,0,0];b=[3,0,0];c=[0,0,0];d=[3,0,0]
            a[axis]=b[axis]=1.+shift;c[axis]=d[axis]=-1.
            raw={k:m.V(*v) for k,v in zip("abcd",(a,b,c,d))}
            g=m.graph({k:raw[k] for k in keys},{"a":["b"],"b":["a"],"c":["d"],"d":["c"]},
                      readonly=False,inner=False,ro_lists=False)
            f=F();t=f.declare_generation(SITE_IDS[0],None,g)
            need(t is not None and f.prepare_generation(SITE_IDS[0],t,g),"tie graph")
            o=m.V(1.5,0,0);goal=m.S("d")
            x=old_seed(g,o,goal);y=f.seed(SITE_IDS[0],t,g,o,goal)
            expected,_=p.oracle(o.p,g,bits)
            need(x==y and (y[0],y[1],y[2].p,y[3])==expected and
                 old_full(g,o,goal)==f.route(SITE_IDS[0],t,g,o,goal),"near-tie generation introduction had mathematical drift")
            fields[f"{bits}/{shift}/{''.join(keys)}/{axis}"]=str(y[0])
    mark("80 independent arithmetic-oracle precision/axis/order controls preserve within-mode tie winners",
         len(fields)==80 and fields[f"32/{2**-26}/abcd/2"]=="a" and fields[f"64/{2**-26}/abcd/2"]=="c")
    # Demonstrate f64 .001 clamp with the same known numeric counterexample,
    # not just a grep. Repeated reseed may never change that scalar storage.
    m.PRECISION=32
    src=m.graph({"a":m.V(0,0,0),"b":m.V(.0137,0,0)},{"a":["b"],"b":["a"]})
    f=F();site=SITE_IDS[0]
    t=f.declare_generation(site,None,src)
    need(f.prepare_generation(site,t,src),"minimum clamp")
    goal=m.S("b")
    denom=f._generations[site].cache.denominators[0]
    saw=None
    for j in range(1,1001):
        probe=m.V(j*.000041,.001,0)
        effective=f.seed(site,t,src,probe,goal)
        truth=old_seed(src,probe,goal)
        need(effective==truth and denom==.001,"scalar precision not preserved")
        start=src.nodes["a"];span=src.nodes["b"]-start
        d=p.qf(denom,32)
        fake=(start+span*max(0.,min(1.,(probe-start).dot(span)/d))).p
        if fake!=truth[2].p:
            saw={"synthetic_index":j,"stock_and_v11":truth[2].p,"wrong_hypothetical_downcast":fake}
            break
    mark("sub-f32 denominator counterexample retained without downcasting",saw is not None)
    # Byte-identical sort tail for two portable hypothetical tie policies.
    m.PRECISION=64
    g=m.graph({"s":m.V(0,0,0),"l":m.V(1,0,1),"r":m.V(1,0,-1),"g":m.V(2,0,0)},
              {"s":["l","r"],"l":["s","g"],"r":["s","g"],"g":["l","r"]})
    ff=F();tt=ff.declare_generation(site,None,g);need(ff.prepare_generation(site,tt,g),"sort control prepare")
    arms=[]
    for reverse in (False,True):
        DA.tie_reverse=reverse
        q=m.V(0,0,0);goal=m.S("g")
        o=old_full(g,q,goal);n=ff.route(site,tt,g,q,goal)
        need(o==n,"hypothetical equal-sort order and stock flag differ")
        arms.append([v.p for v in o])
    DA.tie_reverse=False
    mark("hypothetical equal-cost tails choose alternate arms without candidate drift",arms[0]!=arms[1])
    return {"per_axis_order_precision_tie_winner":fields,"retained_f64_floor_counterexample":saw,
            "different_hypothetical_sort_orders":arms,"native_selected_float_or_sort_not_claimed":True}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--shared",type=Path,required=True)
    p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path,required=True)
    args=p.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    args.shared=args.shared.absolute()
    m,peer,prior,prior_receipt,stock,census=evidence(args)
    current=read(ROOT/"far_route_generation.gd",POLICY)
    checks=[]
    def mark(label,yes):
        need(yes,label)
        checks.append(label)
    tail=source_checks(args,m,current,stock,prior,mark)
    _,DA=peer.trace_types(m)
    old_builder,old_seed,old_full,old_copy=m.instruments(stock,prior)
    F,Pv,Pd=runtime(m,current.decode())
    lifecycle_by_width={}
    for width in (32,64):
        m.PRECISION=width
        lifecycle_by_width[str(width)]=lifecycle(m,F,Pv,Pd,old_full,old_builder,old_copy,mark)
    ops=budget(m,peer,F,stock,prior_receipt,old_seed,old_full,mark)
    ties=precision_probes(m,peer,F,old_seed,old_full,DA,mark)
    one=ops["bogiston/32"]["measures"]["1"]
    many=ops["bogiston/32"]["measures"]["24"]
    need(one["stock_complete"]["vector_subtract"]==one["candidate_including_initial_registration_copy_validation_and_pack"]["vector_subtract"]==158 and
         many["stock_complete"]["array.sort_calls"]==many["candidate_steady_complete"]["array.sort_calls"]==1656,
         "complete modeled cost caveat retained")
    out={"schema":"orom.lr113-D.distant-route-generation-v1.1-portable/1",
         "status":"SOURCE_ONLY_CALLER_GENERATION_AND_BUFFER_PROJECTION_PASS_NATIVE_INTEGRATION_MOBILE_PROFILE_HOLD",
         "pins":{"previous_manifest":ARCHIVE_MANIFEST,"previous_policy":ARCHIVE_POLICY,"previous_replay":ARCHIVE_RESULT,
                 "previous_peer_checksums":PEER_SUMS,"previous_peer_receipt":PEER_RESULT,
                 "previous_render_manifest":RENDER_MANIFEST,"detached_candidate":POLICY,
                 "source_cut_owner":m.OWNER,"exact_owner_inbox_blob":m.INBOX,
                 "stock_commit":m.BASE,"stock_tree":m.TREE,"stock_Dijkstra_tail":tail},
         "unchanged_stock_scope":census,"tested_site_ids":SITE_IDS,"control_count":len(checks),"controls":checks,
         "lifecycle":lifecycle_by_width,"exact_route_and_modeled_cost":ops,"tie_precision":ties,
         "bounds":{"integrated_into_stock":False,"stock_game_or_native_started":False,"APK_PR_CI_or_deployment_touched":False,
                   "J3_J4_Fleet_cadence_stream_Source_edited":False,"near_current_UI_save_motion_or_scheduling_changed":False,
                   "no_separate_authority_from_identity_only":True,"outside_synchronous_owner_no_thread_or_concurrency_promise":True,
                   "requires_owner_invalidate_before_in_place_edit_or_reseed":True,"no_external_mutability_of_private_state_promised":True,
                   "stock_ordinary_null_fallback_example_only":True,"measured_CPU_GPU_time_FPS_or_device":False,
                   "no_net_savings_guarantee_at_one_or_low_call_count":True,"allocation_counts_are_operations_not_runtime_metrics":True}}
    print(json.dumps(out,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False))

if __name__=="__main__":
    try: main()
    except (ValueError,TypeError,OSError,AttributeError,RuntimeError,SyntaxError,KeyError,IndexError,subprocess.SubprocessError,OverflowError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2)
