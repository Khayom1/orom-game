#!/usr/bin/env python3
"""Add a single-clock custody denominator to the sealed D v1 comparison.

No external/project scripts are executed. The exact previously authored D v1
comparison is loaded by pinned bytes as the unchanged numeric/scope core.
"""
import argparse
import contextlib
import copy
import hashlib
import io
import json
from pathlib import Path
import re
import sys
import types

HERE=Path(__file__).resolve().parent
V1_DIR="orom-lr113-mobile-cost-readiness"
V1_MANIFEST="50fd8d24248fb793cacc88d8464ea9f9843c583fa513b8393536ad922ff85cfe"
V1_CODE="8bb3a3deffb4c41cf03c7206e915fedf6994b27fa24335a3740f3a3e06b59b71"
V1_REPORT="8fc9a5165732ab421b78465d676c577f1e92088ff6fd26d23f98dbc438dd648e"
V1_SUMS="374b3082a3b84c21f0640cf9930e0845a82c8d98183f9c8c5eb2d6e451dbfa6a"
PUBLIC_ARCHIVE="a201ab0cf58acc1569a34656c505bc7a022c589e2570d7484533104364a33375"
A35_FIXTURE="4b1235a93916cde23c2d553bdfe2ad53bdd44404e54a8348da0d2e9975ceb58d"
ROUTE_OLD="orom.lr113-D.cost-comparison-input/1"
SCHEMA="orom.lr113-D.cost-comparison-input/1.1"
ROAD_DIR="orom-lr113-mobile-cost-readiness-peer"
ROAD_MANIFEST="ac08c64dfb178a48f210bcb505e6e53f41473d812b544baf8b8ff3416f5f9a3f"
ROAD_RECEIPT="5de6ac3fdf499642322d4f3d36aa5cdac8b387db81db65143f01837b8ddd15a6"
PACKET_KEYS=("schema","lane","origin","domain","stock_commit","candidate_sha256","witness","limits","pairs","timebase")
LEG_KEYS=("arm","id","output_context_first","output_context_last","window","safety","artifact_sha256","raster","payload","custody")
CLOCK_FIELDS=("clock_source","clock_unit","clock_origin_sha256","recording_custody_sha256","app_surface_clock_bridge")
CUSTODY_FIELDS=("timebase_sha256","recording_custody_sha256","raw_span_ordinals_inclusive")
PRESENT_FIELDS=("clock_source","clock_unit","clock_origin_sha256","mapping","app_surface_identity_sha256")
PUBLIC_CLOCK="public_fixture_only_relative_to_rebased_monotonic_us"
ANDROID_CLOCKS=("android_clock_boottime_us","android_clock_monotonic_us")
MAX_RAW=2_000_000

class Hold(ValueError):
    pass

def need(ok,why):
    if not ok:
        raise Hold(why)

def sha(b):
    return hashlib.sha256(b).hexdigest()

def exact(v,fields,why):
    need(type(v) is dict and set(v)==set(fields),why+" schema")
    return v

def bounded_int(n,lower=0,upper=10**15):
    return type(n) is int and lower<=n<=upper

def digest(h):
    return type(h) is str and re.fullmatch("[0-9a-f]{64}",h) is not None

def read(path,h=None):
    need(path.is_file() and path.absolute()==path.resolve() and 0<path.stat().st_size<=MAX_RAW,
         "bounded direct evidence file")
    b=path.read_bytes()
    need(h is None or sha(b)==h,"evidence pin drift "+path.name)
    return b

def roadmap(shared):
    d=shared/ROAD_DIR
    rec=json.loads(read(d/"independent-result.json",ROAD_RECEIPT))
    idx=json.loads(read(d/"freeze-manifest.json",ROAD_MANIFEST))
    need(idx["author_manifest_sha256"]==V1_MANIFEST and idx["author_replay_sha256"]==V1_REPORT and
         idx["actual_device_frames"]==0 and idx["overlap_denominator_boundary_all_three_lanes"] is True and
         idx["files"]["review_cost.py"]["sha256"]=="faf71c2aecd28c54f5803b198e9161ef94890e4369c0b758aee71cbd84c2988f",
         "immutable independent peer source and predecessor association")
    for k,v in idx["files"].items():
        need(Path(k).name==k,"canonical peer archive file name only")
        need(len(read(d/k,v["sha256"]))==v["bytes"],"independent peer archive bytes; no execution")
    test=rec["cross_visit_overlap_residue"]
    need(set(test)=={"route","far","render"} and all(
         z["logical_visit_ids"]==3 and z["absolute_triplet_intervals_independent"]==1 and
         z["reported_minimum_matches_structural"] is True and z["no_actual_device"] is True and
         z["fake_claim_present_or_cpu_metrics"] is None for z in test.values()) and
         test["render"]["render_interior_offset_us"]==[1,2,3],"exact reproduced peer witness")
    return {"peer_manifest":sha(read(d/"freeze-manifest.json")),"peer_receipt":sha(read(d/"independent-result.json")),
            "peer_lanes":test,"peer_old_packet_seal_checked":bool(idx)}

def old_core(shared):
    d=shared/V1_DIR
    manifest=json.loads(read(d/"freeze-manifest.json",V1_MANIFEST))
    read(d/"SHA256SUMS",V1_SUMS)
    for path,v in manifest["files"].items():
        need(Path(path).name==path,"canonical predecessor file name only")
        data=read(d/path,v["sha256"]);need(len(data)==v["bytes"],"exact predecessor bytes")
    report=read(d/"cost-readiness-replay.json",V1_REPORT)
    read(d/"public-source-provenance.json",PUBLIC_ARCHIVE)
    body=read(d/"cost_gate.py",V1_CODE)
    m=types.ModuleType("pinned_own_predecessor_cost_v1")
    m.__file__=str(d/"cost_gate.py")
    exec(compile(body,m.__file__,"exec"),m.__dict__)
    need(m.TRUSTED_PHYSICAL=={},"predecessor must have no physical witness allowlist")
    out=io.StringIO()
    own=sys.argv
    try:
        sys.argv=[m.__file__,"--shared",str(shared)]
        with contextlib.redirect_stdout(out):
            m.main()
    finally:
        sys.argv=own
    need(out.getvalue().encode()==report,"reproduce exact v1 tests and unchanged numeric receipt in this interpreter mode")
    return m,json.loads(report)

def timebase(v,origin,lane):
    exact(v,CLOCK_FIELDS,"typed timebase/custody")
    need(v["clock_unit"]=="us" and digest(v["clock_origin_sha256"]) and digest(v["recording_custody_sha256"]),
         "microsecond origin and recording custody commitments required; unknown time origin HOLD")
    kind=v["clock_source"];bridge=v["app_surface_clock_bridge"]
    if origin=="public_fixture_rehearsal":
        need(kind==PUBLIC_CLOCK and v["clock_origin_sha256"]==A35_FIXTURE and bridge is None,
             "public relative callback fixture is not Android time or presentation")
    else:
        need(origin=="physical_capture_claim" and kind in ANDROID_CLOCKS,"unknown host clock origin or unsupported reset mapping")
        if lane!="render":
            need(bridge is None,"CPU scope with an optional/unmapped presentation clock cannot be mixed")
        else:
            exact(bridge,PRESENT_FIELDS,"independent app-surface presentation bridge")
            need(bridge["clock_source"]==kind and bridge["clock_unit"]=="us" and
                 bridge["clock_origin_sha256"]==v["clock_origin_sha256"] and
                 bridge["mapping"]=="identity_microseconds_same_clock" and digest(bridge["app_surface_identity_sha256"]),
                 "present timestamps must already be independently tied to the identical monotonic origin; no implicit clock conversion")
    return v

def span(v,why):
    need(type(v) is list and len(v)==2 and all(bounded_int(i) for i in v) and v[0]<=v[1],why)
    return v

def projections(p,base):
    """Preflight every visit from the single clock before any context counts."""
    exact(p,PACKET_KEYS,"v1.1 custody comparison packet")
    mode,lane=p["origin"],p["lane"]
    need(p["schema"]==SCHEMA and (type(lane) is str and lane in ("route","far","render")) and
         mode in ("public_fixture_rehearsal","physical_capture_claim"),"explicit lane, schema and origin")
    need(p["domain"]==base.expected_domain(lane,mode),"one unchanged timing domain")
    clock=timebase(p["timebase"],mode,lane)
    bind=base.fp(clock);j=p["pairs"]
    need(type(j) is list and 1<=len(j)<=12,"one or more typed A0/B/A1 visits")
    plot=[];time_end=-1;raw_end=-1
    legacy={k:v for k,v in p.items() if k not in ("schema","timebase")};legacy["schema"]=ROUTE_OLD;legacy["pairs"]=[]
    for pair in j:
        exact(pair,("visit","legs"),"one visit")
        legs=pair["legs"]
        need(type(legs) is list and len(legs)==3,"three chronological legs")
        item={"visit":pair["visit"],"legs":[]}
        normalized={"visit":pair["visit"],"legs":[]}
        for wanted,leg in zip(base.PHASES,legs):
            exact(leg,LEG_KEYS,"new bracket leg")
            need(leg["arm"]==wanted,"ordered A0/B/A1 capture")
            c=exact(leg["custody"],CUSTODY_FIELDS,"leg custody")
            need(c["timebase_sha256"]==bind and c["recording_custody_sha256"]==clock["recording_custody_sha256"],
                 "mixed, relabeled or different capture origin/recording")
            w=span(leg["window"],"invalid window microseconds")
            # The first leg of a new visit must begin strictly after the previous
            # A1 closes. This compares *entire* visit envelopes including gaps,
            # not just timestamps inside each leg or a context-local ledger.
            need(w[0]<w[1] and w[0]>time_end,
                 "same-clock visits and legs must be disjoint in declared chronology; overlapping/rewound/touching window held")
            ordinal=span(c["raw_span_ordinals_inclusive"],"invalid raw capture ordinal range")
            need(ordinal[0]>raw_end,
                 "same recording ordinals reused, shared, or reversed despite distinct window/caller labels")
            key="present_or_callback_timestamps_us" if lane=="render" else "events"
            evidence=exact(leg["payload"],(key,),"one authenticated-timing or scoped event tape")
            need(type(evidence[key]) is list and 1<=len(evidence[key])<=4000 and
                 ordinal[1]-ordinal[0]+1==len(evidence[key]),"raw ordinal count must cover the complete input tape")
            time_end=w[1];raw_end=ordinal[1]
            item["legs"].append({"arm":wanted,"window_us_inclusive_boundaries":list(w),"raw_record_span_inclusive":list(ordinal)})
            normalized["legs"].append({k:v for k,v in leg.items() if k!="custody"})
        item["visit_envelope_us"]=[item["legs"][0]["window_us_inclusive_boundaries"][0],time_end]
        item["visit_envelope_record_scope"]=[item["legs"][0]["raw_record_span_inclusive"][0],raw_end]
        plot.append(item);legacy["pairs"].append(normalized)
    return legacy,{"timebase_sha256":bind,"recording_custody_sha256":clock["recording_custody_sha256"],
        "window_clock_source":clock["clock_source"],"window_clock_unit":"us","presentation_bridge_required_and_declared":
        mode=="physical_capture_claim" and lane=="render",
        "bound_custody_plot_by_visit":plot,"all_spans_share_one_declared_clock_and_recording":True,
        "all_visit_envelopes_and_raw_ranges_globally_disjoint_before_context_count":True,
        "numerical_custody_is_not_independent_physical_witness":True}

def compare(p,pins,base):
    old,plot=projections(p,base)
    # The inherited old witness hash omits typed v1.1 custody; never reuse it
    # to claim an admitted source. Current reviewed witness registry is empty.
    need(base.TRUSTED_PHYSICAL=={},"no carry-over of narrower predecessor witness hashes")
    v=base.grade(old,pins)
    need(v["witness_verified"] is False and v["approved_to_integrate_ship_or_apply_settings"] is False,"physical and release hold retained")
    v["capture_custody"]=plot
    v["enough_nonoverlapping_shape_matches_per_context"]=v["enough_matches_per_context"]
    if p["origin"]=="physical_capture_claim":
        need(v["status"]=="HOLD_UNWITNESSED_PHYSICAL" and all(not row["phase_reports_in_declared_domain"] and
             row["measurement_delta"] is None for row in v["pairs"]),"unwitnessed packet cannot get CPU or presented numerics")
        # A claimed measurement not yet witnessed contributes no counted
        # physical repeats, even when its metadata looks disjoint.
        v["enough_matches_per_context"]=False
        v["unwitnessed_structural_group_counts"]=v.pop("comparison_group_counts")
        v["comparison_group_counts"]={}
    v["device_custody_or_cross_packet_clock_correlation_verified"]=False
    return v

def method_clock(base):
    return {"clock_source":PUBLIC_CLOCK,"clock_unit":"us","clock_origin_sha256":A35_FIXTURE,
            "recording_custody_sha256":base.fp([A35_FIXTURE,"v1.1 synthetic plot and ordinal reconstruction only"]),
            "app_surface_clock_bridge":None}

def attach(old,base,clock=None):
    p=copy.deepcopy(old);p["schema"]=SCHEMA;p["timebase"]=copy.deepcopy(clock or method_clock(base))
    v=p["timebase"]
    identity=base.fp(v);cursor=0
    key="present_or_callback_timestamps_us" if p["lane"]=="render" else "events"
    for pair in p["pairs"]:
        for l in pair["legs"]:
            n=len(l["payload"][key])
            l["custody"]={"timebase_sha256":identity,"recording_custody_sha256":v["recording_custody_sha256"],
                          "raw_span_ordinals_inclusive":[cursor,cursor+n-1]}
            cursor+=n
    return p

def shifted(visit,offset,lane):
    for leg in visit["legs"]:
        leg["window"]=[x+offset for x in leg["window"]]
        if lane=="render":
            k="present_or_callback_timestamps_us"
            leg["payload"][k]=[x+offset for x in leg["payload"][k]]
    return visit

def retag(visit,i):
    visit["visit"]="synthetic-visit-"+str(i)
    for j,l in enumerate(visit["legs"]):
        l["id"]="synthetic-leg-"+str(i)+"-"+str(j)
    return visit

def phantom(g,q):
    p=copy.deepcopy(q)
    p.update(origin="physical_capture_claim",domain=g.expected_domain(p["lane"],"physical_capture_claim"),
             witness=g.fp("self-presented faux physical claim omitted from all trusted records"))
    for v in p["pairs"]:
        for j,l in enumerate(v["legs"]):
            for k in ("output_context_first","output_context_last"):
                c=l[k];c.update(capture_unit="unverified-physical-device",capture_surface="unverified-native-surface",warm_class="cold")
                c["settings"].update(pipeline="mobile_vulkan_arm64",engine_reference="4.6.3-stable")
            if j==1:l["artifact_sha256"]=g.fp("unverified variant artifact")
            if p["lane"]=="render":
                l["raster"]["timing_source"]="exact_android_app_surface_frametimeline"
            else:
                # For adverse only use an existing on-disk *operation* count
                # to test raw num input shape. It is never treated as measured
                # ns: the packet is unwitnessed, and receives no metrics.
                for r in l["payload"]["events"]:
                    r["thread_ns"]=79
    clock={"clock_source":"android_clock_boottime_us","clock_unit":"us",
           "clock_origin_sha256":g.fp("unverified boot-time assertion"),
           "recording_custody_sha256":g.fp("unverified recorder assertion"),"app_surface_clock_bridge":None}
    if p["lane"]=="render":
        clock["app_surface_clock_bridge"]={"clock_source":clock["clock_source"],"clock_unit":"us",
          "clock_origin_sha256":clock["clock_origin_sha256"],"mapping":"identity_microseconds_same_clock",
          "app_surface_identity_sha256":g.fp("unverified app-surface assertion")}
    return p,clock

def disjoint_config(q,fixture,g):
    p=copy.deepcopy(q)
    original=p["pairs"][0]
    gap=original["legs"][1]["window"][0]-original["legs"][0]["window"][0]
    step=gap*3
    need(step>original["legs"][2]["window"][1]-original["legs"][0]["window"][0],"disjoint synthetic tape schedule")
    p["pairs"]=[]
    archive_map=[]
    # Nine distinct full-length stock callback vectors from the exact public
    # fixture. The offsets below define only this deliberately synthetic
    # monotonic plot, not dates, performance, origin or independent visits.
    src=[(i,j) for i in (5,6,7,8,10) for j in (0,2)][:9]
    for i in range(3):
        v=retag(shifted(copy.deepcopy(original),i*step,p["lane"]),i)
        if p["lane"]=="render":
            for j,l in enumerate(v["legs"]):
                a,b=src[i*3+j]
                t=fixture["traces"][a];w=t["windows"][b]
                c=g.condition(t,w,l["output_context_first"]["firmware"])
                l["output_context_first"]=c;l["output_context_last"]=copy.deepcopy(c)
                timestamps=w["frames_us"];start=l["window"][0]
                baked=[x+start-timestamps[0] for x in timestamps]
                l["payload"]["present_or_callback_timestamps_us"]=baked;l["window"]=[baked[0],baked[-1]]
                need([y-x for x,y in zip(timestamps,timestamps[1:])]==[y-x for x,y in zip(baked,baked[1:])],
                     "exact public numeric vectors preserved after relative synthetic rebase")
                archive_map.append({"trace_index":a,"source_leg":w["phase"],"source_pattern":t["pattern"],
                  "output_recorder_shape_only":True,"raw_relative_sha256":g.fp([y-x for x,y in zip(timestamps,timestamps[1:])])})
        p["pairs"].append(v)
    return p,archive_map

def attack(q,g):
    p=copy.deepcopy(q)
    t=copy.deepcopy(p["pairs"][0]);p["pairs"]=[]
    for i in range(3):
        q=retag(copy.deepcopy(t),i)
        if p["lane"]=="render":
            for l in q["legs"]:
                l["payload"]["present_or_callback_timestamps_us"][1]+=i+1
        p["pairs"].append(q)
    return p

def proof(shared,g,v1,road):
    pins,counts,fixture=g.archive(shared)
    fix=fixture["traces"][4]
    at=g.sha(g.canonical(fixture))
    legacy={k:g.fixture_packet(fix,pins,k,at) for k in ("route","far","render")}
    safety={};actual={};legacy_repro={};good={};maps={}
    def rejected(label,packet,why):
        try:compare(packet,pins,g)
        except (Hold,g.Hold) as ex:
            need(why in str(ex),"incorrect rejection for "+label+": "+str(ex))
            safety[label]=str(ex)
        else:raise Hold("accepted custody adverse "+label)
    def positive(old,label):
        new=attach(old,g)
        out=compare(new,pins,g)
        previous=g.grade(old,pins)
        for key in previous:
            need(previous[key]==out[key],"inherited method arithmetic or scope changed "+label+"/"+key)
        return out
    for lane,old in legacy.items():
        one=positive(old,lane)
        need(one["status"]=="METHOD_ONLY_NO_DEVICE_ADMISSION" and not one["enough_matches_per_context"],"single method not enough")
        q=attack(old,g)
        pre=g.grade(q,pins)
        need(pre["enough_matches_per_context"] is True and list(pre["comparison_group_counts"].values())==[3],
             "same exact shipped predecessor denominator bug reproduced")
        need([l["window"] for l in q["pairs"][0]["legs"]]==road["peer_lanes"][lane]["same_clock_windows"],
             "same absolute independent peer window preimages")
        if lane=="render":
            for i,pair in enumerate(q["pairs"]):
                for j,l in enumerate(pair["legs"]):
                    seed=old["pairs"][0]["legs"][j]["payload"]["present_or_callback_timestamps_us"]
                    observed=l["payload"]["present_or_callback_timestamps_us"]
                    need(observed[:1]==seed[:1] and observed[2:]==seed[2:] and observed[1]-seed[1]==i+1,"all offsets exactly reproduce Road")
        legacy_repro[lane]={"three_id_aliases_previously_counted":list(pre["comparison_group_counts"].values())[0],
          "actual_unique_time_envelope_count":1,"phantom_metrics_emitted":False}
        rejected(lane+" exact Road same-window replay including adjusted interior timestamp",attach(q,g),"same-clock visits")
        mask,alleged_clock=phantom(g,q)
        rejected(lane+" same-window replay relabeled as an unwitnessed physical packet",
                 attach(mask,g,alleged_clock),"same-clock visits")
        n,origin_map=disjoint_config(old,fixture,g)
        o=positive(n,lane+" disjoint")
        need(o["enough_matches_per_context"] is True and list(o["comparison_group_counts"].values())==[3] and
             len(o["capture_custody"]["bound_custody_plot_by_visit"])==3,"genuine known-positive chronological custody shape")
        good[lane]={"one_exact_inherited_pair_no_threshold":one,"three_rebased_synthetic_matching_disjoint_visits":o}
        actual[lane]=n;maps[lane]=origin_map
    p=copy.deepcopy(actual["render"])
    for l in p["pairs"][2]["legs"]:
        for k in ("output_context_first","output_context_last"):
            l[k]["camera_path"]=g.fp(["different exact declared synthetic camera scope"])
    groups=compare(attach(p,g),pins,g)
    need(sorted(groups["comparison_group_counts"].values())==[1,2] and not groups["enough_matches_per_context"],
         "different disjoint context may not pool even with total three")
    # Use valid chronological independent synthetic render input as the mutation
    # base so guards are checked before packet math/label reuse.
    base=actual["render"]
    def mutate(label,f,why):
        p=attach(base,g);f(p)
        rejected(label,p,why)
    def relocate(p,visit,relative):
        prev=p["pairs"][0]["legs"][0]["window"][0]
        old=p["pairs"][visit]["legs"][0]["window"][0]
        shifted(p["pairs"][visit],prev+relative-old,"render")
    length=base["pairs"][0]["legs"][0]["window"][1]-base["pairs"][0]["legs"][0]["window"][0]
    def cross_context_overlap(p):
        relocate(p,1,max(1,length//2))
        for l in p["pairs"][1]["legs"]:
            for k in ("output_context_first","output_context_last"):
                l[k]["camera_path"]=g.fp("separately tagged render context")
    mutate("distinct subgroup with partial absolute overlap remains HOLD",cross_context_overlap,"same-clock visits")
    # Arms are separated by 20s; adding half a 20s interval lands visit 2
    # entirely in interstitial gaps but still overlaps the A0..A1 envelope.
    half=(base["pairs"][0]["legs"][1]["window"][0]-base["pairs"][0]["legs"][0]["window"][0])//2
    need(all(l["window"][1]-l["window"][0]<half for pair in base["pairs"] for l in pair["legs"]),
         "interleaved fixture has no pairwise leg-window overlap")
    mutate("arms interleaved despite individual nonoverlap cannot contribute",lambda p:relocate(p,1,half),"same-clock visits")
    end=base["pairs"][0]["legs"][2]["window"][1]-base["pairs"][0]["legs"][0]["window"][0]
    mutate("both literal endpoints touch in same timebase",lambda p:relocate(p,1,end),"touching")
    mutate("reverse ordering of already disjoint visits",lambda p:p["pairs"].reverse(),"same-clock visits")
    mutate("one leg claims different clock alias",lambda p:p["pairs"][1]["legs"][0]["custody"].update(timebase_sha256=g.fp("alternate")),"mixed")
    mutate("one leg claims another recording identity",lambda p:p["pairs"][1]["legs"][0]["custody"].update(recording_custody_sha256=g.fp("other")),"recording")
    mutate("clock identity has no known origin",lambda p:p["timebase"].update(clock_origin_sha256=None),"origin")
    mutate("clock kind unknown",lambda p:p["timebase"].update(clock_source="untyped-relative-clock"),"not Android")
    mutate("unit nanoseconds not implicitly converted",lambda p:p["timebase"].update(clock_unit="ns"),"microsecond")
    mutate("invalid raw span booleans cannot be integers",lambda p:p["pairs"][1]["legs"][0]["custody"].update(raw_span_ordinals_inclusive=[False,True]),"ordinal")
    mutate("late standalone context claims already-used ordinals",lambda p:p["pairs"][1]["legs"][0]["custody"].update(
           raw_span_ordinals_inclusive=p["pairs"][0]["legs"][0]["custody"]["raw_span_ordinals_inclusive"]),"ordinals reused")
    mutate("overlarge declared ordinal width hides missing raw samples",lambda p:p["pairs"][1]["legs"][0]["custody"]["raw_span_ordinals_inclusive"].__setitem__(1,
           p["pairs"][1]["legs"][0]["custody"]["raw_span_ordinals_inclusive"][1]+1),"count")
    mutate("fixture callback cannot attach a purported native presentation map",lambda p:p["timebase"].update(app_surface_clock_bridge={"not":"supported"}),"not Android")
    mutate("other custody nested field cannot override clock",lambda p:p["pairs"][1]["legs"][0]["custody"].update(override_clock="untrusted"),"custody schema")
    rejected("legacy v1 packet is not silently upgraded to independent timebase",legacy["render"],"v1.1 custody comparison packet schema")
    # Rebasing exact bytes isn't new raw evidence; keep predecessor fingerprint
    # gate even when all custody interval/ordinal metadata is nonoverlapping.
    exact_copies=copy.deepcopy(legacy["render"]);original=exact_copies["pairs"][0]
    exact_copies["pairs"]=[retag(shifted(copy.deepcopy(original),i*100_000_000,"render"),i) for i in range(3)]
    rejected("disjoint plot still rejects exact raw frame-vector replay",attach(exact_copies,g),"reused raw pacing")
    fake,clock=phantom(g,actual["render"])
    no_proof=compare(attach(fake,g,clock),pins,g)
    need(no_proof["status"]=="HOLD_UNWITNESSED_PHYSICAL" and no_proof["enough_nonoverlapping_shape_matches_per_context"] is True and
         not no_proof["enough_matches_per_context"] and no_proof["comparison_group_counts"]=={} and
         all(row["measurement_delta"] is None for row in no_proof["pairs"]),"no phantom physical denominator despite disjoint shape")
    audit=copy.deepcopy(clock);audit["app_surface_clock_bridge"]=None
    rejected("physical presentation without optional validated bridge",attach(fake,g,audit),"presentation bridge")
    audit=copy.deepcopy(clock);audit["app_surface_clock_bridge"]["clock_source"]="android_clock_monotonic_us"
    rejected("Android monotonic vs boottime no identity bridge",attach(fake,g,audit),"identical monotonic origin")
    audit=copy.deepcopy(clock);audit["app_surface_clock_bridge"]["mapping"]="arbitrary_offset"
    rejected("source capture timestamp origin not inferred through unknown offset",attach(fake,g,audit),"no implicit clock")
    fake_cpu,cpu_clock=phantom(g,actual["route"])
    with_claim=compare(attach(fake_cpu,g,cpu_clock),pins,g)
    need(with_claim["status"]=="HOLD_UNWITNESSED_PHYSICAL" and not with_claim["enough_matches_per_context"] and
         with_claim["comparison_group_counts"]=={} and all(r["measurement_delta"] is None for r in with_claim["pairs"]),
         "disjoint CPU windows are not witnessed CPU time")
    cpu_clock["app_surface_clock_bridge"]=clock["app_surface_clock_bridge"]
    rejected("CPU scopes must not pull in render bridge clock",attach(fake_cpu,g,cpu_clock),"CPU scope")
    return {"old_scope_and_numeric_controls_unchanged":{"method_positive":len(v1["settings_and_admission_controls"]["public_fixture_method_shapes"]),
          "negative":len(v1["settings_and_admission_controls"]["specific_refusals"]),"first_use":v1["settings_and_admission_controls"]
          ["modeled_single_category_first_use_sign_reversal_even_when_pretending_steady_is_free"],
          "severe_tail_callback_controls":v1["settings_and_admission_controls"]["exact_archived_noncomparable_callback_tail_controls"],
          "cross_domain_authority_still_disabled":True},
        "independent_exact_peer_and_own_reproduction":road,"exact_prev_adverse_v1_showed_three_with_only_one_envelope":legacy_repro,
        "new_denominator_rejections":safety,"new_denominator_rejection_count":len(safety),
        "chronological_disjoint_positive_methods":good,"relative_callback_vectors_source_mapping":maps["render"],
        "same_clock_disjoint_different_context_groups_do_not_pool":sorted(groups["comparison_group_counts"].values()),
        "unwitnessed_disjoint_present_still_no_physical_count":no_proof,"unwitnessed_disjoint_CPU_still_no_physical_count":with_claim,
        "device_samples_acquired_or_promoted":0,"typed_scope_gate_never_authorizes_ship_settings_or_capture":True}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--shared",type=Path,required=True);p.add_argument("--input",type=Path)
    a=p.parse_args();need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    shared=a.shared.absolute()
    g,previous=old_core(shared)
    if a.input is None:
        result={"schema":"orom.lr113-D.cost-readiness-capture-custody-v1.1/1",
            "status":"PASS_TYPED_SINGLE_CLOCK_CUSTODY_SHAPE_ONLY__PHYSICAL_AND_INTEGRATION_HOLD",
            "previous_seal":V1_MANIFEST,"previous_exact_numeric_replay":V1_REPORT,"public_source_pins":previous["source_pins"],
            "closed_clock_design":"no multiple boot/mapping/recorder roots in a packet; no cross-packet pooling",
            "device_cpu_GPU_frame_metrics_witnessed":0,"review":proof(shared,g,previous,roadmap(shared))}
    else:
        q=g.parse(read(a.input))
        need(type(q) is dict and q.get("origin")=="physical_capture_claim","fixture method is internal, not external evidence")
        result=compare(q,previous["candidate_source_sha256"],g)
    print(json.dumps(result,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,AttributeError,IndexError,KeyError,OSError,ArithmeticError) as e:
        print(json.dumps({"status":"HOLD","reason":str(e),"not_approved_to_apply_or_ship":True}),file=sys.stderr)
        raise SystemExit(2)
