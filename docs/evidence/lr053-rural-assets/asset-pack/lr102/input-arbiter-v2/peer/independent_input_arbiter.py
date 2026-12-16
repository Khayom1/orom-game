#!/usr/bin/env python3
"""Independent offline Main/ProductWorld input-arbiter peer, no Godot or save I/O."""
import argparse
import hashlib
import itertools
import json
import os
import re
import subprocess
from pathlib import Path

HEAD="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PARENT="1b0cf1f72ecc85d584c7ae139f794431363768fb"
MAIN="game/main.gd"
PRODUCT="game/product_world.gd"
GATE="game/lr102_startup_input_gate.gd"
FILES={"README.md","build_exact_patch.py","preimages.json",GATE,"handoff/startup-input-held.patch",
       "handoff/source-receipt.json","qa/test_input_arbiter.py","qa/lr102_input_gate_native_test.gd",
       "qa/prepare_native_replay.py"}
DEFAULT="user://OROM-world-v2.save"
CANON=tuple(f"user://OROM-world-v2-slot-{n:02d}.save" for n in range(1,9))


def require(ok,message):
    if not ok:
        raise ValueError(message)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def oid(kind,b):
    return hashlib.sha1((kind+" "+str(len(b))).encode()+b"\0"+b).hexdigest()


def git(repo,*args):
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_ALLOW_PROTOCOL":""}
    return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(repo),
                                    "-c","protocol.allow=never",*args],env=env,timeout=12)


def original(repo,lock):
    obj=git(repo,"cat-file","commit",HEAD)
    require(oid("commit",obj)==HEAD and obj.startswith(("tree "+TREE+"\nparent "+PARENT+"\n").encode()),
            "wrong comparator preimage")
    require(lock["commit"]==HEAD and lock["tree"]==TREE and lock["mutate_only"]==[MAIN,PRODUCT]
            and lock["add_component_only"]==GATE and len(lock["sources"])==9,"preimage lock changed scope")
    raw={}
    for n,(length,bid,digest) in lock["sources"].items():
        b=git(repo,"cat-file","blob",HEAD+":"+n)
        require(len(b)==length and oid("blob",b)==bid and sha(b)==digest,n+" old blob no longer exact")
        raw[n]=b.decode()
    require(not git(repo,"ls-tree",HEAD,"--",GATE),"unsupported already-present gate")
    return raw


def unified(text, orig):
    # Independently apply the actual reviewed unified artifact in memory.
    # Reject extra files, bad context, bad offsets or nonterminal rows.
    lines=text.splitlines(keepends=True)
    out={}
    at=0
    while at<len(lines):
        require(lines[at].startswith("--- a/") and at+1<len(lines),"patch lacks exact old header")
        path=lines[at][6:].rstrip("\n")
        require(path in (MAIN,PRODUCT) and path not in out and lines[at+1]=="+++ b/"+path+"\n",
                "patch introduces unexpected, duplicate, or renamed target")
        at+=2
        old=orig[path].splitlines(keepends=True);result=[];old_pos=0
        while at<len(lines) and lines[at].startswith("@@"):
            m=re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\n]*\n",lines[at])
            require(m is not None,"malformed unified range")
            i,j,k,l=(int(v) if v is not None else 1 for v in m.groups())
            li=(i if j==0 else i-1); ri=(k if l==0 else k-1)
            require(old_pos<=li<=len(old),"overlapping or impossible source edit")
            result.extend(old[old_pos:li]);old_pos=li
            require(len(result)==ri,"new hunk start inconsistent with exact old positional context")
            at+=1;seen_old=0;seen_new=0
            while at<len(lines) and lines[at][0] in " +-" and not lines[at].startswith(("+++ ","--- ")):
                row=lines[at];sig,body=row[0],row[1:]
                if sig in " -":
                    require(old_pos<len(old) and old[old_pos]==body,"patch old context bytes differ")
                    old_pos+=1;seen_old+=1
                if sig in " +":
                    result.append(body);seen_new+=1
                at+=1
            require((seen_old,seen_new)==(j,l),"diff span differs")
        require(at==len(lines) or lines[at].startswith("--- a/"),"unstructured lines in patch")
        result.extend(old[old_pos:]);out[path]="".join(result)
    require(set(out)=={MAIN,PRODUCT} and all(out[p]!=orig[p] for p in out),"patch target count")
    return out


def method(raw,n):
    m=re.search(r"(?m)^(?:static )?func "+re.escape(n)+r"\(.*?(?=^(?:static )?func |\Z)",raw,re.S|re.M)
    require(m is not None,"missing expected method "+n)
    body=m[0].split("\n@rpc",1)[0]
    while body.endswith("\n"):
        body=body[:-1]
    return body


def clause(s, needles, label):
    require(all(n in s for n in needles),label)


def ordering(s,tokens,label):
    at=0
    for n in tokens:
        found=s.find(n,at)
        require(found>=0,label+": "+n)
        at=found+len(n)


def exact_unmanaged(old,new,n,drops):
    a=method(old,n);b=method(new,n)
    for x in drops:
        require(b.count(x)==1,"unexpected legacy normalization for "+n)
        b=b.replace(x,"",1)
    require(a==b,"changed unmanaged behavior: "+n)


def model():
    setup=[]
    for intent,path,digest,owner,ticket in itertools.product(
        ("new","continue","lan_host","lan_guest","bad"),
        ("",DEFAULT,*CANON,"user://OROM-world-v2-slot-09.save","user://tmp/../OROM-world-v2.save"),
        ("","b4"*32,"F4"*32,"ab"*31),(0,9),(-7,0,3)):
        solo=(intent=="continue" and path in (*CANON,DEFAULT)) or (intent=="new" and path in CANON)
        lobby=intent in ("lan_host","lan_guest") and not path and not digest
        setup.append(bool(owner and ticket>0 and ((solo and digest=="b4"*32) or lobby)))
    flags={}
    total=0
    for mode in ("legacy","held_new","held_continue","lan_host","lan_guest","revoked"):
        count=0
        for owner,receipt,slot,sent,role,cp,res,locked,ro,bound in itertools.product(
            ("ok","bad"),("ok","bad"),("ok","bad"),("ok","stale"),
            ("offline","connecting","connected","hosting","error"),
            ("armed","held","restored","admitted","blocked"),
            ("place_once","checkpoint_restored","checkpoint_owned"),(True,False),(True,False),(True,False)):
            permit=((mode,cp,res) in {("held_new","held","place_once"),
                                     ("held_continue","restored","checkpoint_restored")}
                    and (owner,receipt,slot,sent,role,locked,ro,bound)==
                    ("ok","ok","ok","ok","offline",True,True,True))
            total+=1;count+=permit
        flags[mode]=count
    require(flags=={"legacy":0,"held_new":1,"held_continue":1,"lan_host":0,"lan_guest":0,"revoked":0},
            "reference state machine accepted false mode")
    return {"setup_combinations":len(setup),"legal_setup_combinations":sum(setup),
            "gate_combinations":total,"accepted_handoff_shapes":flags,"executes_no_godot_or_candidate_code":True}


def analyze(stock, patches, gate):
    a,b=patches[MAIN],patches[PRODUCT]
    m=lambda n:method(a,n)
    p=lambda n:method(b,n)
    gg=lambda n:method(gate,n)
    clause(gg("arm"),("phase != LEGACY","phase = REFUSED","mode == \"continue\" and path == DEFAULT_PATH",
                      "not numbered(path)",'mode in ["lan_host", "lan_guest"]','phase = LOBBY_ONLY'),"armed gate types")
    clause(gg("may_open"),("phase != HELD","not exact_owner(supplied_ticket, owner)","path != slot",
                           "proof != receipt_sha256",'role != "offline"',"not binding","not locked","not read_only",
                           'intent == "new" and checkpoint == "held" and outcome == "place_once"',
                           'intent == "continue" and checkpoint == "restored" and outcome == "checkpoint_restored"'),
           "strict release checkpoint/witness")
    clause(gg("continued_binding"),("phase != ADMITTED",'role != "offline"',"not binding","not read_only",
                                    'intent == "new" and checkpoint == "held"',
                                    'intent == "continue" and checkpoint == "restored"'),
           "live read-only admission remains pinned")
    clause(gg("admit"),("not may_open(","phase = ADMITTED"),"release mutation before checks")
    clause(gg("invalidate"),("if phase != LEGACY","phase = REVOKED"),"admission cannot reopen")
    clause(m("prepare_startup_input"),("is_inside_tree()", "get_parent()!=null", "is_node_ready()", "initialized",
                                        "_startup_input.arm(intent", "_startup_detached_checkpoint_ok",
                                        "_startup_resident_guard = resident_guard"),"detached launch ordering")
    ready=m("_ready")
    ordering(ready,("if startup_input_is_managed()","_startup_input.phase != InputGate.HELD","return",
                    "visual_test", "_startup_resident_before_attach(life,","add_child(life)",
                    "_startup_resident_before_attach(village,","add_child(village)",
                    "_startup_attach_owned_checkpoint()", "else:",
                    "world_save=WorldSave.new()","initialized=true"),"no legacy or attached resident before gate")
    for child, f in (("player","_create_player"),("controls","_create_ui")):
        stage=m(f)
        ordering(stage,(child+".enabled = false","add_child("+child+")","_startup_hold_nodes()"),
                 child+" attached before initial brake")
    clause(m("_startup_hold_nodes"),("player.enabled = false","player.set_physics_process(false)","controls.enabled = false",
                                     "controls.set_process_input(false)","controls.set_process(false)","player.reset_motion()",
                                     "controls.reset_input()"),"held input/tick or queue was not fully closed")
    bnd=m("_startup_checkpoint_bound")
    clause(bnd,("world_save==_startup_checkpoint","world_save.get_parent()==self",
                "world_save.is_inside_tree()",'world_save.get("path")==_startup_input.slot'),"binding switched receiver")
    exact_checkpoint_script=("WorldSave" in bnd or "WorldSave" in m("_startup_detached_checkpoint_ok"))
    clause(m("_startup_read_only"),("world_save.holds_managed_solo_input()",'world_save.get("enabled")==false',
                                     'life.get("save_enabled")==false','village.get("save_enabled")==false'),
           "not guarding both independent sidecars and actual checkpoint writer")
    require(".admit_managed_solo(" not in m("admit_startup_input"),"input changes checkpoint writer authority")
    managed_offline="class ManagedOfflineStatus extends Node:" in b
    ordering(m("admit_startup_input"),("owner_capability != _startup_capability",
                                      "expected_checkpoint != _startup_checkpoint","_startup_read_only()",
                                      "_application_paused","_startup_hold_nodes(true)","_startup_input.admit(",
                                      "products._update_input()", "if startup_hold_input_if_needed():",
                                      "player.set_physics_process(_startup_player_physics)",
                                      "controls.set_process_input(_startup_touch_input)",
                                      "controls.set_process(_startup_touch_process)")+
                                      (() if managed_offline else ("products.startup_restore_phone_input()",)),
             "validated owner/witness must precede actual processing restore")
    for f in ("_handle_action","_toggle_settings","_interaction_performed","_rural_service_requested"):
        clause(m(f),("if startup_hold_input_if_needed(): return",),f+" misses actor/input guard")
    for f in ("_physics_process","_process","_phone_state","_update_input","handle_action","_try_phone_focus"):
        clause(p(f),("_startup_blocks_input()",),f+" misses ProductWorld callback guard")
    ordering(p("_update_input"),("_startup_blocks_input()","game.player.enabled =",
                                  "game.controls.enabled ="),"stock normal writers should follow checked gate")
    ordering(m("_notification"),("NOTIFICATION_WM_GO_BACK_REQUEST","if startup_hold_input_if_needed(): return",
                                  "products.phone.back()","_toggle_settings()"),"held back acts on stock phone/menus")
    clause(m("_save_settings"),("if startup_input_is_managed() or smoke_test or android_test or inspection: return",
                                 'config.save("user://orom.cfg")'),"managed settings may write")
    clause(p("_can_start_session"),("if is_instance_valid(game) and game.has_method",
                                    "game.startup_input_is_managed()", 'return "Ҳуҷраи гурӯҳиро аз менюи оғоз кушоед."'),
           "old phone starts managed LAN in scene")
    # Most restricted callbacks retain their exact historic body behind a new guard.
    for f in ("_handle_action","_interaction_performed","_rural_service_requested"):
        exact_unmanaged(stock[MAIN],a,f,["\n\tif startup_hold_input_if_needed(): return"])
    exact_unmanaged(stock[MAIN],a,"_notification",["\n\t\tif startup_hold_input_if_needed(): return"])
    for f in ("_process","_phone_state","_try_phone_focus"):
        exact_unmanaged(stock[PRODUCT],b,f,["\n\tif _startup_blocks_input(): return"])
    exact_unmanaged(stock[PRODUCT],b,"handle_action",["\n\tif _startup_blocks_input(): return true"])
    exact_quit=[]
    for f in ("request_exit","_complete_exit","_notification"):
        if re.search(r"(?m)^func "+re.escape(f)+r"\(",stock[PRODUCT]):
            require(method(stock[PRODUCT],f)==p(f),f+" legacy pure semantics changed")
            exact_quit.append(f)
    # Any direct, observable phone-processing reopen must recheck the gate itself.
    restore=p("startup_restore_phone_input")
    phone_sink=restore.index("phone.set_process_input(_startup_phone_input)")
    direct_phone_guard=("_startup_blocks_input()" in restore[:phone_sink] or
                        "startup_hold_input_if_needed()" in restore[:phone_sink])
    clause(p("startup_park_phone_input"),("phone.set_process_input(false)","_startup_phone_input = phone.is_processing_input()",
                                         "_phone_focus_pending = false","_clear_pending_hand()"),"phone parking changed")
    # Do not infer all user:// writes are blocked. This is a pinned source trace.
    stock_lan=stock["game/lan_session.gd"]
    old_aux=p("_setup_legacy_handheld_and_lan") if managed_offline else p("setup")
    clause(old_aux,("lan = Lan.new()","add_child(lan)","phone.setup("),"auxiliary attachment changed: review")
    if managed_offline:
        boot=p("setup")
        fence='''	if _startup_managed_view():
		lan = ManagedOfflineStatus.new()
		lan.name = "ManagedOfflineStatus"
		add_child(lan)
	else:
		_setup_legacy_handheld_and_lan()
'''
        require(boot.count(fence)==1 and not any(x in boot for x in ("Lan.new()","phone.setup(", "lan.leave()")),
                "managed source took stock phone/LAN storage branch")
        require(boot.replace(fence,old_aux.partition("\n")[2]+"\n",1)==method(stock[PRODUCT],"setup"),
                "legacy ProductWorld initialization order changed")
        clause(p("startup_auxiliary_services_deferred"),("_startup_managed_view()", "lan is ManagedOfflineStatus",
                                                        "lan.get_parent()==self","phone==null"),"live auxiliary edge changed")
        clause(m("_startup_lan_role"),("not products.startup_auxiliary_services_deferred()",),"_owned offline view not required")
        clause(m("_startup_detached_checkpoint_ok"),("node.get_script()==WorldSave",), "untrusted checkpoint adapter accepted")
        clause(bnd,("world_save.get_script()==WorldSave",),"checkpoint script swap after attach allowed")
        block=b.split("class ManagedOfflineStatus extends Node:",1)[1].split("\nvar game",1)[0]
        require(not any(x in block for x in ("FileAccess","DirAccess","_ready","_process","@rpc","ENet")),
                "managed offline view has transport or storage behavior")
        clause(block,('return "offline"',"func is_connected_session() -> bool: return false",
                      "func is_host() -> bool: return false","signal status_changed", "signal peer_left"),
               "managed offline observer has non-offline role or missing signals")
        require("products.startup_restore_phone_input()" not in m("admit_startup_input"),
                "new managed gameplay should never instantiate or reenable stock phone")
    clause(method(stock_lan,"_ready"),("_load_storage()",),"stock LAN storage transition changed")
    clause(method(stock_lan,"_load_storage"),("_save_storage()",),"stock LAN normalizes storage at initialization")
    clause(method(stock_lan,"_save_storage"),("FileAccess.WRITE","DirAccess.rename_absolute("),
           "stock LAN write semantics changed")
    return {"direct_phone_restore_rechecks_live_gate":direct_phone_guard,
            "managed_boot_does_not_attach_stock_phone_or_lan":managed_offline,
            "legacy_original_startup_order_verified_after_rejoining_helper":managed_offline,
            "checkpoint_bound_to_preloaded_exact_script_class_statically":exact_checkpoint_script,
            "admission_requires_exact_current_checkpoint_status_and_two_disabled_resident_writers":True,
            "admission_does_not_arm_checkpoint_or_legacy_settings_writes":True,
            "held_window_has_independent_player_physics_touch_event_and_touch_tick_brakes":True,
            "unmanaged_guard_removal_preserves_stock_callback_bytes":8,
            "stock_exit_and_pause_methods_remain_exact":exact_quit,
            "stock_main_legacy_back_close_behavior_unchanged":True,
            "storage_scope":("Both stock auxiliary services excluded during managed boot. "
                           "No claim of arbitrary user-root or native I/O exhaustion." if managed_offline else
                           "Stock LanSession normalizes/writes its phone LAN profile during _ready; phone store also initializes."
                           " This gate fences checkpoint/resident/settings writers, not all user:// I/O."),
            "scope_does_not_authenticate_minted_slot_receipt_on_its_own":True}



def independent_phone_calls(patched_product, direct_gate):
    # Tiny interpreter for only the bool guards and two field writes in this
    # method. No candidate script import/eval, no game or platform callbacks.
    rs=method(patched_product,"startup_restore_phone_input")
    if 'game.startup_input_status()!="admitted"' in rs:
        # Verify explicit Native-like control ordering and only interpret the
        # three literal bool outcomes for the status+binding guard.
        ordering(rs,('game.startup_input_status()!="admitted"', "game.startup_hold_input_if_needed()",
                     "phone.set_process_input(false)","return false",
                     "phone.set_process_input(_startup_phone_input)"),"direct restore guard")
        require(direct_gate,"phone restore gate was not recognized")
        results={}
        for phase,still_held,old in itertools.product(("held","revoked","admitted"),(True,False),(True,False)):
            reached_phone_sink=phase=="admitted" and not still_held
            results[phase+"/"+str(still_held)+"/"+str(old)] = bool(reached_phone_sink and old)
        require(sum(results.values())==1,"direct restore may reopen without actual admission")
        return results
    lines=[row.strip() for row in rs.splitlines()[1:]
           if row.strip() and not row.lstrip().startswith("#")]
    def step(previous,held,phone_event,parked):
        state={"not _startup_phone_parked":not parked,
               "not is_instance_valid(phone)":False,
               "_startup_blocks_input()":held,
               "_paused":False}
        index=0
        while index<len(lines):
            cmd=lines[index]
            if cmd.startswith("if ") and cmd.endswith(":"):
                terms=cmd[3:-1].split(" or ")
                require(all(t in state for t in terms),"unsupported phone-restore condition")
                require(index+1<len(lines) and lines[index+1]=="return",
                        "unsupported phone-restore conditional effect")
                if any(state[t] for t in terms):
                    return phone_event,parked
                index+=2
                continue
            if cmd=="phone.set_process_input(_startup_phone_input)":
                phone_event=previous
            elif cmd=="_startup_phone_parked = false":
                parked=False
            else:
                raise ValueError("unreviewed phone restoration statement")
            index+=1
        return phone_event,parked
    masks={}
    for previous in (False,True):
        event,parked=step(previous,True,False,True)
        require(event==(previous and not direct_gate),
                "source ordering and independent interpreted phone callback disagree")
        checked=None
        if direct_gate:
            checked,unparked=step(previous,False,event,parked)
            require(checked is previous and not unparked,"prior phone processing choice changed")
        masks[str(previous)]={"after_direct_callback_while_held":event,
                             "after_verified_simulated_release":checked}
    return masks


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("candidate",type=Path);p.add_argument("public_git_dir",type=Path)
    a=p.parse_args()
    all_files={str(c.relative_to(a.candidate)) for c in a.candidate.rglob("*") if c.is_file()}
    require(all_files==FILES,"candidate publication allowlist mismatch")
    b={f:(a.candidate/f).read_bytes() for f in FILES}
    locked=json.loads(b["preimages.json"]); hist=original(a.public_git_dir,locked)
    new=unified(b["handoff/startup-input-held.patch"].decode(),hist)
    receipt=json.loads(b["handoff/source-receipt.json"])
    require(receipt["source_only"] is True and receipt["world_save_modified"] is False and
            receipt["engine_executed"] is receipt["integration_verified"] is receipt["device_verified"] is False,
            "author evidence claims native, world-save modification or device work")
    details=analyze(hist,new,b[GATE].decode())
    phones=independent_phone_calls(new[PRODUCT],details["direct_phone_restore_rechecks_live_gate"])
    result={"schema":"orom.lr102.independent-input-arbiter-peer/1",
            "verdict":"ACCEPT_ISOLATED_INPUT_GATE_SOURCE_ONLY" if details["direct_phone_restore_rechecks_live_gate"]
            else "HOLD_PHONE_RESTORE_BYPASS",
            "exact_stock_head":HEAD,"exact_stock_tree":TREE,"stock_runtime_blobs_rehashed":len(hist),
            "deterministically_patched_result_hashes":{f:sha(r.encode()) for f,r in new.items()},
            "candidate_files_sha256":{f:sha(v) for f,v in b.items()},
            "source":details,"reference_model":model(),"interpreted_phone_callbacks_only":phones,
            "native_engine_executed":False,
            "native_scene_adopted":False,"apk_ci_or_git_writes":False}
    print(json.dumps(result,ensure_ascii=True,indent=2,sort_keys=True))


if __name__=="__main__":
    main()
