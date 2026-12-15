extends SceneTree
## Native fixture, intentionally not executed without the coordinated engine slot.
## All poses/support decisions come from ordinary production Bird processing.
## Staged starting states/positions and changed real colliders are disclosed.
## The extra8 QA toe rays at checkpoints are not production query-cost samples.
## The additive overhead/legacy-handoff case uses bounded independent skin
## reads and real colliders; it never writes private pose or controller flags.

const Bird = preload("res://game/bird.gd")
const Contact = preload("res://game/fauna_quality_bird_contact.gd")
const Lodges = preload("res://game/lodges.gd")
const SOURCE_SHA256 := "7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947"
const TOLERANCE_M := 0.002
const CEILING_SKIN_SCAN_LIMIT := 220
var checks: Array[Dictionary] = []
var observations: Array[Dictionary] = []
var world: Node3D
var ecosystem: FixtureEcosystem
var bird: Node3D
var qa_rays := 0
var output_path := "res://build/fauna-quality-bird-contact.json"
var pose_positions: Array[Vector3] = []
var pose_scales: Array[Vector3] = []
var ceiling_reader: Dictionary = {}
var ceiling_skin_scans := 0
var ceiling_skin_trace: Array[Dictionary] = []
var last_ceiling_frame := -1
var last_ceiling_skin: Dictionary = {}
var alarm_events: Array[Dictionary] = []


class FixtureEcosystem extends Node3D:
	var clock_seconds := 0.0
	var hour := 10.0
	var wind := 0.1
	var rain := 0.0
	var season := 1
	var storm_approaching := false
	var player: Node3D
	var perch := Vector3.ZERO
	var calls := 0
	var slope: StaticBody3D
	var narrow_support: StaticBody3D
	func _process(delta: float) -> void:
		clock_seconds += delta
	func ground(x: float, z: float) -> float:
		if is_instance_valid(narrow_support) and absf(x - narrow_support.global_position.x) < 0.08 and absf(z - narrow_support.global_position.z) < 0.012:
			return narrow_support.global_position.y + 0.20
		if is_instance_valid(slope) and absf(x - slope.global_position.x) < 0.8 and absf(z - slope.global_position.z) < 0.8:
			var normal := slope.global_basis.y.normalized()
			return slope.global_position.y + (0.1 - normal.x * (x - slope.global_position.x) - normal.z * (z - slope.global_position.z)) / normal.y
		return 0.0
	func bird_ground_point(at: Vector3) -> Vector3:
		return Vector3(at.x, ground(at.x, at.z) + 0.02, at.z)
	func bird_water_point(x: float) -> Vector3:
		return Vector3(x, 0.02, -2.0)
	func bird_perch_point(_id: int) -> Vector3:
		return perch
	func bird_call(_at: Vector3, _variant: int) -> void:
		calls += 1


class SingleCabin extends Lodges:
	func _ready() -> void:
		# One unchanged production cabin/rail, rather than the three-cabin set.
		_build_cabin(0)


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--bird-contact-output="):
			output_path = argument.trim_prefix("--bird-contact-output=")
	_run.call_deferred()


func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))


func frames(count: int) -> void:
	for _index in range(count):
		await physics_frame


func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body


func stage(at: Vector3, state := "rest") -> void:
	# A disclosed initial condition. Never call probe/solve/commit or pose bones.
	bird.global_position = at
	bird.rotation = Vector3.ZERO
	bird.set("heading", 0.0)
	bird.set("state", state)
	bird.set("state_age", 0.0)
	bird.set("state_duration", 600.0)
	bird.set("goal", at)
	bird.set("fear", 0.0)
	ecosystem.rain = 0.0
	ecosystem.storm_approaching = false


func snapshot(label: String, pads := false) -> Dictionary:
	var helper: RefCounted = bird.get("contact")
	var contact: Dictionary = helper.call("contact_snapshot", ecosystem.clock_seconds, pads)
	var row := {"label": label, "clock": ecosystem.clock_seconds,
		"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames(),
		"position": bird.global_position, "state": bird.get("state"),
		"hunger": bird.get("hunger"), "thirst": bird.get("thirst"), "contact": contact,
		"diagnostics": helper.call("diagnostics")}
	observations.append(row)
	return row


func wait_for_contact(label: String, maximum_frames: int, required_state := "") -> Dictionary:
	for index in range(maximum_frames):
		await physics_frame
		var helper: RefCounted = bird.get("contact")
		var current: Dictionary = helper.call("contact_snapshot", ecosystem.clock_seconds)
		if bool(current.get("contact_valid", false)) and (required_state.is_empty() or String(bird.get("state")) == required_state):
			return snapshot(label, true)
		if index % 60 == 0:
			snapshot(label + "_waiting_" + str(index))
	return snapshot(label + "_timeout", true)


func verify_actual_toes(label: String, row: Dictionary, expected_normal: Vector3) -> void:
	var contact: Dictionary = row.contact
	var rows: Array[Dictionary] = []
	var valid := bool(contact.get("contact_valid", false)) and bool(contact.get("calibrated", false))
	var count := 0
	var pad_minimum := INF
	var lower_leg_minimum := INF
	for foot in contact.get("feet", []):
		var actual_plane: Dictionary = {}
		for point in foot.toe_points:
			var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.01, point - Vector3.UP * 0.012, 1)
			var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
			qa_rays += 1
			var gap := INF
			var agrees := false
			if not hit.is_empty():
				gap = (point - (hit.position as Vector3)).dot(hit.normal)
				agrees = int(hit.collider_id) == int(foot.collider_id) and (hit.normal as Vector3).dot(expected_normal) > 0.999
				actual_plane = hit
			valid = valid and agrees and absf(gap) <= TOLERANCE_M
			rows.append({"side": foot.side, "actual_toe": point, "ray_hit": not hit.is_empty(),
				"gap_m": gap, "collider_and_normal_agree": agrees})
			count += 1
		if actual_plane.is_empty():
			valid = false
		else:
			for point in foot.get("pad_points", []):
				pad_minimum = minf(pad_minimum, (point - (actual_plane.position as Vector3)).dot(actual_plane.normal))
			for point in foot.get("lower_leg_points", []):
				lower_leg_minimum = minf(lower_leg_minimum, (point - (actual_plane.position as Vector3)).dot(actual_plane.normal))
	check(label + ": actual eight imported toes meet fresh independent collider rays", valid and count == 8, rows)
	check(label + ": neighboring weighted pad vertices do not penetrate support", is_finite(pad_minimum) and pad_minimum >= -TOLERANCE_M, pad_minimum)
	check(label + ": actual weighted lower-leg vertices stay above the observed support plane", is_finite(lower_leg_minimum) and lower_leg_minimum >= -TOLERANCE_M, lower_leg_minimum)
	var rig: Skeleton3D = bird.get("skeleton")
	var unchanged := rig != null and pose_positions.size() == rig.get_bone_count()
	if rig != null:
		for index in range(rig.get_bone_count()):
			unchanged = unchanged and rig.get_bone_pose_position(index).is_equal_approx(pose_positions[index]) and rig.get_bone_pose_scale(index).is_equal_approx(pose_scales[index])
	check(label + ": solver preserves all imported bone translations and scales", unchanged)
	check(label + ": production contact rays remain bounded to two per process frame", int(row.diagnostics.get("max_queries_per_frame", 999)) <= 2, row.diagnostics)


func find_rail(node: Node, marker: Vector3) -> CollisionShape3D:
	if node is CollisionShape3D:
		var shape_node := node as CollisionShape3D
		if shape_node.shape is BoxShape3D and (shape_node.shape as BoxShape3D).size.is_equal_approx(Vector3(2.78, 0.98, 0.14)) and shape_node.global_position.distance_to(marker - Vector3.UP * 0.51) < 0.003:
			return shape_node
	for child in node.get_children():
		var found := find_rail(child, marker)
		if found != null:
			return found
	return null


func record_alarm(_specimen: Node3D, at: Vector3, strength: float) -> void:
	alarm_events.append({"clock": ecosystem.clock_seconds, "position": at, "strength": strength})


func legacy_bird_row() -> Dictionary:
	# The existing shared_objects.gd wire row, not private controller flags.
	var row := {"id": int(bird.get("bird_id")), "position": bird.global_position,
		"rotation": bird.rotation, "heading": bird.get("heading"),
		"state": bird.get("state"), "age": bird.get("state_age"),
		"landing": bird.get("_landing_state")}
	for field in ["flight_start", "flight_end", "flight_elapsed", "flight_duration", "flight_height"]:
		row[field] = bird.get(field)
	return row


func replay_legacy_bird_row(row: Dictionary) -> void:
	bird.global_position = row.position
	bird.rotation = row.rotation
	for field in ["heading", "state", "flight_start", "flight_end", "flight_elapsed", "flight_duration", "flight_height"]:
		bird.set(field, row[field])
	bird.set("state_age", row.age)
	# This is the established wire landing key's property mapping; no private
	# crouch, takeoff, support, timer, RNG or bone state is replayed.
	bird.set("_landing_state", row.landing)


func prepare_ceiling_skin_reader() -> bool:
	var rig: Skeleton3D = bird.get("skeleton")
	if rig == null:
		return false
	var pending: Array[Node] = [bird]
	var mesh: MeshInstance3D
	var visited := 0
	while not pending.is_empty() and visited < 96:
		var node: Node = pending.pop_back()
		visited += 1
		if node is MeshInstance3D:
			var candidate := node as MeshInstance3D
			if candidate.skin != null and candidate.get_node_or_null(candidate.skeleton) == rig:
				mesh = candidate
				break
		for child in node.get_children():
			pending.append(child)
	if mesh == null or not (mesh.mesh is ArrayMesh) or mesh.skin.get_bind_count() != 41:
		return false
	if not (rig.global_transform.affine_inverse() * mesh.global_transform).is_equal_approx(Transform3D.IDENTITY):
		return false
	var imported := mesh.mesh as ArrayMesh
	if imported.get_surface_count() != 1:
		return false
	var arrays: Array = imported.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indexed: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bone_indices: Variant = arrays[Mesh.ARRAY_BONES]
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	var influences := 8 if (imported.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	if vertices.size() != 840 or indexed.size() != 1242 * 3 or bone_indices.size() != 840 * influences or weights.size() != bone_indices.size():
		return false
	var bones: Array[int] = []
	var binds: Array[Transform3D] = []
	for bind in range(mesh.skin.get_bind_count()):
		var name := String(mesh.skin.get_bind_name(bind))
		var bone := rig.find_bone(name)
		if name.is_empty() or bone < 0:
			return false
		bones.append(bone)
		binds.append(mesh.skin.get_bind_pose(bind))
	var referenced: Dictionary = {}
	for index in indexed:
		if index < 0 or index >= vertices.size():
			return false
		referenced[index] = true
	if referenced.size() != 840:
		return false
	for index in range(bone_indices.size()):
		if not is_finite(float(weights[index])) or int(bone_indices[index]) < 0 or int(bone_indices[index]) >= bones.size():
			return false
	ceiling_reader = {"rig": rig, "vertices": vertices, "indices": bone_indices,
		"weights": weights, "influences": influences, "bones": bones, "binds": binds}
	return true


func ceiling_skin_clearance(center: Vector3, size: Vector3, standing_y: float, with_rest := false) -> Dictionary:
	# Independent indexed imported-skin readback. No bones are written. One
	# cached 840-vertex scan per observed pose is QA work, not runtime cost.
	if not center.is_finite() or not size.is_finite() or not is_finite(standing_y):
		return {"valid": false, "reason": "nonfinite_observed_ceiling_frame"}
	var frame := Engine.get_process_frames()
	if not with_rest and frame == last_ceiling_frame:
		return last_ceiling_skin
	if ceiling_skin_scans >= CEILING_SKIN_SCAN_LIMIT:
		return {"valid": false, "reason": "ceiling_skin_scan_budget"}
	if ceiling_reader.is_empty() and not prepare_ceiling_skin_reader():
		return {"valid": false, "reason": "independent_named_skin_unavailable"}
	var rig: Skeleton3D = ceiling_reader.rig
	var poses: Array[Transform3D] = []
	var rests: Array[Transform3D] = []
	for bind in range(ceiling_reader.bones.size()):
		poses.append(rig.get_bone_global_pose(int(ceiling_reader.bones[bind])) * (ceiling_reader.binds[bind] as Transform3D))
		if with_rest:
			rests.append(rig.get_bone_global_rest(int(ceiling_reader.bones[bind])) * (ceiling_reader.binds[bind] as Transform3D))
	var bottom := center.y - size.y * 0.5
	var top := center.y + size.y * 0.5
	var highest := -INF
	var highest_point := Vector3.ZERO
	var highest_vertex := -1
	var contained := 0
	var standing_inside := 0
	for vertex in range(ceiling_reader.vertices.size()):
		var local := Vector3.ZERO
		var rest_local := Vector3.ZERO
		var weight_sum := 0.0
		for slot in range(int(ceiling_reader.influences)):
			var offset: int = vertex * int(ceiling_reader.influences) + slot
			var weight: float = float(ceiling_reader.weights[offset])
			if weight <= 0.0:
				continue
			var bind: int = int(ceiling_reader.indices[offset])
			var source_point: Vector3 = ceiling_reader.vertices[vertex]
			local += (poses[bind] * source_point) * weight
			if with_rest:
				rest_local += (rests[bind] * source_point) * weight
			weight_sum += weight
		if absf(weight_sum - 1.0) > 0.001 or not local.is_finite():
			return {"valid": false, "reason": "nonfinite_or_unweighted_skin", "vertex": vertex}
		var point := rig.global_transform * local
		if absf(point.x - center.x) <= size.x * 0.5 and absf(point.z - center.z) <= size.z * 0.5:
			contained += 1
			if point.y > highest:
				highest = point.y
				highest_point = point
				highest_vertex = vertex
		if with_rest:
			var standing := rig.global_transform * rest_local
			standing.y += standing_y - bird.global_position.y
			if absf(standing.x - center.x) <= size.x * 0.5 and absf(standing.z - center.z) <= size.z * 0.5 and standing.y >= bottom and standing.y <= top:
				standing_inside += 1
	ceiling_skin_scans += 1
	last_ceiling_frame = frame
	last_ceiling_skin = {"valid": contained > 0, "process_frame": frame,
		"physics_frame": Engine.get_physics_frames(), "clock": ecosystem.clock_seconds,
		"vertices_evaluated": 840, "vertices_under_footprint": contained,
		"ceiling_bottom_m": bottom, "minimum_ceiling_clearance_m": bottom - highest,
		"highest_vertex": highest_vertex, "highest_point": highest_point,
		"standing_rest_vertices_inside_box": standing_inside,
		"standing_rest_is_hypothetical_readback": with_rest}
	return last_ceiling_skin


func takeoff_row(quality: Dictionary) -> Dictionary:
	# Keep observed IDs and numbers; do not serialize live RIDs or Node refs.
	var sweep: Dictionary = quality.get("sweep", {})
	var blocker: Dictionary = sweep.get("blocker", {})
	return {"clock": ecosystem.clock_seconds, "process_frame": Engine.get_process_frames(),
		"physics_frame": Engine.get_physics_frames(), "position": bird.global_position,
		"state": quality.get("state", ""), "authority": quality.get("authority", false),
		"crouch_m": quality.get("crouch_m", 0.0), "peck_weight": quality.get("peck_weight", 0.0),
		"takeoff_settling": quality.get("takeoff_settling", false),
		"ground_pose_held": quality.get("ground_pose_held", false),
		"flight_elapsed": quality.get("flight_elapsed", 0.0),
		"flight_blocked": quality.get("flight_blocked", false),
		"contact_valid": bool((quality.get("contact", {}) as Dictionary).get("contact_valid", false)),
		"support": quality.get("support", {}), "sweep_reason": sweep.get("reason", ""),
		"sweep_initial_overlap": sweep.get("initial_overlap", false),
		"blocker_id": int(blocker.get("collider_id", 0))}


func trace_ceiling(phase: String, quality: Dictionary, center: Vector3, size: Vector3, standing_y: float) -> Dictionary:
	var skin := ceiling_skin_clearance(center, size, standing_y)
	var frame := Engine.get_process_frames()
	if ceiling_skin_trace.is_empty() or int(ceiling_skin_trace[-1].process_frame) != frame or String(ceiling_skin_trace[-1].phase) != phase:
		ceiling_skin_trace.append({"phase": phase, "process_frame": frame,
			"skin": skin, "controller": takeoff_row(quality)})
	return skin


func crouched_takeoff_handoff_regression() -> void:
	# Public initial conditions only. The real controller chooses every peck,
	# support solve, delayed alarm flight, stand-up and subsequent departure.
	stage(Vector3(-4.0, 0.02, 8.0), "forage")
	bird.set("hunger", 0.85)
	bird.set("thirst", 0.10)
	var quality: Dictionary = {}
	var ready := false
	for _index in range(180):
		await physics_frame
		quality = bird.call("quality_snapshot")
		if String(quality.get("state", "")) == "forage" and float(quality.get("crouch_m", 0.0)) >= 0.006 and bool((quality.get("contact", {}) as Dictionary).get("contact_valid", false)):
			ready = true
			break
	check("takeoff regression reaches an ordinary actual-skin feeding crouch", ready, takeoff_row(quality))
	if not ready:
		return
	var standing_y: float = float((quality.get("support", {}) as Dictionary).get("root_y", INF))
	var ceiling_size := Vector3(0.24, 0.025, 0.20)
	var ceiling_center := Vector3(bird.global_position.x, standing_y + 0.1225, bird.global_position.z - 0.06)
	var initial_skin := ceiling_skin_clearance(ceiling_center, ceiling_size, standing_y, true)
	var fits := bool(initial_skin.get("valid", false)) and float(initial_skin.get("minimum_ceiling_clearance_m", -INF)) >= 0.002 and int(initial_skin.get("standing_rest_vertices_inside_box", 0)) > 0
	check("fixed overhead box clears actual crouched skin and intersects imported standing-rest skin", fits, initial_skin)
	if not fits:
		return
	var ceiling := box(ceiling_center, ceiling_size)
	var ceiling_id := ceiling.get_instance_id()
	var delay_skin_clear := true
	for _index in range(3):
		await physics_frame
		quality = bird.call("quality_snapshot")
		var skin := trace_ceiling("ceiling_registration", quality, ceiling_center, ceiling_size, standing_y)
		delay_skin_clear = delay_skin_clear and bool(skin.get("valid", false)) and float(skin.get("minimum_ceiling_clearance_m", -INF)) >= 0.0
	var issued_at := ecosystem.clock_seconds
	var alarm_count := alarm_events.size()
	bird.call("hear_event", bird.global_position + Vector3(0.70, 0.0, 0.0), 1.0, issued_at, false, &"stone_impact")
	var crouched_flight := false
	for _index in range(120):
		await physics_frame
		quality = bird.call("quality_snapshot")
		var skin := trace_ceiling("alarm_delay", quality, ceiling_center, ceiling_size, standing_y)
		delay_skin_clear = delay_skin_clear and bool(skin.get("valid", false)) and float(skin.get("minimum_ceiling_clearance_m", -INF)) >= 0.0
		if String(quality.get("state", "")) == "fly" and float(quality.get("crouch_m", 0.0)) > 0.001 and bool(quality.get("takeoff_settling", false)):
			crouched_flight = true
			break
	check("ordinary hear_event yields delayed fly while a physical crouch is still applied", crouched_flight and alarm_events.size() == alarm_count + 1 and ecosystem.clock_seconds - issued_at >= 0.08, {"issued_at": issued_at, "events": alarm_events, "actual": takeoff_row(quality)})
	check("actual crouched skin stays below the unchanged ceiling throughout alarm delay", delay_skin_clear, {"trace_samples": ceiling_skin_trace.size(), "last": takeoff_row(quality)})
	if not crouched_flight:
		ceiling.queue_free()
		await frames(2)
		return
	var legacy := legacy_bird_row()
	var before_role := bird.global_transform
	bird.call("set_simulation_authority", false)
	var off_jump := bird.global_position.distance_to(before_role.origin)
	var off_basis_unchanged := bird.global_basis.is_equal_approx(before_role.basis)
	await frames(2)
	replay_legacy_bird_row(legacy)
	var before_gain := bird.global_transform
	bird.call("set_simulation_authority", true)
	var gain_jump := bird.global_position.distance_to(before_gain.origin)
	check("legacy-only role replay preserves the physically crouched root at both boundaries", off_jump <= 0.000001 and off_basis_unchanged and gain_jump <= 0.000001 and bird.global_basis.is_equal_approx(before_gain.basis), {"legacy_row": legacy, "off_jump_m": off_jump, "off_basis_unchanged": off_basis_unchanged, "gain_jump_m": gain_jump})
	observations.append({"label": "crouched_flight_legacy_replay", "clock": ecosystem.clock_seconds, "legacy_row": legacy, "after_gain": takeoff_row(bird.call("quality_snapshot"))})
	var held_at := bird.global_position
	var held_elapsed: float = float(bird.get("flight_elapsed"))
	var held_since := ecosystem.clock_seconds
	var maximum_hold_travel := 0.0
	var maximum_clock_advance := 0.0
	var ceiling_block_seen := false
	var hold_skin_clear := true
	var supported_hold := false
	for _index in range(90):
		await physics_frame
		quality = bird.call("quality_snapshot")
		var row := takeoff_row(quality)
		maximum_hold_travel = maxf(maximum_hold_travel, bird.global_position.distance_to(held_at))
		maximum_clock_advance = maxf(maximum_clock_advance, absf(float(bird.get("flight_elapsed")) - held_elapsed))
		ceiling_block_seen = ceiling_block_seen or (bool(row.takeoff_settling) and bool(row.flight_blocked) and bool(row.sweep_initial_overlap) and int(row.blocker_id) == ceiling_id)
		var skin := trace_ceiling("authority_gain_ceiling_hold", quality, ceiling_center, ceiling_size, standing_y)
		hold_skin_clear = hold_skin_clear and bool(skin.get("valid", false)) and float(skin.get("minimum_ceiling_clearance_m", -INF)) >= 0.0
		if ecosystem.clock_seconds - held_since >= 0.65 and bool(row.contact_valid) and ceiling_block_seen:
			supported_hold = true
			break
	check("actual overhead collider holds stand-up and the flight clock after legacy authority gain", ceiling_block_seen and maximum_hold_travel <= 0.00001 and maximum_clock_advance <= 0.000001 and String(bird.get("state")) == "fly", {"ceiling_id": ceiling_id, "maximum_root_travel_m": maximum_hold_travel, "maximum_flight_clock_advance_s": maximum_clock_advance, "actual": takeoff_row(quality)})
	check("held stand-up reacquires actual skin support and keeps every sampled skin pose below the ceiling", supported_hold and hold_skin_clear, {"supported_hold": supported_hold, "skin_clear": hold_skin_clear, "actual": takeoff_row(quality)})
	var held_contact := snapshot("crouched_ceiling_hold", true)
	verify_actual_toes("crouched_ceiling_hold", held_contact, Vector3.UP)
	ceiling.queue_free()
	await frames(2)
	var departed := false
	for _index in range(180):
		await physics_frame
		quality = bird.call("quality_snapshot")
		var travel := bird.global_position - held_at
		if String(quality.get("state", "")) == "fly" and not bool(quality.get("takeoff_settling", true)) and float(quality.get("crouch_m", INF)) <= 0.0001 and travel.y > 0.20 and Vector2(travel.x, travel.z).length() > 0.10 and float(bird.get("flight_elapsed")) > 0.10:
			departed = true
			break
	check("removing the real ceiling permits normal stand-up and physical departure", departed, {"start": held_at, "travel": bird.global_position - held_at, "actual": takeoff_row(quality)})
	check("overhead regression respects its bounded independent skin-readback budget", ceiling_skin_scans > 0 and ceiling_skin_scans <= CEILING_SKIN_SCAN_LIMIT, {"scans": ceiling_skin_scans, "maximum": CEILING_SKIN_SCAN_LIMIT})


func _run() -> void:
	Engine.max_fps = 60 # Test work cap; no performance/FPS claim.
	check("actual immutable sparrow source is present and pinned", FileAccess.file_exists(Contact.SOURCE_ASSET) and FileAccess.get_sha256(Contact.SOURCE_ASSET) == SOURCE_SHA256)
	check("actual imported sparrow scene is available", ResourceLoader.exists(Contact.SOURCE_ASSET))
	if not bool(checks[0].passed) or not bool(checks[1].passed):
		_finish()
		return
	world = Node3D.new()
	root.add_child(world)
	box(Vector3(0.0, -0.5, 0.0), Vector3(70.0, 1.0, 70.0))
	ecosystem = FixtureEcosystem.new()
	world.add_child(ecosystem)
	ecosystem.player = Node3D.new()
	ecosystem.player.position = Vector3(30.0, 0.0, -25.0)
	world.add_child(ecosystem.player)
	ecosystem.slope = box(Vector3(3.0, 0.1, 0.0), Vector3(2.0, 0.2, 2.0))
	ecosystem.slope.rotation.z = deg_to_rad(8.0)
	bird = Bird.new()
	bird.set("bird_id", 0)
	bird.set("ecosystem", ecosystem)
	bird.position = Vector3(0.0, 0.02, 0.0)
	ecosystem.add_child(bird)
	bird.connect("started_alarm_flight", record_alarm)
	stage(bird.global_position)
	await frames(3)
	var helper: RefCounted = bird.get("contact")
	check("production Bird exposes its contact helper", helper != null)
	if helper == null:
		_finish()
		return
	var unavailable_visual := Contact.new()
	check("requested visuals cannot silently use assetless contact", not unavailable_visual.configure(bird, null, null) and unavailable_visual.diagnostics().get("mode", "") == "unavailable", unavailable_visual.diagnostics())
	var diagnostics: Dictionary = helper.call("diagnostics")
	var calibration: Dictionary = diagnostics.get("calibration", {})
	check("imported bind and rest calibration succeeds without manual scale", bool(calibration.get("calibrated", false)) and int(calibration.get("vertices_scanned_once", 0)) == 840 and int(calibration.get("skin_binds", 0)) == 41 and float(calibration.get("maximum_marker_error_m", INF)) <= Contact.REST_TOLERANCE_M, calibration)
	var rig: Skeleton3D = bird.get("skeleton")
	if rig == null or not bool(calibration.get("calibrated", false)):
		_finish()
		return
	for index in range(rig.get_bone_count()):
		pose_positions.append(rig.get_bone_pose_position(index))
		pose_scales.append(rig.get_bone_pose_scale(index))
	var flat: Dictionary = await wait_for_contact("flat_settled", 180)
	verify_actual_toes("flat", flat, Vector3.UP)
	check("flat settlement removes the old20mm root lift", absf(bird.global_position.y) < TOLERANCE_M, bird.global_position)
	stage(Vector3(3.0, ecosystem.ground(3.0, 0.0) + 0.02, 0.0))
	var slope: Dictionary = await wait_for_contact("slope_settled", 180)
	verify_actual_toes("eight_degree_slope", slope, ecosystem.slope.global_basis.y.normalized())
	# A contour-aligned heading hides repeated-projection drift. This extra
	# initial condition is oblique; ordinary Bird processing must settle it.
	var oblique_heading := 0.63
	stage(Vector3(3.0, ecosystem.ground(3.0, 0.0) + 0.02, 0.0))
	bird.rotation.y = oblique_heading
	bird.set("heading", oblique_heading)
	var oblique: Dictionary = await wait_for_contact("oblique_slope_settled", 180)
	await frames(24)
	var retained: Dictionary = snapshot("oblique_slope_retained", true)
	var forward := -bird.global_basis.z
	var actual_heading := atan2(-forward.x, -forward.z)
	check("oblique slope retains actual contact and its horizontal heading", bool(oblique.contact.get("contact_valid", false)) and bool(retained.contact.get("contact_valid", false)) and absf(wrapf(actual_heading - oblique_heading, -PI, PI)) <= 0.015, {"requested_heading": oblique_heading, "actual_heading": actual_heading, "retained": retained})
	await crouched_takeoff_handoff_regression()
	# Real but too narrow for all four toes: centres alone cannot certify it.
	var thin := box(Vector3(6.0, 0.20, -0.01), Vector3(0.16, 0.40, 0.024))
	ecosystem.narrow_support = thin
	stage(Vector3(6.0, 0.42, 0.0), "forage")
	var false_contact := false
	var examined := 0
	var supported_centres_seen := false
	var consumed_without_contact := false
	var previous_hunger: float = bird.get("hunger")
	for index in range(90):
		await physics_frame
		var contact: Dictionary = helper.call("contact_snapshot", ecosystem.clock_seconds)
		if absf(bird.global_position.x - 6.0) < 0.06 and absf(bird.global_position.z) < 0.06 and bird.global_position.y > 0.30:
			examined += 1
			supported_centres_seen = supported_centres_seen or bool(contact.get("supported", false))
			false_contact = false_contact or bool(contact.get("contact_valid", false))
			if not bool(contact.get("contact_valid", false)):
				consumed_without_contact = consumed_without_contact or float(bird.get("hunger")) < previous_hunger - 0.000001
		previous_hunger = float(bird.get("hunger"))
		if index % 30 == 0:
			snapshot("narrow_support_" + str(index))
	check("two supported centres cannot invent an eight-toe footprint", examined > 0 and supported_centres_seen and not false_contact, {"examined": examined, "supported_centres_seen": supported_centres_seen, "false_contact": false_contact})
	check("unsupported peck cannot consume hunger", not consumed_without_contact, consumed_without_contact)
	thin.queue_free()
	var cabin := SingleCabin.new()
	world.add_child(cabin)
	await frames(3)
	check("production lodge creates its actual rail marker", not cabin.marker_perches.is_empty())
	if cabin.marker_perches.is_empty():
		_finish()
		return
	ecosystem.perch = cabin.marker_perches[0]
	var rail := find_rail(cabin, ecosystem.perch)
	check("production rail collider is found without replacing it", rail != null)
	if rail == null:
		_finish()
		return
	stage(Vector3(ecosystem.perch.x, 0.02, ecosystem.perch.z - 1.0))
	await frames(30)
	ecosystem.rain = 0.3 # Ordinary weather decision triggers the perch flight.
	ecosystem.storm_approaching = true
	var perched: Dictionary = await wait_for_contact("production_rail_arrival", 720, "perch")
	verify_actual_toes("production_rail", perched, Vector3.UP)
	check("ordinary weather flight physically arrives at the lodge rail", String(bird.get("state")) == "perch" and bird.global_position.distance_to(ecosystem.perch) < 0.05 and bool(perched.contact.get("contact_valid", false)), {"root": bird.global_position, "marker": ecosystem.perch})
	var rail_parent: Node = rail.get_parent()
	var rail_pose: Transform3D = rail.transform
	var rail_resource: Shape3D = rail.shape
	var previous_owner_id := rail.get_instance_id()
	rail.queue_free() # Keep the lodge StaticBody alive; only its support vanishes.
	var removed: Dictionary = helper.call("contact_snapshot", ecosystem.clock_seconds)
	check("queued removal of the rail shape invalidates contact immediately", not bool(removed.get("contact_valid", true)), removed)
	await frames(6)
	removed = snapshot("rail_shape_removed", true)
	check("missing real rail cannot retain valid footprint support", not bool(removed.contact.get("contact_valid", true)), removed.contact)
	var restored := CollisionShape3D.new()
	restored.transform = rail_pose
	restored.shape = rail_resource
	rail_parent.add_child(restored)
	check("restored support has a new physical shape owner", restored.get_instance_id() != previous_owner_id)
	var returned: Dictionary = await wait_for_contact("rail_restored_arrival", 600, "perch")
	verify_actual_toes("restored_production_rail", returned, Vector3.UP)
	check("restored rail requires fresh real contact before accepted perch", String(bird.get("state")) == "perch" and bool(returned.contact.get("contact_valid", false)), returned.contact)
	_finish()


func json_value(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is AABB:
		return {"position": json_value(value.position), "size": json_value(value.size)}
	if value is Dictionary:
		var out := {}
		for key in value:
			out[str(key)] = json_value(value[key])
		return out
	if value is Array or value is PackedVector3Array:
		var out: Array = []
		for child in value:
			out.append(json_value(child))
		return out
	if value is float and not is_finite(value):
		return str(value)
	return value


func _finish() -> void:
	var passed := checks.all(func(row: Dictionary) -> bool: return bool(row.passed))
	var hashes := {}
	for path in ["res://game/bird.gd", "res://game/fauna_quality_bird_contact.gd", "res://game/fauna_quality_bird_flight.gd", "res://game/fauna_quality_bird_senses.gd", "res://qa/fauna_quality_bird_contact_test.gd", "res://game/shared_objects.gd", "res://game/lodges.gd", Contact.SOURCE_ASSET]:
		hashes[path] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "absent"
	var report := {"passed": passed, "checks": checks, "observations": observations,
		"engine": Engine.get_version_info(), "renderer": RenderingServer.get_current_rendering_method(),
		"source_sha256": hashes, "qa_checkpoint_rays": qa_rays,
		"qa_ceiling_skin_scans": ceiling_skin_scans, "qa_ceiling_skin_scan_limit": CEILING_SKIN_SCAN_LIMIT,
		"ceiling_skin_trace": ceiling_skin_trace, "ordinary_alarm_events": alarm_events,
		"fixtures": ["staged initial rest on real flat/slope", "staged forage, real low ceiling, normal delayed hear_event, legacy public-row role replay, then actual ceiling removal and departure", "staged forage on physically inadequate narrow support", "one unchanged production cabin; weather-triggered ordinary perch flight", "actual rail shape removal/restoration while its StaticBody survives"],
		"limits": ["CPU evaluation of the actual imported skin; no raster/GPU readback claim", "extra QA checkpoint rays and bounded indexed skin scans are separate from production query budget", "fixed/limited test timing is not device performance", "no helper solve/probe/commit calls and no direct bone poses from this fixture", "overhead case adds at most 577 physics-frame waits within the unchanged external 90-second child deadline; only public initial conditions and captured legacy wire fields are staged", "role replay is a direct public-API fixture, not a LAN transport test; the landing wire key retains its existing _landing_state property mapping", "standing-rest skin is hypothetical imported-rest readback used only to verify that the fixed real ceiling obstructs standing anatomy"]}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_path.get_base_dir()))
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write bird contact report: " + output_path)
		quit(2)
		return
	file.store_string(JSON.stringify(json_value(report), "\t") + "\n")
	file.close()
	if is_instance_valid(world):
		world.queue_free()
	print("FAUNA_BIRD_CONTACT_COMPLETE " + str(passed))
	quit(0 if passed else 1)
