#!/usr/bin/env python3
"""Review the exact LR-103 solo receiver over an independently rebuilt source tree."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

SEAM_SHA="1bc522a9421edb3344678c4e5cafb115a7292a416e7a81ef00b3055a4eb2b744"
ACTUAL_PEER_SHA="058b9bc418e138c78a2b96ed353c3e53a856ba84844f06d248a0defed679c224"
FIXTURE_PEER_SHA="00ac81ab60ef34bb3b281857e43bcbccd77fb692ca297b95460dae3c3ebffceb"
MAIN="game/main.gd"
PRODUCT="game/product_world.gd"
RECEIVER="game/lr103_solo/solo_receiver.gd"
POLICY="game/lr103_solo/solo_receiver_policy.gd"
LEGACY="game/lr103_legacy/legacy_relationships_bridge.gd"
STAGE2_TREE="dda628bacba165064d0129dd28c5d85759608018"
STAGE2_MANIFEST="26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1"
STAGE2_SCHEMA="orom.lr103.input-arbiter-assembly/1"
PUBLISHED_ARBITER="275b2df76fc5875f0e5bba9d1c5024011918ff3a"
PATCH2="6ec2f9855318461fd76a61e4b5da0c3c6cec6eb871b10e2a57f76acb4d8493d4"
PATCH1="49e68d4c4673a5661eed9e230f0338165a5dcd7418c3df9241b8fab622adbaf4"
SUPERSEDED_RECEIVER="92331cdc63327c183670a23aa9f45878cacf6844a1cbaca79aa114281dd4b87f"
SUPERSEDED_CONTRACT="8f9dd788db1994d96dcaff22afbf2fa334c416b0f2e9f606a0100aab661b05d3"
MISSING_DEADLINE_RECEIVER="92ec7d7129e4966b7ddb63fe3b927d739a5912790bc17858e521fdb669b4b670"
SUPERSEDED_FIXTURE="848f594df47117dcf9c7e32dc8e5acb20c208b00cb8d85c44d53aa408ff44ed7"
PINS={
    "README.md":"b67e40b63008a3ce838b57d212cad9d2115cf0dbb0fb45fd7c97ba0968546824",
    RECEIVER:"c647c1e239116b63c1727530a7b3317d2ac1276de6df5a6f15b5e24e51464f75",
    POLICY:"b5a035bf9c5f49faaf3925de3ff7b302c6b2d7308d842683b9a7154e606486a8",
    "handoff/COMPOSITION.md":"c95d99c2e942b8c34a772383f1863ca89b94e05c47f00f3789ff91a0b68bf2b1",
    "handoff/contract.json":"e9dca1435461098388f9b1599ea778f377c86fdb9ac8f3e72612a0ceaaa00fc8",
    "handoff/evidence.json":"f9f4febfc2af5a100912de4b9ad53615d6bac0782f3bd26a8a4caf26dd541848",
    "owner_reservation_fixture.py":"2fd3b080c2bd11ceaeccaadd47c63637e8b76c9dd32b99f691b8bd1575314048",
    "receiver_workflow_fixture.py":"39a79fbcdf242246d803d09c27b35831c5748d96bbd815a27c015b8b83f4b5af",
    "verify_solo_receiver.py":"05d4cb432ed7fa01c1a0b4fc28445ad36b8464513ac4d770a8bb69a2eb754fdf",
}

def need(ok,label):
    if not ok: raise ValueError(label)

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def load_exact(path, digest, name):
    need(path.absolute().resolve()==path.absolute() and path.is_file(),"unsafe source module path")
    raw=path.read_bytes()
    need(sha(raw)==digest,"frozen independent driver does not match "+path.name)
    env={"__name__":name,"__file__":str(path)}
    exec(compile(raw,str(path),"exec"),env,env)
    return env

def strict_read_receipt(source_file, base, path,expected):
    return json.loads(source_file(base,path,expected))

def literal_closure(sources,start):
    seen=set()
    pending=list(start)
    edges=set()
    resource=re.compile(rb'(?:preload\(\s*"|extends\s*"|path=")res://([^"]+)')
    while pending:
        name=pending.pop()
        if name in seen: continue
        seen.add(name)
        need(name in sources,"staged path missing: "+name)
        if not name.endswith((".gd",".tscn",".tres")): continue
        for b in resource.findall(sources[name]):
            # Runtime-generated resource paths are not literal and need other proofs.
            if b.endswith(b"/"): continue
            path=b.decode()
            need(path in sources,"staged preload unresolved: "+name+" -> "+path)
            edges.add((name,path));pending.append(path)
    return edges

def historical_failures(glue, stock_work, old, fixtures, actual):
    s,fn=glue["source_file"],glue["function"]
    code=s(old,RECEIVER,SUPERSEDED_RECEIVER)
    con=s(old,"handoff/contract.json",SUPERSEDED_CONTRACT)
    own=s(old,"owner_reservation_fixture.py",SUPERSEDED_FIXTURE)
    rows=json.loads(con)["dependency_sha256"]
    need(PATCH1 in rows.values() and PATCH2 not in rows.values(),"old contract did not replicate reported wrong v1 dependency")
    added={**stock_work,RECEIVER:code}
    need("game/legacy_relationships_bridge.gd" not in added and
         b'preload("res://game/legacy_relationships_bridge.gd")' in code,"old nested preload mismatch not preserved")
    current=fn(code,"_read_only_scene_binding")
    need("is_inside_tree()" not in current and "startup_input_status" not in current,"old detach guard differs")
    after=fn(code,"commit_held_solo_pair").split('call("commit_solo_menu_once"',1)[1]
    need("_read_only_scene_binding" not in after and "_expired()" not in after,"old post-menu guard differs")
    report=fixtures["inspect"](own,Path(old)/"owner_reservation_fixture.py")
    need(report["namespace_refusals"]["root_replaced"]=={"same_old_lease":True,"probe":"empty"}
         and report["namespace_refusals"]["marker_changed"]=={"same_old_lease":True,"probe":"empty"},
         "old evidence no longer reproduces known temporary-root defect")
    cases=actual["exercise"](current)
    bad=[name for name,value in cases.items() if value and not name.endswith(":none")]
    need(len(bad)==14, "known superseded source detachment accept count changed")
    return {"false_live_scene_acceptances":bad,"old_dependency_pin":PATCH1,"old_nested_legacy_preload_absent":True,
            "detachment_guard_missing":True,"post_menu_checkpoint_and_deadline_guard_missing":True,
            "known_temp_ownership_defects":report["namespace_refusals"],"scope":"superseded v1 only; do not adopt"}

def review_current(glue, stage, staged_modes, candidate, controls, actual, dependencies, stage2):
    sf,fn,seq,has=(glue[k] for k in ("source_file","function","ordered","contains"))
    files={p.relative_to(candidate).as_posix() for p in candidate.rglob("*") if not p.is_dir() or p.is_symlink()}
    need(set(PINS)==files and bool(PINS),"receiver freeze allowlist differs")
    payload={k:sf(candidate,k,v) for k,v in PINS.items()}
    contract=json.loads(payload["handoff/contract.json"])
    d=contract["dependency_sha256"]
    need(contract.get("input_arbiter_ref")==PUBLISHED_ARBITER and PATCH1 not in d.values()
         and d.get("orom-lr102-input-arbiter-v2/handoff/startup-input-held.patch")==PATCH2,
         "reject outdated v1/input-arbiter path mismatch")
    contract_blob=payload["handoff/contract.json"]
    need(STAGE2_MANIFEST.encode() in contract_blob and STAGE2_TREE.encode() in contract_blob,
         "contract omits exact assembly tree and file manifest")
    sources={**stage,**{k:v for k,v in payload.items() if k in (RECEIVER,POLICY)}}
    need(LEGACY in sources and b'preload("res://'+LEGACY.encode()+b'")' in sources[RECEIVER],
         "receiver fails exact nested bridge path")
    closure=literal_closure(sources,[RECEIVER,POLICY,MAIN,PRODUCT])
    need((RECEIVER,LEGACY) in closure and (RECEIVER,POLICY) in closure
         and (RECEIVER,"game/village_start_adapter.gd") in closure,"recursive literal closure incomplete")
    unresolved_stock_runtime_loads=sorted((name,path) for name in {p for edge in closure for p in edge}
         if name.endswith(".gd") for rawp in re.findall(rb'(?<![A-Za-z_])load\(\s*"res://([^"]+)"',sources[name])
         if b"%" not in rawp and not rawp.endswith(b"/") and (path:=rawp.decode()) not in sources)
    review_src=sources[RECEIVER]
    executable=b"\n".join(x.split(b" #",1)[0] for x in review_src.splitlines() if not x.lstrip().startswith(b"#"))
    need(not re.search(rb'\b(?:admit_managed_solo|FileAccess|DirAccess|OS\.execute|add_child|queue_free|set_process_input)\s*(?:\(|\.)',executable)
         and not re.search(rb'\benabled\s*=\s*true',executable),
         "receiver directly arms storage/input, performs disk I/O or mounts scene")
    reserve=fn(review_src,"reserve_ticket")
    seq(reserve,'Policy.intent_allows','"path":Policy.slot_path(request.slot)', 'call("reserve_solo_ticket"',
        '_typed_pin(_pin)', '_projection(_pin, expected.keys()) != expected', '_owner_alive()', 'Policy.RESERVED')
    has(fn(review_src,"_typed_pin"), 'not pin.get("ui_ticket") is int', 'not pin.get("epoch") is int',
        'pin.path != Policy.slot_path(pin.slot)', '_hex(pin.get("slot_proof"), 64, 64)')
    has(fn(review_src,"_typed_storage"), 'value.get(key) is bool', 'not value.read_only or value.continuity_bound',
        'choice not in [base, base + ".bak"]', '_hex(digest, 64, 64)')
    has(fn(review_src,"_owner_alive"), 'is_instance_valid(_broker)', 'live.get("role") != "offline"',
        'live.get("owner_capability") != _owner_capability', 'live_pin == _pin', 'live_storage == _storage')
    seq(fn(review_src,"arm_checkpoint_before_attach"), 'checkpoint.get_parent() != null',
        'res://game/world_save.gd', '_owner_alive()', 'prepare_managed_start", _pin.intent, _pin.path', 'Policy.ARMING')
    seq(fn(review_src,"arm_detached_main_before_mount"), 'game.get_parent() != null', '_owner_alive()',
        'weakref(game)', 'call("prepare_startup_input"', 'Callable(self, "arm_resident_before_attach")')
    seq(fn(review_src,"arm_resident_before_attach"), '_owner_alive()', 'lock_resident_sidecar_before_attach')
    seq(fn(review_src,"bind_held_scene"), '_prepared_main.get_ref() != game', '_boot_game = game',
        '_scene_locks(true)', 'call("managed_startup_status") != "held"', 'Policy.HELD')
    seq(fn(review_src,"step_held_solo_boot"), '_owner_alive()', '_scene_locks(true)', '_expired()',
        'start_from_locked_boot(_boot_game, "new", "create_distinct_new_slot")',
        'call("start_managed_continue", _pin.path, "checkpoint")', '_loading_backup',
        'step == "restored"', '_restored_storage()', '_apply_relationships()')
    release=fn(review_src,"commit_held_solo_pair")
    seq(release,'_used_pair = true','Policy.PAIRING','call("consume_held_solo_pair"',
        '_entry_sink_is_held()', 'call("admit_startup_input"', 'call("commit_solo_menu_once"',
        '_exact_menu_approval', '_read_only_scene_binding()', 'Policy.ADMITTED','"writer_eligible":false')
    after=release.split('call("commit_solo_menu_once"',1)[1]
    has(after,'_expired()', '_owner_alive()', '_entry_sink_is_held()')
    post_menu_cases=actual["exercise_final_guard"](release)
    need(all(refuses!= (case=="none") for case,refuses in post_menu_cases.items()), "actual post-menu fault can report accepted")
    has(release.split('call("consume_held_solo_pair"',1)[1].split('call("admit_startup_input"',1)[0],'_expired()')
    ongoing=fn(review_src,"_read_only_scene_binding")
    mounted=fn(review_src,"_exact_mounted_binding")
    has(ongoing,"_exact_mounted_binding()", 'managed_startup_status','startup_input_status','"admitted"','get("enabled") != false')
    has(mounted,"is_inside_tree()", "_checkpoint.get_parent() != _boot_game", '_pin.get("path")',
        '_scene_lost','_mounted_parent','_mounted_tree', 'has_checkpoint_only_resident_storage')
    has(fn(review_src,"bind_held_scene"),"not is_instance_valid(_checkpoint)",'game.tree_exiting.connect(_record_scene_departure',
        '_checkpoint.tree_exiting.connect(_record_scene_departure')
    has(fn(review_src,"_record_scene_departure"),"_scene_lost = true")
    scene_cases=actual["exercise"](ongoing,mounted)
    need(len(scene_cases)==32 and all(v==name.endswith(":none") for name,v in scene_cases.items()),
         "current read-only actual source predicate accepts a stale or replaced receiver")
    seq(fn(review_src,"guard_live_read_only_entry"), "Policy.ADMITTED", "_owner_alive()", "_read_only_scene_binding()",
        '_fail("hold_entry_lease_revoked")')
    seq(fn(review_src,"_fail"), "_state = Policy.BLOCKED", '_checkpoint.set("enabled", false)',
        '"_block_managed_start"', '"cancel_startup_input"', 'player.set("enabled", false)', 'controls.set("enabled", false)')
    report=controls["inspect"](payload["owner_reservation_fixture.py"],candidate/"owner_reservation_fixture.py")
    need(all(report["namespace_refusals"][case]=={"same_old_lease":False,"probe":"held"}
             for case in ("root_replaced","root_missing","marker_changed","marker_replaced")),"mutated synthetic fixture root still acceptable")
    evidence=json.loads(payload["handoff/evidence.json"])
    src_tree=glue["git_tree"]({p:(staged_modes.get(p,"100644"),b) for p,b in sources.items()})
    composed=evidence["complete_assembly_preloads"]
    need(len(sources)==831 and composed["proposed_paths"]==831 and composed["overlay_read_only_tree"]==src_tree,
         "exact 831-path in-memory tree differed from candidate source receipt")
    out={"receiver":PINS[RECEIVER],"policy":PINS[POLICY],"source_receipt":PINS["handoff/evidence.json"],
         "resolved_own_direct_edges":sorted([end for start,end in closure if start==RECEIVER]),
         "resolved_reachable_edges":len(closure),"unhydrated_historical_runtime_loads":unresolved_stock_runtime_loads,
         "overlay_tree_source_only":src_tree,
         "actual_predicates_on_fake_nodes":scene_cases,"actual_post_menu_refusal_predicate":post_menu_cases,
         "peer_posix":report,"proof_level":"exact isolated source and disposable synthetic fixture only",
         "holds":["no actual router/mount/sink","no native input or restore","no writer promotion","no existing profile or mobile claims"]}
    if dependencies is not None:
        args=[sys.executable,"-IB",str(candidate/"verify_solo_receiver.py"),"--dependencies",str(dependencies)]
        if stage2 is not None: args.extend(["--assembly",str(stage2)])
        first=subprocess.check_output(args,cwd=candidate,timeout=40)
        repeat=subprocess.check_output([args[0],"-IOB",*args[2:]],cwd=candidate,timeout=40)
        need(first==repeat and json.loads(first)==evidence,"author normal/optimized replay differs from frozen receipt")
        out["author_replay_stdout_sha256"]=sha(first)
    return out


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("peer-driver","stock-git","foundation","primary","guards","arbiter","receiver"):
        p.add_argument("--"+key,type=Path,required=True)
    p.add_argument("--superseded",type=Path)
    p.add_argument("--missing-deadline-predecessor",type=Path)
    p.add_argument("--dependencies",type=Path)
    p.add_argument("--stage2",type=Path)
    arg=p.parse_args()
    glue=load_exact(arg.peer_driver,SEAM_SHA,"assembly_seam")
    froot=Path(__file__).resolve().parent
    controls=load_exact(froot/"peer_slot_controls.py",FIXTURE_PEER_SHA,"slot_controls")
    actual=load_exact(froot/"peer_actual_seam.py",ACTUAL_PEER_SHA,"actual_scene_seam")
    stock=glue["public_stock"](arg.stock_git)
    foundation,_=glue["stock_and_foundation"](stock,arg.foundation,arg.primary,arg.guards)
    all_source,_=glue["exact_seam"](stock,foundation,arg.arbiter)
    stage={p:b for p,(_,b) in all_source.items()}
    modes={p:mode for p,(mode,_) in all_source.items()}
    manifest={p:{"mode":mode,"git_blob":glue["objid"]("blob",b),"bytes":len(b),"sha256":sha(b)}
              for p,(mode,b) in all_source.items()}
    raw=glue["jsonbytes"]({"schema":STAGE2_SCHEMA,"tree":STAGE2_TREE,"files":manifest})
    need(sha(raw)==STAGE2_MANIFEST,"in-memory full input tree manifest differs")
    r=review_current(glue,stage,modes,arg.receiver,controls,actual,arg.dependencies,arg.stage2)
    data={"accepted_receiver":r,"base_arbiter_tree":STAGE2_TREE,"base_arbiter_manifest":STAGE2_MANIFEST,
          "native_acceptance_contract_sha256":sha((froot/"NATIVE_ACCEPTANCE.md").read_bytes()),
          "runtime_mounted_or_tested":False,"real_saves_read":False,"private_J1_tree_accessed":False,
          "CI_or_APK":False}
    if arg.superseded: data["superseded_v1"]=historical_failures(glue,stage,arg.superseded,controls,actual)
    if arg.missing_deadline_predecessor:
        old=glue["source_file"](arg.missing_deadline_predecessor,RECEIVER,MISSING_DEADLINE_RECEIVER)
        predicates=actual["exercise_final_guard"](glue["function"](old,"commit_held_solo_pair"))
        need(predicates["synchronous_deadline_crossed"] is False, "v2 exact reported callback gap not reproduced")
        data["superseded_v2_deadline_predicate"]=predicates
    sys.stdout.buffer.write(glue["jsonbytes"](data))

if __name__=="__main__":
    try: main()
    except (ValueError,KeyError,OSError,subprocess.SubprocessError) as e:
        print("REFUSE: "+str(e),file=sys.stderr)
        raise SystemExit(2)
