#!/usr/bin/env python3
"""Rebuild narrow exact #90 startup-input overlay as text. Never applies it."""
import argparse
import difflib
import hashlib
import json
from pathlib import Path
import sys

ROOT=Path(__file__).resolve().parent
TARGETS=("game/main.gd","game/product_world.gd")
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"

def need(ok,why):
    if not ok:
        raise ValueError(why)

def fingerprints(raw):
    return len(raw),hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest(),hashlib.sha256(raw).hexdigest()

def preimages(root):
    lock=json.loads((ROOT/"preimages.json").read_bytes())
    need(lock["commit"]==BASE and lock["tree"]==TREE,"wrong exact source")
    folder=root.resolve(strict=True)
    files={}
    for name,pin in lock["sources"].items():
        p=folder/name
        need(p.resolve(strict=True)==p and p.is_file(),"non-stationary preimage: "+name)
        raw=p.read_bytes()
        need(fingerprints(raw)==tuple(pin),"preimage changed: "+name)
        files[name]=raw.decode("utf-8")
    return files

def rewrite(path,old,edits):
    result=old
    for a,b in edits:
        need(result.count(a)==1,path+" missing unique prerequisite: "+a)
        result=result.replace(a,b,1)
    return result

MAIN_API = "\n## Held startup is an exact local capability, armed on a fully detached Main.\n## It does not admit checkpoint writes and never opens a world for menu LAN.\nfunc prepare_startup_input(intent: String, ticket: int, canonical_path: String, slot_proof: String,\n\t\towner_capability: RefCounted, detached_checkpoint: Node = null,\n\t\tresident_guard: Callable = Callable()) -> bool:\n\tif is_inside_tree() or get_parent()!=null or is_node_ready() or initialized:\n\t\treturn false\n\tvar owner_id: int = owner_capability.get_instance_id() if is_instance_valid(owner_capability) else 0\n\tif not _startup_input.arm(intent, ticket, canonical_path, slot_proof, owner_id):\n\t\treturn false\n\tif _startup_input.phase == InputGate.LOBBY_ONLY:\n\t\tif detached_checkpoint != null:\n\t\t\t_startup_input.invalidate()\n\t\t\treturn false\n\t\t_startup_capability = owner_capability\n\t\treturn true\n\tif not _startup_detached_checkpoint_ok(detached_checkpoint) or not resident_guard.is_valid():\n\t\t_startup_input.invalidate()\n\t\treturn false\n\t_startup_capability = owner_capability\n\t_startup_checkpoint = detached_checkpoint\n\t_startup_resident_guard = resident_guard\n\treturn true\n\nfunc startup_input_is_managed() -> bool:\n\treturn _startup_input.managed()\n\nfunc startup_input_status() -> String:\n\treturn _startup_input.phase\n\nfunc _startup_detached_checkpoint_ok(node: Node) -> bool:\n\treturn is_instance_valid(node) and not node.is_inside_tree() and node.get_parent()==null \\\n\t\tand not node.is_node_ready() and node.get_script()==WorldSave and node.has_method(\"managed_startup_status\") \\\n\t\tand node.has_method(\"holds_managed_solo_input\") and node.has_method(\"setup\") \\\n\t\tand node.managed_startup_status()==\"armed\" and node.get(\"path\")==_startup_input.slot and node.get(\"enabled\")==false\n\nfunc _startup_checkpoint_bound() -> bool:\n\treturn is_instance_valid(_startup_checkpoint) and world_save==_startup_checkpoint and world_save.get_parent()==self \\\n\t\tand world_save.is_inside_tree() and world_save.get_script()==WorldSave and world_save.get(\"path\")==_startup_input.slot\n\nfunc _startup_read_only() -> bool:\n\treturn _startup_checkpoint_bound() and world_save.get(\"enabled\")==false and world_save.holds_managed_solo_input() \\\n\t\tand is_instance_valid(life) and life.get(\"save_enabled\")==false \\\n\t\tand is_instance_valid(village) and village.get(\"save_enabled\")==false\n\nfunc _startup_lan_role() -> String:\n\tif not is_instance_valid(products) or products.get_parent()!=self or not is_instance_valid(products.lan) \\\n\t\tor not products.startup_auxiliary_services_deferred():\n\t\treturn \"\"\n\tif products.lan.state != \"offline\" or products.lan.get(\"_enet\")!=null or products.lan.is_connected_session():\n\t\treturn \"not_offline\"\n\treturn \"offline\"\n\nfunc _startup_hold_nodes(force_reset: bool = false) -> void:\n\tvar reset: bool = force_reset\n\tif is_instance_valid(player):\n\t\treset = reset or player.enabled or player.is_physics_processing()\n\t\tplayer.enabled = false\n\t\tplayer.set_physics_process(false)\n\tif is_instance_valid(controls):\n\t\treset = reset or controls.enabled or controls.is_processing_input() or controls.is_processing()\n\t\tcontrols.enabled = false\n\t\tcontrols.set_process_input(false)\n\t\tcontrols.set_process(false) # Stock deferred touch/hold presses also stop.\n\tif reset:\n\t\tif is_instance_valid(player): player.reset_motion()\n\t\tif is_instance_valid(controls): controls.reset_input()\n\nfunc startup_hold_input_if_needed() -> bool:\n\tif not startup_input_is_managed():\n\t\treturn false\n\tif _startup_input.phase == InputGate.ADMITTED:\n\t\tvar checkpoint_state: String = world_save.managed_startup_status() if _startup_checkpoint_bound() else \"\"\n\t\tif _startup_input.continued_binding(_startup_lan_role(), checkpoint_state, _startup_checkpoint_bound(), _startup_read_only()):\n\t\t\treturn false\n\t\t_startup_input.invalidate() # No implicit reopen after session/receiver changes.\n\t_startup_hold_nodes()\n\treturn true\n\nfunc _startup_resident_before_attach(node: Node, kind: String) -> bool:\n\tif _startup_input.phase != InputGate.HELD or not is_instance_valid(node) or not _startup_resident_guard.is_valid():\n\t\treturn false\n\tvar accepted: Variant = _startup_resident_guard.call(node, kind)\n\treturn accepted is bool and accepted and _startup_input.phase == InputGate.HELD and node.get_parent()==null \\\n\t\tand not node.is_inside_tree() and not node.is_node_ready() and node.get(\"save_enabled\")==false\n\nfunc _startup_attach_owned_checkpoint() -> bool:\n\tif _startup_input.phase != InputGate.HELD or not _startup_detached_checkpoint_ok(_startup_checkpoint):\n\t\treturn false\n\tworld_save = _startup_checkpoint\n\tworld_save.name = \"WorldCheckpoint\"\n\tadd_child(world_save)\n\tif _startup_input.phase != InputGate.HELD or not _startup_checkpoint_bound() \\\n\t\tor world_save.managed_startup_status()!=\"armed\" or world_save.get(\"enabled\")!=false:\n\t\treturn false\n\tworld_save.setup(self)\n\treturn _startup_input.phase == InputGate.HELD and _startup_read_only() and world_save.managed_startup_status()==\"held\"\n\nfunc admit_startup_input(owner_capability: RefCounted, ticket: int, canonical_path: String, slot_proof: String,\n\t\texpected_checkpoint: Node, verified_outcome: String) -> bool:\n\t# Local owner invokes this once on actual matching placement or restored checkpoint.\n\t# This function never calls admit_managed_solo or upgrades read-only storage.\n\tif _startup_input.phase != InputGate.HELD or not initialized or not is_inside_tree() \\\n\t\tor owner_capability == null or owner_capability != _startup_capability \\\n\t\tor expected_checkpoint != _startup_checkpoint or not _startup_checkpoint_bound() or not _startup_read_only() \\\n\t\tor not is_instance_valid(player) or not is_instance_valid(controls) or not is_instance_valid(products) \\\n\t\tor _application_paused or not _application_focused or products._paused:\n\t\treturn false\n\t_startup_hold_nodes(true)\n\tvar locked: bool = not player.enabled and not controls.enabled and not player.is_physics_processing() \\\n\t\tand not controls.is_processing_input() and not controls.is_processing()\n\tif not _startup_input.admit(ticket, canonical_path, slot_proof, owner_capability.get_instance_id(),\n\t\t\t_startup_lan_role(), world_save.managed_startup_status(), verified_outcome, _startup_checkpoint_bound(),\n\t\t\tlocked, _startup_read_only()):\n\t\treturn false\n\tproducts._update_input()\n\tif startup_hold_input_if_needed():\n\t\treturn false\n\tplayer.set_physics_process(_startup_player_physics)\n\tcontrols.set_process_input(_startup_touch_input)\n\tcontrols.set_process(_startup_touch_process)\n\treturn true\n\nfunc cancel_startup_input(owner_capability: RefCounted, ticket: int) -> bool:\n\tif owner_capability == null or owner_capability != _startup_capability \\\n\t\tor not _startup_input.cancel(ticket, owner_capability.get_instance_id()):\n\t\treturn false\n\t_startup_hold_nodes(true)\n\tif is_instance_valid(products): products.startup_park_phone_input()\n\treturn true\n"
PRODUCT_API = "\nfunc startup_park_phone_input() -> void:\n\t_phone_focus_pending = false\n\t_clear_pending_hand()\n\tif not is_instance_valid(phone):\n\t\treturn\n\tif not _startup_phone_parked:\n\t\t_startup_phone_input = phone.is_processing_input()\n\t\t_startup_phone_parked = true\n\tphone.set_process_input(false)\n\nfunc startup_restore_phone_input() -> bool:\n\t# No delayed/direct helper call may bypass the owning Main's authenticated state.\n\tif not is_instance_valid(game) or not game.has_method(\"startup_input_status\") \\\n\t\tor not game.has_method(\"startup_hold_input_if_needed\"):\n\t\treturn false\n\tif game.startup_input_status()!=\"admitted\" or game.startup_hold_input_if_needed():\n\t\tif _startup_phone_parked and is_instance_valid(phone): phone.set_process_input(false)\n\t\treturn false\n\tif not _startup_phone_parked or not is_instance_valid(phone):\n\t\treturn false\n\tphone.set_process_input(_startup_phone_input)\n\t_startup_phone_parked = false\n\treturn true\n\nfunc _startup_managed_view() -> bool:\n\treturn is_instance_valid(game) and game.has_method(\"startup_input_is_managed\") and game.startup_input_is_managed()\n\nfunc startup_auxiliary_services_deferred() -> bool:\n\treturn _startup_managed_view() and is_instance_valid(lan) and lan is ManagedOfflineStatus \\\n\t\tand lan.get_parent()==self and phone==null\n\nfunc _startup_blocks_input() -> bool:\n\tif is_instance_valid(game) and game.has_method(\"startup_hold_input_if_needed\") and game.startup_hold_input_if_needed():\n\t\tstartup_park_phone_input()\n\t\treturn true\n\treturn false\n"
MANAGED_STATUS = "class ManagedOfflineStatus extends Node:\n\t# Main/Checkpoint/SharedObjects need an observer, not a transport or a profile.\n\tsignal status_changed(state: String, detail: String)\n\tsignal peer_left(peer_id: int)\n\tvar state: String:\n\t\tget: return \"offline\"\n\tvar microphone_enabled: bool:\n\t\tget: return false\n\tvar _enet: Variant:\n\t\tget: return null\n\tvar peers: Dictionary:\n\t\tget: return {}\n\tvar player_states: Dictionary:\n\t\tget: return {}\n\tvar seat_owners: Dictionary:\n\t\tget: return {}\n\tfunc is_connected_session() -> bool: return false\n\tfunc is_host() -> bool: return false\n\tfunc local_peer_id() -> int: return 0\n"

def transform_main(old):
    return rewrite(TARGETS[0],old,[
        ('const ProductWorld = preload("res://game/product_world.gd")\n',
         'const ProductWorld = preload("res://game/product_world.gd")\nconst InputGate = preload("res://game/lr102_startup_input_gate.gd")\n'),
        ('var _application_focused := true\n',
         'var _application_focused := true\nvar _startup_input = InputGate.new()\nvar _startup_capability: RefCounted\n'
         'var _startup_checkpoint: Node\nvar _startup_resident_guard := Callable()\nvar _startup_player_physics := false\n'
         'var _startup_touch_input := false\nvar _startup_touch_process := false\n'),
        ('\nfunc _ready() -> void:\n\tvisual_test',
         '\n'+MAIN_API.strip('\n')+'\n\nfunc _ready() -> void:\n'
         '\tif startup_input_is_managed() and (_startup_input.phase != InputGate.HELD or not _startup_detached_checkpoint_ok(_startup_checkpoint)):\n'
         '\t\treturn # Invalid or LAN-only opt-in never instantiates a Main world.\n\tvisual_test'),
        ('\tplayer.water_height=Rural.water_height\n\tadd_child(player)\n\tvar avatar',
         '\tplayer.water_height=Rural.water_height\n\tif startup_input_is_managed(): player.enabled = false\n'
         '\tadd_child(player)\n\tif startup_input_is_managed():\n\t\t_startup_player_physics = player.is_physics_processing()\n'
         '\t\t_startup_hold_nodes()\n\tvar avatar'),
        ('\tcontrols=Controls.new()\n\tlayer.add_child(controls)\n\tcontrols.action_requested',
         '\tcontrols=Controls.new()\n\tif startup_input_is_managed(): controls.enabled = false\n'
         '\tlayer.add_child(controls)\n\tif startup_input_is_managed():\n\t\t_startup_touch_input = controls.is_processing_input()\n'
         '\t\t_startup_touch_process = controls.is_processing()\n\t\t_startup_hold_nodes()\n\tcontrols.action_requested'),
        ('\tlife.save_enabled=not smoke_test and not android_test and not inspection\n\tadd_child(life)',
         '\tif startup_input_is_managed():\n\t\tif not _startup_resident_before_attach(life,"living_world"):\n'
         '\t\t\t_startup_input.invalidate()\n\t\t\tlife.free()\n\t\t\tlife = null\n\t\t\treturn\n'
         '\telse:\n\t\tlife.save_enabled=not smoke_test and not android_test and not inspection\n\tadd_child(life)'),
        ('\tvillage.save_enabled=not smoke_test and not android_test and not inspection\n\tadd_child(village)',
         '\tif startup_input_is_managed():\n\t\tif not _startup_resident_before_attach(village,"village_residents"):\n'
         '\t\t\t_startup_input.invalidate()\n\t\t\tvillage.free()\n\t\t\tvillage = null\n\t\t\treturn\n'
         '\telse:\n\t\tvillage.save_enabled=not smoke_test and not android_test and not inspection\n\tadd_child(village)'),
        ('\trural_world.set_render_camera_sources(get_viewport(),products.phone.camera_viewport)\n',
         '\tif startup_input_is_managed():\n\t\trural_world.set_render_camera_sources(get_viewport())\n'
         '\telse:\n\t\trural_world.set_render_camera_sources(get_viewport(),products.phone.camera_viewport)\n'),
        ('\tworld_save=WorldSave.new();world_save.name="WorldCheckpoint";add_child(world_save);world_save.setup(self)\n',
         '\tif startup_input_is_managed():\n\t\tif not _startup_attach_owned_checkpoint():\n'
         '\t\t\t_startup_input.invalidate()\n\t\t\treturn\n\telse:\n'
         '\t\tworld_save=WorldSave.new();world_save.name="WorldCheckpoint";add_child(world_save);world_save.setup(self)\n'),
        ('func _handle_action(action:StringName) -> void:\n\tif products!=null',
         'func _handle_action(action:StringName) -> void:\n\tif startup_hold_input_if_needed(): return\n\tif products!=null'),
        ('func _toggle_settings() -> void:\n\tsettings_panel.visible',
         'func _toggle_settings() -> void:\n\tif startup_hold_input_if_needed(): return\n\tsettings_panel.visible'),
        ('\tcontrols.enabled=not settings_panel.visible\n\tcontrols.reset_input()\n\tplayer.enabled=not settings_panel.visible\n',
         '\tif startup_input_is_managed():\n\t\tcontrols.reset_input()\n\t\tif is_instance_valid(products): products._update_input()\n\t\treturn\n'
         '\tcontrols.enabled=not settings_panel.visible\n\tcontrols.reset_input()\n\tplayer.enabled=not settings_panel.visible\n'),
        ('func _interaction_performed(kind:StringName,target:Node3D) -> void:\n\tif kind in',
         'func _interaction_performed(kind:StringName,target:Node3D) -> void:\n\tif startup_hold_input_if_needed(): return\n\tif kind in'),
        ('func _rural_service_requested(site_id:String,actor:Node3D) -> void:\n\tif rural_life',
         'func _rural_service_requested(site_id:String,actor:Node3D) -> void:\n\tif startup_hold_input_if_needed(): return\n\tif rural_life'),
        ('func _save_settings() -> void:\n\tif smoke_test or android_test or inspection: return',
         'func _save_settings() -> void:\n\tif startup_input_is_managed() or smoke_test or android_test or inspection: return'),
        ('\tif what in [NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_WM_CLOSE_REQUEST]:\n\t\tif products!=null',
         '\tif what in [NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_WM_CLOSE_REQUEST]:\n'
         '\t\tif startup_hold_input_if_needed(): return\n\t\tif products!=null'),
    ])

def transform_product(old):
    # Keep producer initialization literally intact in the separate default branch.
    start='\tlan = Lan.new()\n'
    end='\tgame.controls.context_pressed.connect(game.interaction.capture_context_target)\n'
    need(old.count(start)==1 and old.count(end)==1,"exact auxiliary context missing")
    a=old.index(start); b=old.index(end,a)
    legacy=old[a:b]
    parked=('\tif _startup_managed_view():\n\t\tlan = ManagedOfflineStatus.new()\n'
            '\t\tlan.name = "ManagedOfflineStatus"\n\t\tadd_child(lan)\n'
            '\telse:\n\t\t_setup_legacy_handheld_and_lan()\n')
    return rewrite(TARGETS[1],old,[
        (legacy,parked),
        ('func handle_action(action: StringName) -> bool:', 'func _setup_legacy_handheld_and_lan() -> void:\n'+legacy+'\nfunc handle_action(action: StringName) -> bool:'),
        ('var game\n', MANAGED_STATUS+'\nvar game\n'),
        ('var _phone_focus_pending := false\n','var _phone_focus_pending := false\n'
         'var _startup_phone_parked := false\nvar _startup_phone_input := false\n'),
        ('\nfunc setup(owner_game: Node3D) -> void:\n','\n'+PRODUCT_API.strip('\n')+'\n\nfunc setup(owner_game: Node3D) -> void:\n'),
        ('func handle_action(action: StringName) -> bool:\n\tif not _ready_complete: return false',
         'func handle_action(action: StringName) -> bool:\n\tif _startup_blocks_input(): return true\n\tif not _ready_complete: return false'),
        ('func _process(_delta: float) -> void:\n\tif _ready_complete and _client()',
         'func _process(_delta: float) -> void:\n\tif _startup_blocks_input(): return\n\tif _ready_complete and _client()'),
        ('func _try_phone_focus() -> void:\n\tif not _ready_complete',
         'func _try_phone_focus() -> void:\n\tif _startup_blocks_input(): return\n\tif not _ready_complete'),
        ('func _phone_state(_open: bool, focused: bool) -> void:\n\tif not _open',
         'func _phone_state(_open: bool, focused: bool) -> void:\n\tif _startup_blocks_input(): return\n\tif not _open'),
        ('func _update_input() -> void:\n\tif game==null: return\n',
         'func _update_input() -> void:\n\tif game==null or _startup_blocks_input(): return\n'),
        ('func _physics_process(delta: float) -> void:\n\tif not _ready_complete: return\n\t_update_input()',
         'func _physics_process(delta: float) -> void:\n\tif not _ready_complete or _startup_blocks_input(): return\n\t_update_input()'),
        ('func _can_start_session() -> String:\n\tif game.get("rural_life")',
         'func _can_start_session() -> String:\n'
         '\tif is_instance_valid(game) and game.has_method("startup_input_is_managed") and game.startup_input_is_managed():\n'
         '\t\treturn "Ҳуҷраи гурӯҳиро аз менюи оғоз кушоед."\n\tif game.get("rural_life")'),
    ])

def transformed(files):
    return {TARGETS[0]:transform_main(files[TARGETS[0]]),TARGETS[1]:transform_product(files[TARGETS[1]])}

def diff(files,output):
    return "".join("".join(difflib.unified_diff(files[k].splitlines(True),output[k].splitlines(True),
                         "a/"+k,"b/"+k)) for k in TARGETS)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--source",choices=TARGETS,help="emit one patched source instead of unified diff")
    flags=p.parse_args()
    files=preimages(flags.stock)
    output=transformed(files)
    sys.stdout.write(output[flags.source] if flags.source else diff(files,output))

if __name__=="__main__":
    main()
