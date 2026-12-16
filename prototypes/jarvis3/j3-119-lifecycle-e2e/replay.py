#!/usr/bin/env python3
"""Bridge exact detached Godot pickup measurements to portable condition/service."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types
from decimal import Decimal, ROUND_HALF_UP

SCHEMA = "orom.j3.lr119.measure-mechanics-lifecycle.v1"
BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PINS = {"physics": "07144e70a89254677a387ec56243a34cfd677509",
        "condition": "d1b37f195c881225d904aa9166df660dc6d450f8",
        "workshop": "f66511f0df7e6617e4b2ff59b06ca69c30667ddb"}
PHYSICS_FILES = ("project.godot", "vehicle_spec.gd", "vehicle_body.gd", "benchmark.gd")
PROT = "prototypes/jarvis3/j3-119-vehicle-"
PUBLISHED = "docs/evidence/jarvis3/j3-119-vehicle-physics/receipt.json"
VEHICLE = "lr119:measured-collision-01"
FIXTURE = "collision"
MAX_JSON = 180_000
SETTLE_TICKS = 150     # Exact pinned benchmark warm-up.
AFTER_HIT_TICKS = 25   # Exact pinned brake-and-sample wait, NOT time of impact.
REPEATS = 2


class Rejected(ValueError):
    pass


def need(ok, why):
    if not ok:
        raise Rejected(why)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")


def strict(raw):
    def pairs(entries):
        result = {}
        for key, val in entries:
            need(key not in result, "duplicate JSON key")
            result[key] = val
        return result
    def bad(_):
        raise Rejected("nonfinite JSON number")
    need(0 < len(raw) <= MAX_JSON, "empty/oversized JSON")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=bad)


def read_bound(path):
    with path.open("rb") as stream:
        return stream.read(MAX_JSON+1)


def git_blobset(repo):
    """Only named, immutable source blobs are extracted; no checkout or ref writes."""
    def git(*args):
        return subprocess.run(("git", "--no-replace-objects", "--git-dir", str(repo), *args),
                              check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              timeout=12).stdout
    for pin in PINS.values():
        obj = git("cat-file", "commit", pin).partition(b"\n\n")[0]
        need([x[7:].decode() for x in obj.splitlines() if x.startswith(b"parent ")] == [BASE],
             "missing or stale pinned commit parent")

    def blob(lane, path):
        pin = PINS[lane]
        tree = git("ls-tree", "-z", pin, "--", path)
        b = git("cat-file", "blob", f"{pin}:{path}")
        oid = hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
        need(0 < len(b) <= MAX_JSON and tree == f"100644 blob {oid}\t{path}\0".encode(),
             "unexpected source mode or recorded blob")
        return b

    physics = {name: blob("physics", PROT+"physics/"+name) for name in PHYSICS_FILES}
    upstream_raw = blob("physics", PUBLISHED)
    upstream = strict(upstream_raw)
    actual = {name:sha(raw) for name,raw in physics.items()}
    need(upstream["schema"] == 1 and upstream["baseline"] == BASE and
         upstream["engine_version"] == ENGINE and upstream["engine_sha256"] == ENGINE_SHA256 and
         upstream["fresh_process_repetitions"] == 2 and upstream["source_sha256"] == actual,
         "stale upstream physics source/engine receipt")
    condition = blob("condition", PROT+"condition/vehicle_condition.py")
    workshop = blob("workshop", PROT+"workshop/workshop.py")
    binding = {"commit_pins": PINS.copy(), "baseline":BASE, "engine_version":ENGINE,
               "engine_sha256":ENGINE_SHA256, "physics_receipt_sha256":sha(upstream_raw),
               "physics_project_sha256":actual,
               "condition_module_sha256":sha(condition), "workshop_module_sha256":sha(workshop)}
    return physics, upstream["results"][FIXTURE], condition, workshop, binding


def finite_number(x):
    return type(x) in (int, float) and math.isfinite(x)


def aligned(want, got, path):
    """Recursive exact shape/discrete values; tolerance as pinned upstream runner."""
    if type(want) is dict:
        need(type(got) is dict and set(want)==set(got), f"field/fixture mix at {path}")
        for k, v in want.items():
            aligned(v, got[k], k)
    elif type(want) is list:
        need(type(got) is list and len(got)==len(want), f"array shape at {path}")
        for a, b in zip(want, got):
            aligned(a, b, path)
    elif type(want) is float:
        tol = .06 if path.endswith("_n") else .004
        need(finite_number(got) and abs(want-got)<=tol, f"published fixture mismatch at {path}")
    else:
        need(type(got) is type(want) and want==got, f"published identity mismatch at {path}")


def observation(row):
    need(type(row) is dict and set(row)=={"measurement", "exit_code"} and
         type(row["exit_code"]) is int and row["exit_code"]==0, "fixture did not pass")
    m = row["measurement"]
    need(type(m) is dict and m.get("fixture")==FIXTURE and m.get("vehicle")=="farm_pickup" and
         type(m.get("schema")) is int and m["schema"]==1 and m.get("engine")=="4.6.3-stable (official)"
         and type(m.get("sim_ticks_per_second")) is int and m["sim_ticks_per_second"]==60
         and m.get("surface")=="asphalt" and m.get("failure")=="" and m.get("invalid_load") is False,
         "wrong fixture or engine identity")
    need(all(finite_number(m.get(k)) and m[k] == 0 for k in ("wetness","slope_deg","cross_slope_deg"))
         and m.get("friction_cap_violations")==0 and
         m.get("startup_contacts")==4 and m.get("min_contact_count")==4, "invalid fixture controls")
    tick, hit = m.get("tick_count"), m.get("hit_tick")
    need(type(tick) is int and type(hit) is int and 30 <= hit < 450 and
         tick == SETTLE_TICKS+hit+1+AFTER_HIT_TICKS, "out-of-range/inconsistent collision time")
    peak, exit_, pos = (m.get("pre_impact_peak_speed_m_s"),m.get("impact_exit_speed_m_s"),
                        m.get("finish_displacement_m"))
    need(all(finite_number(x) for x in (peak,exit_,pos)) and
         7.0 < peak < 12.0 and abs(exit_) < .65 and 13.0 < pos < 18.0,
         "out-of-range collision observation")
    approx = int(((Decimal(str(peak))-Decimal(str(exit_)))*1000).to_integral_value(rounding=ROUND_HALF_UP))
    need(0 < approx < 12000, "approximate slowdown reached unmeasured severe threshold")
    active = tick-SETTLE_TICKS
    dt = (active+59)//60
    distance = int(Decimal(str(pos)).to_integral_value(rounding=ROUND_HALF_UP))
    return {"duration_s": dt, "distance_m": distance, "powered_distance_m": distance,
            "engine_on_s": dt, "sample_id": 1, "impact_delta_v_mm_s": approx,
            "impact_zone":"front"}


def measurements(rows, published):
    need(type(rows) is list and len(rows)==REPEATS, "two separate captures required")
    derived=[]
    for row in rows:
        observed=observation(row)
        aligned(published, row, "published")
        derived.append(observed)
    aligned(rows[0], rows[1], "repetitions")
    need(derived[0]==derived[1], "replays quantize to different lifecycle samples")
    return derived[0]


def run_native(engine, source):
    need(engine.is_file() and not engine.is_symlink(), "exact ordinary engine file required")
    def engine_digest():
        with engine.open("rb") as stream:
            return hashlib.file_digest(stream,"sha256").hexdigest()
    need(engine_digest()==ENGINE_SHA256, "engine binary SHA-256 not pinned Godot 4.6.3")
    result=[]
    with tempfile.TemporaryDirectory(prefix="orom-j3-e2e-") as temp:
        for i in range(REPEATS):
            root=Path(temp)/str(i)
            root.mkdir()
            for name, raw in source.items():
                (root/name).write_bytes(raw)
            env=os.environ | {"LC_ALL":"C", "HOME":str(root/"home"),
                              "XDG_CACHE_HOME":str(root/"xdg-cache"),
                              "XDG_CONFIG_HOME":str(root/"xdg-config"),
                              "XDG_DATA_HOME":str(root/"xdg-data")}
            cmd=(str(engine),"--headless","--fixed-fps","60","--path",str(root),"--script",
                 "res://benchmark.gd","--",FIXTURE)
            p=subprocess.run(cmd,cwd=root,env=env,capture_output=True,check=False,timeout=30)
            prefix=b"J3_VEHICLE_RECEIPT "
            lines=[line[len(prefix):] for line in p.stdout.splitlines() if line.startswith(prefix)]
            need(p.returncode==0 and not p.stderr.strip() and len(lines)==1 and
                 ENGINE.encode() in p.stdout and b"ERROR:" not in p.stdout and b"WARNING:" not in p.stdout,
                 "Godot run failed, emitted diagnostics or returned an unexpected marker")
            result.append({"exit_code": p.returncode,"measurement":strict(lines[0])})
    need(engine_digest()==ENGINE_SHA256, "engine file changed during replay")
    return result


def module(name, source):
    # Only byte-identical sources extracted from the exact three authorized Git
    # commits reach this function. Never run code from a measurement packet.
    m=types.ModuleType(name)
    sys.modules[name]=m
    exec(compile(source, "<pinned "+name+">", "exec"), m.__dict__)
    return m


def lifecycle(rows, published, cs, ws):
    sample=measurements(rows,published)
    cond=module("orom_j3_e2e_pinned_condition",cs)
    shop=module("orom_j3_e2e_pinned_workshop",ws)
    healthy=cond.new_state(VEHICLE,"farm_pickup",fuel_ml=37_000)
    initially_worn=cond.validate_state(healthy | {"components":healthy["components"] | {"body":7500},
        "synthetic_unrelated":{"note":"preserve across the detached workshop transaction"}})
    factors=cond.physics_factors(healthy)
    need(cond.physics_factors(initially_worn)==factors==rows[0]["measurement"]["condition_factors"],
         "synthetic starting state changes observed physics factors")

    # Distinct starting states share one measured-motion fixture. The cosmetic
    # body condition neither feeds physics factors nor fabricates an impact.
    hc=cond.advance(healthy,sample)
    dc=cond.advance(initially_worn,sample)
    need(hc["severe_impact"] is False and dc["severe_impact"] is False and
         hc["impact_loss"]==dc["impact_loss"], "unearned severe-impact or inconsistent damage")
    stable=cond.dump_state(dc["state"])
    reloaded=cond.load_state(stable)
    need(reloaded==dc["state"] and cond.dump_state(reloaded)==stable, "condition JSON round-trip")
    staff={"schema_version":1,"workshop_id":"Synthetic-Collision-Bay","revision":41,"open":True,
           "staffed":True,"stock":{"panel_kit":1,"panel_fasteners":2,"coolant":3}}
    control=shop.diagnose(hc["state"],staff)
    check=shop.diagnose(reloaded,staff)
    primary="repair_body"
    def option(v):
        return next((x for x in v["available_requests"] if x["service_id"]==primary),None)
    affected=option(check)
    need(option(control) is None and affected is not None and affected["kind"]=="repair" and
         affected["component"]=="body" and not affected["missing_parts"] and dc["impact_loss"]["body"]>0,
         "no measured affected body repair option")
    q=shop.quote_service(reloaded,staff,[primary],1200)
    order=shop.start_service(reloaded,staff,q,1201)
    done=shop.complete_service(reloaded,staff,order,order["ready_minute"])
    after=cond.validate_state(done["vehicle"])
    expected=reloaded["components"] | {"body":affected["after"]}
    need(after==reloaded | {"components":expected} and
         after["components"]["body"]>reloaded["components"]["body"] and
         done["workshop"]==staff | {"revision":42,"stock":{"panel_kit":0,"panel_fasteners":1,"coolant":3}},
         "workshop mutated unrelated condition/stock or failed to apply")
    after_hit_factors=cond.physics_factors(reloaded)
    need(after_hit_factors==cond.physics_factors(after) and after_hit_factors!=factors,
         "body-only repair cannot clear changed driveline factors")
    try:
        shop.complete_service(after,done["workshop"],order,order["ready_minute"])
    except shop.WorkshopError as exc:
        stale=exc.code
    else:
        raise Rejected("applied ticket accepted again")
    need(stale=="STALE_CONDITION", "wrong consumed-ticket rejection")
    return {"sample":sample,"physics_factors_in_both_starting_states":factors,
            "sample_phase": {"excluded_settle_ticks":SETTLE_TICKS,"late_exit_ticks":AFTER_HIT_TICKS},
            "same_impact_loss_permyriad":dc["impact_loss"],"severe_impact":False,
            "projected_factors_after_collision_and_body_service":after_hit_factors,
            "healthy_control":{"initial_body":10000,"post_impact_body":hc["state"]["components"]["body"],
                              "repair_body_available":False},
            "fictional_repair":{"initial_body":7500,"post_impact_body":reloaded["components"]["body"],
                               "post_service_body":after["components"]["body"],
                               "non_body_components_unchanged_by_service":True,
                               "odometer_m_after_sample_and_service":after["odometer_m"],
                               "unrelated_vehicle_fields_unchanged_by_service":True,
                               "fuel_ml_initial":healthy["fuel_ml"],"fuel_ml_after_sample":reloaded["fuel_ml"],
                               "fuel_ml_after_repair":after["fuel_ml"],
                               "condition_round_trip_sha256":sha(stable.encode()),
                               "post_repair_condition_sha256":sha(cond.dump_state(after).encode()),
                               "parts_used":done["receipt"]["parts_used"],
                               "synthetic_labor_minutes":q["labor_minutes"],
                               "fee_minor_units":q["fee_minor_units"],
                               "workshop_revision_after":done["workshop"]["revision"],
                               "same_order_live_replay_rejection":stale}}


def outcome(rows, inputs):
    _, published, cs,ws,binding=inputs
    return {"schema":SCHEMA,"binding":binding,"native_capture_repetitions":rows,
            "camera_or_device_evidence":False,
            "limits":["GodotPhysics3D 60Hz desktop headless, exact isolated pickup fixture only.",
                      "Peak longitudinal pre-hit speed minus delayed exit speed is not a collision-impulse measurement.",
                      "Distance and powered distance are rounded projected displacement proxies; temperature, load and detailed fuel are unmeasured.",
                      "Synthetic starting body wear, stock, game-minute service window and condition/repair model; not stock integration or real saves."],
            "lifecycle":lifecycle(rows,published,cs,ws)}


def verify(raw, inputs):
    report=strict(raw)
    need(type(report) is dict and report.get("schema")==SCHEMA and report.get("binding")==inputs[-1],
         "stale, mixed or unpinned aggregate receipt")
    result=outcome(report.get("native_capture_repetitions"),inputs)
    need(canonical(result)==canonical(report), "mismatched lifecycle receipt")
    return result


def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("mode",choices=("run","verify"))
    p.add_argument("--git-dir",required=True,type=Path)
    p.add_argument("--godot",type=Path)
    p.add_argument("--receipt",type=Path)
    a=p.parse_args(argv)
    try:
        need(a.mode=="run" and a.godot is not None and a.receipt is None or
             a.mode=="verify" and a.receipt is not None and a.godot is None,
             "run requires --godot; verify requires --receipt")
        inputs=git_blobset(a.git_dir.resolve())
        if a.mode=="run":
            need(not a.godot.is_symlink(),"engine symlink")
            report=outcome(run_native(a.godot.resolve(),inputs[0]),inputs)
        else:
            report=verify(read_bound(a.receipt),inputs)
        print(json.dumps(report,indent=2,sort_keys=True,allow_nan=False))
    except (ValueError, OSError, subprocess.SubprocessError, KeyError, TypeError, OverflowError, RecursionError) as exc:
        print(f"J3-119 lifecycle rejected: {exc}",file=sys.stderr)
        return 2
    return 0


if __name__=="__main__":
    raise SystemExit(main())
