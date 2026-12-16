#!/usr/bin/env python3
"""Independent portable v1.1 transition oracle; no project or engine launch."""
import argparse
from collections import Counter
import hashlib
import importlib.util
import itertools
import json
import math
from pathlib import Path
import random
import sys

A_NAME="orom-lr113-mobile-npc-scheduling-budget-v1.1"
MANIFEST="623c2cad96eddae9c0df6bd229a7b41ad884ab4158395474eba81d007ac62323"
RECEIPT="ecd400e5442a92bf0bf532b960dd52b23c7de29cc5263d1c1593476ffe7955be"
BODY="7792fd2c0bc5df6306434b5499c30558b627f85b7b28c293d3d4ed55cf67251e"
HARNESS="7ecf6abe8bd9deb259f63f7b9e3172734161db611c56dab7579ac68853c8ff52"
TAIL="44a1eebad285c7d89c6d1b29cc42c9a4aae3378fdc9d2edf50ac02ee8b7dfcc7"
SITES=("bogiston","chashmasor")

def check(ok,message):
    if not ok:
        raise ValueError(message)

def digest(b):
    return hashlib.sha256(b).hexdigest()

def read(path, pin=None):
    check(path.is_file() and path.absolute()==path.resolve(),"noncanonical "+str(path))
    b=path.read_bytes()
    check(pin is None or digest(b)==pin,"preimage "+path.name)
    return b

def load(a):
    d=a.shared/A_NAME
    ms=read(d/"freeze-manifest.json",MANIFEST)
    mf=json.loads(ms)
    rc=read(d/"generation-replay.json",RECEIPT)
    hand=json.loads(read(d/"handoff.NON_RUNNABLE.json"))
    check(mf["actual_native_runs"]==0 and mf["ordinary_stock_route_still_active"] and
          not mf["caller_installed"] and not mf["actual_device_CPU_or_FPS_claim"] and not hand["activated"],
          "original non-activated handoff")
    inventory={key:{"sha256":digest(read(d/key)),"bytes":(d/key).stat().st_size} for key in mf["files"]}
    check(inventory==mf["files"] and set(inventory)|{"freeze-manifest.json","SHA256SUMS"}==
          {f.name for f in d.iterdir()},"author file closure")
    check({file:token for token,file in (l.split("  ") for l in read(d/"SHA256SUMS").decode().splitlines())}==
          {k:v["sha256"] for k,v in inventory.items()}|{"freeze-manifest.json":MANIFEST},"author checksums")
    candidate=read(d/"far_route_generation.gd",BODY).decode()
    py=d/"replay_generation.py"
    read(py,HARNESS)
    spec=importlib.util.spec_from_file_location("lr122_current_lowerer",py)
    mod=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=mod
    spec.loader.exec_module(mod)
    m,peer,v1,old_receipt,stock,scope=mod.evidence(a)
    check(mod.POLICY==BODY and json.loads(rc)["unchanged_stock_scope"]==scope,"author source identity & census")
    return m,peer,mod,candidate,stock,v1,json.loads(rc),inventory

def basic_graph(m, variant=0, bad=False):
    return m.graph({"a":m.V(0,30,0),"b":m.V(3,30,0),"c":m.V(3,30,3+variant),
                    "d":m.V(4+variant,30,3+variant)},
                   {"a":["b"],"b":["a","c"],"c":["b","d"],"d":([] if bad else ["c"])},
                   readonly=False,inner=False,ro_lists=False)

def key(data):
    return data,data["nodes"],data["edges"]

def same_key(x,y):
    return all(a is b for a,b in zip(x,y))

def sequence_oracle(m,F,stock_route):
    """Script requested transitions from independently named absent/pending/ready/tombstone phases."""
    rng=random.Random(1779103)
    probe=m.V(.61,30,.14)
    goal=m.S("d")
    graph_pool=[basic_graph(m,n) for n in (0,1,2,0)] + [basic_graph(m,9,True)]
    expected_graph_valid={id(g):i!=4 for i,g in enumerate(graph_pool)}
    live=F()
    phase={}
    minted=[]
    event_counts=Counter()
    alien=object()
    serial=0

    for i in range(720):
        site=SITES[i%2] if i<24 else rng.choice(SITES)
        other=SITES[1-SITES.index(site)]
        current=phase.get(site)
        op=("declare","prepare","route","invalidate","declare","prepare","route","route")[i//2%8] if i<24 else rng.choice(
            ("declare","declare","prepare","prepare","route","route","route","invalidate"))
        x_type=("initial" if i<4 else "own") if i<24 else rng.choice(
            ("own","own","own","own","other","historical","initial","alien"))
        g=graph_pool[0] if i<24 else rng.choice(graph_pool)
        if current is not None and rng.randrange(3)!=0:
            g=current["identity"][0]
        t={"own":current["cap"] if current else None,"other":phase[other]["cap"] if other in phase else alien,
           "historical":rng.choice(minted) if minted else alien,"initial":None,"alien":alien}[x_type]
        reseed=i>=24 and rng.randrange(4)==0
        owns=bool(current and t is current["cap"])
        identity_ok=bool(owns and same_key(current["identity"],key(g)))
        state=current["state"] if current else "absent"
        before_other=live._generations.get(other)
        before_current=live._generations.get(site)
        other_bytes=(before_other.snapshot,before_other.cache,before_other.retired) if before_other is not None else None
        if op=="declare":
            # A first enrollment and an explicit replacement are distinct privileges.
            if state=="absent":
                expectation="mint" if t is None and not reseed else "none"
            elif not owns:
                expectation="none"
            elif reseed or not identity_ok:
                expectation="mint"
            else:
                expectation="current" if state!="tombstone" else "none"
            actual=live.declare_generation(site,t,g,reseed)
            if expectation=="mint":
                check(actual is not None and all(actual is not prior for prior in minted),"fresh token "+str(i))
                if current is not None:
                    check(before_current.retired and before_current.cache is None and before_current.snapshot is None,
                          "prior cleared before replacement "+str(i))
                minted.append(actual)
                serial+=1
                phase[site]={"state":"pending","cap":actual,"identity":key(g),"serial":serial}
            else:
                check(actual is (t if expectation=="current" else None),"declared capability return "+str(i))
        elif op=="invalidate":
            expected=owns and state in ("ready","pending")
            check(live.invalidate_generation(site,t)==expected,"invalidate "+str(i))
            if expected:
                current["state"]="tombstone"
        else:
            access=owns and state in ("ready","pending")
            if access and not identity_ok:
                current["state"]="tombstone"
            allowed=access and identity_ok
            if op=="prepare":
                expected=bool(allowed and (state=="ready" or expected_graph_valid[id(g)]))
                check(live.prepare_generation(site,t,g)==expected,"prepare "+str(i))
                if allowed:
                    current["state"]="ready" if expected else "tombstone"
            else:
                out=live.route(site,t,g,probe,goal)
                expected=stock_route(g,probe,goal) if allowed and state=="ready" else None
                check(out==expected and (out is None)==(expected is None),"route "+str(i))
        event_counts["/".join((op,state,"own" if owns else x_type))]+=1
        row=live._generations.get(site)
        expected_row=phase.get(site)
        if expected_row is None:
            check(row is None,"no implicit record")
        else:
            check(row.token is expected_row["cap"] and same_key((row.source,row.nodes,row.edges),expected_row["identity"]),
                  "exact per-site registration vector")
            st=expected_row["state"]
            check(row.retired==(st=="tombstone") and (row.cache is not None)==(st=="ready") and
                  (row.snapshot is not None)==(st=="ready"),"per-site published state "+str(i))
        if before_other is not None:
            check(live._generations.get(other) is before_other and
                  before_other.snapshot is other_bytes[0] and before_other.cache is other_bytes[1] and
                  before_other.retired==other_bytes[2],"sibling isolation "+str(i))
        else:
            check(live._generations.get(other) is None,"no other allocation")
    check(sum(event_counts.values())==720 and len(minted)>=12,"sequence coverage")
    return {"steps":720,"distinct_operation_state_token_classes":len(event_counts),"issued_tokens":len(minted),
            "classes":dict(sorted(event_counts.items()))}

def positive(m,F,stock_route,stock_seed):
    checks={}
    def mark(name,yes):
        check(yes,name)
        checks[name]=True
    a,b=SITES
    q=m.V(.7,30,.07)
    goal=m.S("d")
    g0=basic_graph(m)
    g1=basic_graph(m,2)
    f=F()
    t0=f.declare_generation(a,None,g0)
    h0=f._generations[a]
    mark("new distinct cap and not ready",t0 is not None and f.route(a,t0,g0,q,goal) is None and f.prepare_generation(a,t0,g0))
    stale_snapshot=h0.snapshot
    t1=f.declare_generation(a,t0,g1)
    mark("transition synchronous",h0.retired and h0.snapshot is None and h0.cache is None and
         f.prepare_generation(a,t1,g1))
    t2=f.declare_generation(a,t1,g0)
    mark("A to B to same A graph object never revives first capability",t0 is not t2 and t1 is not t2 and
         f.route(a,t0,g0,q,goal) is None and not f.prepare_generation(a,t0,g0) and
         f.route(a,t2,g0,q,goal) is None and f.prepare_generation(a,t2,g0) and
         f.route(a,t0,stale_snapshot,q,goal) is None and f.route(a,t2,g0,q,goal)==stock_route(g0,q,goal))
    out=f.route(a,t2,g0,q,goal)
    out.clear()
    mark("route result mutated by caller is not the graph or buffer",len(f.route(a,t2,g0,q,goal))>0 and
         f.route(a,t2,g0,q,goal)==stock_route(g0,q,goal))
    # Aliased mutable topology across slots is allowed by the detached holder.
    # It is NOT authority and it does not confer cross-slot edit notification.
    sibling=f.declare_generation(b,None,g0)
    mark("same live root can enroll separately by two site identifiers",sibling is not None and sibling is not t2 and
         f.prepare_generation(b,sibling,g0))
    old_b=f.route(b,sibling,g0,q,goal)
    mark("invalidate first slot before shared-node mutation",f.invalidate_generation(a,t2))
    g0.nodes["d"]=m.V(9,30,6)
    now=stock_route(g0,q,goal)
    mark("shared-root alias still needs notification for BOTH slots",old_b!=now and
         f.route(a,t2,g0,q,goal) is None and f.route(b,sibling,g0,q,goal)==old_b)
    mark("alias can be recovered with explicitly retired/reseeded sibling",f.invalidate_generation(b,sibling))
    t3=f.declare_generation(a,t2,g0,True)
    sibling2=f.declare_generation(b,sibling,g0,True)
    mark("explicit reseed of each alias matches current stock",f.prepare_generation(a,t3,g0) and
         f.prepare_generation(b,sibling2,g0) and f.route(a,t3,g0,q,goal)==f.route(b,sibling2,g0,q,goal)==now)
    # More subtle independent outer/maps sharing only a mutable leaf adjacency.
    ga=basic_graph(m)
    gb=basic_graph(m)
    gb.edges["c"]=ga.edges["c"]
    gb.edges["d"]=ga.edges["d"]
    check(all(x is not y for x,y in zip(key(ga),key(gb))),"distinct tracked identity paths")
    r=F()
    at=r.declare_generation(a,None,ga)
    bt=r.declare_generation(b,None,gb)
    check(r.prepare_generation(a,at,ga) and r.prepare_generation(b,bt,gb),"aliased leaves setup")
    before=r.route(b,bt,gb,q,goal)
    check(r.invalidate_generation(a,at),"known alpha mutation notification")
    ga.edges["c"].remove("d")
    ga.edges["d"].remove("c")
    mark("alias below three distinct identity maps must also be covered by owner protocol",
         len(before)>0 and stock_route(gb,q,goal)==[] and r.route(b,bt,gb,q,goal)==before
         and r.route(a,at,ga,q,goal) is None)
    actual=r.route(a,at,ga,q,goal)
    # Fallback is a test-side read only: both stock [] and stale guard null proven separate.
    used_fallback=actual is None
    fallback=stock_route(ga,q,goal) if used_fallback else actual
    mark("current stock [] is only observer-owned fallback, never guard authority",used_fallback and fallback==[] and
         not r.prepare_generation(a,at,ga))
    # Both IDs accepted, but graph label is neither required nor validated by token.
    mislabeled=basic_graph(m)
    mislabeled["id"]=b
    mislabeled["goals"]=m.D()
    h=F(); cap=h.declare_generation(a,None,mislabeled)
    mark("mechanical token does not verify site metadata or confer user authority",h.prepare_generation(a,cap,mislabeled) and
         h.route(a,cap,mislabeled,q,goal)==stock_route(mislabeled,q,goal))
    return checks

def bounds_faults(m,F,Pv,Pd,stock_route):
    a,b=SITES
    q=m.V(.2,30,.07)
    goal=m.S("d")
    def lattice(n,plus):
        names=[f"k{i:03d}" for i in range(n)]
        nodes={x:m.V(i%13,30+(i%7)*.01,i//13) for i,x in enumerate(names)}
        links={x:[] for x in names}
        for i,x in enumerate(names):
            for step in (1,2):
                y=names[(i+step)%n]
                links[x].append(y)
                links[y].append(x)
        if plus:
            links[names[0]].append(names[10])
            links[names[10]].append(names[0])
        return m.graph(nodes,links,readonly=False,inner=False,ro_lists=False)
    scenarios=[]
    for n,extra,expected in ((128,False,True),(128,True,False),(129,False,False)):
        f=F()
        g=lattice(n,extra)
        t=f.declare_generation(a,None,g)
        check(f.prepare_generation(a,t,g)==expected,"packing exact 128/512 boundary")
        row=f._generations[a]
        if expected:
            check(row.cache.count==256 and
                  f.route(a,t,g,q,m.S("k051"))==stock_route(g,q,m.S("k051")),"exact 256 packed and route")
        else:
            check(row.retired and row.cache is None and row.snapshot is None,"never publish out of bound")
        scenarios.append([n,4*n+(2 if extra else 0),expected])
    probes=("negative_count","fraction_count","string_count","wrong_packed_spans","packed_edge_ids","drop_end_ids",
            "remove_starts","short_parallel_buffers_after_reseed","too_long_denominator","opaque_token_mix_current_graph")
    for index,label in enumerate(probes):
        f=F(); ga=basic_graph(m); gb=basic_graph(m,2)
        prior=f.declare_generation(a,None,ga); tb=f.declare_generation(b,None,gb)
        check(f.prepare_generation(a,prior,ga) and f.prepare_generation(b,tb,gb),"fault setup")
        new=f.declare_generation(a,prior,ga,True)
        check(f.prepare_generation(a,new,ga),"fault after reseed")
        row=f._generations[a]; cache=row.cache; sibling=f._generations[b]
        before=sibling.cache
        edited=m.D(cache)
        if label=="negative_count": edited["count"]=-1
        if label=="fraction_count": edited["count"]=float(cache.count)
        if label=="string_count": edited["count"]="3"
        if label=="wrong_packed_spans": edited["spans"]=Pd((3.,6.,9.))
        if label=="packed_edge_ids": edited["begin_ids"]=Pv((m.V(0,0,0),)*3)
        if label=="drop_end_ids":
            cut=m.A(cache.end_ids[:-1]); cut.make_read_only(); edited["end_ids"]=cut
        if label=="remove_starts": del edited["starts"]
        if label=="short_parallel_buffers_after_reseed":
            edited["starts"]=Pv(cache.starts[:-1]); edited["spans"]=Pv(cache.spans[:-1])
        if label=="too_long_denominator": edited["denominators"]=Pd(list(cache.denominators)+[1.])
        if label=="opaque_token_mix_current_graph": edited["token"]=tb
        edited.make_read_only(); row["cache"]=edited
        via_route=(index%2==0)
        absent=(f.route(a,new,ga,q,goal) is None) if via_route else (not f.prepare_generation(a,new,ga))
        check(absent and row.retired and row.cache is None and row.snapshot is None and
              f.route(a,prior,ga,q,goal) is None and f.route(a,new,ga,q,goal) is None and
              not f.prepare_generation(a,new,ga) and sibling.cache is before and
              f.route(b,tb,gb,q,goal)==stock_route(gb,q,goal),"buffer fault "+label)
    return {"bounds_nodes_arcs_ready":scenarios,"new_buffer_controls":probes,
            "covered_entrypoints":["route","prepare"],"private_fault_scope_only":True}

def arithmetic(m,F,stock_route,stock_seed):
    out=hashlib.sha256()
    n=0
    for x,offset,zero,reverse in itertools.product(
            (-.025,math.nextafter(-.025,-math.inf),math.nextafter(-.025,math.inf),.0,.025,
             math.nextafter(.025,math.inf),math.nextafter(.025,-math.inf),.0137),
            (-1e-6,1e-6,.0), (True,False), (True,False)):
        positions={"a":m.V(0.,0.,0.),"b":m.V(0. if zero else .0137,0,0),
                   "c":m.V(0,0,1),"d":m.V(.0137,0,1)}
        ordered=list(reversed(positions)) if reverse else list(positions)
        graph=m.graph({k:positions[k] for k in ordered},
               {"a":["b"],"b":["a"],"c":["d"],"d":["c"]},readonly=False,inner=False,ro_lists=False)
        f=F(); t=f.declare_generation(SITES[0],None,graph)
        check(f.prepare_generation(SITES[0],t,graph),"arithmetic setup")
        q=m.V(x,0,.5+offset)
        for goal in (m.S("d"),m.S("a")):
            ref=stock_seed(graph,q,goal)
            same=ref==f.seed(SITES[0],t,graph,q,goal)
            candidate=f.route(SITES[0],t,graph,q,goal)
            check(same and candidate==stock_route(graph,q,goal),"signed clamp / strict tie drift")
            out.update(json.dumps([str(goal),str(ref[0]),str(ref[1]),ref[2].p,ref[3],[v.p for v in candidate]],
                                  separators=(",",":"),allow_nan=False).encode()+b"\n")
            n+=1
    return {"strict_seed_full_route_pairs":n,"ordered_digest_sha256":out.hexdigest()}

def sum_ops(list_ops):
    total=Counter()
    for part in list_ops:
        total.update(part)
    return dict(sorted(total.items()))

def cost(m,F,stock,stock_route,author):
    ptrs=m.scan_sites(stock["rural_layout"])
    prof=m.scan_profile(stock["rural_profiles"])
    out={}
    stock_seed_overhead=80*2+79*4+1
    guard_indexes=2+3+1+3+2+5
    setup_gets=3+3+2*(2+80)
    check((stock_seed_overhead,guard_indexes,setup_gets)==(477,16,170),"independent source-line accounting")
    for site in SITES:
        graph=m.full_graph(site,ptrs[site],stock["rural_anchors"])
        # Deliberately re-use the exact stock signed site inputs, no live or save source.
        probes=[(graph.nodes[m.S(home+"_yard")],m.S(site+"_counter")) for _,which,home,_ in prof if which==site]
        got={}
        for count in (1,2,6,12,24):
            f,create=m.measured(F)
            cap,reg=m.measured(lambda:f.declare_generation(site,None,graph))
            ready,prep=m.measured(lambda:f.prepare_generation(site,cap,graph))
            batch=[probes[i%len(probes)] for i in range(count)]
            current,now=m.measured(lambda:[stock_route(graph,*p) for p in batch])
            result,steady=m.measured(lambda:[f.route(site,cap,graph,*p) for p in batch])
            all_ops=sum_ops([create,reg,prep,steady])
            src=author["exact_route_and_modeled_cost"][f"{site}/{m.PRECISION}"]["measures"][str(count)]
            check(ready and current==result and now==src["stock_complete"] and
                  steady==src["candidate_steady_complete"] and
                  all_ops==src["candidate_including_initial_registration_copy_validation_and_pack"],"budget receipt exact")
            check(now["dict.index"]-steady["dict.index"]==(stock_seed_overhead-guard_indexes)*count and
                  steady["dict.get"]==11*count and all_ops["dict.get"]==setup_gets+11*count and
                  now["array.sort_calls"]==all_ops["array.sort_calls"] and
                  now["vector_distance_to_sqrt"]==all_ops["vector_distance_to_sqrt"] and
                  all_ops["dict.allocate"]-now["dict.allocate"]==86 and
                  all_ops["array.allocate"]-now["array.allocate"]==85 and
                  all_ops["dict.assign"]-now["dict.assign"]==321 and
                  all_ops["span_length_squared"]==79 and now["span_length_squared"]==79*count,
                  "query costs include all setup and read guards")
            got[str(count)]={"stock":now,"steady":steady,"complete":all_ops}
        # Generation churn and guarded misses are not part of the headline amortized batch.
        fresh_graphs=[m.full_graph(site,ptrs[site],stock["rural_anchors"]) for _ in range(3)]
        def churn():
            f=F(); t=None; out=[]
            for graph_new,probe in zip(fresh_graphs,probes):
                t=f.declare_generation(site,t,graph_new)
                check(f.prepare_generation(site,t,graph_new),"explicit refresh")
                out.append(f.route(site,t,graph_new,*probe))
            return out
        result,rotations=m.measured(churn)
        now,base_ops=m.measured(lambda:[stock_route(g,*p) for g,p in zip(fresh_graphs,probes)])
        check(result==now and rotations["span_length_squared"]==base_ops["span_length_squared"]==237 and
              rotations["dict.allocate"]-base_ops["dict.allocate"]==256 and
              rotations["logical_token.allocate"]==3,"headlines do not transfer to one query per generation")
        f=F(); cap=f.declare_generation(site,None,graph); check(f.prepare_generation(site,cap,graph),"miss setup")
        probe=probes[0]
        def with_external_read_fallback(ticket):
            value=f.route(site,ticket,fresh_graphs[0],*probe)
            return value if value is not None else stock_route(fresh_graphs[0],*probe)
        target,reference=m.measured(lambda:stock_route(fresh_graphs[0],*probe))
        wrong,wrong_total=m.measured(lambda:with_external_read_fallback(object()))
        stale,stale_total=m.measured(lambda:with_external_read_fallback(cap))
        wrong_extra=Counter(wrong_total)-Counter(reference)
        stale_extra=Counter(stale_total)-Counter(reference)
        check(target==wrong==stale and f._generations[site].retired and wrong_extra=={
                 "dict.get":1,"dict.index":2,"identity.compare":1} and stale_extra=={
                 "dict.get":1,"dict.index":3,"identity.compare":2,"dict.assign":3},
              "cold miss overhead and authorization-free stand-alone stock fallback")
        out[site]={"same_generation_modes":got,"three_distinct_one_query_generations":rotations,"churn_stock":base_ops,
                   "wrong_token_plus_stock_extra":dict(wrong_extra),"identity_mismatch_plus_stock_extra":dict(stale_extra)}
    return out

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--shared",type=Path,required=True)
    ap.add_argument("--stock-git",type=Path,required=True)
    ap.add_argument("--parser-dir",type=Path,required=True)
    args=ap.parse_args()
    check(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    args.shared=args.shared.absolute()
    m,peer,lower,current,stock,old,author,file_map=load(args)
    common=lower.CUT
    current_tail=m.func(current,"route").split(common,1)[1]
    stock_tail=m.func(stock["rural_anchors"],"route").split(common,1)[1]
    check(current_tail==stock_tail and digest((common+stock_tail).encode())==TAIL,"no waypoint or sorting changes")
    opts={}
    for label in ("freeze_graph_copy","_valid_readonly_graph"):
        check(m.func(current,label)==m.func(old,label),"retained v1 "+label)
        opts[label]=digest(m.func(current,label).encode())
    check("anchors[id]=Anchors.describe(definition)" in m.func(stock["rural_life"],"setup") and
          'var result: Dictionary={"id":str(site.id),"homes":{},"furniture":{},"goals":{},"nodes":{},"edges":{}' in
          m.func(stock["rural_anchors"],"describe") and
          "data.edges[id]=[]" in m.func(stock["rural_anchors"],"_node") and
          "Anchors.route(anchors[value.site],value.position,str(goal.id))" in m.func(stock["rural_life"],"_advance_far"),
          "stock constructs distinct root/node/edge and adjacency storage per call; stock route remains active")
    peer.trace_types(m)
    _,stock_seed,stock_route,_=m.instruments(stock,old)
    F,Pv,Pd=lower.runtime(m,current)
    trials={}
    for bits in (32,64):
        m.PRECISION=bits
        trials[str(bits)]={
          "transitions":sequence_oracle(m,F,stock_route),"specific_owner_boundaries":positive(m,F,stock_route,stock_seed),
          "shape_and_bounds":bounds_faults(m,F,Pv,Pd,stock_route),"arithmetic":arithmetic(m,F,stock_route,stock_seed),
          "attributed_operations":cost(m,F,stock,stock_route,author)}
    print(json.dumps({
      "schema":"orom.lr113-D.route-generation-v1.1-independent/1",
      "status":"SOURCE_ONLY_V11_SCOPED_PASS__CALLER_GRAPH_OWNERSHIP_ALIAS_NATIVE_MOBILE_HOLD",
      "pins":{"author_manifest":MANIFEST,"author_result":RECEIPT,"author_files":file_map,
              "stock_cut":m.BASE,"stock_tree":m.TREE,"owner_lr122":m.OWNER,"owner_inbox":m.INBOX,
              "stock_signed_tail":TAIL,"unchanged_v1_helpers":opts},
      "trials":trials,
      "boundaries":{"activation_and_owner_authority":False,"game_or_godot_runs":0,"builds":0,
                    "timing_or_device_measured":False,"scenario_counts_not_traffic_claims":True,
                    "caller_stock_fallback_on_null_is_not_authority":True,
                    "unsignaled_same_identity_changes_not_detectable_including_aliased_leaf_lists":True,
                    "future_single_owner_or_all_aliases_invalidation_must_be_pinned_before_writes":True,
                    "exact_stock_constructs_fresh_graph_per_village_source_only":True,
                    "runtime_capability_namespace_is_not_a_site_metadata_check":True}},
      sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    try:
        main()
    except (ValueError, OSError, AttributeError, RuntimeError, TypeError, KeyError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

