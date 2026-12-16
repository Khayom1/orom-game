"""Replay optional support-probe scaling on the exact verified Godot 4.6.3 Linux engine."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import tempfile

SLUG="j3-122-physics-scaling"
ROOT=Path(__file__).resolve().parents[3]
SRC=ROOT/"prototypes"/"jarvis3"/SLUG
FILES=("project.godot","probe_budget.gd","benchmark.gd")
SCOPE="optional current-support diagnostics only; native rigid bodies unchanged"
ENGINE="4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
REFERENCE={
    "commit":"07144e70a89254677a387ec56243a34cfd677509",
    "tree":"516dcdd1d50e7c440b0b50a110e3d161696fa02d",
    "path":"prototypes/jarvis3/j3-119-vehicle-physics/vehicle_body.gd",
    "blob":"0e20d16e268ffe08e40481a993547efd7d2700b4",
    "sha256":"5cb85aa858d955cc3c7f14362c8dd7bd3f6a8cb2b356ed81830611b296b80f59",
}
PREFIX="J3_SCALING_RECEIPT "
CONTROLS=(
    "active_work_never_charged_to_optional_budget","all_unstable_kept_full","before_impulse_still_sleeping",
    "epoch_change_discards_proofs","native_impulse_wakes_body","toy_body_engine_sleep_eligible",
    "overcapacity_expiry_promotes_to_full","stable_proxy_initially_sleeping","tile_lost_after_clean_audit",
    "invalid_epoch_rejected_from_optional","nonfinite_velocity_rejected_from_optional",
)
CONTROL_ON=(
    "moving_after_wake_stays_full","non_boolean_occupancy_forces_full","occupancy_forces_full",
    "pending_input_forces_full","stale_frame_fails_closed","unclassified_role_kept_full",
    "visibility_forces_full","wrong_population_fails_closed",
)
CONTROL_OFF=("fixture_policy_stable_control","stable_proxy_optional_not_full","stable_reenters_after_lease_and_window")
PAIRS=5
SAFE_KEYS=("moving_slot_displacement_m","moving_slot_final_speed_m_s","parked_drift_max_m","probe_misses",
           "start_tick","end_tick","sample_ticks","body_count","full_vehicle_ticks","audit_vehicle_ticks",
           "max_audits_per_tick","max_audit_gap_ticks")
TIME_KEYS=("p50_us","p95_us","p99_us")


class Rejected(RuntimeError):
    """A measurement or safety signal falls outside the claimed fixture contract."""


def need(condition,label):
    if not condition:
        raise Rejected(label)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def verify_reference(repo: Path) -> dict:
    def git(*argv):
        p=subprocess.run(["git","--git-dir",str(repo),*argv],
                         env={**os.environ,"GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"},
                         capture_output=True,timeout=10)
        need(p.returncode==0,f"reference read failure: {p.stderr!r}")
        return p.stdout
    target=REFERENCE["commit"]+":"+REFERENCE["path"]
    need(git("rev-parse",REFERENCE["commit"]+"^{tree}").decode().strip()==REFERENCE["tree"],"reference tree")
    need(git("rev-parse",target).decode().strip()==REFERENCE["blob"],"reference blob")
    ref=git("show",target)
    need(hashlib.sha256(ref).hexdigest()==REFERENCE["sha256"] and b"can_sleep = false" in ref and b"state.get_space_state().intersect_ray" in ref,
         "reference body exact or required suspension evidence")
    return dict(REFERENCE,verified_from_local_git=True,old_ray_suspension_allowed_to_sleep=False)


def verify_common(result, mode):
    need(result["engine"]=="4.6.3-stable (official)" and result["scope"]==SCOPE and result["mode"]==mode,
         f"scope {mode}")
    need(result["failures"]==[] and result["no_mandatory_full_skip"] is True,f"full-path safeguard {mode}")


def verify_controls(result):
    verify_common(result,"controls")
    c=result["checks"]
    need(result["body_count"]==18,"control population")
    for key in CONTROLS:
        need(c[key] is True,f"control {key}")
    for key in CONTROL_ON:
        need(type(c[key]) is int and c[key]==1,f"control {key}")
    for key in CONTROL_OFF:
        need(type(c[key]) is int and c[key]==0,f"control {key}")
    need(c["unforced_transition_drift_m"]<=.001 and c["native_impulse_displacement_m"]>=.12,"motion/drift safeguard")
    need(1<=c["support_miss_observed_in_ticks"]<=27 and 1<=c["support_loss_forced_full_in_ticks"]<=27,"hidden support expiry")
    need(c["overcapacity_optional_cap_intact"]==4,"overcapacity budget")


def verify_pair(results):
    need(set(results)=={"baseline","bounded"},"A/B pair incomplete")
    a,b=results["baseline"],results["bounded"]
    for mode,r in results.items():
        verify_common(r,mode)
        need(r["body_count"]==96 and r["sample_ticks"]==160 and r["start_tick"]==215 and r["end_tick"]==374,
             f"measurement envelope {mode}")
        need(r["full_vehicle_ticks"]>=960 and r["max_audits_per_tick"]<=4 and 1<=r["max_audit_gap_ticks"]<=26,
             f"fairness and moving coverage {mode}")
        need(r["moving_slot_displacement_m"]>3 and r["moving_slot_final_speed_m_s"]>.9 and r["parked_drift_max_m"]<=.001
             and r["probe_misses"]==0, f"same functioning physical bodies {mode}")
        timing=[r[k] for k in TIME_KEYS]
        need(all(type(x) is int and x>0 for x in timing) and timing==sorted(timing),f"timing samples {mode}")
    for key in SAFE_KEYS:
        need(a[key]==b[key],f"A/B physical or policy drift: {key}")
    need(a["total_probing_rays"]==a["sample_ticks"]*a["body_count"]*8,"baseline actual work count")
    need(b["total_probing_rays"]==(b["full_vehicle_ticks"]+b["audit_vehicle_ticks"])*8,"bounded actual work count")
    need(b["total_probing_rays"] < a["total_probing_rays"]*.25,"expected parked-heavy workload distinction")


def replay(engine,mode):
    with tempfile.TemporaryDirectory(prefix="orom-j3-budget-") as tmp:
        path=Path(tmp)
        for n in FILES:
            need((SRC/n).is_file() and not (SRC/n).is_symlink(),f"source {n}")
            shutil.copyfile(SRC/n,path/n)
        env={**os.environ,"LC_ALL":"C","XDG_CONFIG_HOME":str(path/"config"),
             "XDG_CACHE_HOME":str(path/"cache"),"XDG_DATA_HOME":str(path/"data")}
        argv=[str(engine),"--headless","--fixed-fps","60","--path",str(path),"--script","res://benchmark.gd","--",mode]
        p=subprocess.run(argv,capture_output=True,text=True,timeout=30,cwd=path,env=env)
        rs=[line.removeprefix(PREFIX) for line in p.stdout.splitlines() if line.startswith(PREFIX)]
        need(p.returncode==0 and len(rs)==1 and ENGINE in p.stdout and not p.stderr.strip()
             and not any(x in p.stdout for x in ("ERROR:","WARNING:")), f"engine {mode}: {p.stderr or p.stdout}")
        return json.loads(rs[0])


def capture(engine, repo):
    need(engine.is_file() and digest(engine)==ENGINE_SHA256,"official Linux Godot 4.6.3 executable required")
    ref=verify_reference(repo) if repo else dict(REFERENCE,verified_from_local_git=False,old_ray_suspension_allowed_to_sleep=False)
    sig={n:digest(SRC/n) for n in FILES}
    checks=[replay(engine,"controls") for _ in range(3)]
    for c in checks:
        verify_controls(c)
    need(checks[0]==checks[1]==checks[2],"quantized control replay differences")
    series=[]
    for i in range(PAIRS):
        order=("baseline","bounded") if i%2==0 else ("bounded","baseline")
        pair={mode:replay(engine,mode) for mode in order}
        verify_pair(pair)
        series.append({"order":list(order),"result":pair})
    for p in series:
        for mode in ("baseline","bounded"):
            for key in SAFE_KEYS+("total_probing_rays",):
                need(p["result"][mode][key]==series[0]["result"][mode][key],f"unsafe inter-run difference {mode}/{key}")
    need(sig=={n:digest(SRC/n) for n in FILES},"source changed during run")
    times={}
    for mode in ("baseline","bounded"):
        a=[p["result"][mode]["p50_us"] for p in series]
        times[mode]={"median_of_run_p50_us":statistics.median(a),"min_run_p50_us":min(a),"max_run_p50_us":max(a)}
    return {
        "schema":1,"reference":ref,"engine_version":ENGINE,"engine_sha256":ENGINE_SHA256,
        "host":platform.system()+"/"+platform.machine(),"source_sha256":sig,"replay_sha256":digest(Path(__file__)),
        "pairs":series,"same_machine_alternating_order":True,"time_summary":times,
        "control_runs":len(checks),"controls":checks[0],
        "measurement_limits":"Only synthetic probe-scheduler callback time; excludes solver, rendering, game and mobile.",
        "no_required_physics_workload_removed":True,
    }


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot",required=True,type=Path)
    ap.add_argument("--reference-git",type=Path)
    ap.add_argument("--receipt",type=Path)
    args=ap.parse_args()
    result=capture(args.godot.resolve(),args.reference_git.resolve() if args.reference_git else None)
    if args.receipt:
        args.receipt.write_text(json.dumps(result,indent=2,sort_keys=True,allow_nan=False)+"\n",encoding="utf-8")
    print("Three control replays and five alternating sequential native A/B pairs passed.")
    print(json.dumps(result["time_summary"],sort_keys=True))
