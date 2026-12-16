"""Read-only exact Git pin replay: J2 stale corner acceptance vs bounded J3 cut binding."""
from __future__ import annotations
import argparse
from copy import deepcopy
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys

SCOPE = "j3-119-traction-freshness"
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT/"prototypes"/"jarvis3"/SCOPE))
import traction_freshness as fresh

PACKET = "docs/evidence/lr119-j2-transport-handoff/"
TRACTION = PACKET+"traction-source/"
SOURCE_PINS = {
    PACKET+"source-file-allowlist.json": ("07ca1706ebae94228adc679f14eebea59e24f09a", "6a8e758b7a37960fc217ee9ab1dd453bbdcb879411d12d21860c92366e76f0ac"),
    TRACTION+"freeze-manifest.json": ("e3fcf4f9ae9365ef9e0bf9ff9f92f853fa32f0bc", "aa71df34c67793dc1520b5d9251ce6249eccf9998eb30f24b4313bb379dfee3d"),
    TRACTION+"source-replay.json": ("5acfc58b14199ecdc5e8f7bd490b4f9465178e94", "aad2047c577c75bf1c10ca9339451857a7e6f0803d11ae6926495db14a88f8b0"),
    TRACTION+"fixture-handoff.NON_RUNNABLE.json": ("551668d9fadf30f73106fd5464961247fa4f873d", "d4e8a9d5ece33314fa48b653d5efe7bc05d269916931c457fef224cdecf391a8"),
    TRACTION+"tooling/traction_receipt.py": ("46410ae493a1d53448d707ee3878d6c44e1b478a", "54d3b8f93accf59694cebaba212e9d6017af528d8f8bb5dcf826ed77ef294b28"),
    TRACTION+"additive/qa/lr116/traction_observer.gd": ("ffe4296b5b8d83601376e4a43f4f76385a270305", "e40c18236df91e53f69d928078ba9f004a61998c46b1577542b987f1080452ce"),
    "game/vehicle.gd": (fresh.VEHICLE_BLOB, "339fad507e693c240a6dfc076146dfd279883ed848db6626f15f255a9cf552a5"),
    "game/rural_layout.gd": ("9365c7a890a4db64a0b497e1300f4cdf64c15c48", "f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
    "game/shore.gd": ("a3f31b3894e33cc4dcda07df1443c02481444b8b", "56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb"),
    "game/village_layout.gd": ("51d23fb132b98c6f70a0fb399bcb321d4ed03a45", "6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce"),
}
ANCHORS = ((-1., .18, -1.45), (1., .18, -1.45), (-1., .18, 1.45), (1., .18, 1.45))


def need(test, message):
    if not test:
        raise ValueError(message)


def read_pins(path):
    env = {**os.environ, "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0",
           "GIT_CONFIG_NOSYSTEM":"1", "GIT_CONFIG_GLOBAL":os.devnull}
    def git(*args):
        return subprocess.check_output(["git", f"--git-dir={path.resolve()}", *args], env=env, timeout=15)
    need(git("show","-s","--format=%P %T",fresh.HANDOFF).decode().strip() ==
         f"{fresh.STOCK} {fresh.HANDOFF_TREE}", "handoff parent/tree mismatch")
    need(git("show","-s","--format=%T",fresh.STOCK).decode().strip() == fresh.STOCK_TREE, "stock tree mismatch")
    entries = git("diff-tree","--no-commit-id","-r","--name-status",fresh.HANDOFF).decode().splitlines()
    need(len(entries) == 22 and all(e.startswith("A\t"+PACKET) for e in entries), "handoff outside 22 additive evidence files")
    exact = {}
    for f,(git_oid,sha) in SOURCE_PINS.items():
        data = git("show", f"{fresh.HANDOFF}:{f}")
        calc_oid = hashlib.sha1(b"blob "+str(len(data)).encode("ascii")+b"\x00"+data).hexdigest()
        need(calc_oid == git_oid and hashlib.sha256(data).hexdigest() == sha, f"preimage differs: {f}")
        if not f.startswith(PACKET):
            need(git("show",f"{fresh.STOCK}:{f}") == data, f"stock path changed: {f}")
        exact[f]=data
    allowed = json.loads(exact[PACKET+"source-file-allowlist.json"])
    freeze = json.loads(exact[TRACTION+"freeze-manifest.json"])
    for file, item in freeze["files"].items():
        raw=git("show",f"{fresh.HANDOFF}:{TRACTION}{file}")
        need(len(raw)==item["bytes"] and hashlib.sha256(raw).hexdigest()==item["sha256"]
             == allowed["lanes"]["traction-source"][file], f"traction freeze entry differs: {file}")
    initial = json.loads(exact[TRACTION+"fixture-handoff.NON_RUNNABLE.json"])
    need(initial["admission"]["decision"] == "HOLD" and initial["admission"]["native_receipt_sha256"] == "" and
         not initial["admission"]["engine"] and not initial["admission"]["physical_results"], "input not non-runnable")
    return exact


def shoreline_threshold(x):
    """Narrow transcription of pinned Shore.waterline(x) + 7.6 only."""
    return 1.1+math.sin(x*.47)*.58+math.sin(x*1.12)*.18+math.sin(x*.091)*.82+7.6


def bounded_label(p):
    x, y, z = p
    need(-2. <= x <= 2. and .3 <= y <= 1. and 4. <= z <= 9., "point outside inert fixture window")
    track = abs(math.hypot(max(abs(x)-62.,0.), z-44.5)-32.)
    loop = abs(math.hypot(x,max(abs(z-154.)-28.,0.))-10.)
    village = min(loop, math.hypot(x, z-max(76.,min(z,116.))))
    # Earlier cases are proven unselected for the given window; wood later is
    # impossible below 9 m. No attempt to reconstruct a physical ray or hit RID.
    need(min(track, village) >= 2.9 and y >= -.035 and z < 14.5, "unproved classifier priority")
    return "sand" if z < shoreline_threshold(x) else "ground"


def read_point(ws):
    return [fresh.f32_value(w,-8192,8192,"fixture word") for w in ws]


def cut(tick,generation,body_z,spin_value=0.):
    patches = []
    for i,(x,y,z) in enumerate(ANCHORS):
        # 0.44 wheel radius + 0.54 unloaded spring − 0.20 compression.
        p = [fresh.f32_word(q) for q in (x, 1.2+y+.20-.98, body_z+z)]
        patches.append(dict(wheel=fresh.ORDER[i], write_tick=tick, write_generation=generation,
                            contact=True, point_f32=p, compression_f32=fresh.f32_word(.20),
                            spin_f32=fresh.f32_word(spin_value), surface=bounded_label(read_point(p))))
    return dict(schema=fresh.SNAPSHOT_SCHEMA, stock=fresh.STOCK, vehicle="beach", slot=0, hz=60,
                lineage=[str(i) for i in range(101,112)], writer_epoch=7,
                tick=tick, generation=generation, patches=patches, vehicle_wetness_f32=0, vehicle_rain_f32=0)


def pair(a,b):
    return dict(schema=fresh.PAIR_SCHEMA,evidence_origin=fresh.ORIGIN,prior=a,renewed=b)


def cases():
    z0 = shoreline_threshold(-1.) - 1.45 - .0025
    z1 = z0 + .005
    a, b = cut(41,901,z0), cut(42,902,z1,-.005/.44)
    source = pair(a,b)
    unchanged = pair(a,cut(42,902,z0))
    bare_cache = deepcopy(source)
    bare_cache["renewed"]["patches"] = deepcopy(a["patches"])
    relabelled_cache = deepcopy(bare_cache)
    for p in relabelled_cache["renewed"]["patches"]:
        p.update(write_tick=42,write_generation=902)
    stationary = pair(cut(71,901,z0),cut(72,902,z0))
    return z0,z1,source,bare_cache,relabelled_cache,stationary,unchanged


def old_row(snapshot, body_z, velocity_z):
    patches=[]
    for p in snapshot["patches"]:
        patches.append(dict(hit=True,surface=p["surface"],point=read_point(p["point_f32"]),
                            compression=fresh.f32_value(p["compression_f32"],0.,.46,"fixture comp"),
                            spin=fresh.f32_value(p["spin_f32"],-1e9,1e9,"fixture spin")))
    return dict(schema="orom.lr116.beach-stock-sample/1", stock=fresh.STOCK, state="OBSERVATION_ONLY",
                tick=snapshot["tick"], hz=60, lineage=list(snapshot["lineage"]), phase="driver",
                seat=0, engine=True, vehicle="beach", slot=0, position=[0.,1.2,body_z],
                velocity=[0.,0.,velocity_z], basis=[[1.,0.,0.],[0.,1.,0.],[0.,0.,1.]],
                angular=[0.,0.,0.], stock_forward=-velocity_z, steering=0., vehicle_wetness=0.,
                vehicle_rain=0., patches=patches, request=[0.,0.,0.], command=[0.,0.,0.], pedals=[False]*6)


def run(path, fixtures=False):
    pinned = read_pins(path)
    # Executed code is exactly the checked detached pure Python reducer (only
    # math and itertools imports), not packet launcher, GDScript or game code.
    ns={"__name__":"exact_frozen_fixture", "__file__":TRACTION+"tooling/traction_receipt.py"}
    exec(compile(pinned[TRACTION+"tooling/traction_receipt.py"],ns["__file__"],"exec",dont_inherit=True),ns)
    z0,z1,source,unmarked,retagged,stationary,unchanged=cases()
    pin=fresh.sha256_wire(source)
    before=ns["sample"](old_row(source["prior"],z0,0.3))
    stale=ns["sample"](old_row(retagged["renewed"],z1,0.3))
    need(before["surface"] == stale["surface"] == "sand" and math.isclose(stale["pose_error"], .005, abs_tol=1e-6),
         "historical phase allowance counterexample not reproduced")
    old_true_reason=None
    try:
        ns["sample"](old_row(source["renewed"],z1,0.3))
    except ns["Refusal"] as exc:
        old_true_reason=str(exc)
    need(old_true_reason=="mixed_wheel_surfaces","not the exact corner split")
    output={
        "missing_source":fresh.evaluate(retagged),
        "stale_original_writes":fresh.evaluate(unmarked,source,pin),
        "stale_retagged_writes":fresh.evaluate(retagged,source,pin),
        "source_pair_substitution":fresh.evaluate(unchanged,unchanged,pin),
        "fresh_boundary":fresh.evaluate(source,source,pin),
        "stationary_equal_bits_proved_by_separate_cut":fresh.evaluate(stationary,stationary,fresh.sha256_wire(stationary)),
    }
    for k,v in output.items():
        need(not v["native_admitted"] and not v["wet_attribution"], f"authorization promotion: {k}")
    table = dict(missing_source="NO_SEPARATE_PINNED_SOURCE_PAIR",stale_original_writes="STALE_PATCH_WRITE",
                 stale_retagged_writes="RENEWED_CUT_MISMATCH",source_pair_substitution="PINNED_SOURCE_PAIR_MISMATCH",
                 fresh_boundary="RENEWED_BOUNDARY_OR_MIXED_SURFACE_HOLD",
                 stationary_equal_bits_proved_by_separate_cut="RENEWED_SINGLE_SURFACE_SOURCE_ONLY")
    need(all(output[k]["reason"] == reason for k,reason in table.items()),"counterexample boundary not held")
    if fixtures:
        return dict(source_pair=source, expected_source_pair_sha256=pin, cached_observation=retagged)
    return dict(
        certificate="PINNED_BYTES_AND_INERT_SOURCE_COUNTEREXAMPLE_ONLY",
        handoff_commit=fresh.HANDOFF,handoff_tree=fresh.HANDOFF_TREE,stock=fresh.STOCK,
        stock_tree=fresh.STOCK_TREE,rehashed_traction_freeze_files=8,
        source_pins={k:dict(git_blob=v[0],sha256=v[1]) for k,v in SOURCE_PINS.items()},
        old_sample_counterexample=dict(old_label=before["surface"],cached_label=stale["surface"],
                                       stale_exposed_to_fitted_origin_m=round(stale["pose_error"],9),
                                       floating_allowance_used="one 1/60s interval at 0.30m/s plus QA allowance",
                                       synthetic_body_motion_m=round(z1-z0,9),
                                       crossing_corner="RL",raw_prior_boundary_offset_m=round(
                                           read_point(source["prior"]["patches"][2]["point_f32"])[2]-shoreline_threshold(-1.),9),
                                       raw_renewed_boundary_offset_m=round(
                                           read_point(source["renewed"]["patches"][2]["point_f32"])[2]-shoreline_threshold(-1.),9),
                                       classifier_treatment_of_renewal=old_true_reason),
        prototype_relpath=f"prototypes/jarvis3/{SCOPE}/traction_freshness.py",
        prototype_sha256=hashlib.sha256((ROOT/"prototypes"/"jarvis3"/SCOPE/"traction_freshness.py").read_bytes()).hexdigest(),
        tests_sha256=hashlib.sha256((ROOT/"tests"/"jarvis3"/SCOPE/"test_traction_freshness.py").read_bytes()).hexdigest(),
        results=output,no_game_or_engine_ran=True
    )


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--packet-git",type=Path,required=True)
    p.add_argument("--fixtures",action="store_true")
    args=p.parse_args()
    print(json.dumps(run(args.packet_git,args.fixtures),sort_keys=True,indent=2))
