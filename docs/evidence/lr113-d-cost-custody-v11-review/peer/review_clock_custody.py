#!/usr/bin/env python3
"""Independently replay LR-113-D v1.1 clock custody with detached offline data."""
from copy import deepcopy
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
S=HERE.parent
NEW=S/"orom-lr113-mobile-cost-readiness-v1.1"
OLD=S/"orom-lr113-mobile-cost-readiness"
ROAD=S/"orom-lr113-mobile-cost-readiness-peer"
NEW_MAN="441090d74e4e92894690dbf80e8fb316d96a0603e4ece4c5f99c043f18ade54f"
NEW_RECEIPT="5ced4960ec31ee3346314d8386f5f893d4e7ca7082e7b5a0965e37e30757d901"
NEW_CODE="b28c753705753898873c35fc364ec1b6b10f49b9b812adf6323de624f3faf2e2"
OLD_MAN="50fd8d24248fb793cacc88d8464ea9f9843c583fa513b8393536ad922ff85cfe"
OLD_RECEIPT="8fc9a5165732ab421b78465d676c577f1e92088ff6fd26d23f98dbc438dd648e"
OLD_CODE="8bb3a3deffb4c41cf03c7206e915fedf6994b27fa24335a3740f3a3e06b59b71"
ROAD_MAN="ac08c64dfb178a48f210bcb505e6e53f41473d812b544baf8b8ff3416f5f9a3f"
ROAD_RECEIPT="5de6ac3fdf499642322d4f3d36aa5cdac8b387db81db65143f01837b8ddd15a6"
A35=S/"orom-lr103-a35-perf-corrected/a35-readiness-v1.2/fixtures/synthetic-aba.json"
A35_SHA="4b1235a93916cde23c2d553bdfe2ad53bdd44404e54a8348da0d2e9975ceb58d"
MODE="-IOB" if sys.flags.optimize else "-IB"
SCHEMA="orom.lr113-D.cost-comparison-input/1.1"
PUB="public_fixture_only_relative_to_rebased_monotonic_us"
BOOT="android_clock_boottime_us"
MONO="android_clock_monotonic_us"
CLOCK_MAX=10**15
KEY="present_or_callback_timestamps_us"
LANES=("route","far","render")
NOTES=[]
REFUSALS=[]
QUARANTINE=[]


def need(ok,label):
    if not ok:raise ValueError(label)


def check(label,ok):
    need(ok and label not in NOTES,label)
    NOTES.append(label)


def exact(p,h):
    need(p.is_file() and p.resolve()==p,"immutable file "+str(p))
    b=p.read_bytes()
    need(sha256(b).hexdigest()==h,"raw digest differs "+str(p))
    return b


def digest(p):
    return sha256(json.dumps(p,sort_keys=True,separators=(",",":"),ensure_ascii=False,allow_nan=False).encode()).hexdigest()


def code(p,h,mod):
    exact(p,h)
    spec=importlib.util.spec_from_file_location(mod,p)
    m=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def verify_previous():
    for root,mh,rh,label,name in (
       (OLD,OLD_MAN,OLD_RECEIPT,"original numeric author","cost-readiness-replay.json"),
       (ROAD,ROAD_MAN,ROAD_RECEIPT,"exact overlap peer","independent-result.json"),
       (NEW,NEW_MAN,NEW_RECEIPT,"own-source correction under review","custody-replay.json")):
        m=json.loads(exact(root/"freeze-manifest.json",mh))
        for n,v in m["files"].items():
            check("Exact "+label+" payload "+n,len(exact(root/n,v["sha256"]))==v["bytes"])
        exact(root/name,rh)
    current=exact(NEW/"custody-replay.json",NEW_RECEIPT)
    old=exact(OLD/"cost-readiness-replay.json",OLD_RECEIPT)
    for root,name,reported in ((NEW,"custody_gate.py",current),(OLD,"cost_gate.py",old)):
        out=subprocess.check_output([sys.executable,MODE,str(root/name),"--shared",str(S)],cwd=root,timeout=30)
        check("Exact full offline authored replay "+name,reported==out)
    # Read peer and phase files only; never execute an archived project or the
    # independent review's old script. Load only the two audited pure gates.
    a=code(NEW/"custody_gate.py",NEW_CODE,"independent_custody_candidate_v11")
    b=code(OLD/"cost_gate.py",OLD_CODE,"independent_cost_predecessor_v1")
    road=json.loads(exact(ROAD/"independent-result.json",ROAD_RECEIPT))
    cal=json.loads(exact(A35,A35_SHA))
    n=sum(len(w["frames_us"])-1 for t in cal["traces"] for w in t["windows"])
    check("Original A35 10521 synthetic callback intervals in exact immutable archive, no device or trusted prior",
          n==10521 and len(cal["traces"])==26 and cal["actual_device"] is None and
          cal["provenance"]=="synthetic_generated_no_engine_no_device" and b.TRUSTED_PHYSICAL=={} and
          json.loads(current)["device_cpu_GPU_frame_metrics_witnessed"]==0 and
          json.loads(current)["review"]["old_scope_and_numeric_controls_unchanged"]["negative"]==26)
    return a,b,road,cal,json.loads(old)["candidate_source_sha256"]


def time_registry(kind=PUB,lane="route",salt="fixture-origin"):
    origin=A35_SHA if kind==PUB else digest([kind,salt])
    rec=digest(["recorder projection only",salt])
    bridge=None
    if kind!=PUB and lane=="render":
        bridge={"clock_source":kind,"clock_unit":"us","clock_origin_sha256":origin,
                "mapping":"identity_microseconds_same_clock","app_surface_identity_sha256":digest("scope claim only")}
    return {"clock_source":kind,"clock_unit":"us","clock_origin_sha256":origin,
            "recording_custody_sha256":rec,"app_surface_clock_bridge":bridge}


def keyed(leg,lane):
    return leg["payload"][KEY if lane=="render" else "events"]


def install(old,clock=None,ordinal_start=0):
    # Build the complete v1.1 wire independently of the author's attach helper.
    p=deepcopy(old)
    p.update(schema=SCHEMA,timebase=deepcopy(clock or time_registry()))
    curr=ordinal_start
    h=digest(p["timebase"])
    r=p["timebase"]["recording_custody_sha256"]
    for v in p["pairs"]:
        for leg in v["legs"]:
            n=len(keyed(leg,p["lane"]))
            leg["custody"]={"timebase_sha256":h,"recording_custody_sha256":r,
                            "raw_span_ordinals_inclusive":[curr,curr+n-1]}
            curr+=n
    return p


def old_fixtures(b,pins,cal):
    return {lane:b.fixture_packet(cal["traces"][4],pins,lane,digest("read-only independent early bracket")) for lane in LANES}


def phases(p):
    return [l for v in p["pairs"] for l in v["legs"]]


def tag(v,i):
    v["visit"]="read-only-study-visit-"+str(i)
    for j,l in enumerate(v["legs"]):l["id"]="read-only-"+str(i)+"-arm-"+str(j)


def shift(v,lane,offset):
    for l in v["legs"]:
        l["window"]=[q+offset for q in l["window"]]
        if lane=="render":
            l["payload"][KEY]=[q+offset for q in l["payload"][KEY]]


def close_scope(v,label,key="camera_path"):
    for leg in v["legs"]:
        for field in ("output_context_first","output_context_last"):
            leg[field][key]=digest(label)


def mock_physical(p):
    # Authors already explicitly prohibit entering physical metrics or any
    # provider. Values here are synthetic schema-control operands only.
    q=deepcopy(p);lane=p["lane"]
    q.update(origin="physical_capture_claim",domain="android_app_surface_present_interval_us" if lane=="render"
             else "scoped_thread_cpu_ns",witness=digest("typed self claim"))
    for visit in q["pairs"]:
        for i,l in enumerate(visit["legs"]):
            for k in ("output_context_first","output_context_last"):
                c=l[k];c.update(capture_unit="synthetic-physical-identifier",capture_surface="synthetic-output-id",warm_class="warm")
                lobby=c["settings"];lobby.update(pipeline="mobile_vulkan_arm64",engine_reference="4.6.3-stable")
            if i==1:
                l["artifact_sha256"]=digest(["distinct fake APK by lane",lane])
            if lane=="render":
                l["raster"].update(timing_source="exact_android_app_surface_frametimeline")
            else:
                for i,row in enumerate(l["payload"]["events"]):row["thread_ns"]=910+i
    return q


def denied(a,b,pins,p,label,why):
    try:a.compare(p,pins,b)
    except (a.Hold,b.Hold,TypeError) as e:
        check(label,why in str(e))
        REFUSALS.append({"case":label,"reason":str(e)})
    else:raise ValueError("wrongly admitted "+label)


def disjoint(a,b,pins,fixtures,cal):
    ans={}; positive={}
    # Deterministic independent choice of the full archived relative vectors.
    windows=[(t["windows"][i],t)for index,t in enumerate(cal["traces"])
             if t["route"]=="dense_clear" and index in (5,6,7,8,9,10) for i in (0,2)]
    picked=[]
    known=set()
    for w,t in windows:
        intervals=tuple(y-x for x,y in zip(w["frames_us"],w["frames_us"][1:]))
        if intervals not in known and w["scale_milli"]==666:
            known.add(intervals);picked.append((w,t,intervals))
        if len(picked)==9:break
    check("Nine exact distinct full callback sequences selected independently from same-scale dense_clear archive",len(picked)==9)
    for lane,base_q in fixtures.items():
        old=deepcopy(base_q)
        base_visit=old["pairs"][0]
        old["pairs"]=[]
        for i in range(3):
            v=deepcopy(base_visit)
            tag(v,i)
            shift(v,lane,60_000_000*i)
            if lane=="render":
                for j,l in enumerate(v["legs"]):
                    w,t,delta=picked[3*i+j]; start=l["window"][0]
                    offset=start-w["frames_us"][0]
                    l["payload"][KEY]=[x+offset for x in w["frames_us"]]
                    l["window"]=[l["payload"][KEY][0],l["payload"][KEY][-1]]
                    for k in ("output_context_first","output_context_last"):
                        l[k]["settings"]["scale_milli"]=666
                    need(delta==tuple(y-x for x,y in zip(l["payload"][KEY],l["payload"][KEY][1:])),
                         "independent synthetic numeric vectors fill exact tuple")
            old["pairs"].append(v)
        p=install(old)
        before=deepcopy(p)
        prev=b.grade(old,pins)
        new=a.compare(p,pins,b)
        check("Synthetic three separate chronological "+lane+" visits pass exact no-change predecessor core and no input mutation",
              all(prev[k]==new[k] for k in prev) and new["enough_matches_per_context"] and
              new["enough_nonoverlapping_shape_matches_per_context"] and new["status"]=="METHOD_ONLY_NO_DEVICE_ADMISSION"
              and not new["witness_verified"] and not new["device_custody_or_cross_packet_clock_correlation_verified"] and p==before)
        reports=new["capture_custody"]["bound_custody_plot_by_visit"]
        merged=[v for triplet in reports for v in triplet["legs"]]
        check("Global typed interval and ordinal audit independently matches each "+lane+" payload count",
              all(i["window_us_inclusive_boundaries"][1]<j["window_us_inclusive_boundaries"][0] and
                  i["raw_record_span_inclusive"][1]<j["raw_record_span_inclusive"][0] for i,j in zip(merged,merged[1:])) and
              [x["raw_record_span_inclusive"][1]-x["raw_record_span_inclusive"][0]+1 for x in merged]==
              [len(keyed(l,lane)) for l in phases(p)])
        positive[lane]=old
        ans[lane]={"method_only_group_counts":new["comparison_group_counts"],"visits":3,"capture_custody":new["capture_custody"],
                   "render_scale_milli_only_if_render":666 if lane=="render" else None,"authority":False}
    return positive,ans


def exact_overlap(a,b,pins,bases,road):
    found=[]
    for lane,one in bases.items():
        p=deepcopy(one);source=p["pairs"][0];p["pairs"]=[]
        for i in range(3):
            v=deepcopy(source);tag(v,i)
            if lane=="render":
                for l in v["legs"]:
                    l["payload"][KEY][1]+=i+1
            p["pairs"].append(v)
        matched=road["cross_visit_overlap_residue"][lane]
        old=b.grade(p,pins)
        check("Exact v1 prior simultaneous shifted-vector problem independently reproduced "+lane,
              old["enough_matches_per_context"] and matched["absolute_triplet_intervals_independent"]==1 and
              all([l["window"] for l in v["legs"]]==matched["same_clock_windows"] for v in p["pairs"]) and
              (lane!="render" or matched["render_interior_offset_us"]==[1,2,3]))
        denied(a,b,pins,install(p),lane+" exact three copied envelopes after v1.1","overlapping/")
        q=mock_physical(p)
        for clock in (BOOT,MONO):
            denied(a,b,pins,install(q,time_registry(clock,lane)),lane+" same-window history false physical "+clock,
                   "overlapping/")
        # Changing thermal/scene labels across visits must not create a legal
        # separate visit even before the minimum-three subgroup calculation.
        close_scope(p["pairs"][1],"separately labeled lighting scope","lighting_climate")
        denied(a,b,pins,install(p),lane+" same-window with changed subgroup","overlapping/")
        found.append({"lane":lane,"historical_unique_wall_triplet":1,"historical_claim_ids":3,
                "preserved_numeric_no_physical_metrics":True,"old_enough":True,"new_status":"blank HOLD at preflight"})
    return found


def fake_quarantined(r,n=3):
    return (r["status"]=="HOLD_UNWITNESSED_PHYSICAL" and r["witness_verified"] is False and
            r["approved_to_integrate_ship_or_apply_settings"] is False and
            not r["enough_matches_per_context"] and r["comparison_group_counts"]=={} and
            r["enough_nonoverlapping_shape_matches_per_context"] is True and
            len(r["pairs"])==n and all(k["phase_reports_in_declared_domain"]==[] and
                 k["measurement_delta"] is None for k in r["pairs"]))


def physical_claims(a,b,pins,positive):
    for lane,old in positive.items():
        fake=mock_physical(old)
        for kind,salt,witness in product((BOOT,MONO),("clock epoch one","separate clock epoch two"),
                                       ("old report-looking", "packet-bytes-self-sign")):
            c=time_registry(kind,lane,salt)
            q=install(fake,c)
            q["witness"]=OLD_RECEIPT if witness=="old report-looking" else digest({k:v for k,v in q.items() if k!="witness"})
            result=a.compare(q,pins,b)
            label=lane+" full typed structural claim "+str((kind,salt,witness))
            check(label,fake_quarantined(result) and not result["device_custody_or_cross_packet_clock_correlation_verified"])
            QUARANTINE.append({"lane":lane,"clock":kind,"other_clock_separate":salt,
                               "self_witness_type":witness,"physical_metrics":None,"physical_match_count":0})
        q=install(fake,time_registry(BOOT,lane))
        q["pairs"][2]["legs"][0]["custody"]["timebase_sha256"]=digest(time_registry(MONO,lane))
        denied(a,b,pins,q,"No mixed BOOTTIME and MONOTONIC even with one hash-looking separate leg "+lane,"different capture")
        q=install(fake,time_registry(BOOT,lane))
        q["pairs"][2]["legs"][0]["custody"]["recording_custody_sha256"]=digest("other recorder")
        denied(a,b,pins,q,"No mixed recorder ordinals in common packet "+lane,"recording")
        q=install(fake,time_registry(BOOT,lane))
        q["timebase"]["clock_origin_sha256"]=digest("unknown reset")
        if lane=="render":
            q["timebase"]["app_surface_clock_bridge"]["clock_origin_sha256"]=q["timebase"]["clock_origin_sha256"]
        denied(a,b,pins,q,"Cannot silently swap origin while keeping exact previously packed leg hashes "+lane,"different capture")
        if lane=="render":
            for field,val in (("clock_source",MONO),("clock_unit","ns"),("clock_origin_sha256",digest("other boot")),
                              ("mapping","ns_conversion"),("app_surface_identity_sha256","surface-name")):
                c=time_registry(BOOT,lane); c["app_surface_clock_bridge"][field]=val
                denied(a,b,pins,install(fake,c),"App surface clock bridge no assumed translation "+field,"identical monotonic origin")
            c=time_registry(BOOT,lane); c["app_surface_clock_bridge"]=None
            denied(a,b,pins,install(fake,c),"App surface needs exact presentation bridge metadata","presentation bridge")
        else:
            c=time_registry(BOOT,lane); c["app_surface_clock_bridge"]=time_registry(BOOT,"render")["app_surface_clock_bridge"]
            denied(a,b,pins,install(fake,c),"No clock bridge in isolated CPU "+lane,"CPU scope")
    # Do not mutate or install an allowlist in the real pinned source object.
    # Shim exposes a nonempty old registry to test v1.1 refusal without using
    # any voucher or executing the old grade in that scenario.
    class OldRegistryShim:
        def __getattr__(self,k):
            if k=="TRUSTED_PHYSICAL":
                return {digest("old redacted fake"):digest("old fake stale evidence voucher")}
            return getattr(b,k)
    q=install(mock_physical(positive["route"]),time_registry(BOOT,"route"))
    denied(a,OldRegistryShim(),pins,q,"Predecessor witness without v1.1 clock and recording lineage cannot carry over","no carry-over")


def additional(a,b,pins,positive,fixtures):
    for lane,old in positive.items():
        seed=install(old)
        def control(name,f,reason):
            x=deepcopy(seed)
            f(x)
            denied(a,b,pins,x,lane+" "+name,reason)
        def align(x,difference):
            j=x["pairs"][1]
            prior=x["pairs"][0]["legs"][-1]["window"][-1]
            shift(j,lane,prior+difference-j["legs"][0]["window"][0])
        control("inclusive temporal endpoint abuts next visit",lambda x:align(x,0),"touching")
        control("one microsecond overlap at boundary",lambda x:align(x,-1),"overlapping")
        pos=deepcopy(seed);align(pos,1)
        out=a.compare(pos,pins,b)
        check(lane+" one microsecond beyond closed timestamp bounds is safe method-only shape",
              out["enough_matches_per_context"] and out["status"]=="METHOD_ONLY_NO_DEVICE_ADMISSION")
        def ordinal_align(x,difference):
            leg=x["pairs"][1]["legs"][0]
            last=x["pairs"][0]["legs"][-1]["custody"]["raw_span_ordinals_inclusive"][1]
            _,u=leg["custody"]["raw_span_ordinals_inclusive"]
            n=len(keyed(leg,lane))
            leg["custody"]["raw_span_ordinals_inclusive"]=[last+difference,last+difference+n-1]
        control("inclusive raw ordinal endpoint abuts next visit",lambda x:ordinal_align(x,0),"ordinals reused")
        control("one previous ordinal from another context is held",lambda x:ordinal_align(x,-1),"ordinals reused")
        pos=deepcopy(seed);ordinal_align(pos,1)
        out=a.compare(pos,pins,b)
        check(lane+" adjacent positive ordinal immediately after inclusive prior last is valid synthetic",
              out["enough_matches_per_context"] and out["status"]=="METHOD_ONLY_NO_DEVICE_ADMISSION")
        def cross_group_ordinal(x):
            close_scope(x["pairs"][2],"different scope")
            end=x["pairs"][1]["legs"][-1]["custody"]["raw_span_ordinals_inclusive"][1]
            l=x["pairs"][2]["legs"][0];n=len(keyed(l,lane))
            l["custody"]["raw_span_ordinals_inclusive"]=[end,end+n-1]
        control("global duplicate ordinals cannot move to new camera subgroup",cross_group_ordinal,"ordinals reused")
        control("timebase rejects unknown third clock provenance",lambda x:x["timebase"].update(clock_source="host-realtime-ns"),"not Android")
        control("missing real capture origin fingerprint",lambda x:x["timebase"].update(clock_origin_sha256=""),"unknown time origin")
        control("scope changed after recording timebase bind",lambda x:x["timebase"].update(recording_custody_sha256=digest("unbound rotation")),"recording")
        control("boolean sample ending ordinal",lambda x:x["pairs"][1]["legs"][0]["custody"].update(raw_span_ordinals_inclusive=[2,True]),
                "invalid raw")
        control("partial ordinal count hides a captured sample",lambda x:x["pairs"][2]["legs"][-1]["custody"]["raw_span_ordinals_inclusive"].__setitem__(1,
                  x["pairs"][2]["legs"][-1]["custody"]["raw_span_ordinals_inclusive"][1]-1),"count")
        control("scope expiry unsupported field cannot authorize reuse",lambda x:x["timebase"].update(expiry_us=0),"timebase/custody schema")
        control("packet TTL assertion cannot give a clock origin",lambda x:x.update(capture_expires_us=CLOCK_MAX),"comparison packet schema")
        control("integer capture windows beyond declared bounded range",lambda x:x["pairs"][-1]["legs"][-1]["window"].__setitem__(1,CLOCK_MAX+1),
                "invalid window microseconds")
        control("integer sample ordinals beyond declared bounded range",lambda x:x["pairs"][-1]["legs"][-1]["custody"].update(raw_span_ordinals_inclusive=[CLOCK_MAX,CLOCK_MAX+1]),
                "invalid raw")
        partial=deepcopy(seed)
        close_scope(partial["pairs"][2],"different workload context")
        out=a.compare(partial,pins,b)
        check(lane+" disjoint scope split 2+1 never pools to minimum 3",not out["enough_matches_per_context"] and
              sorted(out["comparison_group_counts"].values())==[1,2] and
              out["capture_custody"]["all_visit_envelopes_and_raw_ranges_globally_disjoint_before_context_count"])
    old=deepcopy(fixtures["route"])
    q=install(old)
    # Move the whole closed last CPU leg to the maximum legal endpoint.
    last=q["pairs"][0]["legs"][-1];dur=last["window"][1]-last["window"][0]
    last["window"]=[CLOCK_MAX-dur,CLOCK_MAX]
    x=a.compare(q,pins,b)
    check("Within-bound last CPU sample endpoint can reach maximum, no inferred expiry or actual time",
          x["status"]=="METHOD_ONLY_NO_DEVICE_ADMISSION" and not x["enough_matches_per_context"])
    q=install(old)
    B=q["pairs"][0]["legs"][1]
    B["payload"]["events"][6]["outcome"]="candidate"
    denied(a,b,pins,q,"Expired prior route generation still cannot qualify a current route hit","stale")
    q=install(old)
    B=q["pairs"][0]["legs"][1]
    B["payload"]["events"].pop()
    B["custody"]["raw_span_ordinals_inclusive"][1]-=1
    denied(a,b,pins,q,"Missing epoch retirement/invalidation still fails unchanged original accounting","closed measured")
    for lane,old in fixtures.items():
        q=install(old)
        unwrapped,plot=a.projections(q,b)
        check(lane+" exact v1 projection preserves full numeric tapes, measurements and grouping prerequisites",
              unwrapped==old and plot["window_clock_unit"]=="us" and
              b.grade(old,pins)["pairs"]==a.compare(q,pins,b)["pairs"])
    # Same raw layout shifted in time must still fail exact existing vector replay guard.
    old=deepcopy(fixtures["render"])
    one=old["pairs"][0]
    old["pairs"]=[]
    for i in range(3):
        v=deepcopy(one);tag(v,i);shift(v,"render",90_000_000*i);old["pairs"].append(v)
    denied(a,b,pins,install(old),"Reused exact callback vectors remain rejected even with disjoint spans","reused raw pacing")


def main():
    a,b,road,cal,pins=verify_previous()
    fixtures=old_fixtures(b,pins,cal)
    fixed=exact_overlap(a,b,pins,fixtures,road)
    positive,shapes=disjoint(a,b,pins,fixtures,cal)
    physical_claims(a,b,pins,positive)
    additional(a,b,pins,positive,fixtures)
    report={"schema":"orom.lr113-D.mobile-cost-v11-independent-denominator-custody-peer/1",
            "verdict":"ACCEPT_NARROW_TYPED_SINGLE_CLOCK_DENOMINATOR_SOURCE__NATIVE_AND_CAPTURE_AUTHORITY_HELD",
            "author_manifest":NEW_MAN,"author_receipt":NEW_RECEIPT,"author_source":NEW_CODE,
            "v1_independent_peer_preserved":ROAD_MAN,"v1_same_window_exact_repro_for_all_lanes":fixed,
            "matching_valid_synthetic_shapes":shapes,"named_checks":len(NOTES),"check_names":NOTES,
            "negative_count":len(REFUSALS),"negative_controls":REFUSALS,"physical_case_count":len(QUARANTINE),
            "physical_void_proof":QUARANTINE,"real_device_cpu_gpu_frames_or_capture_acquired":0,
            "real_witness_allowed":0,"clock_scope_relabels_do_not_authorize_cross_packet_pooling":True,
            "wrong_clock_scope_or_retired_route_epoch_not_admitted":True,"stock_runtime_J3_J4_settings_APK_CI_and_cost_changed":False}
    print(json.dumps(report,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
