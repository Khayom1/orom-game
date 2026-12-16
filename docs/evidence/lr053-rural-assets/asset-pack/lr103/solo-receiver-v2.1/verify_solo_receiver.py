#!/usr/bin/env python3
"""Source + real disposable POSIX reservation and inert scene-effect replay."""
from __future__ import annotations

import argparse
import ast
import concurrent.futures
import hashlib
import itertools
import json
import os
import re
import secrets
import stat
import sys
import tempfile
import textwrap
import threading
from collections import Counter
from dataclasses import replace
from pathlib import Path

BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE))
from owner_reservation_fixture import DEFAULT, LOCK, MARKER, FixtureAuthority, Hold, SLOTS, need
from receiver_workflow_fixture import Broker, Grant, Model, Scope, StockCheckpoint, Storage, World

HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
ARB="275b2df76fc5875f0e5bba9d1c5024011918ff3a"
OWNER="3698a430fc7f8ff08ac03f7023f3a3198e061742"
PINS={
    "orom-lr102-checkpoint-gate/checkpoint-gate-v1/handoff/world-save-held.patch":"ed1fa7c4d7521af1e5f2fabdaa4e2f7441b72754c1b464d3e435e2e7eb5996c7",
    "orom-lr102-checkpoint-gate/checkpoint-gate-v1/game/managed_checkpoint_policy.gd":"397604be60f932127857438b126615152b1c501250418d5c0ee8d538f08bb19e",
    "orom-lr102-village-candidate/village-start-v1/game/village_start_adapter.gd":"6a1fc95bb8f1de2ee1be9956ef10639f9413252273a519e2be84db821bdc1937",
    "orom-lr102-legacy-relationships/legacy-relationships-v1/game/legacy_relationships_bridge.gd":"0781094323a3e40bcc69135033af57577c3143c81509007cb06499f8d00f8601",
    "orom-lr102-input-arbiter-v2/game/lr102_startup_input_gate.gd":"2efeeb79b5b68b3c456d4a5571987a01ebfcde013eb7d7284d6e47f544a64e03",
    "orom-lr102-input-arbiter-v2/handoff/startup-input-held.patch":"6ec2f9855318461fd76a61e4b5da0c3c6cec6eb871b10e2a57f76acb4d8493d4",
    "orom-lr102-menu-candidate-v3/game/lr099_startup/startup_flow.gd":"d4ebb78f35aa7e801437ebed3b5b5edfa5a7bfcc217c49885a97db35941e0421",
    "orom-lr102-menu-candidate-v3/game/lr099_startup/startup_menu.gd":"5ae5ef66fc30c44a9242e006f5e48c907028e2f89b7faad126e371e4624b6d30",
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def exact_sources(root):
    actual={}
    for name,expected in PINS.items():
        path=root/name
        need(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root.resolve()),"missing_frozen_public_dependency")
        raw=path.read_bytes()
        need(sha(raw)==expected,"frozen_dependency_differs: "+name)
        actual[name]=raw.decode()
    source_stock=(root/"orom-lr102-village-candidate/stock/game/world_save.gd").read_bytes()
    fmt=f"blob {len(source_stock)}\0".encode()+source_stock
    need(hashlib.sha1(fmt).hexdigest()=="18066e9479863defd7d6a8700a25ba9ec8f45153","wrong_exact_world_checkpoint_stock")
    contract=json.loads((BASE/"handoff/contract.json").read_bytes())
    need(contract["owner"]==OWNER and contract["base_head"]==HEAD and contract["base_tree"]==TREE and contract["input_arbiter_ref"]==ARB
         and contract["dependency_sha256"]==PINS and contract["native_executed"] is False
         and contract["scope"]=="isolated_read_only_playable_source_hold" and contract["ordinary_world_writing_authorized"] is False, 
         "scope_or_stock_binding_changed")
    return actual


ASSEMBLY_TREE="dda628bacba165064d0129dd28c5d85759608018"
ASSEMBLY_MANIFEST="26f98e96bda734ca8ae62212b99eec498ebada07333c7b1c4393cc4d4788b2e1"
# Exact stage receipt pin, distinct from the wrapper in assembler working notes.
ASSEMBLY_RECEIPT="9f5a4b0241a175b6e019080f9ddb7769946172008f89ca2b6117b43db8d9a31b"
ASSEMBLY_SIZE=23_753_234
RUNTIME_MAP={
    "game/village_start_adapter.gd":PINS["orom-lr102-village-candidate/village-start-v1/game/village_start_adapter.gd"],
    "game/lr103_legacy/legacy_relationships_bridge.gd":PINS["orom-lr102-legacy-relationships/legacy-relationships-v1/game/legacy_relationships_bridge.gd"],
    "game/managed_checkpoint_policy.gd":PINS["orom-lr102-checkpoint-gate/checkpoint-gate-v1/game/managed_checkpoint_policy.gd"],
    "game/lr102_startup_input_gate.gd":PINS["orom-lr102-input-arbiter-v2/game/lr102_startup_input_gate.gd"],
    "game/lr099_startup/startup_flow.gd":PINS["orom-lr102-menu-candidate-v3/game/lr099_startup/startup_flow.gd"],
    "game/lr099_startup/startup_menu.gd":PINS["orom-lr102-menu-candidate-v3/game/lr099_startup/startup_menu.gd"],
    "game/world_save.gd":"fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4",
    "game/main.gd":"399bf13566bbd64cc9dc328b1fe01783633c033fd8248a897f0034ba467f397f",
    "game/product_world.gd":"ea8566228126bfa9559824326aea9106705ae89cc72be4e481bd52dfa95b84c6",
}
OVERLAY=("game/lr103_solo/solo_receiver.gd","game/lr103_solo/solo_receiver_policy.gd")


def oid(kind, raw):
    return hashlib.sha1(f"{kind} {len(raw)}\0".encode("ascii")+raw).hexdigest()


def path_ok(path):
    need(type(path) is str and path and path.isascii() and not any(x in path for x in ("\0","\\","\n","\r"))
         and all(p not in ("",".","..") for p in path.split("/")),"unsafe_manifest_path")
    return path.split("/")


def tree_id(files):
    """Independent Git object digest over bytes and regular modes, no Git writes."""
    root={}
    for path,row in files.items():
        node=root
        *parents, leaf=path_ok(path)
        for part in parents:
            node=node.setdefault(part,{})
            need(type(node) is dict,"file_directory_collision")
        need(leaf not in node,"duplicate_tree_entry")
        node[leaf]=(row["mode"],row["git_blob"])
    def hash_here(node):
        records=[]
        for leaf,value in node.items():
            if type(value) is dict:
                records.append((leaf.encode("ascii")+b"/",b"40000 "+leaf.encode("ascii")+b"\0"+bytes.fromhex(hash_here(value))))
            else:
                mode,blob=value
                need(mode in {"100644","100755"} and re.fullmatch("[0-9a-f]{40}",blob) is not None,"bad_git_tree_member")
                records.append((leaf.encode("ascii"),mode.encode("ascii")+b" "+leaf.encode("ascii")+b"\0"+bytes.fromhex(blob)))
        return oid("tree",b"".join(row[1] for row in sorted(records)))
    return hash_here(root)


def exact_assembly(bundle):
    tree=(bundle/"project").resolve()
    need(bundle.is_dir() and (bundle/"project").is_dir() and not bundle.is_symlink() and not (bundle/"project").is_symlink(),
         "immutable_assembly_root_missing")
    manifest_path=bundle/"source-manifest.json";receipt_path=bundle/"assembly-receipt.json"
    need(not manifest_path.is_symlink() and not receipt_path.is_symlink(),"immutable_metadata_not_regular")
    manifest=manifest_path.read_bytes(); raw_receipt=receipt_path.read_bytes()
    need(sha(manifest)==ASSEMBLY_MANIFEST and sha(raw_receipt)==ASSEMBLY_RECEIPT,"assembly_receipt_or_manifest_differs")
    m=json.loads(manifest);receipt=json.loads(raw_receipt); claims=m["files"]
    need(m["tree"]==ASSEMBLY_TREE and receipt["candidate_tree"]==ASSEMBLY_TREE and receipt["project_files"]==829 and len(claims)==829
         and receipt["project_manifest_sha256"]==ASSEMBLY_MANIFEST and receipt["project_bytes"]==ASSEMBLY_SIZE
         and receipt["arbiter_input"]["commit"]==ARB and receipt["managed_writer_admitted"] is False
         and receipt["native"] is False and receipt["startup_receiver_included"] is False,"assembly_identity_or_scope_differs")
    actual={};sources={}
    aliases={}
    for parent, dirs, filenames in os.walk(tree,followlinks=False):
        for sub in [*dirs,*filenames]:
            child=Path(parent)/sub
            relative=child.relative_to(tree).as_posix()
            path_ok(relative)
            need(relative.casefold() not in aliases or aliases[relative.casefold()]==relative,"casefold_tree_alias")
            aliases[relative.casefold()]=relative
            metadata=child.stat(follow_symlinks=False)
            if sub in dirs:
                need(stat.S_ISDIR(metadata.st_mode) and not child.is_symlink(),"foreign_assembly_directory")
                continue
            need(relative in claims and stat.S_ISREG(metadata.st_mode) and not child.is_symlink(),"foreign_assembly_member")
            rule=claims[relative]
            raw=child.read_bytes()
            mode="100755" if metadata.st_mode & stat.S_IXUSR else "100644"
            row={"mode":mode,"git_blob":oid("blob",raw),"sha256":sha(raw),"bytes":len(raw)}
            need(row==rule,"immutable_tree_member_differs:"+relative)
            actual[relative]=row
            if relative.endswith(".gd"):
                sources[relative]=raw.decode("utf-8")
    need(actual==claims and sum(x["bytes"] for x in actual.values())==ASSEMBLY_SIZE and tree_id(actual)==ASSEMBLY_TREE,
         "incomplete_or_wrong_assembled_tree")
    for target,digest in RUNTIME_MAP.items():
        need(actual.get(target,{}).get("sha256")==digest,"wrong_runtime_dependency_mapping:"+target)
    need("game/legacy_relationships_bridge.gd" not in actual,"rejected_flat_legacy_module_path_present")
    return actual,sources


PRELOAD=re.compile(r"""\bpreload\s*\(\s*["']res://([^"']+)["']\s*\)""")
def preload_closure(claims, gd, overlay):
    provisional=dict(claims)
    for name,raw in overlay.items():
        need(name not in provisional,"receiver_overlay_target_collision:"+name)
        data=raw.encode("utf-8")
        provisional[name]={"mode":"100644","git_blob":oid("blob",data),"sha256":sha(data),"bytes":len(data)}
    refs={}
    for name,text in {**gd,**overlay}.items():
        # Inspect every literal res:// preload in every GDScript in the
        # immutable assembly plus the two additive candidate scripts.
        for match in PRELOAD.finditer(text):
            dest=match.group(1)
            path_ok(dest)
            need(dest in provisional,"unresolved_literal_preload:"+name+" -> "+dest)
            refs.setdefault(name,[]).append(dest)
    direct=sorted(refs.get(OVERLAY[0],()))
    need(direct==sorted([OVERLAY[1],"game/village_start_adapter.gd","game/lr103_legacy/legacy_relationships_bridge.gd"]),
         "receiver_eager_preload_inventory_changed")
    graph=set(); stack=[OVERLAY[0],"game/main.gd","game/product_world.gd"]
    while stack:
        name=stack.pop()
        if name in graph:continue
        graph.add(name)
        stack.extend(refs.get(name,()))
    return {"verified_assembled_git_tree":ASSEMBLY_TREE,"manifest_sha256":ASSEMBLY_MANIFEST,"receipt_sha256":ASSEMBLY_RECEIPT,
            "base_paths":len(claims),"overlay_read_only_tree":tree_id(provisional),"proposed_paths":len(provisional),
            "gdscript_files_scanned":len(gd)+len(overlay),"all_literal_preloads":sum(map(len,refs.values())),
            "receiver_plus_main_product_transitive_paths":len(graph),"receiver_direct_preloads":direct,"runtime_hashes":RUNTIME_MAP}


def scalar_policy():
    text=(BASE/"game/lr103_solo/solo_receiver_policy.gd").read_text()
    sections=re.split(r"^static func ",text,flags=re.M)
    env={"__builtins__":{},"range":range,**dict(re.findall(r'^const ([A-Z_]+) := "([^"]*)"$',sections.pop(0),re.M))}
    allowed={ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.If,ast.For,ast.Return,ast.Compare,ast.Eq,ast.NotEq,ast.Name,ast.Load,
             ast.Constant,ast.BoolOp,ast.And,ast.Or,ast.UnaryOp,ast.Not,ast.BinOp,ast.Mod,ast.Call,ast.Store,ast.IfExp}
    for section in sections:
        # Param lists can span lines. Bodies use a narrow expression subset.
        m=re.match(r"(\w+)\((.*?)\)\s*->\s*\w+:\n([\s\S]+)",section,re.S)
        need(m is not None,"unexpected_scalar_policy_syntax")
        nm,args,rest=m.groups()
        args=", ".join(x.split(":")[0].strip() for x in args.split(","))
        lines=[row.split(" #",1)[0] for row in textwrap.dedent(rest).splitlines() if not row.lstrip().startswith("#")]
        body="\n".join(lines).expandtabs(4)
        body=re.sub(r"\b(true|false)\b",lambda m:{"true":"True","false":"False"}[m.group(1)],body)
        code=ast.parse(f"def {nm}({args}):\n"+textwrap.indent(body,"    "))
        recognized=set(env)|set(args.split(", "))|{"ordinal"}
        need(all(type(n) in allowed and (not isinstance(n,ast.Name) or n.id in recognized) for n in ast.walk(code)),
             "unexpected_scalar_policy_operation")
        exec(compile(code,nm,"exec"),env)
    return env


def own_matrix(p):
    count=Counter()
    def check(fn,expected,*values):
        need(p[fn](*values)==expected,"decision_mismatch:"+fn+":"+str(values))
        count[fn]+=1
    for slot in ("default","01","02","08","00","09","1","", "Default","../01"):
        wanted=("user://"+SLOTS[slot]) if slot in SLOTS else ""
        check("slot_path",wanted,slot)
        for intent,mode,role,preserve in itertools.product(("new","continue","lan_guest","host",""),("create_distinct_new_slot","continue_exact_verified_existing","default",""),("offline","connected","connecting","hosting","error",""),(False,True)):
            w=slot in SLOTS and role=="offline" and ((intent=="new" and slot!="default" and preserve and mode=="create_distinct_new_slot") or (intent=="continue" and mode=="continue_exact_verified_existing"))
            check("intent_allows",w,intent,mode,role,slot,preserve)
    for intent,slot,relationships,house,native in itertools.product(("new","continue",""),("empty","checkpoint","unsupported","preserve"),("none_proven","committed","unproven"),(False,True),(False,True)):
        expected=(house and ((intent,slot,relationships,native)==("new","empty","none_proven",False) or
            (intent=="continue" and slot=="checkpoint" and native and relationships in ("none_proven","committed"))))
        check("matching_storage",expected,intent,slot,relationships,house,native)
    for phase,intent,signal,live,held,write in itertools.product(("held","applying","ready","pairing","blocked",""),
            ("new","continue",""),("place_once","wait_physics","wait_ground","held","applying","restored","blocked",""),
            (True,False),(True,False),(True,False)):
        expect="block"
        if live and held and write:
            expect={("held","new","place_once"):"new_ready",("held","new","wait_ground"):"wait",("held","new","wait_physics"):"wait",
                    ("held","continue","applying"):"restore_queued",("applying","continue","applying"):"wait",
                    ("applying","continue","restored"):"restore_ready"}.get((phase,intent,signal),"block")
        check("next_step",expect,phase,intent,signal,live,held,write)
    for phase,intent,witness in itertools.product(("ready","held","applying","blocked",""),("new","continue",""),("place_once","checkpoint_restored","other","")):
        for live,ih,wh,grant,pair,bound,ro in itertools.product((True,False),repeat=7):
            x=phase=="ready" and all((live,ih,wh,grant,pair,ro)) and not bound and (intent,witness) in (
                ("new","place_once"),("continue","checkpoint_restored"))
            check("release_allowed",x,phase,intent,witness,live,ih,wh,grant,pair,bound,ro)
    return dict(count)


def verify_static(actual,receiver=None):
    src=receiver if receiver is not None else (BASE/"game/lr103_solo/solo_receiver.gd").read_text()
    # Comments can underline forbidden WorldSave admission but no call is accepted.
    code="\n".join(line for line in src.splitlines() if not line.lstrip().startswith("#"))
    need(all(x not in code for x in ("FileAccess.","DirAccess.","admit_managed_solo","change_scene","instantiate()","ENet","set(\"enabled\", true)")),
         "new_direct_nonnative_or_writer_bypass")
    def index_sequence(substrings):
        pos=-1
        for token in substrings:
            pos=code.find(token,pos+1)
            need(pos!=-1,"source_order_or_witness_missing:"+token)
    index_sequence(['"reserve_solo_ticket", expected.duplicate(true)',"if _projection(_pin, expected.keys()) != expected:",
                    "var active := _owner_alive()", '_state = Policy.RESERVED', '"prepare_managed_start", _pin.intent, _pin.path',
                    "func arm_detached_main_before_mount", '"prepare_startup_input", _pin.intent, _pin.ui_ticket, _pin.path, _pin.slot_proof',
                    'Callable(self, "arm_resident_before_attach")','_village.lock_resident_sidecar_before_attach(actor, kind)'])
    index_sequence(["func step_held_solo_boot", "_owner_alive()", '_village.start_from_locked_boot(_boot_game, "new", "create_distinct_new_slot")',
                    '_checkpoint.call("start_managed_continue", _pin.path, "checkpoint")', '_checkpoint.get("_loading_backup")',
                    'not _restored_storage() or not _apply_relationships()', 'Policy.next_step(', "_state = Policy.READY"])
    index_sequence(['func commit_held_solo_pair', 'grant_pin != _pin', 'arbiter_grant.get("witness") != _witness',
                    '"consume_held_solo_pair"', "Policy.release_allowed(", 'var expected_phase := "held" if _pin.intent == "new" else "restored"',
                    '"admit_startup_input", _owner_capability, _pin.ui_ticket, _pin.path',
                    'or not _read_only_scene_binding() or _expired():',
                    '"hold_arbiter_commit_refused"', '"commit_solo_menu_once"', '_exact_menu_approval(event, release_id)', '_state = Policy.ADMITTED', '"writer_eligible":false'])
    index_sequence(["func _fail(", '_checkpoint.set("enabled", false)', '_checkpoint.call("_block_managed_start", reason)', 'main.call("cancel_startup_input"'])
    menu_window=code.split('var event: Variant = _broker.call("commit_solo_menu_once"',1)[1].split("_release_id = release_id",1)[0]
    need('if not _exact_menu_approval(event, release_id) or not _entry_sink_is_held() or not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding() or _expired():' in menu_window,
         "actual_post_menu_deadline_missing")
    index_sequence(["func guard_live_read_only_entry()", "if _busy or _in_owner_call or _state != Policy.ADMITTED:",
                    "var live := _owner_alive() and _read_only_scene_binding()", '_fail("hold_entry_lease_revoked")'])
    index_sequence(["func _record_scene_departure()", "_scene_lost = true", "func _exact_mounted_binding()",
                    "if _scene_lost", "not _boot_game.is_inside_tree()", "_mounted_parent.get_ref()", "_mounted_tree.get_ref()",
                    '_boot_game.call("_startup_checkpoint_bound") == true'])
    need('not _exact_mounted_binding() or _boot_game.call("startup_input_status") != "admitted"' in code
         and 'and not _actual_movement_released()' not in code and
         'not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding() or _expired():' in code
         and 'or not is_instance_valid(_checkpoint) or _prepared_main' in code.split("func bind_held_scene",1)[1].split("func ",1)[0],
         "released_scene_exactness_missing")
    need(code.count('_legacy.apply_committed_continue(')==1 and code.count('_checkpoint.call("start_managed_continue"')==1
         and 'if _storage.relationship == "none_proven":' in code and 'completed.native_restored_exact != true' in code,
         "duplicate_or_unattested_restore_path")
    arb=actual["orom-lr102-input-arbiter-v2/game/lr102_startup_input_gate.gd"]
    apatch=actual["orom-lr102-input-arbiter-v2/handoff/startup-input-held.patch"]
    cpatch=actual["orom-lr102-checkpoint-gate/checkpoint-gate-v1/handoff/world-save-held.patch"]
    menu=actual["orom-lr102-menu-candidate-v3/game/lr099_startup/startup_flow.gd"]
    need('checkpoint == "held" and outcome == "place_once"' in arb and
         'checkpoint == "restored" and outcome == "checkpoint_restored"' in arb and
         'if phase != ADMITTED or role != "offline" or not binding or not read_only:' in arb and
         'world_save.get("enabled")==false and world_save.holds_managed_solo_input()' in apatch and
         'if _boot_phase != Boot.LEGACY and not Boot.may_save_disk' in cpatch and
         '_boot_phase = Boot.ADMITTED' in cpatch and
         '\"save_mode\":\"create_distinct_new_slot\",\"preserve_previous\":true' in menu and
         '\"save_mode\":\"continue_exact_verified_existing\"' in menu, "published_receiver_contract_mismatch")
    return {"accepted_arbiter":"explicit current capability+UI ticket+same checkpoint/path/proof+witness; continues only read-only",
            "write_blocker":"InputGate.continued_binding + Main._startup_read_only require HELD/RESTORED and writer disabled; WorldCheckpoint.admit_managed_solo moves to ADMITTED.",
            "owner_reservation_always_revalidated":True,"no_direct_filesystem_or_scene_mount":True,
            "required_before_accept":"exact pending menu signal under same capability, no live input until outer sink held then lifted",
            "required_after_accept":"external per-input lease watcher plus native arbiter continued binding",
            "only_input_arbiter_may_open_movement":True}


def workflow(p):
    pos={}
    neg={}
    scope_new=Scope("new","create_distinct_new_slot","offline","02","user://"+SLOTS["02"],18,"a"*32,"b"*32,"c"*32,"d"*32,9)
    scope_old=replace(scope_new,intent="continue",mode="continue_exact_verified_existing",slot="default",path="user://"+DEFAULT)
    empty=Storage("empty")
    prior=Storage("checkpoint",DEFAULT,"e"*64,"committed","f"*64,native_validated=True)
    def case(scope=scope_new, storage=empty):
        cp=StockCheckpoint();w=World();broker=Broker(scope,storage);m=Model(p,scope,storage,broker,w,cp)
        return m,broker,w,cp
    def exact_reject(tag,configure,where="start",scope=scope_new,storage=empty):
        m,br,w,cp=case(scope,storage)
        if where!="start":
            need(m.start()=="reserved" and m.attach()=="held","negative_fixture_precondition")
            if where=="commit":
                if scope.intent=="continue":
                    cp.backup=storage.checkpoint.endswith(".bak")
                    need(m.step()=="applying","negative_continue_precondition")
                    cp.phase="restored";w.position=w.pose_at_continue
                need(m.step()=="ready","negative_release_precondition")
        grant=configure(m,br,w,cp)
        status=m.start() if where=="start" else (m.step() if where=="step" else m.commit(grant or Grant(scope,m.witness)))
        cp.save("forced_pause_attempt");w.notifications() if w.scene_attached else None
        need(status=="blocked" and not cp.enabled and not w.player and not w.controls and cp.saved==[] and w.sidecar_writes==0,
             "failed_startup_left_writer_or_input_live:"+tag)
        neg[tag]={"result":status,"reads":cp.reads,"household_writes":w.sidecar_writes,"checkpoint_writes":len(cp.saved)}
    m,br,w,cp=case()
    need(m.start()=="reserved" and m.attach()=="held" and not w.player and not w.controls and not cp.enabled and cp.setup_loads==0,
         "new_pre_attach_failed")
    w.spawn_outcome="wait_physics";need(m.step()=="wait" and cp.reads==0,"native_physics_wait_not_held")
    w.spawn_outcome="place_once";need(m.step()=="ready" and w.position==(-8.75,6.56,154.0),"authorized_new_placed_wrong")
    need(m.commit(Grant(scope_new,"place_once"))=="admitted" and w.player and w.controls and not cp.enabled and cp.phase=="held"
         and cp.reads==0 and w.relation_calls==0 and w.sidecar_reads==0,"new_released_wrong_mode_or_did_io")
    cp.save("foreground");cp.save("pause");w.notifications()
    need(not cp.saved and not w.sidecar_writes and m.commit(Grant(scope_new,"place_once"))=="closed_no_change" and w.player,
         "accepted_v2_new_not_read_only_or_stale_release_revoked_it")
    pos["new"]={"pose":list(w.position),"checkpoint_phase":cp.phase,"writes":len(cp.saved),"reads":cp.reads,"sidecar_reads":w.sidecar_reads}
    for name,storage in (("continue_primary",prior),("continue_backup",replace(prior,checkpoint=DEFAULT+".bak")),
                         ("continue_no_relationship_requirement",replace(prior,relationship="none_proven",artifact_sha=""))):
        m,br,w,cp=case(scope_old,storage)
        need(m.start()=="reserved" and m.attach()=="held" and cp.setup_loads==0,"continue_pre_attach_leaked_load")
        cp.backup=storage.checkpoint.endswith(".bak")
        need(m.step()=="applying" and m.step()=="wait" and cp.reads==1,"continue_queue_or_wait_failed")
        cp.phase="restored";w.position=w.pose_at_continue
        need(m.step()=="ready" and m.commit(Grant(scope_old,"checkpoint_restored"))=="admitted" and cp.phase=="restored"
             and not cp.enabled and w.position==w.pose_at_continue and w.placement_calls==0,
             "continued_pose_changed_or_writer_active")
        cp.save("close");w.notifications()
        need(cp.saved==[] and w.sidecar_reads==w.sidecar_writes==0 and w.relation_calls==int(storage.relationship=="committed"),
             "old sidecar was touched")
        pos[name]={"selected":storage.checkpoint,"pose":w.position,"checkpoint_phase":cp.phase,"reads":cp.reads,
                   "writes":len(cp.saved),"legacy_bridge_calls":w.relation_calls}
    n=lambda *_:None
    configs=[
        ("guest_cannot_reserve",n,"start",replace(scope_new,role="connecting"),empty),
        ("host_cannot_reserve",n,"start",replace(scope_new,role="hosting"),empty),
        ("new_default_fallback",n,"start",replace(scope_new,slot="default",path="user://"+DEFAULT),empty),
        ("no_preserve_previous",n,"start",replace(scope_new,preserve=False),empty),
        ("substituted_slot_path",n,"start",replace(scope_new,path="user://"+SLOTS["01"]),empty),
        ("selected_dirty_new",n,"start",scope_new,replace(empty,classification="preserve")),
        ("writer_enabled_preflight",n,"start",scope_new,replace(empty,read_only=False,continuity_bound=True)),
        ("legacy_required_but_absent",n,"start",scope_old,replace(prior,relationship="unproven")),
        ("households_unreconciled",n,"start",scope_old,replace(prior,households_retained=False)),
        ("checkpoint_not_native_preselected",n,"start",scope_old,replace(prior,native_validated=False)),
        ("linked_restore_choice_disagrees",lambda m,b,w,c:setattr(c,"backup",True),"step",scope_old,prior),
        ("late_role_change",lambda m,b,w,c:setattr(w,"role","connected"),"step",scope_old,prior),
        ("slot_owner_revoked",lambda m,b,w,c:setattr(b,"fresh",False),"step",scope_new,empty),
        ("obstructed_new",lambda m,b,w,c:setattr(w,"spawn_outcome","hold_occupied"),"step",scope_new,empty),
        ("wrong_ui_ticket_pair",lambda m,b,w,c:Grant(replace(scope_new,ui_ticket=19),m.witness),"commit",scope_new,empty),
        ("wrong_owner_lease_pair",lambda m,b,w,c:Grant(replace(scope_new,lease="0"*32),m.witness),"commit",scope_new,empty),
        ("wrong_epoch_pair",lambda m,b,w,c:Grant(replace(scope_new,epoch=10),m.witness),"commit",scope_new,empty),
        ("wrong_placement_witness",lambda m,b,w,c:Grant(scope_new,"checkpoint_restored"),"commit",scope_new,empty),
        ("arbiter_did_not_prove_hold",lambda m,b,w,c:Grant(scope_new,m.witness,held_input_only=False),"commit",scope_new,empty),
        ("arbiter_consume_refused",lambda m,b,w,c:setattr(b,"accept_pair",False),"commit",scope_new,empty),
        ("arbiter_final_refuses",lambda m,b,w,c:setattr(b,"commit_pair",False),"commit",scope_new,empty),
        ("menu_sink_was_not_held",lambda m,b,w,c:setattr(b,"sink",False),"commit",scope_new,empty),
        ("menu_approval_missing",lambda m,b,w,c:setattr(b,"menu_approve",False),"commit",scope_new,empty),
        ("menu_approval_overlapping_old_ticket",lambda m,b,w,c:setattr(b,"menu_wrong_ticket",True),"commit",scope_new,empty),
        ("menu_reentrant_changes_checkpoint_phase",lambda m,b,w,c:setattr(b,"menu_mutation",lambda ww,cc:setattr(cc,"phase","blocked")),"commit",scope_new,empty),
        ("menu_reentrant_detaches_scene",lambda m,b,w,c:setattr(b,"menu_mutation",lambda ww,cc:setattr(ww,"scene_attached",False)),"commit",scope_new,empty),
        ("menu_reentrant_revokes_input",lambda m,b,w,c:setattr(b,"menu_mutation",lambda ww,cc:setattr(ww,"arbiter_phase","revoked")),"commit",scope_new,empty),
        ("consume_callback_exceeds_deadline",lambda m,b,w,c:setattr(b,"consume_runs_long",True),"commit",scope_new,empty),
        ("menu_callback_exceeds_deadline",lambda m,b,w,c:setattr(b,"menu_runs_long",True),"commit",scope_new,empty),
        ("role_scope_lost_during_release",lambda m,b,w,c:setattr(b,"changed_during_commit",True),"commit",scope_new,empty)]
    for row in configs:
        exact_reject(*row)
    for label,field in (("restored_digest_unproved","attested_restore"),("legacy_bridge_refused","relationship_result")):
        m,br,w,cp=case(scope_old,prior)
        need(m.start()=="reserved" and m.attach()=="held" and m.step()=="applying","old_failure_fixture")
        cp.phase="restored"
        setattr(w,field,False)
        need(m.step()=="blocked" and not cp.enabled and not w.player and not w.controls,"unproved_old_world_released")
        neg[label]={"checkpoint_writes":0,"reads":cp.reads,"result":"blocked"}
    m,br,w,cp=case()
    need(m.start()=="reserved" and m.attach()=="held" and m.step()=="ready" and m.commit(Grant(scope_new,"place_once"))=="admitted"
         and m.active_input() and br.menu_events==[("world_entry_approved",scope_new.ui_ticket,"a"*32,"place_once")],"runtime_model_menu_pair_missing")
    br.fresh=False
    need(not m.active_input() and m.phase=="blocked" and not w.player and not w.controls and not cp.enabled and not cp.saved,
         "ongoing_lease_revocation_not_enforced")
    neg["lease_revoked_after_entry"]={"checkpoint_writes":0,"reads":cp.reads,"result":"blocked"}
    for field,value in (("scene_attached",False),("mount_id","reparent"),("tree_id","other-tree"),
                        ("arbiter_phase","revoked"),("scene_departed",True)):
        m,br,w,cp=case()
        need(m.start()=="reserved" and m.attach()=="held" and m.step()=="ready"
             and m.commit(Grant(scope_new,"place_once"))=="admitted","scene_lifecycle_positive")
        setattr(w,field,value)
        need(not m.active_input() and m.phase=="blocked" and not w.player and not cp.enabled,
             "scene_lifecycle_loss_did_not_revoke")
        neg["scene_lifecycle_"+field]={"checkpoint_writes":0,"reads":0,"result":"blocked"}
    return pos,neg


def fixture_posix(policy):
    pos={};neg={}
    def fails(which,fn):
        try:fn()
        except Hold as err:neg[which]=str(err)
        else:raise Hold("fixture_negative_accepted:"+which)
    with tempfile.TemporaryDirectory(prefix="orom-lr103-fixture-") as scratch:
        root=Path(scratch)
        nonce=secrets.token_hex(16)
        (root/MARKER).write_bytes(nonce.encode())
        paths={DEFAULT:b"synthetic-old-primary",DEFAULT+".bak":b"synthetic-older-backup",
               DEFAULT+".rejected":b"synthetic-preserved-quarantine","orom-life.cfg":b"synthetic-standalone-legacy",
               "OROM-village.json":b"synthetic-household-sidecar",SLOTS["01"]:b"synthetic-existing-numbered"}
        for name,data in paths.items():(root/name).write_bytes(data)
        snapshot={name:(data,(root/name).stat().st_ino,(root/name).stat().st_mtime_ns) for name,data in paths.items()}
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            barrier=threading.Barrier(2)
            def join(slot):
                auth=FixtureAuthority(root,nonce)
                barrier.wait()
                try:return auth,auth.reserve(slot,"new","offline"),"owned"
                except Hold as exc:return auth,None,str(exc)
            rs=list(pool.map(join,("02","03")))
        wins=[(a,b) for a,b,c in rs if b is not None]
        need(len(wins)==1 and [c for a,b,c in rs if b is None]==["already_reserved_no_steal"],"not_an_atomic_single_owner")
        for a,b,c in rs:
            if b is None:a.close()
        winner,lease=wins[0]
        need(winner.probe(lease)["classification"]=="empty","historical saves made independent selection unsafe")
        fails("simulated_writer_before_pair",lambda:winner.create_playtest_only(lease,b"fault",authorized_pair=False))
        fails("do_not_release_foreign_token",lambda:winner.release(replace(lease,token="0"*32)))
        # Deliberately not the real read-only receiver: isolated write fixture
        # demonstrates O_EXCL only once in the selected numbered scratch path.
        named=winner.create_playtest_only(lease,b"separate O_EXCL fixture, not native OROM save",authorized_pair=True)
        fails("occupied_numbered_cannot_overwrite",lambda:winner.create_playtest_only(lease,b"overwriting fixture",authorized_pair=True))
        winner.release(lease);winner.close()
        pos["exclusive_race"]={"owners":1,"losing_reservations":1,"different_numbered_slots_serialized":True}
        pos["separate_named_synthetic_create_only"]={"outside_receiver":True,"created_numbered_not_default":named!=DEFAULT}
        for stem in (DEFAULT,DEFAULT+".bak"):
            auth=FixtureAuthority(root,nonce)
            lease=auth.reserve("default","continue","offline")
            chosen=auth.probe(lease,primary=stem,expected_digest=sha(paths[stem]))
            need(chosen["sha256"]==sha(paths[stem]) and chosen["selected"]==stem and chosen["standalone_evidence"]==["OROM-village.json","orom-life.cfg"],
                 "existing_checkpoint_and_sidecar_witness_lost")
            fails("changed_hash_"+("backup" if stem.endswith(".bak") else "primary"),lambda:auth.probe(lease,primary=stem,expected_digest="0"*64))
            auth.release(lease);auth.close()
        for slot,kind in (("04","symlink"),("05","hardlink"),("06","directory"),("07","fifo"),("08","case-alias")):
            fixture=root/SLOTS[slot]
            if kind=="symlink":fixture.symlink_to(DEFAULT)
            if kind=="hardlink":os.link(root/DEFAULT,fixture)
            if kind=="directory":fixture.mkdir()
            if kind=="fifo":os.mkfifo(fixture)
            if kind=="case-alias":
                fixture=fixture.with_name(fixture.name.lower());fixture.write_bytes(b"synthetic-alias")
            auth=FixtureAuthority(root,nonce);lease=auth.reserve(slot,"new","offline")
            fails("reserved_path_"+kind,lambda:auth.probe(lease))
            auth.release(lease);auth.close()
            if kind=="directory":fixture.rmdir()
            else:fixture.unlink()
        (root/LOCK).mkdir()
        auth=FixtureAuthority(root,nonce)
        fails("stale_unknown_lock_never_stolen",lambda:auth.reserve("04","new","offline"))
        fails("fixture_guest_never_reserves",lambda:auth.reserve("04","new","connecting"))
        fails("fixture_default_never_becomes_new",lambda:auth.reserve("default","new","offline"))
        auth.close();(root/LOCK).rmdir()
        for name,(data,inode,mtime) in snapshot.items():
            f=root/name
            need(f.read_bytes()==data and f.stat().st_ino==inode and f.stat().st_mtime_ns==mtime,"old_existing_path_changed")
        pos["preserved_real_disposable_paths"]=len(snapshot)
        pos["same_primary_backup_real_paths_selected"]=2
        # Tie the scenario to a real scratch lease: the held receiver first
        # admits a synthetic read-only world. An actual release + atomic new
        # acquisition invalidates both the ongoing input guard and a delayed
        # old menu callback, with old game files unchanged.
        holder=FixtureAuthority(root,nonce)
        original=holder.reserve("04","new","offline")
        need(holder.probe(original)["classification"]=="empty","actual_guard_fixture_slot_not_empty")
        entry=Scope("new","create_distinct_new_slot","offline","04","user://"+SLOTS["04"],22,"a"*32,"b"*32,"c"*32,original.token,8)
        stored=Storage("empty")
        class HeldByActualCapability(Broker):
            def inspect(self, scope, storage):
                return super().inspect(scope,storage) and holder.same(original)
        facade=HeldByActualCapability(entry,stored)
        world=World();checkpoint=StockCheckpoint()
        m=Model(policy,entry,stored,facade,world,checkpoint)
        need(m.start()=="reserved" and m.attach()=="held" and m.step()=="ready" and
             m.commit(Grant(entry,"place_once"))=="admitted" and m.active_input() and not checkpoint.enabled,
             "actual_owner_fixture_did_not_admit_read_only")
        holder.release(original)
        successor=FixtureAuthority(root,nonce)
        newer=successor.reserve("04","new","offline")
        need(not holder.same(original) and successor.same(newer) and not m.active_input() and
             m.phase=="blocked" and not world.player and not world.controls and not checkpoint.enabled and not checkpoint.saved,
             "revoked_actual_owner_left_input_or_writer_live")
        need(m.commit(Grant(entry,"place_once"))=="closed_no_change" and not world.player and
             facade.release_count==1,"delayed_callback_revived_old_ticket")
        successor.release(newer)
        successor.close();holder.close()
        need(all((root/k).read_bytes()==v[0] for k,v in snapshot.items()),"replaced_lease_changed_prior_save")
        pos["actual_lease_revocation_and_delayed_old_callback"]={"same_slot_new_holder_excluded_previous":True,"ghost_writer":False,
            "old_ticket_could_not_reopen_input":True,"inputs_released_only_once_with_original_authority":True}
        # Explicitly keep the renamed and replacement root inside test scratch.
        marked=root/"orom-lr103-fixture-root-name"
        marked.mkdir(mode=0o700);(marked/MARKER).write_bytes(nonce.encode())
        auth=FixtureAuthority(marked,nonce);token=auth.reserve("02","new","offline")
        renamed=root/"renamed-synthetic-root"
        marked.rename(renamed)
        marked.mkdir(mode=0o700);(marked/MARKER).write_bytes(nonce.encode())
        (marked/SLOTS["02"]).write_bytes(b"self-contained synthetic existing slot")
        need(not auth.same(token),"renamed_root_was_accepted")
        fails("root_rename_replacement_rechecks_absolute_inode",lambda:auth.probe(token))
        fails("renamed_root_lease_cannot_delete_replacement",lambda:auth.release(token))
        auth.close()
        need((marked/SLOTS["02"]).read_bytes()==b"self-contained synthetic existing slot","replacement_path_changed")
        marked_marker=root/"orom-lr103-fixture-root-marker"
        marked_marker.mkdir(mode=0o700);(marked_marker/MARKER).write_bytes(nonce.encode())
        auth=FixtureAuthority(marked_marker,nonce);token=auth.reserve("02","new","offline")
        (marked_marker/MARKER).write_bytes(b"0"*32)
        need(not auth.same(token),"changed_marker_was_accepted")
        fails("changed_marker_refuses_owner_and_probe",lambda:auth.probe(token));auth.close()
        marked2=root/"orom-lr103-fixture-root-marker-inode"
        marked2.mkdir(mode=0o700);(marked2/MARKER).write_bytes(nonce.encode())
        auth=FixtureAuthority(marked2,nonce);token=auth.reserve("02","new","offline")
        (marked2/MARKER).rename(marked2/"old-marker")
        (marked2/MARKER).write_bytes(nonce.encode())
        fails("same_marker_bytes_wrong_inode_refuses",lambda:auth.probe(token));auth.close()
        target=root/"real-ancestor";target.mkdir(mode=0o700)
        child=target/"orom-lr103-fixture-linked-parent";child.mkdir(mode=0o700);(child/MARKER).write_bytes(nonce.encode())
        link=root/"symlinked-ancestor";link.symlink_to(target,target_is_directory=True)
        fails("symlinked_root_ancestor_refused",lambda:FixtureAuthority(link/child.name,nonce))
        unsafe=root/"orom-lr103-fixture-root-mode";unsafe.mkdir(mode=0o700);unsafe.chmod(0o755)
        (unsafe/MARKER).write_bytes(nonce.encode())
        fails("nonprivate_scratch_root_refused",lambda:FixtureAuthority(unsafe,nonce))
        pos["root_identity_loss_and_marker_change"]="Observed on actual disposable POSIX paths; native user:// owner still not proven."
    return pos,neg


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--dependencies",type=Path,required=True,help="parent of frozen isolated source artifacts; never an active game")
    ap.add_argument("--assembly",type=Path,required=True,help="immutable 829-file assembler bundle with project and two receipts")
    args=ap.parse_args()
    sources=exact_sources(args.dependencies)
    mounted,assembled_source=exact_assembly(args.assembly)
    overlay={x:(BASE/x).read_text() for x in OVERLAY}
    closure=preload_closure(mounted,assembled_source,overlay)
    funcs=scalar_policy()
    statics=verify_static(sources)
    decisions=own_matrix(funcs)
    effects,neg=workflow(funcs)
    fs,fsneg=fixture_posix(funcs)
    mutations={}
    have=(BASE/"game/lr103_solo/solo_receiver.gd").read_text()
    for name,source in {
        "legacy_write_mode":have.replace('var released: Variant = _boot_game.call("admit_startup_input"',
            'var released: Variant = _checkpoint.call("admit_managed_solo"',1),
        "ungated_relation_apply":have.replace("not _restored_storage() or not _apply_relationships()", "false",1),
        "no_checkpoint_revoke":have.replace('_checkpoint.set("enabled", false)','_checkpoint.set("enabled", true)',1),
        "uncopied_reservation_ticket":have.replace('"reserve_solo_ticket", expected.duplicate(true)','"reserve_solo_ticket", expected',1),
        "skip_exact_startup_pair":have.replace('"consume_held_solo_pair", _pin.duplicate(true), release_id, _witness, _owner_capability','"incorrect_broker_call"',1),
        "skip_menu_approval":have.replace('_exact_menu_approval(event, release_id)','true',1),
        "skip_ongoing_lease":have.replace('var live := _owner_alive() and _read_only_scene_binding()', 'var live := _read_only_scene_binding()',1),
        "skip_final_callback_deadline":have.replace('or not _read_only_scene_binding() or _expired():','or not _read_only_scene_binding():',2),
        "remove_only_post_menu_deadline":have.replace(
            'if not _exact_menu_approval(event, release_id) or not _entry_sink_is_held() or not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding() or _expired():',
            'if not _exact_menu_approval(event, release_id) or not _entry_sink_is_held() or not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding():',1),
    }.items():
        try:verify_static(sources,source)
        except Hold as ex:mutations[name]=str(ex)
        else:raise Hold("source_negative_accepted:"+name)
    for key,changed in {
        "legacy_bridge_mislocated":{**overlay,OVERLAY[0]:overlay[OVERLAY[0]].replace("lr103_legacy/legacy_relationships_bridge.gd","legacy_relationships_bridge.gd")},
        "missing_new_policy":{OVERLAY[0]:overlay[OVERLAY[0]]},
        "unresolved_dependency":{**overlay,OVERLAY[1]:overlay[OVERLAY[1]]+'\nconst Bad = preload("res://game/nonexistent.gd")\n'}
    }.items():
        try:preload_closure(mounted,assembled_source,changed)
        except Hold as exc:mutations[key]=str(exc)
        else:raise Hold("preload_negative_accepted:"+key)
    old_patch=(args.dependencies/"orom-lr102-input-arbiter/handoff/startup-input-held.patch")
    if old_patch.is_file():
        need(sha(old_patch.read_bytes())!=PINS["orom-lr102-input-arbiter-v2/handoff/startup-input-held.patch"],
             "retired_v1_patch_allowed")
        mutations["rejected_arbiter_v1"]="exact v1 hash cannot meet published v2 dependency pin"
    outcome={"status":"PASS_ISOLATED_READ_ONLY_SOLO_RECEIVER_NATIVE_HOLD","source_head":HEAD,"source_tree":TREE,
        "owner":OWNER,"arbiter_commit":ARB,"independent_frozen_dependencies":PINS,"source_guards":statics,
        "complete_assembly_preloads":closure,"policy_cases":decisions,"policy_total":sum(decisions.values()),"modeled_positive":effects,"modeled_refusals":neg,
        "actual_disposable_fs":fs,"filesystem_refusals":fsneg,"alteration_refusals":mutations,
        "native_run":False,"live_fixture_reads":False,"checkpoint_writer_enabled_by_receiver":False}
    print(json.dumps(outcome,indent=2,sort_keys=True))

if __name__=="__main__":
    try:main()
    except (OSError,Hold,ValueError,SyntaxError) as ex:sys.exit("HOLD: "+str(ex))
