extends RefCounted
## J2-113-C / LR-116. Detached, non-admitted reader; never a driver or launcher.
## A future separately reviewed scope must pin the complete stock tree, authority,
## isolated profile and caller phase. A digest string alone must never arm this file.
const NATIVE_RECEIPT_SHA256 := ""
const SCHEMA := "orom.lr116.beach-stock-sample/1"
const STOCK := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"

static func _hold(reason: String) -> Dictionary:
	return {"state":"HOLD", "reason":reason, "native_admitted":false}

static func _v(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func _patch(hit: Variant, point: Variant, material: Variant, compression: Variant, spin: Variant) -> Dictionary:
	# A miss leaves the old surface string in stock. Do not even serialize it.
	if not hit is bool or not hit:
		return {}
	if not point is Vector3 or not point.is_finite():
		return {}
	if not material is StringName or material not in [&"gravel", &"ground", &"sand"]:
		return {}
	if not compression is float or not is_finite(compression) or not spin is float or not is_finite(spin):
		return {}
	# Exterior of this range includes both clamp ambiguity and non-positive
	# spring compression. This is not a measured positive normal force.
	if compression <= 0.0 or compression >= 0.46:
		return {}
	return {"hit":hit, "surface":str(material), "point":_v(point), "compression":compression, "spin":spin}

static func _live(node: Variant, path: String, tree: SceneTree) -> bool:
	if not is_instance_valid(node) or not node is Node or node.is_queued_for_deletion():
		return false
	if not node.is_inside_tree() or node.get_tree() != tree or node.get_viewport() != tree.root:
		return false
	var script: Script = node.get_script()
	return script != null and script.resource_path == path

static func _context(game: Variant, tick: int) -> Array:
	if NATIVE_RECEIPT_SHA256.is_empty() or not Thread.is_main_thread() or not Engine.is_in_physics_frame():
		return []
	if tick != Engine.get_physics_frames() or Engine.physics_ticks_per_second != 60 or Engine.time_scale != 1.0:
		return []
	if not is_instance_valid(game) or not game is Node3D or not game.is_inside_tree():
		return []
	var tree: SceneTree = game.get_tree()
	if tree.paused or tree.current_scene != game or not _live(game, "res://game/main.gd", tree):
		return []
	if game.scene_file_path != "res://game/main.tscn" or not game.initialized:
		return []
	if game.inspection or game.smoke_test or game.visual_test or game.android_test:
		return []
	if not _live(game.settings_panel, "res://game/settings_panel.gd", tree):
		return []
	if game._application_paused or not game._application_focused or game.settings_panel.visible:
		return []
	var products: Variant = game.products
	var controls: Variant = game.controls
	var player: Variant = game.player
	if not _live(products, "res://game/product_world.gd", tree) or products.game != game or products.get_parent() != game:
		return []
	if not _live(controls, "res://game/touch_controls.gd", tree) or not _live(player, "res://game/player.gd", tree):
		return []
	if player.controls != controls or player.get_world_3d() != game.get_world_3d() or not products._ready_complete:
		return []
	if products._paused or products._awaiting_exit or products._phone_focus_pending or controls.phone_focus:
		return []
	if not _live(products.phone, "res://game/phone.gd", tree) or products.phone.focus_mode or products.phone.is_open:
		return []
	var lan: Variant = products.lan
	if not _live(lan, "res://game/lan_session.gd", tree) or lan.state != "offline" or lan.get_parent() != products:
		return []
	if products.fleet.is_empty() or products.fleet[0] != products.vehicle:
		return []
	var car: Variant = products.fleet[0]
	if not _live(car, "res://game/vehicle.gd", tree) or not car is RigidBody3D or car.get_parent() != game:
		return []
	var slot: Variant = car.get_meta("fleet_index", -1)
	var vehicle_id: Variant = car.get_meta("vehicle_id", "")
	if not slot is int or slot != 0 or not vehicle_id is String or vehicle_id != "beach":
		return []
	if car.get_world_3d() != game.get_world_3d() or not car.network_authority or car.allow_unoccupied_input:
		return []
	if car.freeze or car.sleeping or car.can_sleep or car.streaming_blocked or car.get_meta("stream_frozen", false):
		return []
	if car.mass != 2600.0 or not car.is_physics_processing() or not products.is_physics_processing():
		return []
	var api: MultiplayerAPI = game.multiplayer
	if api == null or not api.multiplayer_peer is OfflineMultiplayerPeer:
		return []
	var context: Array = []
	for node in [game, products, controls, player, lan, car, products.phone]:
		if node.multiplayer != api or not node.can_process():
			return []
		context.append(str(node.get_instance_id()))
	for owner in [tree, api, api.multiplayer_peer, game.get_world_3d()]:
		context.append(str(owner.get_instance_id()))
	return context

static func snapshot(game: Variant) -> Dictionary:
	if NATIVE_RECEIPT_SHA256.is_empty():
		return _hold("no_authorized_receipt")
	# No native admission verifier exists in this handoff. Deliberately hard stop.
	return _hold("separate_scope_implementation_and_review_required")

static func _read_after_products(game: Variant) -> Dictionary:
	# This private seam has no caller in the proposal. It independently fails
	# closed even when called directly, before touching a game object or clock.
	if NATIVE_RECEIPT_SHA256.is_empty():
		return _hold("no_authorized_receipt")
	var tick := Engine.get_physics_frames()
	var lineage := _context(game, tick)
	if lineage.is_empty():
		return _hold("stock_context")
	var products: Variant = game.products
	var car: Variant = products.fleet[0]
	var controls: Variant = game.controls
	var player: Variant = game.player
	var seat: int = products.seat
	var phase := ""
	if seat == 0 and car.occupants.size() == 1 and car.occupants.get(0) == player and car.engine_running:
		if not controls.driver_controls or not controls.vehicle_mode or player.enabled:
			return _hold("driver_role")
		if not products.transition and not products._exiting and controls.enabled:
			phase = "driver"
		elif products.transition and products._exiting and not controls.enabled:
			phase = "exiting"
	elif seat == -1 and car.occupants.is_empty() and not car.engine_running:
		if not products.transition and not products._exiting and player.enabled and controls.enabled and not controls.vehicle_mode and not controls.driver_controls:
			phase = "parked"
	if phase.is_empty():
		return _hold("not_local_drive_exit_or_park")
	var physical := []
	for field in [car.wheel_contacts, car._tyre_contact_previous, car.contact_surfaces, car.compression, car.wheel_spins]:
		if not field is Array or field.size() != 4:
			return _hold("wheel_arity")
	for i in 4:
		var patch := _patch(car.wheel_contacts[i], car._tyre_contact_previous[i], car.contact_surfaces[i], car.compression[i], car.wheel_spins[i])
		if patch.is_empty():
			return _hold("missing_invalid_or_unresolved_stock_patch_" + str(i))
		physical.append(patch)
	var requested: Vector3 = controls.drive_input()
	var command := Vector3(car.throttle, car.steering_input, car.brake_input)
	if phase == "driver" and command != requested:
		return _hold("stock_command_mismatch")
	if phase != "driver" and (requested != Vector3.ZERO or command != Vector3(0, 0, 1)):
		return _hold("unexpected_exit_or_parking_command")
	var basis: Basis = car.global_basis
	var position: Vector3 = car.global_position
	var velocity: Vector3 = car.linear_velocity
	var angular: Vector3 = car.angular_velocity
	if not position.is_finite() or not basis.is_finite() or not velocity.is_finite() or not angular.is_finite():
		return _hold("nonfinite_body")
	if not command.is_finite() or not requested.is_finite() or not is_finite(car.speed_mps) or not is_finite(car.steering_angle):
		return _hold("nonfinite_controls_or_stock_speed")
	if not is_finite(car.wetness) or not is_finite(car.rain):
		return _hold("nonfinite_vehicle_weather_fields")
	var keys: Dictionary = controls.keyboard_keys
	var actions: Array = controls.action_fingers.values()
	var row := {
		"schema":SCHEMA, "stock":STOCK, "state":"OBSERVATION_ONLY", "tick":tick, "hz":60,
		"lineage":lineage, "phase":phase, "seat":seat, "engine":car.engine_running,
		"vehicle":"beach", "slot":0, "position":_v(position), "velocity":_v(velocity),
		"basis":[_v(basis.x), _v(basis.y), _v(basis.z)], "angular":_v(angular),
		"stock_forward":car.speed_mps, "steering":car.steering_angle,
		"vehicle_wetness":car.wetness, "vehicle_rain":car.rain, "patches":physical,
		"request":_v(requested), "command":_v(command),
		"pedals":[keys.get(KEY_W, false), &"accelerate" in actions, keys.get(KEY_SPACE, false), &"brake" in actions, keys.get(KEY_S, false), controls.reverse_selected]
	}
	if _context(game, tick) != lineage:
		return _hold("context_changed_during_read")
	return row
