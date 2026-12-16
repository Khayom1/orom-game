#!/usr/bin/env python3
"""Rebuild the exact #90 held WorldCheckpoint integration patch, never activate it."""
import argparse, difflib, hashlib, sys
from pathlib import Path

PREIMAGE_BLOB="18066e9479863defd7d6a8700a25ba9ec8f45153"
PREIMAGE_SHA256="4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb"

def source(stock):
    p=stock/"game/world_save.gd"
    data=p.read_bytes()
    if hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()!=PREIMAGE_BLOB or hashlib.sha256(data).hexdigest()!=PREIMAGE_SHA256:
        raise ValueError("refuse changed WorldCheckpoint preimage; reconcile separately")
    return data.decode("utf-8")

def transform(raw):
    out=raw
    def replace(old,new):
        nonlocal out
        if out.count(old)!=1: raise ValueError("one exact context required: "+old)
        out=out.replace(old,new,1)
    replace('const Rural=preload("res://game/rural_layout.gd")\n',
            'const Rural=preload("res://game/rural_layout.gd")\nconst Boot=preload("res://game/managed_checkpoint_policy.gd")\n')
    replace('var _restore_deadline:=0\n\nfunc setup(owner_game: Node3D) -> void:\n\tgame=owner_game\n',
            '''var _restore_deadline:=0
var _boot_phase := Boot.LEGACY
var _boot_intent := ""
var _boot_path := ""

# Invoke while detached, before Main's add_child/setup. Invalid input is a
# consumed attempt: subsequent setup cannot silently take the legacy path.
func prepare_managed_start(intent: String, selected_path: String) -> bool:
	if _boot_phase != Boot.LEGACY or game != null:
		return false
	_boot_phase = Boot.REJECTED
	enabled = false
	if get_parent() != null or is_inside_tree() or is_node_ready():
		return false
	if not Boot.intent_path_valid(intent, selected_path):
		return false
	_boot_intent = intent
	_boot_path = selected_path
	path = selected_path
	_boot_phase = Boot.ARMED
	return true

func _managed_bound() -> bool:
	return is_instance_valid(game) and game.is_inside_tree() and game.get("world_save") == self and is_instance_valid(game.player) and is_instance_valid(game.controls)

func _managed_role() -> String:
	if not _managed_bound() or not is_instance_valid(game.products) or not is_instance_valid(game.products.lan):
		return ""
	return str(game.products.lan.state)

func _managed_path_matches() -> bool:
	return _managed_bound() and path == _boot_path and Boot.canonical(_boot_path)

func _managed_start_locked() -> bool:
	return _managed_bound() and enabled == false and game.player.get("enabled") == false and game.controls.get("enabled") == false

func _lock_managed_start_movement() -> void:
	if _managed_bound():
		game.player.enabled = false
		game.controls.enabled = false
		game.controls.reset_input()

func _setup_managed(owner_game: Node3D) -> void:
	if _boot_phase != Boot.ARMED:
		return
	enabled = false
	_boot_phase = Boot.REJECTED
	if not is_instance_valid(owner_game) or get_parent() != owner_game:
		return
	game = owner_game
	if not _managed_bound() or not is_instance_valid(game.products) or not is_instance_valid(game.products.lan):
		return
	_lock_managed_start_movement()
	if game.inspection or game.smoke_test or game.android_test:
		return
	game.products.lan.status_changed.connect(_session_changed)
	_boot_phase = Boot.HELD
	var role := _managed_role()
	_remote = role in ["connecting", "connected"]
	if Boot.role_revokes_startup(_boot_phase, _boot_intent, role):
		_block_managed_start("startup_role_not_offline")

func _discard_revoked_restore(reason: String) -> void:
	last_error = reason
	_loading_backup = false
	_restore_blocked = true
	_pending = {}
	_pending_stops.clear()

func _block_managed_start(reason: String) -> void:
	_boot_phase = Boot.BLOCKED
	enabled = false
	_discard_revoked_restore(reason)
	_lock_managed_start_movement()

# The menu/lobby owner supplies a fresh selected-slot metadata result while
# holding exclusive slot authority. Existence never substantiates a valid save:
# untouched stock header, checksum, schema and terrain restoration must succeed.
func start_managed_continue(verified_path: String, slot_status: String) -> bool:
	if not Boot.may_start_continue(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches() and verified_path == _boot_path, slot_status):
		return false
	_boot_phase = Boot.DECODING
	_load_checkpoint()
	if _boot_phase != Boot.DECODING:
		return false
	if _pending.is_empty():
		_block_managed_start(_disk_error if not _disk_error.is_empty() else "startup_no_valid_checkpoint")
		return false
	_boot_phase = Boot.APPLYING
	return true

# Called only by the managed startup owner. For New the village adapter must
# have returned its real full-ray-and-capsule "place_once" for this same ticket.
# For Continue restoration must already have completed in this actual receiver.
# The caller, not WorldCheckpoint, opens movement after a successful return.
func admit_managed_solo(verified_path: String, witness: String) -> bool:
	if not Boot.may_admit(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches() and verified_path == _boot_path, not _pending.is_empty(), witness):
		return false
	_boot_phase = Boot.ADMITTED
	_elapsed = 0.0
	# A recoverable backup with occupied quarantine remains read-only, just
	# like the original checkpoint writer. Restored-world admission is separate.
	enabled = _disk_error.is_empty() and not _restore_blocked
	return true

func managed_startup_status() -> String:
	return _boot_phase

# Merge-time composition must put this before every ProductWorld/Main input
# writer. Dedicated LAN input ownership belongs to the lobby, not this gate.
func holds_managed_solo_input() -> bool:
	return _boot_phase != Boot.LEGACY and _boot_phase != Boot.ADMITTED and _boot_intent != "lan_guest" and _boot_intent != "lan_host"

func setup(owner_game: Node3D) -> void:
	if _boot_phase != Boot.LEGACY:
		_setup_managed(owner_game)
		return
	game=owner_game
''')
    replace('func _load_checkpoint() -> void:\n\tvar primary:=FileAccess.file_exists(path)\n',
            '''func _load_checkpoint() -> void:
	if _boot_phase != Boot.LEGACY and not Boot.may_read_disk(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches()):
		return
	var primary:=FileAccess.file_exists(path)
''')
    replace('\t_pending_stops.clear()\n\tgame.player.enabled=true\n\nfunc restore_state',
            '''	_pending_stops.clear()
	if _boot_phase != Boot.LEGACY and _boot_phase != Boot.ADMITTED:
		_block_managed_start(reason)
	elif _boot_phase == Boot.LEGACY or Boot.may_resume_player(_boot_phase, _managed_role()):
		game.player.enabled=true

func restore_state''')
    replace('func restore_state(value: Dictionary) -> bool:\n\tif not _valid(value):last_error="invalid_world_state";return false\n\tgame.products.prepare_world_restore()\n\t_pending=value.duplicate(true)\n',
            '''func restore_state(value: Dictionary) -> bool:
	if _boot_phase != Boot.LEGACY and not Boot.may_queue_or_apply(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches(), true):
		return false
	if not _valid(value):last_error="invalid_world_state";return false
	game.products.prepare_world_restore()
	if _boot_phase == Boot.DECODING:
		# prepare_world_restore can synchronously emit phone-focus signals.
		_lock_managed_start_movement()
	if _boot_phase != Boot.LEGACY and not Boot.may_queue_or_apply(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches(), true):
		return false
	_pending=value.duplicate(true)
''')
    replace('func _finish_restore() -> void:\n\tvar value:=_pending\n',
            '''func _finish_restore() -> void:
	if _boot_phase != Boot.LEGACY and (_pending.is_empty() or not Boot.may_queue_or_apply(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches(), false)):
		return
	var value:=_pending
''')
    replace('\tgame.player.reset_motion();game.player.enabled=true\n',
            '''	game.player.reset_motion()
	if _boot_phase == Boot.LEGACY or Boot.may_resume_player(_boot_phase, _managed_role()):
		game.player.enabled=true
''')
    replace('\t_loading_backup=false\n\nfunc _process(delta: float) -> void:\n\tif not _pending.is_empty():\n',
            '''	_loading_backup=false
	if _boot_phase == Boot.APPLYING:
		_lock_managed_start_movement()
		if Boot.may_queue_or_apply(_boot_phase, _boot_intent, _managed_role(), _managed_start_locked(), _managed_path_matches(), false):
			_boot_phase = Boot.RESTORED
		else:
			_block_managed_start("startup_binding_changed")

func _process(delta: float) -> void:
	if _boot_phase != Boot.LEGACY:
		if Boot.role_revokes_startup(_boot_phase, _boot_intent, _managed_role()):
			_block_managed_start("startup_authority_changed")
			return
		if _boot_phase == Boot.APPLYING:
			if not _managed_start_locked() or not _managed_path_matches() or _pending.is_empty():
				_block_managed_start("startup_binding_changed")
				return
		elif _boot_phase != Boot.ADMITTED:
			return
		elif not _pending.is_empty() and (not Boot.memory_role(_managed_role()) or not _managed_path_matches()):
			_discard_revoked_restore("restore_authority_changed")
			return
	if not _pending.is_empty():
''')
    replace('func save_now() -> Error:\n\tif not _disk_error.is_empty():',
            '''func save_now() -> Error:
	if _boot_phase != Boot.LEGACY and not Boot.may_save_disk(_boot_phase, _managed_role(), _managed_path_matches()):
		return ERR_UNAVAILABLE
	if not _disk_error.is_empty():''')
    replace('func _session_changed(state:String,_detail:String) -> void:\n\tvar remote:=state in ["connecting","connected"]\n',
            '''func _session_changed(state:String,_detail:String) -> void:
	var remote:=state in ["connecting","connected"]
	if _boot_phase != Boot.LEGACY:
		if _boot_phase != Boot.ADMITTED:
			_remote = remote
			if Boot.role_revokes_startup(_boot_phase, _boot_intent, state):
				_block_managed_start("startup_authority_changed")
			return
		if remote and not _pending.is_empty():
			_discard_revoked_restore("restore_authority_changed")
''')
    replace('func _notification(what:int) -> void:\n\tif what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and enabled:save_now()\n',
            '''func _notification(what:int) -> void:
	if _boot_phase != Boot.LEGACY and not Boot.may_save_disk(_boot_phase, _managed_role(), _managed_path_matches()):
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and enabled:save_now()
''')
    return out

def unified(raw, out):
    return "".join(difflib.unified_diff(raw.splitlines(True),out.splitlines(True),
                                       "a/game/world_save.gd","b/game/world_save.gd"))

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--stock",required=True,type=Path)
    p.add_argument("--output",choices=("patch","source"),default="patch")
    a=p.parse_args()
    raw=source(a.stock)
    out=transform(raw)
    sys.stdout.write(out if a.output=="source" else unified(raw,out))
if __name__=="__main__":
    main()
