#!/usr/bin/env python3
"""Independent legacy relation source peer. Uses only self-created memory fixtures."""
import argparse
import base64
import copy
import hashlib
import importlib
import itertools
import json
import os
import re
import struct
import subprocess
import sys
from dataclasses import replace
from pathlib import Path

HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PARENT="1b0cf1f72ecc85d584c7ae139f794431363768fb"
ENGINE="35e80b3a8822a9df9be390814b62f44c0a9c69e8"
SOURCE={
 "game/living_world.gd":"f1c8d8c3286ec67547f752052eb885f13cd38689",
 "game/world_save.gd":"18066e9479863defd7d6a8700a25ba9ec8f45153",
 "game/village_residents.gd":"ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6",
 "game/dialogue.gd":"da6eda51185401c3a3f58f456108900048f5a51c",
 "game/npc.gd":"53698e8d3f7d32e7327e7a5d6c4c493073e70c31",
}
STOCK="OROM-world-v2.save"
LEGACY="orom-life.cfg"
IDS=("farzona","daler","manizha","kamol","nilufar","firuz")
VALUES={
 "farzona":"-0.000e+4",
 "daler":"4.9406564584124654e-324",
 "manizha":"0.000e-4",
 "kamol":"9.999999999999998e-1",
 "nilufar":"-1.0",
 "firuz":"-1.2345678901234567E-9",
}
PRESERVED={
 ("dialogue","unknown_note"):'  unknown_note = {"language": "тоҷикӣ", "values": [null, true, 7]} ; pending note\r\n'.encode(),
 ("relationships","new_household"):b'new_household={"v":false,"reserve":[1,-3,0.42]}\r\n',
 ("future","Калид"):'"Калид" = "Тағйир надиҳед"\r\n'.encode(),
}
SOURCE_CONSTANTS=(("head",HEAD),("tree",TREE))


def need(ok,note):
    if not ok:
        raise ValueError(note)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def git_oid(kind,data):
    return hashlib.sha1((kind+" "+str(len(data))).encode()+b"\0"+data).hexdigest()


def git(repo,*args):
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_CONFIG_GLOBAL":os.devnull,"GIT_CONFIG_NOSYSTEM":"1",
         "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_ALLOW_PROTOCOL":""}
    return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(repo),
                                    "-c","protocol.allow=never",*args],env=env,timeout=12)


def source(repo,package):
    c=git(repo,"cat-file","commit",HEAD)
    need(git_oid("commit",c)==HEAD and c.startswith(("tree "+TREE+"\nparent "+PARENT+"\n").encode()),
         "exact Git anchors")
    rows={}
    for path, pin in SOURCE.items():
        raw=git(repo,"cat-file","blob",HEAD+":"+path)
        need(git_oid("blob",raw)==pin,"stock file differs")
        rows[path]=raw.decode()
    life, world, npc=(rows["game/"+f+".gd"] for f in ("living_world","world_save","npc"))
    actual=json.loads(re.search(r"(?m)^const PEOPLE := (\[.*\])$",life)[1])
    need(tuple(actual)==IDS and 'npc.actor_id = PEOPLE[index]' in life and
         'config.save("user://orom-life.cfg")' in life and
         'config.set_value("relationships", npc.actor_id, npc.relationship)' in life and
         'clampf(float(config.get_value("relationships", npc.actor_id, 0.0)), -1.0, 1.0)' in life and
         'var relationship := 0.0' in npc,
         "exact stock six legacy relations and float/range not found")
    need('"guests":game.life.dialogue.snapshot()' in world and
         '"households":game.village._memory_snapshot()' in world and
         'game.life.dialogue.restore(value.guests)' in world and
         not re.search(r"(?i)relationship[Ss]?",world),
         "checkpoint projection does not leave exactly the legacy relationship gap")
    bridge=(package/"game/legacy_relationships_bridge.gd").read_text()
    apply=bridge.split("func apply_committed_continue(",1)[1].split("func capture_same_slot_continue(",1)[0]
    capture=bridge.split("func capture_same_slot_continue(",1)[1]
    need(not any(name in bridge for name in ("FileAccess.","DirAccess.","ConfigFile.","OS.execute","@rpc")),
         "unexpected file input/output, shell or network interface in bridge")
    pos=apply.index('targets[actor].set("relationship"')
    need(apply.index("HashingContext.new()")<apply.index('hash.finish().hex_encode()')<
         apply.index('JSON.parse_string(')<apply.index('_binary64_be(relation) != bits')<pos and
         apply.count('.set("relationship"')==1,'native adapter does not stage and guard all values before effects')
    need('!= _applied_scope' in capture and '_applied_game.get_ref() != game' in capture and
         '_applied_targets' in capture and 'captured' in capture and
         '_applied_game = weakref(game)' in apply and '_input_locked(game)' in apply and
         'not scope.get("authority_matched") is bool' in bridge and
         'not scope.get("artifact_epoch") is int' in bridge and
         '_is_lower_hex(active, 32, 64)' in bridge and "exclusive_lease" in bridge,
         "capture does not prove exact prior application scope and actor instances")
    ln=package/"handoff/source-lock.json"
    data=json.loads(ln.read_bytes())
    need(all(data.get(k)==v for k,v in SOURCE_CONSTANTS) and data["stock"]==SOURCE,"candidate source lock differs")
    return {"head":HEAD,"first_parent":PARENT,"tree":TREE,"read_stock_blob_ids":SOURCE,
            "relationships_absent_from_stock_world_checkpoint":True,
            "stock_dialogue_and_households_remain_separate":True,
            "native_bridge_declares_no_storage_api":True,"native_bridge_snapshot_order_verified_statically":True}


def blob(payload):
    return b"OROMWORLD2"+struct.pack("<I",len(payload))+hashlib.sha256(payload).digest()+payload


def create_fixture():
    r=("[dialogue]\r\n"
       'memory={"daler": {"encounters": 1, "recent": ["peace"]}}\r\n').encode()
    r+=PRESERVED["dialogue","unknown_note"]+b"\r\n[relationships]\r\n"
    for k in reversed(IDS):
        r+=("  "+k+" = "+VALUES[k]+" ; src\r\n").encode()
    r+=PRESERVED["relationships","new_household"]+b"\r\n[future]\r\n"+PRESERVED["future","Калид"]
    return r


def isolated_checks(package):
    sys.path.insert(0,str(package.resolve()))
    config=importlib.import_module("legacy_config")
    api=importlib.import_module("legacy_relationships")
    req0=api.Request(intent="continue",role="offline",slot="default",ticket="a2"*16,epoch=3,
                     profile_scope="be"*16,operation="legacy_migration")
    oldworld=blob(b"independent-read-only-fixture;not-native-variant-v2")
    legacy=create_fixture()
    hashes={"old":sha(oldworld),"legacy":sha(legacy)}
    trusted=api.Receipt(request=req0,root_id="c3"*16,lease_id="d4"*16,source_commit=HEAD,
                        native_checkpoint_validated=True,private_root_validated=True,
                        exclusive_lease_validated=True,canonical_slot_validated=True,
                        checkpoint_name=STOCK,checkpoint_sha256=hashes["old"],
                        legacy_kind="independently_reviewed_default_primary_pair",
                        legacy_sha256=hashes["legacy"])
    negatives, positives = {},{}

    class Memory:
        def __init__(self, receipt, data, expire=None, override=None):
            self.receipt=receipt
            self.data=copy.deepcopy(data)
            self.calls=[]
            self.probes=[]
            self.expire=expire
            self.override=override or {}
        def confirms_current_authority(self, request, root_id, lease_id):
            self.probes.append((request.operation,root_id,lease_id))
            return (request==self.receipt.request and root_id==self.receipt.root_id and lease_id==self.receipt.lease_id
                    and (self.expire is None or len(self.calls)<self.expire))
        def observe(self,name):
            return api.Read(basename=name,root_id=self.receipt.root_id,lease_id=self.receipt.lease_id,
                            canonical_regular_stable=True,link_count=1,content=self.data[name])
        def __call__(self,name,cap):
            self.calls.append((name,cap))
            if name in self.override:
                return self.override[name]
            if name not in self.data:
                raise FileNotFoundError
            return self.observe(name)

    def refusal(name, cb, reader=None, count=None):
        try:
            cb()
        except config.Refusal as err:
            negatives[name]=str(err)
        else:
            raise ValueError("unsafe success in independently constructed control: "+name)
        if reader is not None:
            need(len(reader.calls)==count,"unexpected reader path count for "+name)

    mem=Memory(trusted,{STOCK:oldworld,LEGACY:legacy})
    plan=api.prepare_legacy_migration(req0,trusted,mem)
    need([x[0] for x in mem.calls]==[STOCK,LEGACY] and mem.data=={STOCK:oldworld,LEGACY:legacy}
         and plan.target_name==STOCK+".relationships-v1-"+hashes["old"]+".json"
         and plan.target_must_be_absent is plan.preserve_checkpoint_and_source is True,
         "creation plan did more than exact read-only primary selection")
    data=json.loads(plan.content)
    exp=[(k,VALUES[k],struct.pack(">d",float(VALUES[k])).hex()) for k in IDS]
    need([(r["actor"],r["decimal"],r["binary64_be"]) for r in data["residents"]]==exp and
         exp[0][2]=="8000000000000000" and exp[1][2]=="0000000000000001" and exp[2][2]=="0000000000000000" and
         exp[4][2]=="bff0000000000000","independent legacy lexeme, signs or bits changed")
    got={(r["section"],r["key"]):base64.b64decode(r["record_base64"],validate=True) for r in data["opaque"]}
    need(got==PRESERVED and not any(b'"encounters"' in value for value in got.values()),
         "opaque byte assignment, comments or dialogue authority changed")
    need(data["legacy"]=={"name":LEGACY,"retain_original":True,"sha256":sha(legacy),"size":len(legacy)},
         "original preservation lineage lost")
    positives["legacy_exact_decimal_and_signed_zero_and_subnormal"]=exp
    positives["unknown_assignment_byte_sha256"]={k[0]+"/"+k[1]:sha(v) for k,v in got.items()}
    positives["unknown_byte_total"]=sum(map(len,got.values()))
    positives["create_only_rechecks_exact_double_observations"]=api.confirm_plan_before_atomic_publish(
        req0,trusted,plan,checkpoint_now=mem.observe(STOCK),legacy_now=mem.observe(LEGACY),destination_absent_stable=True,
        live_authority=mem.confirms_current_authority)
    need(positives["create_only_rechecks_exact_double_observations"]=="EXACT_CREATE_ONLY_PLAN_CALLER_ATOMIC_COMMIT_REQUIRED",
         "read-only confirmation claimed file commit")

    req1=replace(req0,operation="scoped_continue")
    admitted=replace(trusted,request=req1,legacy_kind="",legacy_sha256="",supplement_sha256=sha(plan.content))
    cm=Memory(admitted,{STOCK:oldworld,plan.target_name:plan.content})
    cont=api.continue_scoped(req1,admitted,cm)
    need(cont.resident_bits==tuple(exp) and [x[0] for x in cm.calls]==[STOCK,plan.target_name],
         "selected Continue looked at another file")
    positives["explicit_primary_reads_only_selected_checkpoint_and_digest_bound_supplement"]=[v[0] for v in cm.calls]

    bname=STOCK+".bak"
    b_receipt=replace(admitted,checkpoint_name=bname)
    bm=Memory(b_receipt,{bname:oldworld,plan.target_name:plan.content})
    bk=api.continue_scoped(req1,b_receipt,bm)
    need(bk.resident_bits==tuple(exp) and [v[0] for v in bm.calls]==[bname,plan.target_name],
         "earlier authorized backup without exact name");
    positives["explicit_same_byte_backup_not_a_fallback"]=[v[0] for v in bm.calls]
    mm=Memory(admitted,{bname:oldworld,plan.target_name:plan.content})
    refusal("absent_explicit_primary_no_backup_fallback",lambda:api.continue_scoped(req1,admitted,mm),mm,1)
    need(mm.calls[0][0]==STOCK,"unexpected fallback path")
    bad=Memory(b_receipt,{STOCK:oldworld,plan.target_name:plan.content})
    refusal("absent_explicit_backup_no_primary_fallback",lambda:api.continue_scoped(req1,b_receipt,bad),bad,1)
    need(bad.calls[0][0]==bname,"unexpected fallback path")

    req_08=replace(req1,slot="08")
    nfile="OROM-world-v2-slot-08.save"
    n_sup=nfile+".relationships-v1-"+sha(oldworld)+".json"
    n_bytes=api.dumps_exact({**data,"slot":"08","legacy":None,"opaque":[]})
    r_08=replace(admitted,request=req_08,checkpoint_name=nfile,supplement_sha256=sha(n_bytes))
    nr=Memory(r_08,{nfile:oldworld,n_sup:n_bytes,STOCK:oldworld,LEGACY:legacy})
    other=api.continue_scoped(req_08,r_08,nr)
    need(other.slot=="08" and other.resident_bits==tuple(exp) and [t[0] for t in nr.calls]==[nfile,n_sup],
         "numbered Continue attempted default scan or old legacy")
    positives["explicit_slot08_never_checks_default_or_legacy"]=[v[0] for v in nr.calls]
    nr_missing=Memory(r_08,{STOCK:oldworld,LEGACY:legacy,n_sup:n_bytes})
    refusal("missing_numbered_never_reads_default",lambda:api.continue_scoped(req_08,r_08,nr_missing),nr_missing,1)
    need(nr_missing.calls[0][0]==nfile,"forbidden default fallback")
    for slot, basename in (("01","OROM-world-v2-slot-01.save"),("default",bname)):
        m_req=replace(req0,slot=slot);m_rec=replace(trusted,request=m_req,checkpoint_name=basename)
        tested=Memory(m_rec,{basename:oldworld,LEGACY:legacy})
        refusal("unbound_legacy_pair_for_"+slot+"_"+basename,lambda:api.prepare_legacy_migration(m_req,m_rec,tested),tested,0)
    no_artifact=replace(admitted,supplement_sha256="")
    mm=Memory(no_artifact,{STOCK:oldworld,LEGACY:legacy})
    refusal("no_implicit_legacy_on_continue_with_no_admitted_supplement",lambda:api.continue_scoped(req1,no_artifact,mm),mm,0)

    upcoming=blob(b"second-exact-content-addressed-scope/synthetic")
    req2=replace(req0,operation="scoped_followup")
    follow=replace(admitted,request=req2,checkpoint_sha256=sha(upcoming))
    capt={k:float(v) for k,v in VALUES.items()}
    capt["nilufar"]=0.8125
    fm=Memory(follow,{STOCK:upcoming,plan.target_name:plan.content,LEGACY:legacy})
    next_plan=api.prepare_same_slot_followup(req2,follow,cont,capt,fm)
    next_content=json.loads(next_plan.content)
    need([v[0] for v in fm.calls]==[STOCK,plan.target_name] and
         next_content["opaque"]==data["opaque"] and next_content["legacy"]==data["legacy"]
         and next_plan.target_name!=plan.target_name and fm.data[LEGACY]==legacy,
         "same-scope follow-up did not preserve unknown exact bytes")
    row=next_content["residents"][4]
    need((row["actor"],row["decimal"],row["binary64_be"])==("nilufar","0.8125","3fea000000000000"),
         "future relationship bytes differ")
    positives["same_scope_successor_keeps_opaque_and_original_unchanged"]=True
    refusal("followup_occupied_destination_no_overwrite",lambda:api.confirm_followup_before_atomic_publish(
        req2,follow,next_plan,cont,capt,checkpoint_now=fm.observe(STOCK),
        supplement_now=fm.observe(plan.target_name),destination_absent_stable=False,live_authority=fm.confirms_current_authority))
    refusal("occupied_destination_no_overwrite",lambda:api.confirm_plan_before_atomic_publish(
        req0,trusted,plan,checkpoint_now=mem.observe(STOCK),legacy_now=mem.observe(LEGACY),destination_absent_stable=False,live_authority=mem.confirms_current_authority))
    refusal("mutated_checkpoint_never_replaces_source",lambda:api.confirm_plan_before_atomic_publish(
        req0,trusted,plan,checkpoint_now=replace(mem.observe(STOCK),content=upcoming),
        legacy_now=mem.observe(LEGACY),destination_absent_stable=True,live_authority=mem.confirms_current_authority))

    for not_live in (False,1):
        refusal("precommit_nonliteral_or_revoked_live_authority_"+repr(not_live),
                lambda:api.confirm_plan_before_atomic_publish(req0,trusted,plan,
                    checkpoint_now=mem.observe(STOCK),legacy_now=mem.observe(LEGACY),
                    destination_absent_stable=True,live_authority=lambda *unused:not_live))
    for f,v in (("profile_scope","f1"*16),("ticket","f2"*16),("epoch",4)):
        wrong_previous=replace(cont,**{f:v})
        m=Memory(follow,{STOCK:upcoming,plan.target_name:plan.content,LEGACY:legacy})
        refusal("prior_context_cannot_cross_"+f,
                lambda:api.prepare_same_slot_followup(req2,follow,wrong_previous,capt,m),m,0)
    epoch_one=replace(req0,epoch=1)
    malformed_receipt=replace(trusted,request=replace(epoch_one,epoch=True))
    m=Memory(malformed_receipt,{STOCK:oldworld,LEGACY:legacy})
    refusal("native_receipt_boolean_epoch_not_literal_integer",
            lambda:api.prepare_legacy_migration(epoch_one,malformed_receipt,m),m,0)

    for field,value in (("checkpoint_name","../"+STOCK),("private_root_validated",1),
                        ("exclusive_lease_validated",False),("source_commit","e7"*20),("checkpoint_sha256","3c"*12)):
        rr=replace(trusted,**{field:value});m=Memory(rr,{STOCK:oldworld,LEGACY:legacy})
        refusal("invalid_outer_receipt_"+field,lambda:api.prepare_legacy_migration(req0,rr,m),m,0)
    mismatch=replace(req0,ticket="b2"*16)
    test=Memory(trusted,{STOCK:oldworld,LEGACY:legacy})
    refusal("different_active_request_ticket",lambda:api.prepare_legacy_migration(mismatch,trusted,test),test,0)
    for expiry in (0,1,2):
        m=Memory(trusted,{STOCK:oldworld,LEGACY:legacy},expire=expiry)
        refusal("permission_revoked_at_read_"+str(expiry),lambda:api.prepare_legacy_migration(req0,trusted,m),m,expiry)
    for f,v in (("canonical_regular_stable",1),("link_count",True),("link_count",2),("basename",bname),
                ("root_id","ea"*16),("lease_id","ea"*16),("content",upcoming)):
        m=Memory(trusted,{STOCK:oldworld,LEGACY:legacy},override={STOCK:replace(mem.observe(STOCK),**{f:v})})
        refusal("checkpoint_stale_observation_"+f+"_"+str(len(v) if type(v) is bytes else v),
                lambda:api.prepare_legacy_migration(req0,trusted,m),m,1)

    mode_trials=0
    all_intents=("continue","new","host","join","resume_different")
    all_roles=("offline","lobby_client","lobby_host","hosting","connecting","connected","error","")
    for (intent,role),op in itertools.product(itertools.product(all_intents,all_roles),
                                             ("legacy_migration","scoped_continue","scoped_followup")):
        if (intent,role)==("continue","offline"):
            continue
        req=replace(req0,intent=intent,role=role,operation=op)
        rr=replace(trusted,request=req);m=Memory(rr,{STOCK:oldworld,LEGACY:legacy})
        call={"legacy_migration":lambda:api.prepare_legacy_migration(req,rr,m),
              "scoped_continue":lambda:api.continue_scoped(req,rr,m),
              "scoped_followup":lambda:api.prepare_same_slot_followup(req,rr,cont,capt,m)}[op]
        try:call()
        except config.Refusal as err:
            need("mode" in str(err) and not m.calls and not m.probes,"mode touched the live reader")
        else:raise ValueError("non-Continue/non-offline request passed")
        mode_trials+=1

    # Threshold controls use only finite harmless in-memory fixture records.
    # Our fixture already has three known sections; exact boundary preserves
    # their content, while a one-header-over file and aliases fail closed.
    extras=b"".join(("[unused_%03d]\r\n" % i).encode() for i in range(125))
    exact=config.parse_legacy(legacy+extras)
    need(exact.rows==tuple(exp) and
         {(section,key):base64.b64decode(raw,validate=True) for section,key,raw in exact.opaque}==PRESERVED,
         "an empty-section boundary changed approved legacy content")
    positives["exact_128_section_boundary_preserves_rows_and_opaque_records"]=True
    refusal("bounded_empty_sections_129",lambda:config.parse_legacy(legacy+extras+b"[unused_extra]\r\n"))
    refusal("folded_future_section_alias",lambda:config.parse_legacy(legacy+b"[Other]\r\n[other]\r\n"))
    boundary_key="k"*1024
    boundary_record=('"' + boundary_key + '" = 0.0\r\n').encode()
    need(config.canonical_record("future",boundary_key,base64.b64encode(boundary_record).decode())==boundary_record,
         "exact opaque key boundary did not preserve its original assignment bytes")
    positives["exact_1024_character_opaque_key_record_roundtrip"]=True
    over_key=boundary_key+"k"
    over_record=('"' + over_key + '" = 0.0\r\n').encode()
    refusal("opaque_key_over_original_limit",lambda:config.canonical_record(
        "future",over_key,base64.b64encode(over_record).decode()))
    raw_ctrl=b'"safe'+bytes([92])+b'u0001key" = 0.0\r\n'
    ctrl_key="safe"+chr(1)+"key"
    refusal("opaque_key_control_not_allowed_by_original_document",lambda:config.canonical_record(
        "future",ctrl_key,base64.b64encode(raw_ctrl).decode()))

    cfg_variants={
        "ambiguous_assignment_name":legacy.replace(b"new_household",b"FarZoNa"),
        "bad_negative_underflow":legacy.replace(VALUES["daler"].encode(),b"-1e-990"),
        "out_of_range_rounds_to_one":legacy.replace(VALUES["kamol"].encode(),b"1.0000000000000000002"),
        "nonprimitive_config_constructor":legacy.replace(b"null, true, 7",b"Vector2(1,2)"),
        "unterminated_cfg":legacy[:-3],
        "duplicate_dialogue_field":legacy.replace(b'"encounters": 1',b'"encounters": 1, "encounters": 2'),
    }
    for name,value in cfg_variants.items():
        refusal(name,lambda:config.parse_legacy(value))
    forged={
        "different_bound_slot":api.dumps_exact({**data,"slot":"08"}),
        "scope_digest_turn_changed":api.dumps_exact({**data,"checkpoint_sha256":"ea"*32}),
        "duplicate_json_identity":plan.content.replace(b"{",b'{"slot":"default",',1),
        "untrusted_extra":api.dumps_exact({**data,"untested":True}),
        "invalid_float_rounded":api.dumps_exact({**data,"residents":[{**data["residents"][0],"binary64_be":"0000000000000000"},
                                                                  *data["residents"][1:]]}),
        "opaque_actor_alias":api.dumps_exact({**data,"opaque":[{**data["opaque"][1],
                                                              "section":"relationships","key":"FARZONA"}]}),
        "opaque_multiple_assignments":api.dumps_exact({**data,"opaque":[{**data["opaque"][1],"record_base64":
                                              base64.b64encode(b'new_household=false\nextra=true\n').decode()}]}),
    }
    for name,value in forged.items():
        r=replace(admitted,supplement_sha256=sha(value));m=Memory(r,{STOCK:oldworld,plan.target_name:value})
        refusal(name,lambda:api.continue_scoped(req1,r,m),m,2)
    return {"positives":positives,"negative_controls":negatives,
            "negative_controls_count":len(negatives),"non_offline_or_non_continue_mode_refusals_zero_reads":mode_trials,
            "synthetic_fixture_hash":hashes["legacy"],
            "old_real_save_objects_read":False,"private_live_roots_scanned":False,"actual_write_performed":False,
            "native_scope_cryptographically_authenticated_by_fixture":False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("candidate",type=Path);p.add_argument("public_git_db",type=Path)
    q=p.parse_args()
    anchors=source(q.public_git_db,q.candidate)
    proof=isolated_checks(q.candidate)
    hashes={str(f.relative_to(q.candidate)):sha(f.read_bytes()) for f in q.candidate.rglob("*") if f.is_file()}
    need(set(hashes)=={"README.md","game/legacy_relationships_bridge.gd","legacy_relationships.py",
                       "verify_legacy_relationships.py","legacy_config.py","fixtures/legacy-synthetic.cfg",
                       "handoff/source-lock.json","handoff/evidence.json","handoff/INTEGRATION.md"},
         "review only the exact nine-file author candidate")
    print(json.dumps({"schema":"orom.lr102.independent-legacy-relationships/1","verdict":"ACCEPT_ISOLATED_FIXTURE_ONLY",
                      "source":anchors,"candidate_files_sha256":hashes,"fixture":proof,
                      "actual_world_save_restore_verified":False,"godot_executed":False,
                      "engine_source_reference_only":[f"https://github.com/godotengine/godot/blob/{ENGINE}/core/io/config_file.cpp",
                                                      f"https://github.com/godotengine/godot/blob/{ENGINE}/core/variant/variant_parser.cpp"],
                      "configured_native_owner_receipt_or_lease_available":False},ensure_ascii=True,indent=2,sort_keys=True))


if __name__=="__main__":
    main()
