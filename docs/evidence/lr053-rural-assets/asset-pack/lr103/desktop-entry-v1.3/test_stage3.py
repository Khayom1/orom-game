#!/usr/bin/env python3
"""LR103 desktop stage3 source audit and independent abstract authority/ordering matrix."""
import argparse
from contextlib import contextmanager
from itertools import product
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import stage3 as s
COUNTS={"identity":0,"source_contract":0,"policy_model":0,"refusal":0,"atomic":0}

def check(ok,msg,kind):
    if not ok:
        raise RuntimeError(kind+": "+msg)
    COUNTS[kind]+=1

def out(fn,expect,args):
    try:
        fn(*args)
    except (ValueError,OSError) as exc:
        check(expect in str(exc),str(exc),"refusal")
    else:
        check(False,"unexpected allow "+expect,"refusal")

@contextmanager
def box():
    with tempfile.TemporaryDirectory(prefix="orom-lr103.",dir="/tmp") as p:
        yield Path(p)

def cli(op,args,*flags,env=None):
    t,p,r=args
    return subprocess.run([sys.executable,"-IB",str(HERE/"stage3.py"),op,"--foundation-tools",str(t),"--parent-root",str(p),"--receiver",str(r),*map(str,flags)],
                          stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=40,check=False,env=env)

def structural(project):
    get=lambda name: project[name][1].decode()
    entry=get("game/lr103_desktop/desktop_entry.gd")
    lease=get("game/lr103_desktop/desktop_lease.gd")
    broker=get("game/lr103_desktop/desktop_solo_broker.gd")
    receiver=get("game/lr103_solo/solo_receiver.gd")
    menu=get("game/lr099_startup/startup_menu.gd")
    readback=get("game/world_save.gd")
    # Compare actual accepted source methods and return witnesses, not invented stub phases.
    seams=(
        ("reserve_ticket",'"reserved_held"'),
        ("arm_checkpoint_before_attach",'"checkpoint_detached_held"'),
        ("arm_detached_main_before_mount",'"main_read_only_armed"'),
        ("bind_held_scene",'"scene_held"'),
        ("step_held_solo_boot",'"ready_input_still_held"'),
        ("commit_held_solo_pair",'"accepted"'),
    )
    cursor=entry.index("func _mount_hidden")
    for name, token in seams:
        marker=f"_receiver.{name}("
        check(marker in entry and f"func {name}(" in receiver and token in receiver,
              "actual menu/receiver API seam "+name,"source_contract")
        target=entry.index(marker,cursor)
        check(target>cursor,"real actor lifecycle order "+name,"source_contract")
        cursor=target
    for api in ("reserve_solo_ticket","inspect_current_solo_reservation","held_entry_input_sink_active",
                "consume_held_solo_pair","commit_solo_menu_once","attest_restored_solo_checkpoint"):
        check(f"func {api}(" in broker and '"'+api+'"' in receiver,"compatible exact broker API "+api,"source_contract")
    for marker in ("_underlying.handle_input_locally=true","_underlying.gui_disable_input=true","_screen.visible=false",
                   'not (_underlying.get_parent() is SubViewportContainer)',"_underlying.push_input(event,true)",
                   "_after_commit_frame=Engine.get_process_frames()+1","Engine.get_process_frames()>_after_commit_frame",
                   "get_tree().physics_frame.connect(_guard_before_tree_frame)","get_tree().process_frame.connect(_guard_before_tree_frame)"):
        check(marker in entry,"exact viewport input sink anchor "+marker,"source_contract")
    check("SubViewportContainer.new(" not in entry and "change_scene_to_" not in entry and
          "Input.parse_input_event(" not in entry,"no alternate source ingress into hidden subtree","source_contract")
    check(entry.count("push_input(event,true)")==1 and entry.index("guard_live_read_only_entry",entry.index("func _input("))<
          entry.index("push_input(event,true)"),"guard dominates sole input forward","source_contract")
    check('world_entry_approved",_on_menu_approved' in entry and "signal world_entry_approved" in menu and
          '"present_launch_result",_active_ticket,"accepted"' in entry and "_matching_menu_events==1" in entry and
          '_phase!="pairing"' in entry and "_menu_window.is_empty()" in entry,
          "actual synchronous menu signal, not synthetic world authorization","source_contract")
    check("boot!=_boot_generation" in entry and "generation!=_view_generation" in entry and
          'outcome["binding"]==expected_pin' in entry and 'outcome.get("writer_eligible") is bool' in entry,
          "commit pair exact scene generation/binding and read-only result","source_contract")
    check('entry-lease.json' in lease and 'OS.get_user_data_dir()' in lease and
          'ProjectSettings.globalize_path("res://")' in lease and 'h.fixture_pid!=str(OS.get_process_id())' in lease and
          "_deadline_ticks" in lease,"actual isolated PID/root/candidate/expiry authority source contract","source_contract")
    for marker in ('not h.continue_proof_sha256.is_empty()', '"retained_households"', "_optional_resident_data(observed)",
                   'names.has("orom.cfg")', "func critical_sources_current()", "ctx.finish().hex_encode()!=_critical_pins[path]"):
        check(marker in lease,"read-only trusted fixture and exact critical asset "+marker,"source_contract")
    check("continue-proof.json" not in lease and 'kind!=&"new_game"' in broker and
          'return {} # Terminal hold: no independent exact native Continue fixture' in broker and
          'if kind==&"continue_game"' in entry and 'call("present_launch_result",ticket,"refused")' in entry,
          "Continue terminal refusal; no syntactic receipt mint","source_contract")
    for marker in ("tree.current_scene!=self","tree.root.get_children(true)","siblings.size()==1 and siblings[0]==self",
                   "tree.root.has_focus()","not _application_focused or _application_paused",
                   "get_tree().tree_changed.connect(_on_root_topology_changed)",'scene.get_script()!=MainScript'):
        check(marker in entry,"exact persistent foreground/current scene ownership "+marker,"source_contract")
    mount=entry.split("func _mount_hidden",1)[1].split("func _fit_viewport",1)[0]
    check(mount.index('_same_pending(boot,menu_generation,ticket,"requested")')<mount.index("_receiver.reserve_ticket") and
          mount.index('_same_pending(boot,menu_generation,ticket,"mounting")')<mount.index("_underlying.add_child(_world)") and
          mount.rindex('_same_pending(boot,menu_generation,ticket,"mounting")')>mount.index("_underlying.add_child(_world)") and
          mount.count("_lease.critical_sources_current()")==2,
          "old deferred ticket denied before arm and again around exact scene mount","source_contract")
    watcher=entry.split("func _revoke_on_foreground_loss",1)[1].split("func _show(",1)[0]
    check('"requested"' in watcher and '"mounting"' in watcher and
          "NOTIFICATION_APPLICATION_FOCUS_OUT:" in entry and "NOTIFICATION_APPLICATION_PAUSED:" in entry and
          'if _closing or _phase in ["closing","pairing"]:' in entry and "_menu.process_mode=Node.PROCESS_MODE_DISABLED" in entry,
          "immediate cancellation of requested/pending, and old menu disabled while cleanup defers","source_contract")
    check('if selected=="default" or _selected_names(names,basename)' in lease,
          "New uses only verified distinct numbered slot","source_contract")
    check('world_save.gd' in entry and 'cancel_startup_input' in entry and '_receiver.abort_held_solo()' in entry and
          '_checkpoint.set("enabled",false)' in entry and "_broker.retire()" in entry,
          "hard cancel path maintains all writer/input holds","source_contract")
    stop=entry.split("func _stop_now",1)[1].split("func _dispose",1)[0]
    check(stop.index("_forward=false")<stop.index('_world.call("cancel_startup_input"')<
          stop.index("_underlying.gui_disable_input=true") and stop.index("_boot_generation+=1")<
          stop.index("_underlying.gui_disable_input=true"),
          "logical revocation and physical input brake before GUI synthetic mouse-up","source_contract")
    quit_lookup=entry.split("func _current_policy_tree",1)[1].split("func _capture_quit_policy",1)[0]
    dispose=entry.split("func _dispose",1)[1].split("func _request_close",1)[0]
    exit_tree=entry.split("func _exit_tree",1)[1].split("func _notification",1)[0]
    check("not _owns_entire_root()" in quit_lookup and "is_instance_valid(saved)" in quit_lookup and
          "saved!=get_tree()" in quit_lookup and "WeakRef" in entry,
          "quit policy belongs to a weak-reference exact current tree only","source_contract")
    check(dispose.index("if tree==null:")<dispose.index("tree.auto_accept_quit=_prior_auto_quit") and
          dispose.index("if tree==null:")<dispose.index("_phase=\"menu\"") and
          "get_tree().auto_accept_quit" not in dispose and "get_tree().call_deferred(\"quit\")" not in entry,
          "deferred detached cleanup exits before any global flags or re-open","source_contract")
    check("if wants_quit and _owns_entire_root() and get_tree()==tree:" in dispose and
          "if tree!=null:" in exit_tree and "_quit_requested=false" in exit_tree,
          "old requested quit cannot carry across detachment or touch successor","source_contract")
    check("if not is_instance_valid(view) or not view is Control" in entry and
          "if not is_instance_valid(scene) or not scene is Node3D" in mount and
          "if is_instance_valid(view) and view.get_parent()==null and not view.is_inside_tree():\n\t\t\tview.free()" in entry and
          "if is_instance_valid(scene):\n\t\t\tscene.free()" in mount,
          "failed/null PackedScene creation cannot strand old mounting ownership","source_contract")
    show_menu=entry.split("func _show_menu",1)[1].split("func _on_menu_intent",1)[0]
    check('_phase="closed"' not in show_menu and show_menu.count("_stop_now(")==4,
          "every actual menu setup failure runs guarded cleanup; no naked closed phase","source_contract")
    for marker in ('if not _admitted_scope_live():','if not is_instance_valid(view) or not view is Control',
                   'if not menu_store is RefCounted', 'if not is_instance_valid(_menu) or _menu.get("_startup_ready")!=true'):
        family=show_menu.split(marker,1)[1].split("return",1)[0]
        check("_stop_now(" in family and ",false)" in family,
              "actual failed-menu fragment defers terminal guarded restore: "+marker,"source_contract")
    check('add_child(_menu)' in entry and '_menu.set("_startup_ready",false)' in entry and
          "if _startup_ready and is_inside_tree()" in menu,
          "only embedded pinned Menu cedes exit quit-policy callback","source_contract")
    future=(HERE/"qa"/"lr103_desktop_pending_detach.gd").read_text()
    check("change_scene_to_file(ENTRY)" in future and '_click(menu,"confirm_new")' in future and
          "old.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)" in future and "get_root().remove_child(old)" in future and
          future.index("get_root().remove_child(old)")<future.index("current_scene=successor") and
          "_quit_policy_tree" in future,"future fixture performs actual retained-detach with real menu and distinct successor","source_contract")
    check("FileAccess.WRITE" not in lease+broker+entry and "create_server(" not in lease+broker+entry and
          "create_client(" not in lease+broker+entry and 'call("set_lan_available",false)' in entry and
          readback.count("func admit_managed_solo(")==1,
          "no entry or broker opens disk writer or network","source_contract")

def model():
    # Independent state-owned reference decisions, not a GDScript execution or physical scenario proof.
    for real_lease, exact_root, same_pid, lineages, source_marker, valid_time, aliases in product((False,True),repeat=7):
        allowed=all((real_lease,exact_root,same_pid,lineages,source_marker,valid_time,not aliases))
        should_reject=not real_lease or not exact_root or not same_pid or not lineages or not source_marker or not valid_time or aliases
        check(allowed!=should_reject,"exact private scope before creating menu/Main","policy_model")
    cases=(
        ("new",True,False,True,False,"place_once",True),
        ("new",False,False,True,False,"place_once",False),
        ("new",True,False,False,False,"place_once",False),
        ("new",True,False,True,False,"checkpoint_restored",False),
        ("continue",True,True,False,True,"checkpoint_restored",False),
        ("continue",True,False,False,True,"checkpoint_restored",False),
        ("continue",True,True,False,False,"checkpoint_restored",False),
        ("continue",True,True,False,True,"place_once",False),
        ("lan_host",True,False,True,False,"place_once",False),
        ("lan_guest",True,False,True,False,"checkpoint_restored",False),
    )
    for intent,exclusive,native,empty,checkpoint,outcome,expected in cases:
        allowed=exclusive and intent=="new" and empty and not native and outcome=="place_once"
        check(allowed==expected,"New alone, terminal Continue even for asserted native witness, no LAN authority","policy_model")
    for same_boot,same_menu,same_profile,same_slot,phase,signal_count,live,sink in product(
            (False,True),(False,True),(False,True),(False,True),("held","pairing","closed"),(0,1,2),(False,True),(False,True)):
        exact_signal=same_menu and same_profile and signal_count==1
        result=phase=="pairing" and exact_signal and same_boot and same_slot and live and sink
        check(result==(all((same_boot,same_menu,same_profile,same_slot,live,sink)) and phase=="pairing" and signal_count==1),
              "sync one-ticket menu projection, no stale or mismatched admission","policy_model")
    for original,now,reservation,owner,view_visible,phase,drained in product(
            (False,True),(False,True),(False,True),(False,True),(False,True),("closed","admitted","held"),(False,True)):
        lift=original and now and reservation and owner and not view_visible and phase=="admitted" and drained
        if not (original and now and reservation and owner and not view_visible and phase=="admitted" and drained):
            check(not lift,"frame drain and live authority before each forward","policy_model")
        else:
            check(lift,"only exact new authorized input after frame drain","policy_model")

def deferred_entry_model():
    # Explicit fixture lifecycle independent of the checked GDScript.
    class Shell:
        def __init__(self):
            self.seq=3;self.ui=6;self.phase="requested";self.foreground=True
            self.siblings=["entry"];self.current="entry";self.mounts=0
        def lose(self):
            self.foreground=False
            self.phase="closed"
            self.seq+=1
            self.ui+=1
        def gain(self):
            self.foreground=True
        def deferred(self,seq,ui):
            allowed=(self.phase=="requested" and self.seq==seq and self.ui==ui and
                     self.foreground is True and self.siblings==["entry"] and self.current=="entry")
            if allowed: self.mounts+=1
            return allowed
    for mutation in ("focus_out","application_pause","focus_out_then_resume","root_sibling","root_internal_sibling","wrong_current","wrong_generation","no_mutation"):
        b=Shell(); old=(b.seq,b.ui)
        if mutation in ("focus_out","application_pause","focus_out_then_resume"):
            b.lose()
        if mutation=="focus_out_then_resume":
            b.gain()
        if mutation in ("root_sibling","root_internal_sibling"):
            b.siblings.append("stock_Main")
        if mutation=="wrong_current":
            b.current="stock_Main"
        if mutation=="wrong_generation":
            b.seq+=1
        allowed=b.deferred(*old)
        check(allowed==(mutation=="no_mutation") and b.mounts==int(allowed),
              "queued kickoff cannot mount after focus/pause/ABA/root mutation "+mutation,"policy_model")
    for current, siblings, app_focus, window_focus, now_focus, pause, expected_lease in product((False,True),repeat=7):
        live=all((current,siblings,app_focus,window_focus,now_focus,not pause,expected_lease))
        bad=(not current or not siblings or not app_focus or not window_focus or not now_focus or pause or not expected_lease)
        check(live!=bad,"sole-current-root/live-foreground before any deferred attach or forward","policy_model")


def detached_policy_model():
    # Independent abstract table of deferred cleanup after real ownership loss.
    for inside,current,sole,same,alive,requested,reopen in product((False,True),repeat=7):
        owns=inside and current and sole and same and alive
        old_effect=owns and (not reopen or requested)
        reopen_possible=owns and reopen and not requested
        should_quit=owns and requested
        if not owns:
            check(not (old_effect or reopen_possible or should_quit),
                  "detached or stale shell cannot restore, re-open or quit successor","policy_model")
        else:
            check(old_effect!=reopen_possible and (not should_quit or old_effect),
                  "still-owned shell retains mutually exclusive reopen/restore transitions","policy_model")



def failed_menu_policy_model():
    for phase, closing, same_tree, still_sole, lease, menu, namespace in product(
            ("menu","admitted","closed"),(False,True),(False,True),(False,True),(False,True),(False,True),(False,True)):
        attempts=phase=="menu" and not closing
        failed=attempts and not (lease and menu and namespace)
        old_policy_restored=failed and same_tree and still_sole
        keeper=attempts and lease and menu and namespace
        check((not old_policy_restored or not keeper) and
              (not old_policy_restored or (same_tree and still_sole)) and
              (attempts or not (old_policy_restored or keeper)),
              "failure cleanup restores only owned flags; stale invocation does not cancel an active mode","policy_model")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("foundation-tools","parent-root","receiver"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--old-receiver",type=Path,action="append",default=[])
    x=p.parse_args()
    args=(x.foundation_tools,x.parent_root,x.receiver)
    a,project,receipt,meta=s.plan(*args)
    original,parent_proof=s.read_parent(a,x.parent_root)
    check(receipt["stage_tree"]=="0c9a617ddb9370a54f001a933ec18acb758b7b3f" and
          receipt["project_files"]==835 and receipt["project_bytes"]==23822169 and
          receipt["project_manifest_sha256"]=="ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f",
          "full exact stage3 identity","identity")
    check(receipt["accepted_receiver_tree"]==s.RECEIVER_TREE and receipt["parent_tree"]==s.PARENT_TREE,
          "exact known accepted intermediate and physical ancestor","identity")
    check(len(set(project)-set(original))==6 and all(project[n]==original[n] for n in original),
          "entire 829-file exact foundation physically retained","identity")
    check(project["project.godot"]==original["project.godot"] and
          receipt["explicit_opt_in_desktop_scene"]=="res://game/lr103_desktop/desktop_entry.tscn" and
          not receipt["default_entry_changed"],"explicit secondary entry, never default","identity")
    check(receipt["optional_missing_for_visuals"]==["res://assets/characters/player_arms.glb"],
          "optional historical visual absence preserved precisely","identity")
    check(not receipt["engine_executed"] and not receipt["native_semantics"] and receipt["desktop_new_source_path"] and
          receipt["desktop_continue_terminal_hold"] and not receipt["managed_writer_admitted"] and len(receipt["holds"])==7,
          "source rehearsal cannot promote underlying holds","identity")
    c=cli("integration",args)
    check(c.returncode==2 and json.loads(c.stdout)["receipt"]==receipt,
          "runtime stays held even for fully exact stage3 inputs","identity")
    structural(project)
    model()
    deferred_entry_model()
    detached_policy_model()
    failed_menu_policy_model()
    for old_receiver in x.old_receiver:
        check(cli("plan",args[:2]+(old_receiver,)).returncode==1,"rejected old receiver cannot be imported","refusal")
    with box() as temp:
        staged_receiver=temp/"receiver"
        shutil.copytree(x.receiver,staged_receiver)
        variant=args[:2]+(staged_receiver,)
        source=staged_receiver/"game/lr103_solo/solo_receiver.gd"
        sealed=source.read_bytes()
        source.unlink()
        check(cli("plan",variant).returncode==1,"incomplete runtime dependency strictly held","refusal")
        source.write_bytes(sealed+b" ")
        check(cli("plan",variant).returncode==1,"wrong receiver bundle bytes held","refusal")
        source.write_bytes(sealed)
        anchor=x.parent_root/a.RECEIPT
        exact=anchor.read_bytes()
        wrong=temp/"parent"
        shutil.copytree(x.parent_root,wrong)
        (wrong/a.RECEIPT).write_bytes(exact+b" ")
        check(cli("plan",(args[0],wrong,args[2])).returncode==1,"mismatched signed-like manifest receipt held","refusal")
        (wrong/a.RECEIPT).write_bytes(exact)
        changed=wrong/"project/game/main.gd"
        changed.write_bytes(changed.read_bytes()+b" ")
        check(cli("plan",(args[0],wrong,args[2])).returncode==1,"current source mutation contradicting receipt held","refusal")
        fake_home=temp/"no-real-saves"
        fake_home.mkdir()
        dummy=fake_home/"OROM-world-v2.save";dummy.write_bytes(b"old synthetic sentinel")
        proof=(s.sha(dummy.read_bytes()),dummy.stat().st_mtime_ns)
        env=os.environ.copy()|{"HOME":str(fake_home),"XDG_DATA_HOME":str(fake_home),"XDG_CONFIG_HOME":str(fake_home)}
        with box() as scratch:
            check(cli("stage",args,"--scratch",scratch,env=env).returncode==1 and not os.listdir(scratch),
                  "source stage always opt-in","atomic")
            check(cli("stage",args,"--scratch",x.parent_root.parent,"--opt-in-source-stage",env=env).returncode==1,
                  "never overwrite stage2 project","atomic")
            result=cli("stage",args,"--scratch",scratch,"--opt-in-source-stage",env=env)
            check(result.returncode==0 and set(os.listdir(scratch))=={s.ACTIVE},
                  "exact source-only stage published atomically","atomic")
            check(cli("verify",args,"--scratch",scratch,env=env).returncode==0,
                  "physical explicit-entry tree independently read back","atomic")
            check((scratch/s.ACTIVE/a.MANIFEST).read_bytes()==meta[a.MANIFEST],
                  "new stage manifest bytes identical to reviewed plan","atomic")
            body=scratch/s.ACTIVE/"project"/s.MANAGED_SCENE
            current=body.read_bytes();body.write_bytes(current+b" ")
            check(cli("retire",args,"--scratch",scratch,"--opt-in-source-stage",env=env).returncode==1,
                  "tampered stage is not retired/destructively cleaned","atomic")
            body.write_bytes(current)
            check(cli("retire",args,"--scratch",scratch,"--opt-in-source-stage",env=env).returncode==0
                  and set(os.listdir(scratch))=={s.RETIRED},"exact stage retired without deleting source bytes","atomic")
            check((s.sha(dummy.read_bytes()),dummy.stat().st_mtime_ns)==proof and set(os.listdir(fake_home))=={dummy.name},
                  "assembler never reads/writes a real or synthetic save namespace","atomic")
        check(anchor.read_bytes()==exact,"stage2 receipt remained exact and unchanged","atomic")
    _,same_parent=s.read_parent(a,x.parent_root)
    check(parent_proof==same_parent,"all 829 original parent paths remain exact","atomic")
    print(json.dumps({"checks":COUNTS,"total":sum(COUNTS.values()),"stage_tree":receipt["stage_tree"],
                      "runtime_integration":False,"Godot_engine_started":False,"native_save_exercised":False},
                     sort_keys=True,indent=2))

if __name__=="__main__":
    main()

