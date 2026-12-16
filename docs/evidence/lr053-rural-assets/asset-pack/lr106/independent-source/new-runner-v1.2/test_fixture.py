#!/usr/bin/env python3
"""Source and portable refusal controls. Does not invoke Godot or use user://."""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("source_fixture_verifier",HERE/"verify_fixture.py")
vf=importlib.util.module_from_spec(spec)
spec.loader.exec_module(vf)

CASES=[]
def check(name,ok):
    if not ok:
        raise SystemExit("FAIL "+name)
    CASES.append(name)

def cli(*args,cwd=HERE):
    mode="-IOB" if sys.flags.optimize else "-IB"
    return subprocess.run([sys.executable,mode,str(cwd/"verify_fixture.py"),*map(str,args)],
                          capture_output=True,check=False)

def args_for(stage,peer,hydration):
    return ["--stage",stage,"--stage-peer",peer,"--hydration-source",hydration]

def state(name,cmd,code,needle):
    check(name,cmd.returncode==code and needle.encode() in cmd.stdout+cmd.stderr)

def function(body,name):
    start=body.index("\nfunc "+name+"(")
    stop=body.find("\nfunc ",start+1)
    return body[start:] if stop<0 else body[start:stop]

def ordered(body,*needles):
    at=-1
    for token in needles:
        at=body.find(token,at+1)
        if at<0:
            return False
    return True

CONSTANT={"event_origin":"qa_injected_real_engine_control_dispatch",
          "outer_mutation_monitor_required":True,"native_continue_exercised":False,
          "landed_device_claimed":False,"true_no_mutation_verdict":False}

def row(variant="new-close"):
    d={**CONSTANT,"reason":"approved_shape_only","fixture_marker_bound":True,
       "required_graphics_bound":True,"initial_save_count":0,"variant":variant,
       "sampled_zero_save_files":True,"single_actual_menu_confirmed_new":True}
    if variant=="requested-pause":
        d.update(stale_requested_mount_refused=True,handler_injection="requested_pause_then_resume_not_os_lifecycle")
    else:
        d.update(numbered_slot="01",same_live_ticket_and_slot=True,
                 read_only_checkpoint_held_and_resident_writers_off=True,placement_witness="place_once",
                 placement_metres=[-8.75,6.56,154.0],held_event_excluded=True,
                 input_forward_after_menu_and_frame_guard=True,actual_keyboard_control_observed=True,
                 exact_synchronous_menu_event=True,same_player_and_controls_braked=True)
        if variant=="new-close":
            d.update(synchronous_close_writers_held=True,owned_close_reached_engine_finalize=True,
                     desktop_cleanup_completed=True,owned_close_cleanup_latched_while_live=True,
                     close_witness_contract="live_notice_gate_before_quit",
                     handler_injection="wm_close_notification_not_os_window_event")
        else:
            d.update(no_activation_after_pause=True,handler_injection="admitted_pause_then_resume_not_os_lifecycle")
    return {"schema":vf.SCHEMA,"case":vf.CASE,"scope":"isolated_desktop_new_only","status":"observed",
            "stage_tree":vf.TREE,"source_manifest_sha256":vf.MANIFEST,"details":d}

def encoded(doc):
    return vf.PREFIX+json.dumps(doc,separators=(",",":"),allow_nan=True).encode()+b"\n"

def check_transcripts(t):
    transcript=t/"observation.out"
    def run(doc):
        transcript.write_bytes(doc)
        return cli("shape-check","--transcript",transcript)
    for variant in ("new-close","requested-pause","admitted-pause"):
        raw=encoded(row(variant))
        cmd=run(b"ordinary renderer output\n"+raw)
        state("plausible_"+variant+"_always_hold",cmd,2,"HOLD_TRANSCRIPT_IS_NOT_NATIVE_EVIDENCE")
        check("does_not_admit_"+variant,json.loads(cmd.stdout)["native_accepted"] is False)
    refused=row()
    refused.update(status="refused",details={**CONSTANT,"reason":"graphics_absent","sampled_zero_save_files":False})
    state("actual_refusal_shape_still_held",run(encoded(refused)),2,"reported_status_only")
    raw=encoded(row())
    corruptions={"empty":b"","two_report_lines":raw+raw,
                 "modified_prefix":raw.replace(vf.PREFIX,b"REPLACED ",1),
                 "stdout_cap":b"a"*49153+raw,"no_finite_numbers":raw.replace(b"6.56",b"NaN"),
                 "duplicate_envelope_field":raw.replace(b'{"schema"',b'{"status":"observed","schema"',1),
                 "duplicate_nested_field":raw.replace(b'"numbered_slot":"01"',b'"numbered_slot":"01","numbered_slot":"02"'),
                 "nested_json_limit":vf.PREFIX+b"["*2500+b"]"*2500+b"\n"}
    for name,x in corruptions.items():
        state("transcript_refuses_"+name,run(x),1,"REFUSED:")
    mutations=[
      ("other_tree","stage_tree","0"*40),("other_manifest","source_manifest_sha256","0"*64),
      ("other_case","case","stale_alias"),("other_scope","scope","launch_validated"),
      ("fake_acceptance","status","accepted"),("extra_envelope","native_accepted",True)]
    for name,k,value in mutations:
        d=row(); d[k]=value
        state("transcript_refuses_"+name,run(encoded(d)),1,"REFUSED:")
    mutations=[
      ("private_token","lease_id","private_lease"),("private_absolute_path","reason","/tmp/private/profile"),
      ("mutation_verdict","true_no_mutation_verdict",True),("missing_outer_monitor","outer_mutation_monitor_required",False),
      ("claimed_continue","native_continue_exercised",True),("claimed_device","landed_device_claimed",True),
      ("wrong_slot","numbered_slot","default"),("wrong_coordinates","placement_metres",[2,4,6]),
      ("boolean_coordinates","placement_metres",[False,6.56,154.0]),
      ("huge_integer_coordinates","placement_metres",[10**2000,6.56,154.0]),
      ("wrong_saver_flag","read_only_checkpoint_held_and_resident_writers_off",False),
      ("unsafe_synthetic_approval","exact_synchronous_menu_event",1),
      ("starting_nonzero_saves","initial_save_count",1),("bool_save_count","initial_save_count",False),
      ("invented_real_os_event","handler_injection","real_os_window_close_observed"),
      ("lost_close_finalize","desktop_cleanup_completed",None),
      ("not_latched_before_root_destruction","owned_close_cleanup_latched_while_live",False),
      ("wrong_live_witness","close_witness_contract","merely_graphical_window_lost"),
      ("same_controls_brake_required","same_player_and_controls_braked",False),
      ("disconnected_scope","sampled_zero_save_files",False),
      ("mixed_pause_and_close","no_activation_after_pause",True)]
    for name,k,value in mutations:
        d=row(); d["details"][k]=value
        state("transcript_refuses_"+name,run(encoded(d)),1,"REFUSED:")
    d=row("requested-pause");d["details"]["exact_synchronous_menu_event"]=True
    state("requested_pause_cannot_claim_admission",run(encoded(d)),1,"REFUSED:")
    d=row("admitted-pause");d["details"]["desktop_cleanup_completed"]=True
    state("admitted_pause_cannot_claim_close",run(encoded(d)),1,"REFUSED:")
    d=row()
    del d["details"]["desktop_cleanup_completed"]
    state("unrelated_mainloop_finalize_is_not_owned_close",run(encoded(d)),1,"REFUSED:")
    d=row()
    del d["details"]["owned_close_cleanup_latched_while_live"]
    del d["details"]["close_witness_contract"]
    del d["details"]["same_player_and_controls_braked"]
    state("exact_v1_hypothetical_positive_without_live_witness_refused",run(encoded(d)),1,"REFUSED:")
    d=row()
    d["details"]["reason"]="x"*9000
    state("one_line_report_cap",run(encoded(d)),1,"REFUSED:")

def check_source_fragments(project):
    _,b=vf.locked()
    src=b.decode()
    authorize=function(src,"_authorize")
    boot=function(src,"_run")
    held=function(src,"_held_probe")
    live=function(src,"_live_new")
    approval=function(src,"_approval")
    cleanup=function(src,"_finalize")
    live_close=function(src,"_latch_owned_close")
    arm_close=function(src,"_arm_owned_close")
    emit=function(src,"_emit")
    check("real_graphical_safety_before_any_exact_scene",
          ordered(authorize,'DisplayServer.get_name()=="headless"','current_scene!=null','load(LEASE)',
                  '_lease.open_from_desktop()','_lease.critical_sources_current()','_profile_snapshot()','_verify_hydration()')
          and ordered(boot,'_authorize()','if not blocked.is_empty()',"_finish(false,blocked)",'change_scene_to_file(ENTRY)'))
    check("safe_resource_and_manifest_root_locked",
          'res://game/lr103_desktop/desktop_entry.tscn' in src and vf.TREE in src and vf.MANIFEST in src and vf.RECEIPT in src
          and 'run/main_scene="res://game/main.tscn"' in (project/"project.godot").read_text())
    check("required_media_raw_exact_and_engine_resource_guard",
          ordered(function(src,"_verify_hydration"),"_hex64(expected)",'_sha(raw)!=expected', 'not p["separately_approved"]',
                  'for path: String in REQUIRED',"_project_visual(", "_sha(source)", "ResourceLoader.exists(")
          and all(src.count(n)==1 for n in vf.REQUIRED) and "assets/characters/player_arms.glb" not in src)
    check("real_existing_buttons_via_engine_gui_dispatch",
          ordered(boot,'connect("intent_requested",_intent)','connect("world_entry_approved",_approval)',
                  '_click("solo")','_click("new_game")','_click("confirm_new")','_expected_ui_ticket<=0')
          and ordered(function(src,"_click"),'lr099_focus','get_global_rect()','MOUSE_BUTTON_LEFT','root.push_input(click,true)'))
    check("sole_foreground_lease_and_initial_save_namespace",
          ordered(function(src,"_entry_guard"),"current_scene==_entry","_owns_entire_root","_foreground_ready","_lease.alive()")
          and ordered(function(src,"_profile_snapshot"),"OS.get_user_data_dir()","include_hidden","seen!=[FIXTURE_MARKER]",
                      "get_unix_permissions","mode!=256"))
    check("held_child_control_and_actual_keyboard_exclusion",
          ordered(held,'get("_phase")!="held"',"_savers()",'get("_forward")!=false',
                  'controls.get("enabled")!=false','player.get("enabled")!=false','_key(true)','not keys.has(KEY_W)','_key(false)'))
    check("actual_synchronous_menu_approval_inside_sink",
          ordered(approval,'ticket==_expected_ui_ticket','get("_phase")=="pairing"','get("_forward")==false',
                  "world_view.gui_disable_input","_savers()"))
    check("exact_live_backend_ticket_selected_slot_and_held_checkpoint",
          ordered(live,'get("_phase")!="admitted"','guard_live_read_only_entry','pin.get("slot")!="01"',
                  'pin.get("ui_ticket")!=_expected_ui_ticket','inspect_current_solo_reservation',
                  'ticket.get("ticket")!=pin.get("ticket")','ticket.get("slot_proof")!=pin.get("slot_proof")',
                  'managed_startup_status','startup_input_status','player.global_position','place_once'))
    check("managed_writer_and_resident_sidecars_are_only_inspected",
          'cp.get("enabled")!=false' in function(src,"_savers")
          and function(src,"_savers").count('get("save_enabled")==false')==2
          and all(tok not in src for tok in ("FileAccess.WRITE","store_buffer(","FileAccess.WRITE_READ","DirAccess.make_dir",
                  "get_tree().root.add_child","admit_managed_solo","set(\"save_enabled\"","OS.execute(","OS.create_process(")))
    check("after_admission_event_is_delivered_and_released",
          ordered(boot,'not _live_new()','_key(true)','controls.call("movement")','_key(false)','not pressed or not released'))
    check("requested_pause_revokes_before_deferred_mount",
          ordered(boot,'if _variant=="requested-pause"','NOTIFICATION_APPLICATION_PAUSED','NOTIFICATION_APPLICATION_RESUMED',
                  'await physics_frame','get("_world")==null','>old_generation','not _held_seen'))
    check("actual_admitted_pause_and_close_guard",
          ordered(boot,'if _variant=="admitted-pause"','NOTIFICATION_APPLICATION_PAUSED','var synchronous',
                  '_same_world_input_braked','var press_excluded','await physics_frame','var paused_ok',
                  '_arm_owned_close()','NOTIFICATION_WM_CLOSE_REQUEST','_same_world_input_braked','var safe_close')
          and ordered(live_close,'not _entry_guard()','notice.get_parent()!=_entry','get("_phase")!="closed"',
                      'get("_quit_policy_tree")!=null','get("_boot_generation")!=boot+1',
                      'get("_view_generation")!=menu_generation+1','saved_view.get_ref()',
                      'not view.is_queued_for_deletion()','world.is_inside_tree()',
                      'cp.get("enabled")!=false','broker.call("ticket")!=0','_profile_snapshot()!=_audit',
                      '_owned_close_latched=true','desktop_cleanup_completed')
          and ordered(arm_close,'_entry.call("_current_policy_tree")!=self','notice.is_visible_in_tree()',
                      '_latch_owned_close.bind','notice.visibility_changed.connect(cb, Object.CONNECT_ONE_SHOT)')
          and ordered(cleanup,'_waiting_close','_owned_close_latched','_profile_snapshot()==_audit','_emit(true,')
          and not any(x in cleanup for x in ("current_scene","_entry","is_instance_valid","_lease","get_tree()",".get_parent()")))
    check("observation_does_not_publish_raw_lease_or_path",
          'print(PREFIX+JSON.stringify(report' in emit and 'true_no_mutation_verdict"]=false' in emit
          and all(tok not in emit for tok in ("_lease.record","OS.get_user_data_dir","_profile_snapshot()",
                    '"slot_proof"','"ticket"','"lease_id"','"profile_scope"')))
    lease=(project/"game/lr103_desktop/desktop_lease.gd").read_text()
    menu=(project/"game/lr099_startup/startup_menu.gd").read_text()
    controls=(project/"game/touch_controls.gd").read_text()
    desktop=(project/"game/lr103_desktop/desktop_entry.gd").read_text()
    check("exact_bound_stage_exports_actual_methods_and_identity",
          all(tok in lease for tok in ('critical_sources_current','open_from_desktop','candidate_manifest_sha256'))
          and all(tok in menu for tok in ('signal intent_requested','signal world_entry_approved','"confirm_new"','"lr099_focus"'))
          and all(tok in controls for tok in ('var keyboard_keys','func movement()','KEY_W'))
          and all(tok in desktop for tok in ('func _owns_entire_root()', 'func _foreground_ready()',
                                              '_underlying.push_input(event,true)','func _request_close()')))
    check("old_default_not_used_or_claimed_by_fixture",
          "res://game/main.tscn" not in src and "NOTIFICATION_WM_CLOSE_REQUEST" in src
          and "native_continue_exercised" in src and "real_os_window" not in src)
    check("exact_stage_closes_scene_and_restores_policy_before_live_label_observer",
          ordered(function(desktop,"_dispose"),'remove_child(node)','node.queue_free()','_world=null','_active_ticket=0',
                  '_phase="closed"','_quit_requested=false','tree.auto_accept_quit=_prior_auto_quit',
                  'tree.quit_on_go_back=_prior_go_back','_quit_policy_tree=null','_show(message)','tree.quit()')
          and ordered(function(desktop,"_show"),'_notice.text=message','_notice.visible=not message.is_empty()')
          and ordered(function(desktop,"_request_close"),'_quit_requested=_current_policy_tree()!=null','_stop_now("",false)'))
    check("actual_node_brake_checks_identity_processing_motion_and_keyboard",
          ordered(function(src,"_same_world_input_braked"),'world.get("player")!=player','world.get("controls")!=controls',
                  'player.is_physics_processing()','controls.is_processing_input()','controls.is_processing()',
                  'keyboard_keys','keys.is_empty()','movement.is_zero_approx()'))

class FixtureNode:
    """Portable state handles for executing the literal bounded runner guard; not native nodes."""
    def __init__(self,parent=None,inside=False,**values):
        self.parent=parent
        self.inside=inside
        self.values=values
        self.valid=True
    def get(self,key):
        return self.values.get(key)
    def call(self,key):
        return self.values.get(key)
    def get_parent(self):
        return self.parent
    def is_inside_tree(self):
        return self.inside

class FixtureLabel(FixtureNode):
    text=""
    visible=False
    def is_visible_in_tree(self):
        return self.visible and self.inside

class FixtureViewport(FixtureNode):
    queued=True
    def is_queued_for_deletion(self):
        return self.queued

class FixtureWorld(FixtureNode):
    pass

class FixtureWeakRef:
    def __init__(self,member):
        self.member=member
    def get_ref(self):
        return self.member

class DestroyedHandle:
    def __getattribute__(self, key):
        raise AssertionError("finalize read a destroyed scene handle")

def projection(src,name,params,assigned=()):
    """Translate only the exact checked guard bodies; any new syntax fails for re-review."""
    source=function(src,name)
    colon=source.index(") -> void:\n")
    lines=[]
    for s in source[colon+len(") -> void:\n"):].replace("\\\n"," ").splitlines():
        if not s.strip() or s.lstrip().startswith("#"):
            continue
        # Restricted language subset for the two authored guards only.
        s=re.sub(r"(\blet |\bvar )([a-z_][a-z_0-9]*): [A-Za-z_]+ =",r"\2 =",s)
        s=re.sub(r"(\bfor [A-Za-z_][A-Za-z_0-9]*): [A-Za-z_]+ in",r"\1 in",s)
        s=re.sub(r"\b([a-z_][a-z_0-9]*) is (Label|SubViewport|Node3D|Node)\b",r"isinstance(\1,\2)",s)
        s=re.sub(r"\b([A-Za-z_][A-Za-z_0-9.]*)\.is_empty\(\)",r"(not \1)",s)
        for old,new in (("true","True"),("false","False"),("null","None")):
            s=re.sub(r"\b"+old+r"\b",new,s)
        lines.append(s)
    prefix="def replay("+params+"):\n"+("\tglobal "+", ".join(assigned)+"\n" if assigned else "")
    return compile(prefix+"\n".join(lines)+"\n","<exact pinned "+name+">","exec")

def separate_close_controls():
    _,raw=vf.locked()
    src=raw.decode()
    latch=projection(src,"_latch_owned_close","notice,saved_view,saved_world,saved_cp,boot,menu_generation,previous_quit,previous_back",
                     ("_owned_close_latched",))
    finalizer=projection(src,"_finalize","")
    def state_pair():
        calls=[]
        e=FixtureNode(inside=True,_phase="closed",_closing=False,_forward=False,_active_ticket=0,_quit_requested=False,
                      _quit_policy_tree=None,_boot_generation=90,_view_generation=30)
        notice=FixtureLabel(e,True)
        e.values["_notice"]=notice
        pane=FixtureViewport()
        world=FixtureWorld(pane)
        cp=FixtureNode(world,enabled=False)
        living=FixtureNode(world,save_enabled=False)
        residents=FixtureNode(world,save_enabled=False)
        world.values.update(life=living,village=residents)
        broker=FixtureNode(ticket=0,capability=None)
        e.values["_broker"]=broker
        ns={"__builtins__":{"isinstance":isinstance},"Node":FixtureNode,"Node3D":FixtureWorld,
            "Label":FixtureLabel,"SubViewport":FixtureViewport,
            "is_instance_valid":lambda node:isinstance(node,FixtureNode) and node.valid,
            "_entry_guard":lambda:True,"_owned_close_latched":False,"_waiting_close":True,"_started":True,
            "_variant":"new-close","_entry":e,"_audit":{"isolated":1},"_details":{"synchronous_close_writers_held":True},
            "_profile_snapshot":lambda:{"isolated":1},"auto_accept_quit":True,"quit_on_go_back":False,
            "_finished":False,"_emit":lambda *row:calls.append(row)}
        args=[notice,FixtureWeakRef(pane),FixtureWeakRef(world),FixtureWeakRef(cp),89,29,True,False]
        return ns,args,e,pane,world,cp,living,residents,broker,calls
    def execute_latch(ns,args):
        exec(latch,ns)
        ns["replay"](*args)
        return ns["_owned_close_latched"] and ns["_details"].get("owned_close_cleanup_latched_while_live") is True
    ns,args,*rest=state_pair()
    check("literal_live_latch_guard_accepts_exact_detached_owned_world_state",execute_latch(ns,args))
    check("literal_live_latch_primitive_report_has_exact_scope",
          ns["_details"]["close_witness_contract"]=="live_notice_gate_before_quit")
    # Godot 4.6.3 has already destroyed the root. No dereference may occur.
    ns["_entry"]=DestroyedHandle()
    ns["current_scene"]=DestroyedHandle()
    ns["root"]=DestroyedHandle()
    exec(finalizer,ns)
    ns["replay"]()
    check("literal_finalizer_accepts_latched_primitive_after_root_was_destroyed",
          rest[-1]==[(True,"new_read_only_close_observation")] and ns["_details"]["owned_close_reached_engine_finalize"] is True)
    ns,args,e,detached_view,*_=state_pair()
    detached_view.queued=False
    check("literal_latch_refuses_exact_detached_view_not_queued_for_deletion",not execute_latch(ns,args))
    for field,val in (("_phase","closing"),("_closing",True),("_forward",True),("_active_ticket",7),
                      ("_quit_requested",True),("_quit_policy_tree",object()),("_boot_generation",91),("_view_generation",31),
                      ("_menu",object()),("_receiver",object()),("_checkpoint",object()),("_world",object()),
                      ("_screen",object()),("_underlying",object())):
        ns,args,e,*_=state_pair()
        e.values[field]=val
        check("literal_latch_refuses_live_state"+field,not execute_latch(ns,args))
    for field,val in (("_waiting_close",False),("_started",False),("_variant","admitted-pause"),
                      ("_entry_guard",lambda:False),("auto_accept_quit",False),("quit_on_go_back",True),
                      ("_profile_snapshot",lambda:{"isolated":2})):
        ns,args,*_=state_pair()
        ns[field]=val
        check("literal_latch_refuses_observer_state_"+field,not execute_latch(ns,args))
    for label,attrs in (("wrong_label_owner",{"parent":None}),("detached_label",{"inside":False}),
                         ("parent_hidden_but_locally_visible",{"visible":True}),("showing_unrelated_notice",{"text":"hold"}),
                         ("freed_label",{"valid":False})):
        ns,args,*_=state_pair()
        for key,value in attrs.items(): setattr(args[0],key,value)
        check("literal_latch_refuses_"+label,not execute_latch(ns,args))
    for name,idx,k,v in (("view_not_removed",3,"inside",True),("view_reparented",3,"parent",object()),
                         ("world_not_detached",4,"inside",True),("checkpoint_still_live",5,"inside",True),
                         ("checkpoint_writer_armed",5,"enabled",True),("living_sidecar_writer_armed",6,"save_enabled",True),
                         ("resident_sidecar_writer_armed",7,"save_enabled",True),
                         ("broker_ticket_survives",8,"ticket",7),("broker_capability_survives",8,"capability",object())):
        payload=state_pair()
        ns,args=payload[:2]
        member=payload[idx]
        if k in ("inside","parent"): setattr(member,k,v)
        else: member.values[k]=v
        check("literal_latch_refuses_"+name,not execute_latch(ns,args))
    for name,updates in (("no_scene_latch",{"_owned_close_latched":False}),
                         ("late_save_namespace_change",{"_profile_snapshot":lambda:{"isolated":2}}),
                         ("unrelated_finalization",{"_waiting_close":False}),("missing_fixture_init",{"_started":False})):
        ns,args,*rest=state_pair()
        check("positive_precursor_"+name,execute_latch(ns,args))
        ns.update(updates)
        ns["_entry"]=DestroyedHandle()
        exec(finalizer,ns)
        ns["replay"]()
        check("literal_finalizer_refuses_"+name,rest[-1]==[(False,"no_complete_exact_graphical_new_observation")])

def stage_mutations(t,stage,peer,hydration):
    m=t/"isolated_mutable_copy"
    shutil.copytree(stage,m)
    run=lambda st=m,p=peer,h=hydration:cli("source-check",*args_for(st,p,h))
    a=m/"project/game/lr103_desktop/desktop_entry.gd"
    original=a.read_bytes()
    a.write_bytes(original.replace(b"extends Control",b"extends Nontrol",1))
    state("concrete_changed_same_length_entry",run(),1,"physical stage source mismatch")
    a.write_bytes(original)
    a.chmod(0o755)
    state("same_bytes_wrong_mode_entry",run(),1,"physical stage source mismatch")
    a.chmod(0o644)
    a.unlink()
    a.symlink_to(stage/"project/game/lr103_desktop/desktop_entry.gd")
    state("symlink_to_exact_original_refused",run(),1,"nonregular staged source")
    a.unlink()
    a.write_bytes(original)
    for media in (vf.REQUIRED[0],"assets/characters/player_arms.glb"):
        path=m/"project"/media
        path.parent.mkdir(exist_ok=True,parents=True)
        path.write_bytes(b"placeholder cannot count as source\n")
        state("placeholder_added_"+path.name,run(),1,"physical stage incomplete")
        path.unlink()
        if path.parent not in {p.parent for p in (m/"project").rglob("*") if p.is_file()}:
            path.parent.rmdir()
    install=m/"project"/vf.RUNNER
    install.parent.mkdir(exist_ok=True)
    install.write_bytes((HERE/vf.RUNNER).read_bytes())
    state("runner_not_installed_into_stock_source",run(),1,"physical stage incomplete")
    install.unlink()
    if not any(install.parent.iterdir()):
        install.parent.rmdir()
    (m/"foreign").write_bytes(b"unexpected top-level artifact\n")
    state("root_must_equal_receipt_triple",run(),1,"exact source-only stage root")
    (m/"foreign").unlink()
    edit=m/"assembly-receipt.json"
    pristine=edit.read_bytes()
    edit.write_bytes(pristine+b"\n")
    state("old_or_edited_receipt_unsupported",run(),1,"stage receipts differ")
    edit.write_bytes(pristine)
    alias=t/"aliased_stage"
    alias.symlink_to(m,target_is_directory=True)
    state("aliased_stage_root_refused",run(st=alias),1,"absent or aliased")
    fake_peer=t/"peer.json"
    fake_peer.write_bytes(peer.read_bytes()+b"\n")
    state("nonexact_independent_peer_refused",run(p=fake_peer),1,"source peer receipt not exact")
    fake_hyd=t/"hydration.json"
    fake_hyd.write_text('{"native_ready":true,"real_output_bytes_verified":true}')
    state("self_asserted_hydration_refused",run(h=fake_hyd),1,"unexpected hydration source review")
    pkg=t/"modified_package"
    (pkg/"qa").mkdir(parents=True)
    for n in ("fixture.lock.json","verify_fixture.py",vf.RUNNER):
        shutil.copyfile(HERE/n,pkg/n)
    r=pkg/vf.RUNNER
    original=r.read_bytes()
    r.write_bytes(original.replace(b"extends SceneTree",b"extends SceneTrxx",1))
    state("runner_bytes_pin_refused",cli("source-check",*args_for(stage,peer,hydration),cwd=pkg),1,"source drift")
    r.write_bytes(original)
    lock=pkg/"fixture.lock.json"
    lock.write_bytes(lock.read_bytes()+b"\n")
    state("runner_input_lock_drift_refused",cli("source-check",*args_for(stage,peer,hydration),cwd=pkg),1,"exact source fixture lock")
    state("isolated_stage_restoration_byte_exact",run(),0,"SOURCE_ONLY_FIXTURE_ACCEPTANCE_HELD")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stage",required=True,type=Path)
    p.add_argument("--stage-peer",required=True,type=Path)
    p.add_argument("--hydration-source",required=True,type=Path)
    a=p.parse_args()
    args=args_for(a.stage,a.stage_peer,a.hydration_source)
    before=cli("source-check",*args)
    state("exact_source_only_835_source_bytes",before,0,"SOURCE_ONLY_FIXTURE_ACCEPTANCE_HELD")
    s=json.loads(before.stdout)
    check("exact_source_and_reproducible_size",s["project_files"]==835 and s["project_bytes"]==23822169 and s["stage_tree"]==vf.TREE)
    check("five_distinct_hard_graphics_not_installed",set(s["required_visuals"])==set(vf.REQUIRED) and
          all(v=="MISSING_EXACT_APPROVED_GENERATED_BYTES" for v in s["required_visuals"].values()))
    check("source_never_means_native_or_continue",s["native_accepted"] is False and s["engine_executed"] is False and
          s["native_carrier_or_seat_admitted"] is False and s["continue_terminal_HOLD"] is True and s["runner_installed"] is False)
    state("surface_native_admission_hold",cli("admission",*args),2,"HOLD_NO_VISUALS_NO_SEAT_NO_NATIVE")
    state("no_default_fallback_when_source_inputs_missing",cli("source-check"),1,"requires exact stage")
    check_source_fragments(a.stage/"project")
    separate_close_controls()
    with tempfile.TemporaryDirectory(prefix="orom-lr103-fixture-unit-") as folder:
        t=Path(folder)
        check_transcripts(t)
        stage_mutations(t,a.stage,a.stage_peer,a.hydration_source)
    after=cli("source-check",*args)
    check("untouched_original_before_after_reverified",after.returncode==0 and after.stdout==before.stdout)
    check("distinct_control_ids",len(set(CASES))==len(CASES))
    print(json.dumps({"schema":"orom.lr103.desktop-new-source-controls/1","controls":len(CASES),
                      "names":CASES,"godot_executed":False,"native_accepted":False,
                      "source_report_sha256":hashlib.sha256(before.stdout).hexdigest()},sort_keys=True,indent=2))
    return 0

if __name__=="__main__":
    raise SystemExit(main())

