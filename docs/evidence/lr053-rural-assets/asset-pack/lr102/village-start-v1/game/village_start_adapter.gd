extends RefCounted
## Optional LR-098 fresh-session seam. Not a menu, save implementation, or RPC.
## Instantiate one per boot. Call only from an owned, locked startup physics
## gate after J1 merge/review. Never arm on a pre-existing playable world.
const Policy = preload("res://game/village_start_policy.gd")
const Identity = preload("res://game/village_identity.gd")
const CHECKPOINT_NAME := "OROM-world-v2.save"
const CHECKPOINT_ROOT := "user://"
const LEGACY_LIFE_MEMORY := "orom-life.cfg"
const LEGACY_VILLAGE_MEMORY := "OROM-village.json"

var _placed := false
var _locked_life: Node3D
var _locked_village: Node3D

func lock_resident_sidecar_before_attach(actor: Node3D, kind: String) -> bool:
	if not is_instance_valid(actor) or actor.is_inside_tree() or actor.is_node_ready() or actor.get_parent() != null:
		return false
	var humans: Variant = actor.get("humans")
	if actor.get("player") != null or not humans is Array or not humans.is_empty():
		return false
	var script: Script = actor.get_script()
	if script == null or typeof(actor.get("save_enabled")) != TYPE_BOOL or not actor.has_method("save_memory"):
		return false
	if kind == "living_world" and script.resource_path == "res://game/living_world.gd" and _locked_life == null:
		actor.set("save_enabled", false)
		_locked_life = actor
		return true
	if kind == "village_residents" and script.resource_path == "res://game/village_residents.gd" and _locked_village == null:
		actor.set("save_enabled", false)
		_locked_village = actor
		return true
	return false

func has_checkpoint_only_resident_storage(game: Node3D) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(_locked_life) or not is_instance_valid(_locked_village):
		return false
	return game.get("life") == _locked_life and game.get("village") == _locked_village and _locked_life.get("save_enabled") == false and _locked_village.get("save_enabled") == false

static func _checkpoint_name(path: String, mode: String) -> String:
	if mode == "default":
		if path == CHECKPOINT_ROOT + CHECKPOINT_NAME:
			return CHECKPOINT_NAME
		return ""
	if mode != "create_distinct_new_slot" and mode != "continue_selected":
		return ""
	if mode == "continue_selected" and path == CHECKPOINT_ROOT + CHECKPOINT_NAME:
		return CHECKPOINT_NAME
	for index in range(1, 9):
		var slot_name := "OROM-world-v2-slot-%02d.save" % index
		if path == CHECKPOINT_ROOT + slot_name:
			return slot_name
	return ""

static func _slot_status(checkpoint: Node, mode: String) -> String:
	if checkpoint == null:
		return "unknown"
	var name := _checkpoint_name(str(checkpoint.get("path")), mode)
	if name.is_empty():
		return "unknown"
	# One explicit listing. The get_files/get_directories helpers conceal
	# list_dir_begin() errors and can make an unreadable directory look empty.
	var dir := DirAccess.open(CHECKPOINT_ROOT)
	if dir == null:
		return "unknown"
	dir.include_hidden = true
	dir.include_navigational = true
	if dir.list_dir_begin() != OK:
		return "unknown"
	var reserved := [name, name + ".bak", name + ".tmp", name + ".rejected"]
	var relevant := reserved.duplicate()
	if name == CHECKPOINT_NAME:
		relevant.append(LEGACY_LIFE_MEMORY)
		relevant.append(LEGACY_VILLAGE_MEMORY)
		relevant.append(LEGACY_LIFE_MEMORY + ".tmp")
		relevant.append(LEGACY_VILLAGE_MEMORY + ".tmp")
	var relevant_lower := []
	for target in relevant:
		relevant_lower.append(target.to_lower())
	var seen := []
	var hazardous := false
	var saw_current := false
	var saw_parent := false
	var count := 0
	var entry := dir.get_next()
	while not entry.is_empty():
		count += 1
		if count > 4096:
			dir.list_dir_end()
			return "unknown"
		if entry == ".":
			saw_current = dir.current_is_dir()
		if entry == "..":
			saw_parent = dir.current_is_dir()
		if entry.to_lower() in relevant_lower:
			if entry not in relevant or dir.is_link(entry) or dir.current_is_dir() or entry in seen:
				hazardous = true
			else:
				seen.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	if hazardous:
		return "preserve"
	if not saw_current or not saw_parent:
		return "unknown"
	for target in relevant:
		if dir.is_link(target) or dir.dir_exists(target):
			return "preserve"
		var exists := dir.file_exists(target)
		# Metadata only. On Unix FileAccess.file_exists rejects special files
		# (pipes, sockets and devices) which DirAccess.file_exists can accept.
		if exists != FileAccess.file_exists(CHECKPOINT_ROOT + target):
			return "preserve"
		if exists != (target in seen):
			return "unknown"
	# Legacy-only resident relationships are not part of atomic save v2.
	# Do not hide or overwrite them, even alongside a valid default checkpoint.
	if name == CHECKPOINT_NAME and (LEGACY_LIFE_MEMORY in seen or LEGACY_VILLAGE_MEMORY in seen or LEGACY_LIFE_MEMORY + ".tmp" in seen or LEGACY_VILLAGE_MEMORY + ".tmp" in seen):
		return "preserve"
	if name in seen or name + ".bak" in seen:
		return "checkpoint"
	if name + ".tmp" in seen or name + ".rejected" in seen:
		return "preserve"
	if not str(checkpoint.get("_disk_error")).is_empty() or checkpoint.get("_restore_blocked") != false:
		return "preserve"
	var pending: Variant = checkpoint.get("_pending")
	if not pending is Dictionary or not pending.is_empty():
		return "preserve"
	return "empty"

static func _has_legacy_terrain(object: Variant) -> bool:
	if not object is Node:
		return false
	var node: Node = object
	for _depth in range(4):
		if node == null:
			return false
		if node.get_meta("orom_shore_terrain", false) == true:
			return true
		node = node.get_parent()
	return false

func start_from_locked_boot(game: Node3D, intent: String, save_mode: String = "default") -> String:
	if _placed:
		return "hold_already_placed"
	if not is_instance_valid(game) or not game.is_inside_tree():
		return "hold_unbound_world"
	var products: Node = game.get("products")
	if not is_instance_valid(products):
		return "hold_unbound_world"
	var lan: Node = products.get("lan")
	if not is_instance_valid(lan):
		return "hold_unknown_authority"
	var role := str(lan.get("state"))
	var early := Policy.decision(intent, role, "unknown")
	# In particular, neither guest state nor hosting has any local disk access.
	if early != "hold_unknown_storage":
		return early
	if (intent == "continue" and save_mode == "create_distinct_new_slot") or (intent == "new" and save_mode == "continue_selected"):
		return "hold_wrong_slot_mode"
	if not has_checkpoint_only_resident_storage(game):
		return "hold_resident_sidecars_not_locked"
	var checkpoint: Node = game.get("world_save")
	if not is_instance_valid(checkpoint):
		return "hold_unbound_world"
	if intent == "new" and checkpoint.get("enabled") != false:
		return "hold_checkpoint_not_locked"
	var plan := Policy.decision(intent, role, _slot_status(checkpoint, save_mode))
	if plan != "probe_new_spawn":
		return plan # Continue delegates unchanged, including original restore pose.
	if not Engine.is_in_physics_frame():
		return "wait_physics"
	var player: CharacterBody3D = game.get("player")
	var settlement: Node3D = game.get("settlement")
	var stream: Node3D = game.get("world_stream")
	var controls: Control = game.get("controls")
	if not is_instance_valid(player) or not is_instance_valid(settlement) or not is_instance_valid(stream) or not is_instance_valid(controls):
		return "hold_unbound_world"
	if player.get("enabled") != false or controls.get("enabled") != false or not game.has_method("_shore_height"):
		return "hold_not_locked_boot"
	var boot_pose := Vector3(0.0, float(game.call("_shore_height", 0.0, 8.0)) + 0.1, 8.0)
	if player.global_position.distance_to(boot_pose) > 0.02 or player.velocity.length() > 0.01:
		return "hold_not_locked_boot"
	if settlement.get("site_id") != Policy.START_SITE_ID or settlement.get("is_built") != true:
		return "wait_ground"
	var expected := Vector3(Policy.START_XZ.x, Policy.START_SUPPORT_Y, Policy.START_XZ.y)
	var terrain_ready: Variant = stream.call("is_area_ready", expected, Policy.START_PROBE_RADIUS)
	if terrain_ready != true:
		return Policy.evidence_decision(false, false, false)
	var space := game.get_world_3d().direct_space_state
	var support_query := PhysicsRayQueryParameters3D.create(expected + Vector3.UP * 0.45, expected - Vector3.UP * 0.30, 1)
	var ray := space.intersect_ray(support_query)
	if ray.is_empty() or not _has_legacy_terrain(ray.get("collider")):
		return Policy.evidence_decision(true, false, false)
	var ground: Vector3 = ray.position
	var normal: Vector3 = ray.normal
	if not ground.is_finite() or not normal.is_finite() or absf(ground.y - expected.y) > Policy.MAX_SUPPORT_ERROR or normal.y < Policy.MIN_SUPPORT_NORMAL_Y:
		return Policy.evidence_decision(true, false, false)
	var at := ground + Vector3.UP * Policy.START_FOOT_LIFT
	var shape := CapsuleShape3D.new()
	shape.radius = Policy.GUARD_RADIUS
	shape.height = Policy.STANDING_HEIGHT
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = shape
	clearance.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (Policy.STANDING_HEIGHT * 0.5))
	clearance.collision_mask = player.collision_mask | 2 | 8
	clearance.exclude = [player.get_rid()]
	if not space.intersect_shape(clearance, 1).is_empty():
		return Policy.evidence_decision(true, true, false)
	if str(lan.get("state")) != "offline" or checkpoint.get("enabled") != false or _slot_status(checkpoint, save_mode) != "empty":
		return "hold_authority_or_storage_changed"
	if not has_checkpoint_only_resident_storage(game) or player.get("enabled") != false or controls.get("enabled") != false:
		return "hold_startup_locks_changed"
	_placed = true
	player.global_position = at
	player.set("last_safe_position", at)
	player.set("yaw", Policy.START_YAW)
	player.call("reset_motion")
	controls.call("reset_input")
	# Caller owns enabling input and announcing a successful new game.
	return Policy.evidence_decision(true, true, true)

static func welcome_text() -> String:
	return "Ба " + Identity.SARBAND + " хуш омадед."
