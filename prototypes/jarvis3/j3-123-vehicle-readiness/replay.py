"""Verify exact upstream interfaces and replay the synthetic quarantine on Godot 4.6.3."""
from __future__ import annotations

import argparse
import json
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types

SLUG = "j3-123-vehicle-readiness"
SRC = Path(__file__).resolve().parent
ROOT = SRC.parents[2]
DOCS = ROOT/"docs"/"evidence"/"jarvis3"/SLUG
SOURCES = ("fixture.gd","readiness_gate.gd","vehicle_observer.gd")
MANIFEST_SHA256 = "ed0ef94976361acd64cd04dd7d3587fc340d3c5fd23a7228ef2edb5d3f53dfd1"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE = "4.6.3.stable.official.7d41c59c4"
REPEATS = 4
PREFIX = "J3_READINESS_RECEIPT "
HOLD = {
    4:"TAINTED_PROVIDER",8:"STALE_OR_UNBOUND_PRODUCER",12:"STALE_OR_UNBOUND_PRODUCER",
    16:"STALE_OR_MUTATED_INPUT",20:"STALE_OR_MUTATED_INPUT",24:"NO_SYNTHETIC_PERMIT",
    28:"TAINT_AFTER_PREVIEW",33:"UNCONSUMED_SAMPLE",37:"NO_SYNTHETIC_PERMIT",
    41:"SUPPORT_OR_STABILITY_HELD",42:"SUPPORT_OR_STABILITY_HELD",43:"SUPPORT_OR_STABILITY_HELD",
    62:"STALE_OR_MUTATED_INPUT",66:"STALE_OR_UNBOUND_PRODUCER",70:"STALE_OR_UNBOUND_PRODUCER",
    74:"TAINTED_PROVIDER",78:"INVALID_LOCAL_EPOCH",82:"SUPPORT_OR_STABILITY_HELD",
    87:"FINAL_SUPPORT_CUT_CHANGED",91:"NO_FINAL_SUPPORT_WRITER",
}


class Rejected(ValueError):
    """A detached readiness evidence or prerequisite did not match."""


def require(test, reason):
    if not test:
        raise Rejected(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value,sort_keys=True,indent=2,allow_nan=False)+"\n").encode("utf-8")


def read(path, limit=160_000):
    require(path.is_file() and not path.is_symlink(),f"not a standalone regular file: {path.name}")
    with path.open("rb") as f:
        raw=f.read(limit+1)
    require(0<len(raw)<=limit,f"bounded read: {path.name}")
    return raw


def verify_manifest(raw):
    require(sha(raw)==MANIFEST_SHA256,"wrong pinned contract manifest")
    m=json.loads(raw)
    require(m["scope"]=="detached synthetic only" and m["approved_stock_runtime"] is False and
            m["actual_device_acceptance"] is False and m["shared_or_durable_save_writes"] is False,"manifest scope")
    return m


def exact_git(repo, m):
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    def git(*args):
        p=subprocess.run(["git","--no-replace-objects","--git-dir",str(repo),*args],
                         env=env,capture_output=True,timeout=12)
        require(p.returncode==0,f"immutable local checkout read failed: {p.stderr!r}")
        return p.stdout
    exact={}
    for lane, dep in m["dependencies"].items():
        commit=dep["commit"]
        require(git("rev-parse",commit+"^{tree}").decode().strip()==dep["tree"],f"pinned tree {lane}")
        for name, f in dep["materials"].items():
            expr=commit+":"+f["path"]
            raw=git("cat-file","blob",expr)
            require(0<len(raw)<=160_000 and sha(raw)==f["sha256"] and
                    git("rev-parse",expr).decode().strip()==f["blob"],f"pinned source {lane}/{name}")
            exact[name]=raw
    return exact


def load(name, raw):
    """Only callers that already verified the fixed manifest may call this."""
    require(name not in sys.modules,"fixture module namespace collision")
    mp=types.ModuleType(name)
    sys.modules[name]=mp
    try:
        exec(compile(raw,f"<verified:{name}>","exec",dont_inherit=True),mp.__dict__)
    finally:
        del sys.modules[name]
    return mp


def reject_call(error, code, fn):
    try:
        fn()
    except error as exc:
        require(code in str(exc),f"expected held {code}, got {exc}")
        return code
    raise Rejected(f"missing consumer hold {code}")


def compare_contracts(repo, exact):
    prior=json.loads(exact["pose_receipt"])["result"]
    require(prior["stock_authorized"] is False and prior["j2_phase_or_seat_attested"] is False and
            prior["results"]["restored_inside_callback_gate"]=="MATCH" and
            prior["results"]["restored_callback_adverse_midpoint_observed"] is True and
            prior["results"]["queued_same_callback_gate"]=="MATCH" and
            prior["results"]["hidden_bit_toy_ray_missing"] is True,
            "prior endpoint blind spots not the reviewed fixture")
    telemetry=load("_j3_123_readiness_old_telemetry",exact["telemetry"])
    envelope=load("_j3_123_readiness_old_envelope",exact["envelope"])
    cas=load("_j3_123_readiness_old_cas",exact["cas"])
    codec=envelope.load_codec(exact["condition"])
    original=telemetry.adapt(exact["trace"])
    vehicle=telemetry.HEADER["vehicle_id"]
    reading=original["condition_sample"]
    require(reading==dict(sample_id=1,duration_s=8,distance_m=33,powered_distance_m=20,hard_brake_m=9,engine_on_s=8)
            and original["actual_tire_load"]=="UNKNOWN","old approved synthetic telemetry projection changed")
    start=codec.module.new_state(vehicle,telemetry.HEADER["profile"])
    loaded=codec.module.advance(start,reading)["state"]
    require(loaded["odometer_m"]==33 and loaded["last_sample_id"]==1 and start["odometer_m"]==0,
            "old condition transition was not detached")
    repeated=reject_call(codec.module.ConditionError,"sample_id",lambda:codec.module.advance(loaded,reading))
    def build(id_, state):
        data=dict(schema=envelope.FIXTURE_SCHEMA,origin=envelope.ORIGIN,dataset_id="fixture:lr123-contract",
                  fixture_revision=1,vehicle_order=[id_],records=[state])
        return envelope.migrate_fixture(data,codec,expected_fixture_revision=1,expected_fixture_sha256=envelope.digest(data))
    no_envelope_retag=reject_call(envelope.Hold,"NON_SYNTHETIC_VEHICLE_ID",lambda:build(vehicle,loaded))
    env_id="fixture:lr123-contract"
    state0=envelope.open_envelope(build(env_id,codec.module.new_state(env_id,"farm_pickup")),codec)
    mismatch=reject_call(envelope.Hold,"STALE_OR_WRONG_ENVELOPE_REVISION",
                         lambda:envelope.open_envelope(state0,codec,expected_storage_revision=1))
    native_blob=reject_call(envelope.Hold,"REAL_OROMWORLD_FORMAT_UNSUPPORTED",lambda:envelope.decode(b"OROMWORLD2\nfixture"))
    cars,shops=cas.fixtures()
    shop=shops[0]["workshop_id"]
    with cas.FixtureStore(repo,cars,shops) as store:
        known=store.snapshot(cars[0]["vehicle_id"],shop)
        no_cas_retag=reject_call(cas.Rejected,"INVALID_FIXTURE_ID",lambda:store.admit_fixture_order(vehicle,shop,["replace_battery"],1000,1002))
        stale_cas=reject_call(cas.Rejected,"STALE_VEHICLE_GENERATION",
                              lambda:store.apply_fixture_vehicle(cars[0]["vehicle_id"],known["vehicle_generation"]+1,cars[0]))
        require(known==store.snapshot(cars[0]["vehicle_id"],shop),"denied CAS guards changed fixture snapshot")
    prior_cas=json.loads(exact["cas_receipt"])
    demo=cas.demo(repo)
    require(demo==prior_cas and demo["idempotent_token_replay"] and demo["rollback_probe"]=="after_stock",
            "existing disposable custody replay changed")
    return {
        "prior_exact_endpoint_blind_spot":True,"prior_hidden_bit_still_held":True,
        "pinned_telemetry_projection":reading,"pinned_actual_tire_load":"UNKNOWN",
        "condition_duplicate_refused":repeated,"envelope_stale_revision_refused":mismatch,
        "native_envelope_refused":native_blob,"envelope_cross_lane_identity_refused":no_envelope_retag,
        "workshop_cross_lane_identity_refused":no_cas_retag,"workshop_stale_generation_refused":stale_cas,
        "old_disposable_cas_demo_exact":True,"condition_sample_from_new_native_gate":False,
        "real_retitling_or_durable_save_writes":False,"joint_identity_admission":"HOLD_NO_CUSTODIAN_MAPPING",
    }


def verify_native(r):
    require(set(r)=={"authority","contact_load_attribution","controls","engine","faults","samples","scope"},"native fields")
    require(r["authority"] is False and r["scope"]=="registered toy only" and r["faults"]==[] and
            r["engine"]=="4.6.3-stable (official)" and r["contact_load_attribution"]=="model output only","native scope")
    rows=r["samples"]
    require(len(rows)==95,"row count")
    expected=0
    fields={"angular_mrad_s","authorized","body_height_mm","clean","epoch","frame","min_modeled_n","reason","speed_mm_s","stage","status","toy_rid_hits"}
    for i, item in enumerate(rows):
        require(set(item)==fields,"unexpected admission or sample fields")
        require(item["stage"]==i and item["frame"]==rows[0]["frame"]+i and item["authorized"] is False,"clock or scope escape")
        if i in HOLD:
            require(item["status"]=="HOLD" and item["reason"]==HOLD[i] and item["clean"]==0,f"hold control {i}")
        if 41<=i<=43:
            require(item["toy_rid_hits"]==0 and item["min_modeled_n"]==0,"actual support removal not observed")
        if item["status"]=="HOLD":
            expected=0
            continue
        expected=min(3,expected+1)
        require(item["toy_rid_hits"]==4 and item["min_modeled_n"]>1 and item["speed_mm_s"]<=120 and
                item["angular_mrad_s"]<=120,"candidate without support/settle")
        require(item["clean"]==expected and item["status"]==("SYNTHETIC_READY" if expected==3 else "QUARANTINE"),
                "premature or nonconsecutive candidate")
    require(rows[40]["status"]=="SYNTHETIC_READY" and rows[44]["toy_rid_hits"]==4 and
            rows[44]["status"]=="HOLD" and any(x["status"]=="SYNTHETIC_READY" for x in rows[45:62]),
            "actual floor reentry demonstration missing")
    require(rows[19]["epoch"]==1 and rows[21]["epoch"]==2 and rows[77]["status"]=="SYNTHETIC_READY"
            and rows[85]["status"]=="SYNTHETIC_READY" and rows[94]["status"]=="SYNTHETIC_READY","monotonic epoch or reentry evidence")
    c=r["controls"]
    require(set(c)=={"after_preview_before_close","before_late_mutation","duplicate_kept_count","duplicate_reason","outside_scope_reason","surviving_unjournaled_final_hits","within_callback"},"unexpected control field")
    for key in ("within_callback","after_preview_before_close"):
        require(c[key]==dict(both_writes_registered=True,endpoints_equal=True,observed_midpoint_displacement_m=.25),
                f"taint did not recreate indistinguishable endpoints {key}")
    require(c["before_late_mutation"]=="PENDING_FINAL_SEAL" and c["duplicate_kept_count"] is True and
            c["duplicate_reason"]=="CONSUMED_FRAME" and c["outside_scope_reason"]=="OUTSIDE_INSTRUMENTED_STEP" and
            c["surviving_unjournaled_final_hits"]==0 and rows[87]["toy_rid_hits"]==4,
            "provisional/replay boundary")


def run_engine(binary,inputs):
    with tempfile.TemporaryDirectory(prefix="orom-j3-vehicle-readiness-") as d:
        root=Path(d)
        for name,raw in inputs.items():
            (root/name).write_bytes(raw)
        env={"HOME":d,"LC_ALL":"C","XDG_DATA_HOME":str(root/"data"),"XDG_CONFIG_HOME":str(root/"config"),
             "XDG_CACHE_HOME":str(root/"cache"),"GODOT_SILENCE_ROOT_WARNING":"1"}
        p=subprocess.run([str(binary),"--headless","--fixed-fps","60","--path",d,"--script","res://fixture.gd"],
                         cwd=root,env=env,text=True,capture_output=True,timeout=20)
        lines=[x.removeprefix(PREFIX) for x in p.stdout.splitlines() if x.startswith(PREFIX)]
        require(p.returncode==0 and not p.stderr.strip() and VERSION_IN_TEXT(p.stdout) and len(lines)==1 and
                not any(x in p.stdout for x in ("ERROR","WARNING")),f"engine run diagnostic: {p.stderr or p.stdout}")
        r=json.loads(lines[0])
        verify_native(r)
        return r


def VERSION_IN_TEXT(s):
    return ENGINE in s


def capture(binary,repo):
    with binary.open("rb") as f:
        require(hashlib.file_digest(f,"sha256").hexdigest()==ENGINE_SHA256,"require exact official Linux Godot")
    manifest=verify_manifest(read(DOCS/"contracts.json"))
    exact=exact_git(repo,manifest)
    own={n:read(SRC/n) for n in SOURCES}
    native=dict(own,**{"vehicle_body.gd":exact["body"],"vehicle_spec.gd":exact["spec"],"project.godot":exact["project"]})
    runs=[run_engine(binary,native) for _ in range(REPEATS)]
    require(runs.count(runs[0])==REPEATS,"clean/tainted outcome not repeatable")
    consumers=compare_contracts(repo,exact)
    require(all(read(SRC/n)==data for n,data in own.items()),"authored inputs changed during replay")
    return {"schema":"orom.j3.lr123.readiness-replay.v1","dependency_manifest_sha256":MANIFEST_SHA256,
            "engine":ENGINE,"engine_binary_sha256":ENGINE_SHA256,"fresh_engine_runs":REPEATS,
            "identical_quantized_records":True,"verified_upstream_object_roles":sorted(exact),
            "source_sha256":{n:sha(data) for n,data in own.items()},
            "source_runner_sha256":sha(read(Path(__file__).resolve())),
            "native":runs[0],"consumers":consumers,"integration":"HOLD_NO_NATIVE_MOUNT_OR_SHARED_CUSTODY"}


if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--godot",type=Path,required=True)
    a.add_argument("--git-dir",type=Path,required=True)
    a.add_argument("--receipt",type=Path)
    p=a.parse_args()
    evidence=capture(p.godot.resolve(),p.git_dir.resolve())
    if p.receipt:
        p.receipt.write_bytes(encoded(evidence))
    print(f'{REPEATS} identical native replays; {len(HOLD)} explicitly held boundary points; exact consumer anti-replay holds.')
