#!/usr/bin/env python3
"""Executable tests and deterministic source receipt. Fixtures are synthetic."""
from __future__ import annotations

import argparse
import base64
import itertools
import json
import math
import re
import struct
import sys
from dataclasses import asdict, replace
from hashlib import sha1, sha256
from pathlib import Path

BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE))
from legacy_config import PEOPLE, MAX_SECTIONS, MAX_TOKEN, Refusal, canonical_record, exact_float, need, parse_legacy
from legacy_relationships import (
    HEAD, TREE, FORMAT, MAGIC, STOCK, LEGACY, SLOTS, MAX_CONFIG, MAX_WORLD_FILE, MAX_SUPPLEMENT,
    Request, Receipt, Read, Observations, prepare_legacy_migration, continue_scoped, confirm_plan_before_atomic_publish,
    prepare_same_slot_followup, confirm_followup_before_atomic_publish, dumps_exact, supplement_name, sha, payload_decode,
)


def fixture_world(stamp: bytes) -> bytes:
    # Opaque synthetic payload: correct #90 outer wrapper, not a native
    # valid world. Trusted-receipt booleans are injected analogue signals.
    payload=b"fixture-opaque-not-Godot-Variant:"+stamp
    return MAGIC+struct.pack("<I",len(payload))+sha256(payload).digest()+payload


def verify_sources(src: Path) -> dict:
    lock_content=(BASE/"handoff/source-lock.json").read_bytes()
    need(sha(lock_content)=="db330afcdb58e373a4627897dd13772cb4f7bec47444ae6fb56ff0ebb25b3b32","immutable_source_lock_changed")
    lock=json.loads(lock_content)
    here={"game/living_world.gd", "game/world_save.gd","game/village_residents.gd", "game/dialogue.gd","game/npc.gd"}
    need(lock["head"]==HEAD and lock["tree"]==TREE and set(lock["stock"])==here and lock["public_only"] is True, "wrong_public_snapshot")
    decoded={}
    for name,ref in lock["stock"].items():
        file=src/name
        need(file.is_file() and not file.is_symlink() and file.resolve().is_relative_to(src.resolve()),"wrong_public_source_file")
        data=file.read_bytes()
        need(sha1(f"blob {len(data)}\0".encode()+data).hexdigest()==ref,"immutable_github_blob_changed")
        decoded[name]=data.decode("utf-8")
    life=decoded["game/living_world.gd"]; saver=decoded["game/world_save.gd"]; speech=decoded["game/dialogue.gd"]
    actor_ids=tuple(re.search(r'const PEOPLE := \[([^\]]+)\]',life).group(1).replace('"',"").replace(" ","").split(","))
    need(actor_ids==PEOPLE and 'npc.actor_id = PEOPLE[index]' in life and
         'config.set_value("relationships", npc.actor_id, npc.relationship)' in life and
         'config.save("user://orom-life.cfg")' in life and 'if config.load("user://orom-life.cfg") != OK:' in life and
         'npc.relationship = clampf(float(config.get_value("relationships", npc.actor_id, 0.0)), -1.0, 1.0)' in life,
         "historical_legacy_cap_or_identity_changed")
    need('const MAGIC:="OROMWORLD2"' in saver and 'file.store_32(payload.size())' in saver and
         'payload.decode_var(0,false)' in saver and 'value.version!=2' in saver and
         '"guests":game.life.dialogue.snapshot(),"households":game.village._memory_snapshot()' in saver and
         'game.life.dialogue.restore(value.guests)' in saver and 'game.village._restore_memory(value.households)' in saver and
         not re.search(r"relation(ship|s)",saver,re.I), "stock_world_checkpoint_now_contains_relationship_state_or_different_format")
    need('return memory.duplicate(true)' in speech and 'encounters' in speech and '"recent"' in speech and
         'var relationship := 0.0' in decoded["game/npc.gd"],"separate_npc_float_witness_missing")
    bridge=(BASE/"game/legacy_relationships_bridge.gd").read_text()
    b=list(re.search(r'const PEOPLE := \[([^\]]+)\]',bridge).group(1).replace('"',"").replace(" ","").split(","))
    need(tuple(b)==PEOPLE and HEAD in bridge and all(token not in bridge for token in ("FileAccess.","DirAccess.","ConfigFile.","load(")),
         "runtime_bridge_has_a_disk_or_identity_escape")
    order=['if _used or not _current_offline_continue(game, scope) or not _input_locked(game):','var hash := HashingContext.new()',
           'if hash.finish().hex_encode() != scope.get("artifact_sha256"):', 'if value.get("slot") != scope.get("slot")',
           'var targets := _targets(game)', 'var staged := {}','_binary64_be(relation) != bits',
           'if not _current_offline_continue(game, scope) or not _input_locked(game) or _targets(game) != targets:','_used = true','targets[actor].set("relationship", staged[actor])']
    current=-1
    for needle in order:
        current=bridge.find(needle,current+1)
        need(current!=-1,"bridge_mutates_before_guard")
    need(bridge.count('.set("relationship",')==1 and 'life.get("save_enabled") != false' in bridge and
         'households.get("save_enabled") != false' in bridge and '_scope_identity(scope) != _applied_scope' in bridge and '_applied_game.get_ref() != game' in bridge and
         'not scope.get("artifact_epoch") is int' in bridge and 'not _is_lower_hex(active, 32, 64)' in bridge and
         'checkpoint.get("path") != "user://" + base' in bridge and 'lan.get("state") != "offline"' in bridge,
         "bridge_mounted_without_storage_isolation")
    return {"head":HEAD,"tree":TREE,"exact_git_source_count":len(decoded),"resident_ids":list(actor_ids),
            "existing_world_checkpoint_includes_dialogue_households_not_individual_living_relationships":True,
            "bridge":"static ownership/order only; not compiled or engine-executed"}


class MemoryReader:
    def __init__(self, data: dict[str,bytes], receipt: Receipt, revoke_at: int|None=None):
        self.data=data.copy();self.receipt=receipt;self.calls=[];self.revoke_at=revoke_at
    def confirms_current_authority(self, request, root_id, lease_id):
        return (self.revoke_at is None or len(self.calls)<self.revoke_at) and (
            request==self.receipt.request and root_id==self.receipt.root_id and lease_id==self.receipt.lease_id)
    def __call__(self,name,cap):
        self.calls.append((name,cap))
        if name not in self.data:raise FileNotFoundError()
        return Read(name,self.receipt.root_id,self.receipt.lease_id,True,1,self.data[name])
    def witness(self,name):
        return Read(name,self.receipt.root_id,self.receipt.lease_id,True,1,self.data[name])


def run_tests(source):
    source_proof=verify_sources(source)
    raw=(BASE/"fixtures/legacy-synthetic.cfg").read_bytes()
    checkpoint=fixture_world(b"baseline"); old_hash=sha(checkpoint); source_hash=sha(raw)
    auth=Request("continue","offline","default","a"*32,9,"b"*32,"legacy_migration")
    receipt=Receipt(auth,"c"*32,"d"*32,HEAD,True,True,True,True,STOCK,old_hash,
                    "independently_reviewed_default_primary_pair",source_hash)
    mem=MemoryReader({STOCK:checkpoint,LEGACY:raw},receipt)
    plan=prepare_legacy_migration(auth,receipt,mem)
    parsed=parse_legacy(raw)
    rows={p:(d,bits) for p,d,bits in parsed.rows}
    need(rows["farzona"]==("0.23456789012345678",struct.pack(">d",float("0.23456789012345678")).hex()) and
         rows["kamol"]==("-0.0","8000000000000000") and rows["manizha"]==("0.0","0000000000000000") and
         rows["nilufar"]==("1.0","3ff0000000000000") and rows["firuz"]==("-1.2345e-10",struct.pack(">d",-1.2345e-10).hex()),
         "synthetic_legacy_lexeme_or_bits_changed")
    need(exact_float("4.9406564584124654e-324")[1]=="0000000000000001","subnormal_bits_changed")
    need([(s,k) for s,k,b in parsed.opaque]==[("dialogue","future_hint"),("relationships","future_actor"),("future_notes","рамз")] and
         all(base64.b64decode(d) in raw for _,_,d in parsed.opaque),"unknown_legacy_assignments_not_preserved")
    normalized=raw.replace(b"\n",b"\r\n")
    n=parse_legacy(normalized)
    need(n.rows==parsed.rows and all(base64.b64decode(d).endswith(b"\r\n") for _,_,d in n.opaque),"crlf_is_not_verbatim")
    legacy_sections=raw.count(b"\n[")+int(raw.startswith(b"["))
    exact_headers=b"".join(f"\n[legacy_extension_{i:03d}]\n".encode("ascii") for i in range(MAX_SECTIONS-legacy_sections))
    capped=parse_legacy(raw+exact_headers)
    need(capped.rows==parsed.rows and capped.opaque==parsed.opaque,"exact_section_limit_changed_legacy_values")
    long_key="x"*MAX_TOKEN
    long_assignment=(f'"{long_key}"=0.1\n').encode("ascii")
    admitted_long=parse_legacy(raw+long_assignment)
    need(admitted_long.rows==parsed.rows and canonical_record(*admitted_long.opaque[-1])==long_assignment,
         "exact_opaque_key_bound_failed_verbatim_preservation")
    content=json.loads(plan.content)
    need(plan.source_name==LEGACY and plan.source_sha256==source_hash and plan.checkpoint_name==STOCK and
         plan.content_sha256==sha(plan.content) and plan.target_name==supplement_name("default",old_hash) and
         plan.target_must_be_absent and plan.preserve_checkpoint_and_source and mem.calls==[(STOCK,MAX_WORLD_FILE),(LEGACY,MAX_CONFIG)],
         "migration_plan_scope_changed")
    need(mem.data=={STOCK:checkpoint,LEGACY:raw},"caller_storage_changed_by_plan")
    go=confirm_plan_before_atomic_publish(auth,receipt,plan,checkpoint_now=mem.witness(STOCK),legacy_now=mem.witness(LEGACY),destination_absent_stable=True,live_authority=mem.confirms_current_authority)
    need(go=="EXACT_CREATE_ONLY_PLAN_CALLER_ATOMIC_COMMIT_REQUIRED","actual_action_or_wrong_plan_status")
    req_next=replace(auth,operation="scoped_continue")
    admitted=replace(receipt,request=req_next,legacy_kind="",legacy_sha256="",supplement_sha256=plan.content_sha256)
    saved=MemoryReader({STOCK:checkpoint,plan.target_name:plan.content,LEGACY:raw},admitted)
    continuation=continue_scoped(req_next,admitted,saved)
    need(continuation.resident_bits==parsed.rows and continuation.opaque==parsed.opaque and
         [c[0] for c in saved.calls]==[STOCK,plan.target_name],"scoped_continue_read_unscoped_or_changed_data")
    backup=replace(admitted,checkpoint_name=STOCK+".bak")
    cb=continue_scoped(req_next,backup,MemoryReader({STOCK+".bak":checkpoint,plan.target_name:plan.content},backup))
    need(continuation==cb,"same_content_backup_scope_changed")
    numbered=replace(req_next,slot="03")
    numbered_name=SLOTS["03"]
    numbered_payload=dumps_exact({**content,"slot":"03","legacy":None,"opaque":[]})
    numbered_file=supplement_name("03",old_hash)
    numbered_receipt=replace(admitted,request=numbered,checkpoint_name=numbered_name,supplement_sha256=sha(numbered_payload))
    num_read=MemoryReader({numbered_name:checkpoint,numbered_file:numbered_payload,LEGACY:raw},numbered_receipt)
    need(continue_scoped(numbered,numbered_receipt,num_read).resident_bits==parsed.rows and [v[0] for v in num_read.calls]==[numbered_name,numbered_file],
         "numbered_continue_attempted_legacy_import")
    next_bytes=fixture_world(b"next-authorized")
    req_follow=replace(auth,operation="scoped_followup")
    follow=replace(admitted,request=req_follow,checkpoint_sha256=sha(next_bytes))
    captured={actor:float(num) for actor,num,_ in parsed.rows}
    captured["farzona"]=-0.78125
    follow_mem=MemoryReader({STOCK:next_bytes,plan.target_name:plan.content},follow)
    successor=prepare_same_slot_followup(req_follow,follow,continuation,captured,follow_mem)
    spend=confirm_followup_before_atomic_publish(req_follow,follow,successor,continuation,captured,
                checkpoint_now=follow_mem.witness(STOCK),supplement_now=follow_mem.witness(plan.target_name),destination_absent_stable=True,live_authority=follow_mem.confirms_current_authority)
    need(spend==go and successor.target_name!=plan.target_name and
         json.loads(successor.content)["opaque"]==content["opaque"] and json.loads(successor.content)["legacy"]==content["legacy"],
         "followup_lost_opaque_legacy_or_reused_checkpoint_path")
    nr=replace(follow,request=req_next,supplement_sha256=successor.content_sha256)
    rc=continue_scoped(req_next,nr,MemoryReader({STOCK:next_bytes,successor.target_name:successor.content},nr))
    need(rc.resident_bits[0]==("farzona","-0.78125","bfe9000000000000"),"captured_float_not_preserved")

    negatives={}
    def refuse(name,fn,probes=None,count=None):
        try:fn()
        except Refusal as exc:
            negatives[name]=str(exc)
        else:raise Refusal("negative_unexpectedly_accepted:"+name)
        if probes is not None:
            need(len(probes.calls)==count,"negative_touched_forbidden_bytes:"+name)
    invalid_configs={
        "truncated_last_lf":raw[:-1],"truncated_value":raw.rsplit(b"\n",2)[0]+b"\nfuture_actor={\n",
        "incompatible_BOM":b"\xef\xbb\xbf"+raw,"bad_utf8":raw.replace(b"future_hint",b"\xffuture_hint"),"nul":raw+b"\0\n",
        "blank":b"\n","no_dialogue":raw[raw.index(b"[relationships]"):],"missing_actor":raw.replace(b"manizha=0.0\n",b""),
        "duplicate_actor":raw.replace(b"daler=-0.8123456789012345",b"daler=0.0\ndaler=-0.8123456789012345"),
        "alias_actor":raw.replace(b"future_actor",b"FARZONA"),"duplicate_opaque":raw.replace(b"future_actor",b'farzona=0.3\nfuture_actor'),
        "duplicate_section":raw+ b"\n[relationships]\nfuture=0.0\n","alias_section":raw.replace(b"[relationships]",b"[Relationships]"),
        "folded_duplicate_unknown_section":raw+b"\n[FUTURE_NOTES]\n",
        "one_section_over_limit":raw+exact_headers+b"\n[extra_section]\n",
        "many_empty_sections":raw+b"".join(f"\n[extra_{i:03d}]\n".encode("ascii") for i in range(400)),
        "overlong_opaque_key":raw+(f'"{long_key}x"=0.1\n').encode("ascii"),
        "opaque_key_control":raw+b'"bad\\tname"=0.1\n',
        "duplicate_nested_key":raw.replace(b'"encounters": 6,',b'"encounters": 6, "encounters": 7,'),
        "bad_dialogue_shape":b"[dialogue]\n\nmemory=[]\n"+raw[raw.index(b"[relationships]"):],
        "invalid_unknown_type":raw.replace(b'"not interpreted"',b"Vector3(1, 2, 3)"),
        "forged_section_in_opaque":raw.replace(b'"not interpreted"',b'"[relationships]\nfarzona=0.8"').replace(b"farzona=0.23456789012345678\n",b""),
        "dangling_string":raw.replace(b'"not interpreted"',b'"not interpreted'),
        "overdepth":raw.replace(b'"not interpreted"',b"["*16+b"0"+b"]"*16),
        "out_of_range":raw.replace(b"nilufar=1.0",b"nilufar=1.00000000000000000000000001"),
        "bad_sign":raw.replace(b"manizha=0.0",b"manizha=+0.0"),
        "underflow":raw.replace(b"manizha=0.0",b"manizha=1e-999"),
        "nonfinite":raw.replace(b"manizha=0.0",b"manizha=nan"),
        "integer":raw.replace(b"manizha=0.0",b"manizha=0"),
        "boolean":raw.replace(b"manizha=0.0",b"manizha=true"),
        "future_key_trailing_tokens":raw.replace(b"false, \"value\"",b"false, leftover \"value\""),
        "huge":raw+b" "*MAX_CONFIG+b"\n",
    }
    for key,bad in invalid_configs.items():refuse("cfg_"+key,lambda bad=bad:parse_legacy(bad))
    refuse("opaque_standalone_overlong_metadata",lambda:canonical_record("future_notes",long_key+"x",
        base64.b64encode((f'"{long_key}x"=0.1\n').encode("ascii")).decode()))
    refuse("opaque_standalone_overlong_assignment",lambda:canonical_record("future_notes",long_key,
        base64.b64encode((f'"{long_key}x"=0.1\n').encode("ascii")).decode()))
    refuse("opaque_standalone_control_metadata",lambda:canonical_record("future_notes","bad\tname",
        base64.b64encode(b'"bad\\tname"=0.1\n').decode()))
    refuse("opaque_standalone_control_assignment",lambda:canonical_record("future_notes","ok",
        base64.b64encode(b'"bad\\tname"=0.1\n').decode()))
    roles=("offline","hosting","connecting","connected","error","")
    intents=("new","host","join","continue","")
    ops=("legacy_migration","scoped_continue","scoped_followup")
    # Deliberately supply a structurally current receipt even for New/LAN;
    # independent role/intent guards must prevent all reads.
    blocked=0
    for role,intent,operation in itertools.product(roles,intents,ops):
        if (role,intent)==("offline","continue"):continue
        nreq=replace(auth,role=role,intent=intent,operation=operation)
        nrec=replace(receipt,request=nreq)
        reader=MemoryReader({STOCK:checkpoint,LEGACY:raw},nrec)
        if operation=="legacy_migration":
            call=lambda:prepare_legacy_migration(nreq,nrec,reader)
        elif operation=="scoped_continue":
            call=lambda:continue_scoped(nreq,nrec,reader)
        else:
            call=lambda:prepare_same_slot_followup(nreq,nrec,continuation,captured,reader)
        try: call()
        except Refusal as exc: need(str(exc)=="no_storage_for_this_mode" and not reader.calls,"mode_read_any_storage")
        else:raise Refusal("mode_unexpectedly_accepted")
        blocked+=1
    for key,val in {"native_checkpoint_validated":False,"private_root_validated":False,"exclusive_lease_validated":False,
                    "canonical_slot_validated":False,"source_commit":"0"*40,"checkpoint_name":"../"+STOCK,
                    "legacy_kind":"mtime-only","legacy_sha256":"bad","checkpoint_sha256":"1","root_id":"spoof/","lease_id":"",
                    "supplement_sha256":"b"*64}.items():
        rec=replace(receipt,**{key:val});reader=MemoryReader({STOCK:checkpoint,LEGACY:raw},rec)
        refuse("receipt_"+key,lambda:prepare_legacy_migration(auth,rec,reader),reader,0)
    for key,value in {"ticket":"e"*32,"epoch":10,"profile_scope":"e"*32,"slot":"01","operation":"scoped_continue"}.items():
        req=replace(auth,**{key:value});reader=MemoryReader({},receipt)
        refuse("mismatch_"+key,lambda:prepare_legacy_migration(req,receipt,reader),reader,0)
    one_req=replace(auth,epoch=1)
    alias=replace(receipt,request=replace(auth,epoch=True))
    only_alias=MemoryReader({},alias)
    refuse("receipt_boolean_epoch_not_int",lambda:prepare_legacy_migration(one_req,alias,only_alias),only_alias,0)
    refuse("request_boolean_epoch_not_int",lambda:prepare_legacy_migration(alias.request,alias,only_alias),only_alias,0)
    bad_backup=replace(receipt,checkpoint_name=STOCK+".bak")
    reader=MemoryReader({STOCK+".bak":checkpoint},bad_backup)
    refuse("legacy_not_migrated_from_backup",lambda:prepare_legacy_migration(auth,bad_backup,reader),reader,0)
    bad_slot=replace(auth,slot="01");bad_number=replace(receipt,request=bad_slot,checkpoint_name=SLOTS["01"])
    reader=MemoryReader({SLOTS["01"]:checkpoint,LEGACY:raw},bad_number)
    refuse("legacy_not_migrated_across_slot",lambda:prepare_legacy_migration(bad_slot,bad_number,reader),reader,0)

    malformed_world={"truncated":checkpoint[:-1],"unknown_magic":b"OROMWORLD3"+checkpoint[len(MAGIC):],
                     "torn_length":checkpoint[:len(MAGIC)]+b"\x01\x00\x00\x00"+checkpoint[len(MAGIC)+4:],
                     "torn_hash":checkpoint[:-1]+b"x","no_payload":checkpoint[:len(MAGIC)+36],
                     "too_big":checkpoint+b" "*MAX_WORLD_FILE}
    for key,value in malformed_world.items():
        rec=replace(receipt,checkpoint_sha256=sha(value))
        reader=MemoryReader({STOCK:value,LEGACY:raw},rec)
        refuse("world_"+key,lambda:prepare_legacy_migration(auth,rec,reader),reader,1)
    for field,val in {"root_id":"e"*32,"lease_id":"e"*32,"basename":"alias","link_count":2,
                      "canonical_regular_stable":False,"content":b"other"}.items():
        current=replace(mem.witness(LEGACY),**{field:val})
        refuse("read_"+field,lambda:prepare_legacy_migration(auth,receipt,Observations(receipt,{STOCK:mem.witness(STOCK),LEGACY:current},mem.confirms_current_authority)))
    for epoch_cut in (0,1,2):
        reader=MemoryReader({STOCK:checkpoint,LEGACY:raw},receipt,revoke_at=epoch_cut)
        refuse("reader_live_authority_lost_at_"+str(epoch_cut),lambda:prepare_legacy_migration(auth,receipt,reader),reader,epoch_cut)
    refuse("reader_omitted_live_scope",lambda:prepare_legacy_migration(auth,receipt,lambda name,cap:mem.witness(name)))
    refuse("atomic_destination_exists",lambda:confirm_plan_before_atomic_publish(auth,receipt,plan,
        checkpoint_now=mem.witness(STOCK),legacy_now=mem.witness(LEGACY),destination_absent_stable=False,live_authority=mem.confirms_current_authority))
    refuse("atomic_replaced_source",lambda:confirm_plan_before_atomic_publish(auth,receipt,plan,
        checkpoint_now=mem.witness(STOCK),legacy_now=replace(mem.witness(LEGACY),content=raw+b"\n"),destination_absent_stable=True,live_authority=mem.confirms_current_authority))
    refuse("atomic_replaced_checkpoint",lambda:confirm_plan_before_atomic_publish(auth,receipt,plan,
        checkpoint_now=replace(mem.witness(STOCK),content=next_bytes),legacy_now=mem.witness(LEGACY),destination_absent_stable=True,live_authority=mem.confirms_current_authority))
    refuse("atomic_live_authority_lost",lambda:confirm_plan_before_atomic_publish(auth,receipt,plan,
        checkpoint_now=mem.witness(STOCK),legacy_now=mem.witness(LEGACY),destination_absent_stable=True,live_authority=lambda *_:False))
    refuse("atomic_changed_plan",lambda:confirm_plan_before_atomic_publish(auth,receipt,replace(plan,content=b"invalid"),
        checkpoint_now=mem.witness(STOCK),legacy_now=mem.witness(LEGACY),destination_absent_stable=True,live_authority=mem.confirms_current_authority))
    refuse("atomic_changed_destination",lambda:confirm_plan_before_atomic_publish(auth,receipt,replace(plan,target_name=STOCK),
        checkpoint_now=mem.witness(STOCK),legacy_now=mem.witness(LEGACY),destination_absent_stable=True,live_authority=mem.confirms_current_authority))
    refuse("followup_changed_actor",lambda:prepare_same_slot_followup(req_follow,follow,continuation,{**captured,"unknown":0.},follow_mem))
    refuse("followup_casted_float",lambda:prepare_same_slot_followup(req_follow,follow,continuation,{**captured,"farzona":0},follow_mem))
    refuse("followup_nonfinite",lambda:prepare_same_slot_followup(req_follow,follow,continuation,{**captured,"farzona":math.nan},follow_mem))
    refuse("followup_wrong_lease",lambda:prepare_same_slot_followup(req_follow,follow,replace(continuation,lease_id="a"*32),captured,follow_mem))
    for field,value in {"epoch":auth.epoch+1,"profile_scope":"e"*32,"ticket":"e"*32}.items():
        old_replay=replace(continuation,**{field:value})
        refuse("followup_wrong_"+field,lambda:prepare_same_slot_followup(req_follow,follow,old_replay,captured,follow_mem))
    refuse("followup_reused_checkpoint",lambda:prepare_same_slot_followup(req_follow,replace(follow,checkpoint_sha256=old_hash),continuation,captured,follow_mem))
    refuse("followup_occupied_destination",lambda:confirm_followup_before_atomic_publish(req_follow,follow,successor,continuation,captured,
        checkpoint_now=follow_mem.witness(STOCK),supplement_now=follow_mem.witness(plan.target_name),destination_absent_stable=False,live_authority=follow_mem.confirms_current_authority))

    patched={"wrong_slot":dumps_exact({**content,"slot":"03"}),"wrong_stamp":dumps_exact({**content,"checkpoint_sha256":"1"*64}),
             "wrong_format":dumps_exact({**content,"format":"orom-living-relationships-v2"}),
             "new_key":dumps_exact({**content,"unknown_top":3}),"trim_bytes":plan.content[:-4],
             "mutable_retention":dumps_exact({**content,"legacy":{**content["legacy"],"retain_original":False}}),
             "extra_resident":dumps_exact({**content,"residents":content["residents"]+[content["residents"][0]]}),
             "wrong_resident_order":dumps_exact({**content,"residents":list(reversed(content["residents"]))}),
             "wrong_bits":dumps_exact({**content,"residents":[{**content["residents"][0],"binary64_be":"00"*8},*content["residents"][1:]]}),
             "duplicate_json_key":plan.content.replace(b'{',b'{"slot":"default",',1),
             "noncanonical_whitespace":b" "+plan.content,
             "unknown_attempted_actor":dumps_exact({**content,"opaque":[{**content["opaque"][1],"key":"FARZONA"}]}),
             "unknown_assignment_changed":dumps_exact({**content,"opaque":[{**content["opaque"][1],"key":"alt"}]}),
             "unknown_assignment_with_second":dumps_exact({**content,"opaque":[{**content["opaque"][1],
                  "record_base64":base64.b64encode(b"future_actor={}\nsecond=0.0\n").decode()}]}),
    }
    for case,data in patched.items():
        bad=replace(admitted,supplement_sha256=sha(data))
        reader=MemoryReader({STOCK:checkpoint,plan.target_name:data},bad)
        refuse("artifact_"+case,lambda:continue_scoped(req_next,bad,reader),reader,2)
    return {
        "status":"PASS_ISOLATED_READ_ONLY_RELATIONSHIP_PLAN_NATIVE_HOLD",
        "source":source_proof, "test_mode":"synthetic ConfigFile and checkpoint envelope, trusted-receipt shims; no native reader or writer",
        "positive_checks":["legacy decimal+binary64 and both signed zeros","verbatim UTF-8 and CRLF opaque entries","128 exact sections preserve all legacy state","1024-char opaque key revalidates verbatim",
                           "create-only precommit reconciliation","exact admitted default primary/backup replay",
                           "isolated candidate numbered read without any legacy access","later same-slot persistence carries opaque bytes"],
        "mode_refusals_before_read":blocked, "negative_count":len(negatives), "negative_controls":negatives,
        "synthetic":{"legacy_fixture_sha256":source_hash,"opaque_assignments":len(parsed.opaque),
                     "original_checkpoint_envelope_sha256":old_hash,"create_only_artifact_sha256":sha(plan.content),
                     "subsequent_create_only_artifact_sha256":sha(successor.content),"known_relationship_count":len(rows)},
        "native_mount":False, "file_writes_by_module":False, "publishable_live_artifact":False
    }


if __name__=="__main__":
    arg=argparse.ArgumentParser()
    arg.add_argument("--stock",type=Path,required=True)
    try:
        print(json.dumps(run_tests(arg.parse_args().stock),indent=2,sort_keys=True,ensure_ascii=False))
    except (OSError,Refusal) as e:
        sys.exit("REFUSED: "+str(e))
