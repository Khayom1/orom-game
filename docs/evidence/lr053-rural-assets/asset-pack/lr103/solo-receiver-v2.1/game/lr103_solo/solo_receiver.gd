extends RefCounted
## Inert LR-103 Solo receiver; exact J1 #90 adapters are composed by the owner.
## Only an owned arbiter may release movement. No direct FileAccess, sockets,
## Main/ProductWorld patch, external writer, or scene mounting in this script.
const Policy = preload("res://game/lr103_solo/solo_receiver_policy.gd")
const Village = preload("res://game/village_start_adapter.gd")
const Legacy = preload("res://game/lr103_legacy/legacy_relationships_bridge.gd")
const HEAD := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const PIN_FIELDS := ["slot", "path", "intent", "mode", "ui_ticket", "ticket", "profile_scope", "root_id", "lease_id", "epoch", "slot_proof"]
const STORAGE_FIELDS := ["classification", "checkpoint_name", "checkpoint_sha256", "relationship",
	"artifact_sha256", "retained_households", "native_checkpoint_validated", "read_only", "continuity_bound"]
const MAX_BOOT_MS := 36000

var _state := Policy.COLD
var _reason := ""
var _pin: Dictionary = {}
var _storage: Dictionary = {}
var _broker: Object
var _owner_capability: RefCounted
var _prepared_main: WeakRef
var _mounted_parent: WeakRef
var _mounted_tree: WeakRef
var _scene_lost := false
var _checkpoint: Node
var _boot_game: Node3D
var _village := Village.new()
var _legacy := Legacy.new()
var _busy := false
var _in_owner_call := false
var _entered_at := 0
var _witness := ""
var _used_pair := false
var _applied_relation := false
var _release_id := ""

static func _hex(value: Variant, minimum: int, maximum: int) -> bool:
	if not value is String or value.length() < minimum or value.length() > maximum:
		return false
	for i in value.length():
		if not value.substr(i, 1) in "0123456789abcdef":
			return false
	return true

static func _projection(value: Dictionary, fields: Array) -> Dictionary:
	var out := {}
	for name in fields:
		if not value.has(name):
			return {}
		out[name] = value[name]
	return out

static func _typed_pin(pin: Dictionary) -> bool:
	if pin.size() != PIN_FIELDS.size() or not pin.get("slot") is String or not pin.get("path") is String:
		return false
	if not pin.get("intent") is String or not pin.get("mode") is String or not pin.get("ui_ticket") is int or not pin.get("epoch") is int:
		return false
	if pin.ui_ticket <= 0 or pin.epoch <= 0 or Policy.slot_path(pin.slot) == "" or pin.path != Policy.slot_path(pin.slot):
		return false
	if not _hex(pin.get("slot_proof"), 64, 64):
		return false
	for key in ["ticket", "profile_scope", "root_id", "lease_id"]:
		if not _hex(pin.get(key), 32, 64):
			return false
	return true

static func _typed_storage(value: Dictionary, pin: Dictionary) -> bool:
	if value.size() != STORAGE_FIELDS.size() or not value.get("classification") is String or not value.get("relationship") is String:
		return false
	for key in ["retained_households", "native_checkpoint_validated", "read_only", "continuity_bound"]:
		if not value.get(key) is bool:
			return false
	if not value.read_only or value.continuity_bound:
		return false # v2 arbiter must remain read-only even after admitting input.
	if not Policy.matching_storage(pin.intent, value.classification, value.relationship, value.retained_households, value.native_checkpoint_validated):
		return false
	var choice: Variant = value.get("checkpoint_name")
	var digest: Variant = value.get("checkpoint_sha256")
	var artifact: Variant = value.get("artifact_sha256")
	if not choice is String or not digest is String or not artifact is String:
		return false
	if pin.intent == "new":
		return choice == "" and digest == "" and artifact == "" and value.read_only and not value.continuity_bound
	var base: String = pin.path.trim_prefix("user://")
	if choice not in [base, base + ".bak"] or not _hex(digest, 64, 64):
		return false
	if value.relationship == "committed" and not _hex(artifact, 64, 64):
		return false
	if value.relationship == "none_proven" and artifact != "":
		return false
	return value.read_only and not value.continuity_bound

func _owner_alive() -> bool:
	if not is_instance_valid(_broker) or _pin.is_empty() or _in_owner_call or _state == Policy.BLOCKED:
		return false
	_in_owner_call = true
	var live: Variant = _broker.call("inspect_current_solo_reservation", _pin.duplicate(true))
	_in_owner_call = false
	if not live is Dictionary or live.get("source_head") != HEAD or live.get("role") != "offline" or live.get("owner_capability") != _owner_capability:
		return false
	if not live.get("exclusive") is bool or live.exclusive != true or not live.get("untouched") is bool or live.untouched != true:
		return false
	var live_pin := _projection(live, PIN_FIELDS)
	var live_storage := _projection(live, STORAGE_FIELDS)
	return _typed_pin(live_pin) and live_pin == _pin and _typed_storage(live_storage, _pin) and live_storage == _storage

func reserve_ticket(request: Dictionary, broker: Object) -> String:
	if _state != Policy.COLD or _busy or _in_owner_call:
		return "hold_already_selected"
	if not is_instance_valid(broker) or not broker.has_method("reserve_solo_ticket") or not broker.has_method("inspect_current_solo_reservation") or not broker.has_method("consume_held_solo_pair") or not broker.has_method("commit_solo_menu_once") or not broker.has_method("held_entry_input_sink_active"):
		return _fail("hold_owner_unavailable")
	if not request.get("intent") is String or not request.get("mode") is String or not request.get("slot") is String:
		return _fail("hold_untyped_ticket")
	if not request.get("role") is String or not request.get("ui_ticket") is int or not request.get("preserve_previous") is bool:
		return _fail("hold_untyped_ticket")
	if request.ui_ticket <= 0 or not _hex(request.get("ticket"), 32, 64) or not request.get("epoch") is int or request.epoch <= 0:
		return _fail("hold_untyped_ticket")
	if not _hex(request.get("profile_scope"), 32, 64) or not Policy.intent_allows(request.intent, request.mode, request.role, request.slot, request.preserve_previous):
		return _fail("hold_unapproved_solo_intent")
	_busy = true
	_broker = broker
	# Broker atomically acquires selected private root/slot. UI cannot choose a
	# raw path or make a claim about file existence, compatible save or legacy.
	var expected := {"intent":request.intent, "mode":request.mode, "slot":request.slot, "path":Policy.slot_path(request.slot),
		"ui_ticket":request.ui_ticket, "ticket":request.ticket, "epoch":request.epoch, "profile_scope":request.profile_scope}
	var reserved: Variant = _broker.call("reserve_solo_ticket", expected.duplicate(true))
	_busy = false
	if not reserved is Dictionary or not reserved.get("owner_capability") is RefCounted:
		return _fail("hold_slot_reservation")
	_owner_capability = reserved.owner_capability
	_pin = _projection(reserved, PIN_FIELDS)
	_storage = _projection(reserved, STORAGE_FIELDS)
	if not _typed_pin(_pin) or not _typed_storage(_storage, _pin):
		return _fail("hold_slot_preflight")
	# Recompute verified UI fields after calling broker; do not use a mutable
	# Dictionary that a synchronous integration callback could change.
	if _projection(_pin, expected.keys()) != expected:
		return _fail("hold_ticket_mismatch")
	_busy = true
	var active := _owner_alive()
	_busy = false
	if not active:
		return _fail("hold_changed_reservation")
	_entered_at = Time.get_ticks_msec()
	_state = Policy.RESERVED
	return "reserved_held"

func arm_checkpoint_before_attach(checkpoint: Node) -> String:
	if _state == Policy.ADMITTED or _state == Policy.BLOCKED:
		return "hold_closed"
	if _busy or _in_owner_call:
		return "hold_reentrant"
	if _state != Policy.RESERVED or not is_instance_valid(checkpoint) or checkpoint.get_parent() != null or checkpoint.is_inside_tree() or checkpoint.is_node_ready():
		return _fail("hold_bad_detached_checkpoint")
	var script: Script = checkpoint.get_script()
	if script == null or script.resource_path != "res://game/world_save.gd" or not checkpoint.has_method("prepare_managed_start"):
		return _fail("hold_unexpected_checkpoint")
	if not _owner_alive() or _expired():
		return _fail("hold_changed_reservation")
	_checkpoint = checkpoint
	if checkpoint.call("prepare_managed_start", _pin.intent, _pin.path) != true or checkpoint.get("enabled") != false:
		return _fail("hold_checkpoint_arm")
	_state = Policy.ARMING
	return "checkpoint_detached_held"

func arm_detached_main_before_mount(game: Node3D) -> String:
	if _state != Policy.ARMING or _busy or _in_owner_call or _prepared_main != null:
		return "hold_main_arm_order"
	if not is_instance_valid(game) or game.get_parent() != null or game.is_inside_tree() or game.is_node_ready() or not game.has_method("prepare_startup_input"):
		return _fail("hold_missing_accepted_input_arbiter")
	if not _owner_alive() or _expired():
		return _fail("hold_expired_owner")
	_prepared_main = weakref(game)
	_busy = true
	var armed: Variant = game.call("prepare_startup_input", _pin.intent, _pin.ui_ticket, _pin.path, _pin.slot_proof,
		_owner_capability, _checkpoint, Callable(self, "arm_resident_before_attach"))
	_busy = false
	if not armed is bool or armed != true:
		return _fail("hold_input_arbiter_arm")
	return "main_read_only_armed"

func arm_resident_before_attach(actor: Node3D, kind: String) -> bool:
	if _state != Policy.ARMING or _busy or _in_owner_call or _prepared_main == null:
		return false
	if not _owner_alive() or _expired() or not _village.lock_resident_sidecar_before_attach(actor, kind):
		_fail("hold_resident_sidecar_arm")
		return false
	return true

func bind_held_scene(game: Node3D) -> String:
	if _state == Policy.ADMITTED or _state == Policy.BLOCKED:
		return "hold_closed"
	if _busy or _in_owner_call:
		return "hold_reentrant"
	if _state != Policy.ARMING or not is_instance_valid(game) or not is_instance_valid(_checkpoint) or _prepared_main == null or _prepared_main.get_ref() != game or game.get("world_save") != _checkpoint or _checkpoint.get_parent() != game or not game.is_inside_tree() or not _checkpoint.is_inside_tree() or not is_instance_valid(game.get_parent()):
		return _fail("hold_bind_order")
	_boot_game = game
	_mounted_parent = weakref(game.get_parent())
	_mounted_tree = weakref(game.get_tree())
	game.tree_exiting.connect(_record_scene_departure, CONNECT_ONE_SHOT)
	_checkpoint.tree_exiting.connect(_record_scene_departure, CONNECT_ONE_SHOT)
	if not _owner_alive() or not _scene_locks(true) or _expired() or _checkpoint.call("managed_startup_status") != "held":
		return _fail("hold_unowned_scene")
	_state = Policy.HELD
	return "scene_held"

func _record_scene_departure() -> void:
	# Permanent for this receiver, even if reattached between input guards.
	_scene_lost = true
	if is_instance_valid(_checkpoint):
		_checkpoint.set("enabled", false)

func _exact_mounted_binding() -> bool:
	if _scene_lost or not is_instance_valid(_boot_game) or not is_instance_valid(_checkpoint) or _mounted_parent == null or _mounted_tree == null:
		return false
	if not _boot_game.is_inside_tree() or not _checkpoint.is_inside_tree() or _mounted_parent.get_ref() != _boot_game.get_parent() or _mounted_tree.get_ref() != _boot_game.get_tree():
		return false
	if _checkpoint.get_tree() != _boot_game.get_tree() or _checkpoint.get_parent() != _boot_game or _boot_game.get("world_save") != _checkpoint or _checkpoint.get("path") != _pin.get("path"):
		return false
	if not _boot_game.has_method("_startup_checkpoint_bound") or not _boot_game.has_method("_startup_read_only") or not _boot_game.has_method("_startup_lan_role") or not _boot_game.has_method("startup_input_status"):
		return false
	return _boot_game.call("_startup_checkpoint_bound") == true and _boot_game.call("_startup_read_only") == true and _boot_game.call("_startup_lan_role") == "offline" and _village.has_checkpoint_only_resident_storage(_boot_game)

func _scene_locks(writer_off: bool) -> bool:
	if not _exact_mounted_binding() or _boot_game.call("startup_input_status") != "held":
		return false
	var player: Node = _boot_game.get("player")
	var controls: Node = _boot_game.get("controls")
	if not is_instance_valid(player) or not is_instance_valid(controls) or player.get("enabled") != false or controls.get("enabled") != false:
		return false
	if player.is_physics_processing() or controls.is_processing_input() or controls.is_processing():
		return false
	return not writer_off or _checkpoint.get("enabled") == false

func _entry_sink_is_held() -> bool:
	if not is_instance_valid(_broker) or not is_instance_valid(_owner_capability):
		return false
	var held: Variant = _broker.call("held_entry_input_sink_active", _pin.duplicate(true), _owner_capability)
	return held is bool and held

func _expired() -> bool:
	return Time.get_ticks_msec() - _entered_at > MAX_BOOT_MS

func _restored_storage() -> bool:
	if not _broker.has_method("attest_restored_solo_checkpoint"):
		return false
	var completed: Variant = _broker.call("attest_restored_solo_checkpoint", _pin.duplicate(true), _storage.duplicate(true), _checkpoint)
	if not completed is Dictionary or not completed.get("native_restored_exact") is bool or completed.native_restored_exact != true:
		return false
	var completed_pin := _projection(completed, PIN_FIELDS)
	return _typed_pin(completed_pin) and completed_pin == _pin and completed.get("checkpoint_name") == _storage.checkpoint_name and completed.get("checkpoint_sha256") == _storage.checkpoint_sha256

func _apply_relationships() -> bool:
	if _storage.relationship == "none_proven":
		return true
	if _storage.relationship != "committed" or not _broker.has_method("committed_solo_relationships"):
		return false
	# Only after the chosen WorldCheckpoint truly finished and held locks
	# persisted. This is the exact already-admitted private artifact.
	var proof: Variant = _broker.call("committed_solo_relationships", _pin.duplicate(true), _storage.duplicate(true))
	if not proof is Dictionary or proof.get("artifact_sha256") != _storage.artifact_sha256:
		return false
	var proof_pin := _projection(proof, PIN_FIELDS)
	if not _typed_pin(proof_pin) or proof_pin != _pin:
		return false
	var payload: Variant = proof.get("payload")
	if not payload is PackedByteArray or not _owner_alive() or not _scene_locks(true):
		return false
	var scope := {"intent":"continue", "role":"offline", "source_commit":HEAD,
		"authority_matched":true, "exclusive_lease":true, "checkpoint_restored":true,
		"slot":_pin.slot, "checkpoint_name":_storage.checkpoint_name, "checkpoint_sha256":_storage.checkpoint_sha256,
		"artifact_sha256":_storage.artifact_sha256, "active_ticket":_pin.ticket, "artifact_ticket":_pin.ticket,
		"profile_scope":_pin.profile_scope, "artifact_profile_scope":_pin.profile_scope, "root_id":_pin.root_id,
		"artifact_root_id":_pin.root_id, "lease_id":_pin.lease_id, "artifact_lease_id":_pin.lease_id,
		"epoch":_pin.epoch, "artifact_epoch":_pin.epoch}
	_applied_relation = _legacy.apply_committed_continue(_boot_game, scope, payload) == "relations_applied_once"
	return _applied_relation

func step_held_solo_boot() -> String:
	if _busy or _in_owner_call:
		return "hold_reentrant"
	if _state not in [Policy.HELD, Policy.APPLYING]:
		return "hold_step_order"
	if not _owner_alive() or not _scene_locks(true) or _expired():
		return _fail("hold_expired_or_replaced_owner")
	_busy = true
	var step := ""
	if _state == Policy.HELD and _pin.intent == "new":
		step = _village.start_from_locked_boot(_boot_game, "new", "create_distinct_new_slot")
	elif _state == Policy.HELD and _pin.intent == "continue":
		if _checkpoint.call("start_managed_continue", _pin.path, "checkpoint") == true:
			var used_backup: Variant = _checkpoint.get("_loading_backup")
			if used_backup is bool and used_backup == _storage.checkpoint_name.ends_with(".bak"):
				step = str(_checkpoint.call("managed_startup_status"))
	elif _state == Policy.APPLYING and _pin.intent == "continue":
		step = str(_checkpoint.call("managed_startup_status"))
		if step == "restored" and (not _restored_storage() or not _apply_relationships()):
			step = "hold_unproved_restored_relationships"
	var action := Policy.next_step(_state, _pin.intent, step, _owner_alive() and not _expired(), _scene_locks(false), _scene_locks(true))
	_busy = false
	if action == "wait":
		return "held_wait"
	if action == "restore_queued":
		_state = Policy.APPLYING
		return "held_restore_pending"
	if action == "new_ready" or action == "restore_ready":
		_witness = "place_once" if action == "new_ready" else "checkpoint_restored"
		_state = Policy.READY
		return "ready_input_still_held"
	return _fail("hold_solo_step_refused")

func commit_held_solo_pair(arbiter_grant: Dictionary) -> Dictionary:
	if _state == Policy.ADMITTED or _state == Policy.BLOCKED:
		return {"status":"hold_closed", "release_movement":false}
	if _busy or _in_owner_call:
		return {"status":"hold_reentrant", "release_movement":false}
	if _state != Policy.READY or _used_pair or _expired() or not _scene_locks(true) or not _owner_alive():
		return {"status":_fail("hold_release_order"), "release_movement":false}
	var grant_pin := _projection(arbiter_grant, PIN_FIELDS)
	if not _typed_pin(grant_pin) or grant_pin != _pin or not arbiter_grant.get("held_input_only") is bool or arbiter_grant.held_input_only != true:
		return {"status":_fail("hold_bad_release_pair"), "release_movement":false}
	var release_id: Variant = arbiter_grant.get("release_id")
	if not _hex(release_id, 32, 64) or arbiter_grant.get("witness") != _witness:
		return {"status":_fail("hold_bad_release_pair"), "release_movement":false}
	_used_pair = true
	_state = Policy.PAIRING
	_busy = true
	# Consume the outer arbiter authorization without releasing input. This
	# callable cannot transfer control or yield. This route never opens the writer.
	var accepted: Variant = _broker.call("consume_held_solo_pair", _pin.duplicate(true), release_id, _witness, _owner_capability)
	var permitted := Policy.release_allowed(Policy.READY, _pin.intent, _witness,
		_owner_alive() and _entry_sink_is_held() and not _expired(), _scene_locks(false), _scene_locks(true), accepted is bool and accepted,
		grant_pin == _pin, _storage.continuity_bound, _storage.read_only)
	if not permitted:
		_busy = false
		return {"status":_fail("hold_release_pair_revoked"), "release_movement":false}
	# Published exact InputGate v2 requires the WorldCheckpoint to remain
	# HELD/RESTORED and disabled before, during, and after admitting input.
	# Do not call WorldCheckpoint.admit_managed_solo in this source route.
	var expected_phase := "held" if _pin.intent == "new" else "restored"
	if _checkpoint.call("managed_startup_status") != expected_phase or not _boot_game.has_method("admit_startup_input"):
		_busy = false
		return {"status":_fail("hold_checkpoint_phase"), "release_movement":false}
	# Main's input processes can re-enable inside this exact call. External
	# hidden-world sink must remain active so no current/reentrant menu input
	# enters the staged world before the accepted menu signal is verified.
	var released: Variant = _boot_game.call("admit_startup_input", _owner_capability, _pin.ui_ticket, _pin.path,
		_pin.slot_proof, _checkpoint, _witness)
	if not released is bool or released != true or not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding() or _expired():
		_busy = false
		return {"status":_fail("hold_arbiter_commit_refused"), "release_movement":false}
	var event: Variant = _broker.call("commit_solo_menu_once", _pin.duplicate(true), release_id, _witness, _owner_capability)
	if not _exact_menu_approval(event, release_id) or not _entry_sink_is_held() or not _owner_alive() or not _actual_movement_released() or not _read_only_scene_binding() or _expired():
		_busy = false
		return {"status":_fail("hold_menu_commit_sink"), "release_movement":false}
	_release_id = release_id
	_state = Policy.ADMITTED
	_busy = false
	return {"status":"accepted", "release_movement":true, "binding":_pin.duplicate(true),
		"release_id":_release_id, "witness":_witness, "writer_eligible":false,
		"lift_external_entry_sink":true, "relationships_applied":_applied_relation}

func _exact_menu_approval(value: Variant, release_id: String) -> bool:
	if not value is Dictionary or value.get("event") != "world_entry_approved" or value.get("release_id") != release_id:
		return false
	if not value.get("committed") is bool or value.committed != true or value.get("owner_capability") != _owner_capability:
		return false
	var kind := "new_game" if _pin.intent == "new" else "continue_game"
	var approved_pin := _projection(value, PIN_FIELDS)
	return value.get("kind") == kind and _typed_pin(approved_pin) and approved_pin == _pin

func guard_live_read_only_entry() -> bool:
	# Composer calls this before every forward of input, and on owner/watch
	# invalidations; v2 Main does not by itself observe our external lease.
	if _busy or _in_owner_call or _state != Policy.ADMITTED:
		return false
	_busy = true
	var live := _owner_alive() and _read_only_scene_binding()
	_busy = false
	if not live:
		_fail("hold_entry_lease_revoked")
	return live

func _read_only_scene_binding() -> bool:
	if not _exact_mounted_binding() or _boot_game.call("startup_input_status") != "admitted" or _checkpoint.get("enabled") != false:
		return false
	var expected_phase := "held" if _pin.intent == "new" else "restored"
	return _checkpoint.call("managed_startup_status") == expected_phase

func _actual_movement_released() -> bool:
	if not _read_only_scene_binding():
		return false
	var player: Node = _boot_game.get("player")
	var controls: Node = _boot_game.get("controls")
	if not is_instance_valid(player) or not is_instance_valid(controls):
		return false
	# Preserve the exact arbiter's actual pre-hold processing defaults.
	return player.get("enabled") == true and controls.get("enabled") == true \
		and player.is_physics_processing() == _boot_game.get("_startup_player_physics") \
		and controls.is_processing_input() == _boot_game.get("_startup_touch_input") \
		and controls.is_processing() == _boot_game.get("_startup_touch_process")

func abort_held_solo() -> String:
	if _busy or _in_owner_call:
		return "hold_reentrant"
	if _state == Policy.ADMITTED:
		return "hold_use_normal_world_owner"
	return _fail("hold_cancelled_solo")

func _fail(reason: String) -> String:
	_state = Policy.BLOCKED
	_reason = reason
	if is_instance_valid(_checkpoint):
		_checkpoint.set("enabled", false)
		if _checkpoint.has_method("_block_managed_start"):
			_checkpoint.call("_block_managed_start", reason)
	var main: Variant = _prepared_main.get_ref() if _prepared_main != null else null
	if is_instance_valid(main) and is_instance_valid(_owner_capability) and _pin.has("ui_ticket") and main.has_method("cancel_startup_input"):
		main.call("cancel_startup_input", _owner_capability, _pin.ui_ticket)
	if is_instance_valid(_boot_game):
		var player: Node = _boot_game.get("player")
		var controls: Node = _boot_game.get("controls")
		if is_instance_valid(player):
			player.set("enabled", false)
		if is_instance_valid(controls):
			controls.set("enabled", false)
	return reason

func status() -> String:
	return _state
