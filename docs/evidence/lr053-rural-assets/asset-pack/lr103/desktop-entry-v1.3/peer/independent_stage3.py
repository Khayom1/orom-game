#!/usr/bin/env python3
"""Independent verified source, desktop launch/refusal seams and fake-object tests."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

SEAM="1bc522a9421edb3344678c4e5cafb115a7292a416e7a81ef00b3055a4eb2b744"
ENGINE="4f8181c19b15117bfcc95e54c350b43b36d2cca9a7c171b2d646fcdf92f88fe8"
PHYSICAL="892870cd7192a6f9a6053c210ff5d827b86c45c47754caeaf13f018fb3f4a62c"
PREDICATES="cdf0e70bdd7a86d375cb3eee7663346b1ca16cf00daec90de6ceb0e273ffc58d"
V11_SHA=(
"6b04c114c15f0b349f13e1c6dd9bf84505064212c69c055b7f2458d0abc82099","b1cf83afe2548a050b7da95ee5d190c5765b7c576715e72e2d3d04e5270c3a7c",
"cc2cff17da8bd873e70aaa1fd8bdc7fcc251c398acb43b60a88dd097674432dd","48a572c15c2c619328dee4546b6ec17dfc2ca248bf3f92ba2846ebd45dd4c3a6",
"3da519c630798e45ee37ca36991282c64647b2a435b5964a50480dd69b357376","21e935291eb69e3ca9f740826177876718f3d92bfda09c0ccf909b83872432c2",
"679e3dfaf499d5179952e12e69047b2520fd6efdc6539871bed749dcdfd26488","9ac58000f51a76b8ba8529c7b37ac6d1e834d46a5ca0e70bf24e4de63c2907b2",
"18f0f0b0d29bbd676c70f666e341596d43dbedea15cda4687f2754d13d46a295",
)
V11_ROOTS=("c1e4c1c72913b1aa89153c081ee109d702c6d068","3bfdbae521945123e76bece1cb6a9db167d9901cdfb443501f2d21053eaa62f0",
           "0a458086f10e062a3a3d0e9cd9cadabe7098ae1c2d42ade803b362b444bbd41d")
V12_SHA=(
"f2962bfd0baac81d84c5c5ff67bdee72d29af2ef45ec8989f3ae7c98cac40c10","51f1279fd40dda406d6a780eba47bcea18276ede2e2c064c5f5ea3e9c9fd7c99",
"7645d9c8bfb6ff7f84fda5b10f1a26bed13086041e5671f65c808dafead9f0e9","9dc53789df678c7ae2165024eed7c88f2a26eca3524c93e0e2328edb0a2e96dc",
"ed21c62d50980e4ba2057d43ca98cd0b0a25d2ba3c9b033ea36914affd252007","1608045b9c09f0a18d7989dc6ace572f2c25bc23ca55125355f52c3741bffcc6",
"679e3dfaf499d5179952e12e69047b2520fd6efdc6539871bed749dcdfd26488","9ac58000f51a76b8ba8529c7b37ac6d1e834d46a5ca0e70bf24e4de63c2907b2",
"18f0f0b0d29bbd676c70f666e341596d43dbedea15cda4687f2754d13d46a295","e98d0fb50d23d1214e4a8172fbf53b74ac0698fd87b3dd5f5223023c4b26627a")
V12_ROOTS=("015bc749f71b75778f010636983174fc49edacef","86ebc6372a5cd940ac303ffc211a1d554800d425d881ed224573109c03cd1ae4",
           "43a24116c568719902de673e36ff7b397f0ee1a7a4b0cc1b3ae7b749c64e0f23")
NEXT_SHA=(
"f7b7ed4f7610b9004e43976bff92ba1f6281c1ce56f78ed8b11a6092d02254e2","6499307fbee4f27ce7b478daaa61459caf81cdbe574f2f90cb1a1362a2e2f6d1",
"038dfa6ee0dcf2c78174401e131f1c8de2b32e87c19a2d687ddd17d1e77acb81","4b05f45b09b49235cb5d509ba11a32f97a7cf7e636c016c2e35480ee8437c4f6",
"4c5c23f5612aa47ce53dce27f82440d1d30dca76b82640e74adaf991a9cf3bd3","8e9aa2aa70adb96cf1afc995e1c52198aab76871166b6c18c709f062810b4612",
"679e3dfaf499d5179952e12e69047b2520fd6efdc6539871bed749dcdfd26488","9ac58000f51a76b8ba8529c7b37ac6d1e834d46a5ca0e70bf24e4de63c2907b2",
"18f0f0b0d29bbd676c70f666e341596d43dbedea15cda4687f2754d13d46a295","e98d0fb50d23d1214e4a8172fbf53b74ac0698fd87b3dd5f5223023c4b26627a")
NEXT_ROOTS=("0c9a617ddb9370a54f001a933ec18acb758b7b3f","ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f",
            "0d2631604174fb91b4d379979493746b51475efc08eec4c57c99885df53d3c42")

def require(ok,msg):
    if not ok: raise ValueError(msg)

def sha(raw): return hashlib.sha256(raw).hexdigest()

def exact_module(p,h,n):
    p=Path(p).absolute()
    require(p.resolve()==p and p.is_file() and p.stat().st_size<65536,"unsafe source peer module")
    raw=p.read_bytes()
    require(sha(raw)==h,"exact peer module differs "+p.name)
    env={"__name__":n,"__file__":str(p)}
    exec(compile(raw,str(p),"exec"),env,env)
    return env

def appcheck(glue, stage, source, physical, cases, revised, cleanup, menu_safe):
    fn,ordered,contains=(glue[x] for x in ("function","ordered","contains"))
    ep,lp,bp=(physical[x] for x in ("ENTRY","LEASE","BROKER"))
    entry,lease,broker=(source[x].decode() for x in (ep,lp,bp))
    evidence={p:sha(stage[p][1]) for p in ("game/main.gd","game/player.gd","game/touch_controls.gd","game/product_world.gd","game/interaction.gd")}
    for p in evidence.keys()-{"game/main.gd"}:
        require(not re.search(rb'\bInput\s*\.',stage[p][1]),"global singleton route in exact gameplay controls "+p)
    raw_main=stage["game/main.gd"][1]
    require(re.findall(rb'\bInput\.([a-z_]+)\(',raw_main)==[b"parse_input_event",b"flush_buffered_events"],
            "unexpected global Main Input route")
    contains(fn(stage["game/player.gd"][1],"_physics_process"),"if not enabled:", "controls.movement()", "controls.consume_look()")
    contains(fn(stage["game/touch_controls.gd"][1],"_input"),"if not enabled:", "keyboard_keys[code] = key.pressed")
    contains(fn(stage["game/touch_controls.gd"][1],"reset_input"),"deferred_presses.clear()", "keyboard_keys.clear()")
    ordered(fn(entry,"_mount_hidden"),"_receiver.reserve_ticket", "WorldSave.new()", "_receiver.arm_checkpoint_before_attach",
        "MainScene.instantiate()", "_receiver.arm_detached_main_before_mount", "SubViewport.new()",
        "_underlying.own_world_3d=true","_underlying.handle_input_locally=true","_underlying.gui_disable_input=true",
        "_screen.visible=false", "_sink_is_held()", "_underlying.add_child(_world)", "_receiver.bind_held_scene")
    ordered(fn(entry,"_physics_process"),"_receiver.step_held_solo_boot()", '"ready_input_still_held"', '"pairing"',
        "_broker.held_grant()", "_receiver.commit_held_solo_pair(grant)", "_accepted_outcome", "_sink_is_held()",
        "guard_live_read_only_entry", '_phase="admitted"', "_menu.hide()", "Engine.get_process_frames()+1")
    ordered(fn(entry,"_sync_menu_receipt"),"captured_menu","_menu_window={","_matching_menu_events=0",
        'call("present_launch_result"',"_matching_menu_events==1","generation==_view_generation","_sink_is_held()")
    ordered(fn(entry,"_input"),"_runtime_binding_valid()", "guard_live_read_only_entry()", "set_input_as_handled()",
        "_inside_forward=true", "push_input(event,true)", "_inside_forward=false")
    ordered(fn(entry,"_stop_now"),"_forward=false", "_boot_generation+=1", "_view_generation+=1",
        '"cancel_startup_input"', "PROCESS_MODE_DISABLED", '_checkpoint.set("enabled",false)',
        "_underlying.gui_disable_input=true", "_broker.retire()", "_dispose.call_deferred")
    require(entry.count("push_input(event,true)")==1 and "SubViewportContainer.new(" not in entry
            and "Input.parse_input_event(" not in entry and "change_scene_to_" not in entry,
            "unexpected alternate Stage3 child ingress")
    for name in (ep,lp,bp,physical["RECEIVER"]):
        code="\n".join(x for x in stage[name][1].decode().splitlines() if not x.lstrip().startswith("#"))
        require(not re.search(r'\badmit_managed_solo\s*\(|FileAccess\.WRITE\b|\b(?:save_now|save_memory)\s*\(',code),
                "candidate directly crosses held writer gates")
    for name,p,token in (("save_now","game/world_save.gd","Boot.may_save_disk"),
            ("save_memory","game/living_world.gd","not save_enabled"),
            ("save_memory","game/village_residents.gd","not save_enabled"),
            ("_save_settings","game/main.gd","startup_input_is_managed()")):
        contains(fn(stage[p][1],name),token)
    ordered(fn(broker,"consume_held_solo_pair"),"_owner_pin","held_entry_input_sink_active","_live(pin)","_pair_consumed=true")
    ordered(fn(broker,"commit_solo_menu_once"),"_owner_pin","_live(pin)","held_entry_input_sink_active","_menu_consumed=true",
            "_menu_commit.call","_live(pin)","held_entry_input_sink_active","world_entry_approved")
    raw=cases["input_cases"](entry)
    require(raw["pairing_tail"]==["root_handled"] and raw["admitted_barrier"]==["root_handled"]
            and raw["receiver_revoked"]==["root_handled","park"] and raw["back_edge"]==["root_handled","park_and_reopen"]
            and raw["fresh_key"]==raw["fresh_pointer"]==["root_handled","child_forward_local"],
            "actual input branch did not guard manual sink")
    out={"exact_actual_input_branches_on_fakes":raw,"historical_input_sources_sha256":evidence,
         "managed_ordinary_player_uses_local_controls_not_global_Input":True,
         "checkpoint_both_residents_and_Main_settings_held":True,
         "explicit_opt_in_menu_fixture_settings_only_not_universal_profile_immutability":True}
    if not revised:
        out["known_binding_faults"]=cases["v1_cases"](entry,lease)
        return out
    require(raw["closing_tail"]==["root_handled"],"closing tail can reach old menu")
    out["sole_scene_and_foreground_source_cases"]=cases["v11_binding_cases"](entry)
    out["pending_source_cases"]=cases["v11_pending"](entry)
    contains(fn(entry,"_notification"),"NOTIFICATION_APPLICATION_PAUSED","NOTIFICATION_APPLICATION_FOCUS_OUT","_revoke_on_foreground_loss")
    contains(fn(entry,"_ready"),"not _owns_entire_root()", "physics_frame.connect(_guard_before_tree_frame)",
             "process_frame.connect(_guard_before_tree_frame)", "tree_changed.connect(_on_root_topology_changed)")
    contains(fn(lease,"open_from_desktop"),"not h.continue_proof_sha256.is_empty()")
    contains(fn(broker,"formulate_request"),'kind!=&"new_game"')
    require("continue-proof.json" not in lease and '"valid"' not in fn(broker,"probe")
            and re.search(r'\n\treturn \{\}',fn(broker,"attest_restored_solo_checkpoint"))
            and "native_restored_exact" not in fn(broker,"attest_restored_solo_checkpoint"),
            "Continue can accept stale or unbound witness")
    ordered(fn(entry,"_mount_hidden"),"_same_pending", "critical_sources_current()", "MainScene.instantiate()",
            "scene.get_script()!=MainScript", "_same_pending", "critical_sources_current()", "_underlying.add_child(_world)",
            "_same_pending")
    ordered(fn(lease,"_verify_critical_sources"),"for path: String in CRITICAL","_bounded_bytes",
            "HashingContext.HASH_SHA256","_critical_pins[path]")
    ordered(fn(entry,"_stop_now"),"_forward=false", "_menu.process_mode=Node.PROCESS_MODE_DISABLED", "_menu.hide()",
            "_underlying.gui_disable_input=true")
    out["continue_terminal_held_no_witness_issued"]=True
    if cleanup:
        ordered(fn(entry,"_current_policy_tree"),"_quit_policy_tree==null or not _owns_entire_root()", "return null",
                "_quit_policy_tree.get_ref()", "saved!=get_tree()", "return null", "return saved")
        disposed=fn(entry,"_dispose")
        ordered(disposed,'_phase="closed"', "_current_policy_tree()", "if tree==null:", "return",
             "tree.auto_accept_quit", "tree.quit_on_go_back", "if wants_quit and _owns_entire_root() and get_tree()==tree:", "tree.quit()")
        ordered(fn(entry,"_exit_tree"),"_current_policy_tree()", "if tree!=null:", "tree.auto_accept_quit", "tree.quit_on_go_back")
        ordered(fn(entry,"_request_close"),"_quit_requested=_current_policy_tree()!=null","_stop_now")
        ordered(fn(entry,"_mount_hidden"),"var scene: Node = MainScene.instantiate()", "not is_instance_valid(scene)",
                "if is_instance_valid(scene)", "scene.free()", "_boot_failed", "return")
        m=fn(entry,"_show_menu")
        ordered(m,"var view: Node = MenuScene.instantiate()", "not is_instance_valid(view)", "if is_instance_valid(view)",
                "view.free()", "return", "add_child(_menu)", 'get("_startup_ready")!=true',
                '_menu.set("_startup_ready",false)')
        out["detached_cleanup_before_scene_tree_flag_access"]=True
        out["captured_scene_policy_on_fake_trees"]=cases["captured_policy_cases"](entry)
        out["actual_failed_menu_prefix_on_fake_nodes"]=cases["failed_menu_cases"](entry)
        fixture="qa/lr103_desktop_pending_detach.gd"
        require(fixture in source and fixture not in stage,"detached fixture imported into live source stage")
        test=source[fixture].decode()
        ordered(fn(test,"_run"),"OROM_LR103_DESKTOP_FIXTURE_CASE","change_scene_to_file(ENTRY)", "await scene_changed",
             '_click(menu,"confirm_new")','old.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)',
             "get_root().remove_child(old)", "current_scene=successor", "deferred_old_cleanup_done_without_successor_policy_or_quit")
        out["native_detach_fixture_source_unmounted"]=sha(source[fixture])
        menu_null = m[m.index("var view: Node = MenuScene.instantiate()"):m.index("var menu_store:")]
        menu_decl = m[m.index("var menu_store:"):m.index("_menu=view")]
        if menu_safe:
            contains(menu_null,"_stop_now")
            contains(menu_decl,"_stop_now")
            menu_cases=out["actual_failed_menu_prefix_on_fake_nodes"]
            require(menu_cases["none"]==[] and menu_cases["obsolete_nonmenu_call"]==[] and
                menu_cases["already_closing"]==[] and menu_cases["late_lost_scope"]==["park_restore"] and
                menu_cases["null_menu"]==["park_restore"] and
                all(menu_cases[k]==["free_owned_valid_detached_view","park_restore"]
                    for k in ("unrelated_script","invalid_namespace","store_missing")),
                "exact failed Menu path lacks scoped cleanup")
            out["failed_menu_install_uses_owned_policy_cleanup"]=True
        else:
            require('_phase="closed"' in menu_null and '_phase="closed"' in menu_decl and "_stop_now" not in menu_null
                    and "_stop_now" not in menu_decl, "expected exact v1.2 Menu null closure gap differs")
            out["known_failed_menu_install_leaves_global_quit_disabled"]=True
    else:
        disposed=fn(entry,"_dispose")
        before=disposed[:disposed.index("get_tree().auto_accept_quit")]
        require("_owns_entire_root()" not in before and "is_inside_tree()" not in before,"known v1.1 deferred gap differs")
        out["known_detached_disposal_dereferences_tree"]=True
    return out

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for p in ("peer-driver","stock-git","foundation","primary","guards","arbiter","receiver","candidate","stage","engine-source"):
        ap.add_argument("--"+p,type=Path,required=True)
    ap.add_argument("--revision",choices=("v1","v1.1","v1.2","current"),required=True)
    ap.add_argument("--superseded",type=Path)
    opt=ap.parse_args()
    d=Path(__file__).resolve().parent
    g=exact_module(opt.peer_driver,SEAM,"seam")
    e=exact_module(d/"engine_source_guard.py",ENGINE,"primary_engine")["verify"](opt.engine_source)
    p=exact_module(d/"physical_stage3.py",PHYSICAL,"physical_readback")
    x=exact_module(d/"entry_exact_predicates.py",PREDICATES,"source_cases")
    stock=g["public_stock"](opt.stock_git)
    foundation,_=g["stock_and_foundation"](stock,opt.foundation,opt.primary,opt.guards)
    parent,_=g["exact_seam"](stock,foundation,opt.arbiter)
    ordered_paths=("README.md","stage3.py","test_stage3.py","entry.lock.json","desktop-source-receipt.json",
                   p["ENTRY"],p["SCENE"],p["LEASE"],p["BROKER"],"qa/lr103_desktop_pending_detach.gd")
    pins=p["V1_PINS"] if opt.revision=="v1" else dict(zip(ordered_paths,V11_SHA if opt.revision=="v1.1" else V12_SHA if opt.revision=="v1.2" else NEXT_SHA))
    roots=(p["V1_TREE"],p["V1_MANIFEST"],p["V1_PHYSICAL"]) if opt.revision=="v1" else (
        V11_ROOTS if opt.revision=="v1.1" else V12_ROOTS if opt.revision=="v1.2" else NEXT_ROOTS)
    cand=p["frozen"](g["source_file"],opt.candidate,pins)
    overlay=p["resolve_inputs"](g,cand,opt.receiver)
    files,binding=p["readback"](g,opt.stage,parent,cand,overlay,*roots)
    source=appcheck(g,files,cand,p,x,opt.revision!="v1",opt.revision in ("v1.2","current"),opt.revision=="current")
    result={"revision":opt.revision,"physical":binding,"app_source":source,"engine_primary_revision":e["commit"],
            "native":False,"engine_executed":False,"real_save_profile_access":False,"APK_CI_PR":False,
            "proof_level":"exact isolated source and narrow fake-node predicate checks only"}
    if opt.superseded:
        old=p["frozen"](g["source_file"],opt.superseded,p["V1_PINS"])
        result["superseded_v1_faults"]=x["v1_cases"](old[p["ENTRY"]].decode(),old[p["LEASE"]].decode())
    sys.stdout.buffer.write(g["jsonbytes"](result))
if __name__=="__main__":
    try: main()
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as e:
        print("REFUSE: "+str(e),file=sys.stderr)
        sys.exit(2)
