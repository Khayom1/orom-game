extends SceneTree
## Source-only until a coordinated native slot is granted. This fixture stages
## only public initial activity/needs/position, then observes ordinary Bird ticks.
## No helper timer, contact flag, goal, root transform or bone pose is rewritten
## during either observation window. Actual Water remains the authority.
## Independent toe/bill rays and at most six full-skin scans are QA work only.
## The +13 mm bank proposal was rejected by source geometry, never run natively.
## Godot4.6 named Skin binds and skeleton-local poses:
## https://docs.godotengine.org/en/4.6/classes/class_skin.html
## https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html
## A higher process_priority observes the Bird after its ordinary _process:
## https://docs.godotengine.org/en/4.6/classes/class_node.html#class-node-property-process-priority

const Bird = preload("res://game/bird.gd")
const Contact = preload("res://game/fauna_quality_bird_contact.gd")
const Water = preload("res://game/rural_layout.gd")
const Writer = preload("res://qa/fauna_quality_json.gd")
const SPARROW_SHA256 := "7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947"
const BANK_TOP_M := 0.006
const FORAGE_TOP_M := 0.04
const BOTTOM_TOP_M := -0.10
const WINDOW_SECONDS := 12.0
const WINDOW_WALL_SECONDS := 35.0
const MAX_SAMPLES := 1500
const MAX_SKIN_SCANS := 6
const TOLERANCE_M := 0.002
const SOURCE_PATHS: Array[String] = ["game/bird.gd", "game/fauna_quality_bird_contact.gd",
	"game/fauna_quality_bird_flight.gd", "game/fauna_quality_bird_senses.gd", "game/rural_layout.gd",
	"qa/fauna_quality_bird_feeding_test.gd", "qa/fauna_quality_json.gd", "qa/living_world_test.gd",
	"qa/residents_test.gd", "qa/fauna_quality_bird_contact_test.gd", "project.godot",
	"assets/wildlife/sparrow.glb"]

var world: Node3D
var ecosystem: FixtureEcosystem
var observer: FrameObserver
var checks: Array[Dictionary] = []
var phases: Array[Dictionary] = []
var tracks: Array[Dictionary] = []
var geometry: Array[Dictionary] = []
var skin_scans: Array[Dictionary] = []
var staging: Array[Dictionary] = []
var source_before: Dictionary = {}
var started_usec: int = 0
var qa_rays: int = 0
var observing: bool = false
var phase_process_deltas: Array[float] = []
var phase_wall_intervals: Array[float] = []
var phase_previous_usec: int = 0
var output_path: String = "res://build/fauna-quality-bird-feeding.json"


class FixtureEcosystem extends Node3D:
	var clock_seconds := 0.0
	var hour := 10.0
	var wind := 0.1
	var rain := 0.0
	var season := 1
	var storm_approaching := false
	var player: Node3D
	var solids: Array[Dictionary] = []
	var logical_calls := 0
	func _process(delta: float) -> void:
		clock_seconds += delta
	func ground(x: float, z: float) -> float:
		var height := -INF
		for solid: Dictionary in solids:
			if x >= float(solid.x_min) and x <= float(solid.x_max) and z >= float(solid.z_min) and z <= float(solid.z_max):
				height = maxf(height, float(solid.top_m))
		return height
	func bird_ground_point(at: Vector3) -> Vector3:
		return Vector3(at.x, ground(at.x, at.z) + 0.02, at.z)
	func bird_water_point(x: float) -> Vector3:
		return Vector3(x, ground(x, 0.055) + 0.02, 0.055)
	func bird_perch_point(_id: int) -> Vector3:
		return Vector3(-2.0, 0.06, 2.0)
	func bird_call(_at: Vector3, _variant: int) -> void:
		logical_calls += 1


class FrameObserver extends Node:
	signal sampled
	var sample: Callable
	func _process(delta: float) -> void:
		if sample.is_valid():
			sample.call(delta)
		sampled.emit()


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))


func frames(count: int) -> void:
	for _index: int in range(count):
		await physics_frame


func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCE_PATHS:
		result[path] = FileAccess.get_sha256("res://" + path) if FileAccess.file_exists("res://" + path) else "MISSING"
	return result


func box(label: String, center: Vector3, size: Vector3) -> Dictionary:
	var body := StaticBody3D.new()
	body.name = label
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	var record := {"label": label, "center": center, "size": size,
		"x_min": center.x - size.x * 0.5, "x_max": center.x + size.x * 0.5,
		"z_min": center.z - size.z * 0.5, "z_max": center.z + size.z * 0.5,
		"bottom_m": center.y - size.y * 0.5, "top_m": center.y + size.y * 0.5,
		"collider_id": body.get_instance_id(), "added_clock": ecosystem.clock_seconds}
	geometry.append(record)
	return record


func add_bird(id: int, at: Vector3, activity: String) -> Bird:
	var specimen := Bird.new()
	specimen.bird_id = id
	specimen.visuals_enabled = true
	specimen.ecosystem = ecosystem
	specimen.position = at
	ecosystem.add_child(specimen)
	# Disclosed initial conditions after _ready, before observation begins.
	specimen.state = activity
	specimen.state_age = 0.0
	specimen.state_duration = 600.0
	specimen.goal = at
	specimen.heading = 0.0
	specimen.rotation = Vector3.ZERO
	specimen.hunger = 0.8
	specimen.thirst = 0.8
	specimen.fear = 0.0
	staging.append({"bird_id": id, "clock": ecosystem.clock_seconds, "activity": activity,
		"position": at, "heading": 0.0, "initial_hunger": 0.8, "initial_thirst": 0.8,
		"initial_activity_duration": 600.0, "visuals_enabled": true})
	return specimen


func find_mesh(node: Node, rig: Skeleton3D) -> MeshInstance3D:
	if node is MeshInstance3D:
		var candidate := node as MeshInstance3D
		if candidate.skin != null and candidate.get_node_or_null(candidate.skeleton) == rig:
			return candidate
	for child: Node in node.get_children():
		var found: MeshInstance3D = find_mesh(child, rig)
		if found != null:
			return found
	return null


func skin_reader(specimen: Bird) -> Dictionary:
	# Read named binds once. No source/export index is treated as a bone index.
	var rig: Skeleton3D = specimen.skeleton
	if rig == null:
		return {"valid": false, "reason": "actual_skeleton_missing"}
	var mesh: MeshInstance3D = find_mesh(specimen, rig)
	if mesh == null or mesh.skin == null or not (mesh.mesh is ArrayMesh):
		return {"valid": false, "reason": "actual_named_skin_missing"}
	if not (rig.global_transform.affine_inverse() * mesh.global_transform).is_equal_approx(Transform3D.IDENTITY):
		return {"valid": false, "reason": "mesh_and_skeleton_frames_differ"}
	var imported := mesh.mesh as ArrayMesh
	var skin: Skin = mesh.skin
	if imported.get_surface_count() != 1 or skin.get_bind_count() != 41 or rig.get_bone_count() != 41:
		return {"valid": false, "reason": "pinned_surface_or_named_bind_count"}
	var names: Array[String] = []
	var bones: Array[int] = []
	var binds: Array[Transform3D] = []
	var original_positions: Array[Vector3] = []
	var original_scales: Array[Vector3] = []
	for index: int in range(skin.get_bind_count()):
		var name: String = String(skin.get_bind_name(index))
		var bone: int = rig.find_bone(name)
		if name.is_empty() or bone < 0 or bones.has(bone):
			return {"valid": false, "reason": "unresolved_or_duplicate_named_bind"}
		names.append(name)
		bones.append(bone)
		binds.append(skin.get_bind_pose(index))
	for index: int in range(rig.get_bone_count()):
		original_positions.append(rig.get_bone_pose_position(index))
		original_scales.append(rig.get_bone_pose_scale(index))
	var arrays: Array = imported.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bone_indices: Variant = arrays[Mesh.ARRAY_BONES]
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	var influences: int = 8 if (imported.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	if vertices.size() != 840 or indices.size() != 1242 * 3 or bone_indices.size() != 840 * influences or weights.size() != bone_indices.size():
		return {"valid": false, "reason": "pinned_geometry_or_weight_count"}
	var referenced: Dictionary = {}
	for index: int in indices:
		if index < 0 or index >= vertices.size():
			return {"valid": false, "reason": "actual_index_out_of_bounds"}
		referenced[index] = true
	if referenced.size() != 840:
		return {"valid": false, "reason": "all_840_vertices_must_be_referenced"}
	var records: Array[Dictionary] = []
	var torso_count := 0
	for index: int in range(vertices.size()):
		var links: Array[Dictionary] = []
		var total_weight := 0.0
		var torso := false
		for slot: int in range(influences):
			var offset: int = index * influences + slot
			var weight: float = float(weights[offset])
			if not is_finite(weight) or weight < 0.0:
				return {"valid": false, "reason": "invalid_actual_weight"}
			if weight == 0.0:
				continue
			var bind: int = int(bone_indices[offset])
			if bind < 0 or bind >= bones.size():
				return {"valid": false, "reason": "actual_bind_index_out_of_bounds"}
			links.append({"bone": bones[bind], "local": binds[bind] * vertices[index], "weight": weight})
			total_weight += weight
			torso = torso or names[bind] == "sparrow Spine"
		if absf(total_weight - 1.0) > 0.001 or not vertices[index].is_finite():
			return {"valid": false, "reason": "actual_vertex_or_weight_sum"}
		records.append({"vertex": index, "links": links, "torso": torso})
		torso_count += 1 if torso else 0
	return {"valid": torso_count > 0, "rig": rig, "mesh": mesh, "records": records,
		"original_positions": original_positions, "original_scales": original_scales,
		"proof": {"vertices": records.size(), "indices": indices.size(), "named_binds": names,
			"bone_indices_resolved_by_name": bones, "influences": influences, "torso_vertices": torso_count,
			"torso_definition": "any positive imported weight on named sparrow Spine",
			"mesh_resource_path": imported.resource_path, "skin_resource_path": skin.resource_path}}


func begin_track(label: String, specimen: Bird, positive: bool, support: Dictionary, expected_activity: String) -> Dictionary:
	var quality: Dictionary = specimen.quality_snapshot()
	var metrics: Dictionary = quality.get("metrics", {})
	var reader: Dictionary = skin_reader(specimen)
	var calibration: Dictionary = specimen.contact.diagnostics().get("calibration", {})
	check(label + ": actual immutable skin is calibrated and independently readable",
		bool(reader.get("valid", false)) and bool(calibration.get("calibrated", false)),
		{"reader": reader.get("proof", {"reason": reader.get("reason", "unknown")}), "calibration": calibration})
	return {"label": label, "bird": specimen, "positive": positive, "support": support,
		"activity": expected_activity, "reader": reader, "start_goal": specimen.goal,
		"start_hunger": specimen.hunger, "start_thirst": specimen.thirst, "start_metrics": metrics.duplicate(true),
		"previous_hunger": specimen.hunger, "previous_thirst": specimen.thirst, "previous_metrics": metrics.duplicate(true),
		"history": [], "audits": [], "events": [], "violations": [], "violation_count": 0,
		"frames": 0, "contacts": 0, "eligible_frames": 0, "unsupported_pecks": 0, "unsupported_audits": 0, "covered_pecks": 0,
		"negative_need_frames": 0, "last_audit": -INF, "episode": 0, "peck_active": false,
		"episode_food": 0, "episode_water": 0, "peak_scanned": false, "event_scans": 0,
		"positive_skin_scans": 0, "maximum_peck": 0.0, "last": {}}


func violation(track: Dictionary, reason: String, row: Dictionary) -> void:
	track.violation_count = int(track.violation_count) + 1
	if (track.violations as Array).size() < 32:
		track.violations.append({"reason": reason, "frame": row.process_frame, "clock": row.clock,
			"hunger_delta": row.hunger_delta, "thirst_delta": row.thirst_delta,
			"food_delta": row.food_delta, "water_delta": row.water_delta})


func solid_under(point: Vector3) -> Dictionary:
	var result: Dictionary = {}
	for solid: Dictionary in geometry:
		if point.x >= float(solid.x_min) and point.x <= float(solid.x_max) and point.z >= float(solid.z_min) and point.z <= float(solid.z_max):
			if result.is_empty() or float(solid.top_m) > float(result.top_m):
				result = solid
	return result


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	qa_rays += 1
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false}
	return {"hit": true, "position": hit.position, "normal": hit.normal, "collider_id": int(hit.collider_id)}


func audit_geometry(track: Dictionary, row: Dictionary, contact: Dictionary) -> Dictionary:
	var toe_rows: Array[Dictionary] = []
	var feet_match: bool = bool(contact.get("calibrated", false)) and contact.get("mode", "") == "skin"
	var dry_feet := true
	for foot: Dictionary in contact.get("feet", []):
		for point: Vector3 in foot.get("toe_points", []):
			var actual: Dictionary = ray(point + Vector3.UP * 0.01, point - Vector3.UP * 0.02)
			var gap := INF
			var agrees := false
			var water_y: float = Water.water_height(point.x, point.z)
			var dry := false
			if bool(actual.hit):
				gap = (point - (actual.position as Vector3)).dot(actual.normal)
				agrees = int(actual.collider_id) == int(track.support.collider_id) and int(actual.collider_id) == int(foot.get("collider_id", -1)) and (actual.normal as Vector3).dot(Vector3.UP) > 0.999
				dry = not is_finite(water_y) or (actual.position as Vector3).y > water_y
			feet_match = feet_match and agrees and absf(gap) <= TOLERANCE_M
			dry_feet = dry_feet and dry and (String(track.activity) != "drink" or point.z >= 0.0)
			toe_rows.append({"side": foot.get("side", ""), "point": point, "ray": actual,
				"signed_gap_m": gap, "matches_expected_solid": agrees, "water_y": water_y, "dry": dry})
	feet_match = feet_match and toe_rows.size() == 8
	var bill: Dictionary = contact.get("bill", {})
	var surface: Dictionary = {"hit": false}
	var food_ok := false
	var water_ok := false
	var water_y := -INF
	var upper_gap := INF
	var bill_minimum_gap := INF
	var exposed := false
	if bool(bill.get("valid", false)):
		var upper: Vector3 = bill.upper
		water_y = Water.water_height(upper.x, upper.z)
		# Begin above every fixture solid, even if a wrong pose enters a deck.
		# Starting below the deck would silently miss the known obstruction risk.
		surface = ray(Vector3(upper.x, maxf(0.25, upper.y + 0.10), upper.z), Vector3(upper.x, minf(-0.20, upper.y - 0.15), upper.z))
		if bool(surface.hit):
			exposed = is_finite(water_y) and (surface.position as Vector3).y <= water_y - 0.0005
			for label: String in ["upper", "lower", "underside"]:
				bill_minimum_gap = minf(bill_minimum_gap, ((bill[label] as Vector3) - (surface.position as Vector3)).dot(surface.normal))
			upper_gap = upper.y - water_y - 0.001
			food_ok = feet_match and not exposed and absf(bill_minimum_gap - 0.0005) <= 0.0025
			water_ok = feet_match and dry_feet and exposed and absf(upper_gap) <= 0.003 and (bill.lower as Vector3).y >= water_y - 0.012 and (bill.underside as Vector3).y >= water_y - 0.012
	var result := {"process_frame": row.process_frame, "physics_frame": row.physics_frame, "clock": row.clock,
		"peck_weight": row.peck_weight, "toe_count": toe_rows.size(), "toes": toe_rows,
		"all_eight_supported": feet_match, "all_feet_dry_and_bank_side": dry_feet,
		"bill": bill.duplicate(true), "bill_ray": surface, "water_y": water_y,
		"water_exposed": exposed, "upper_water_clearance_m": upper_gap,
		"minimum_bill_solid_gap_m": bill_minimum_gap, "food_geometry_valid": food_ok, "water_geometry_valid": water_ok}
	track.audits.append(result)
	track.last_audit = float(row.clock)
	return result


func scan_skin(track: Dictionary, row: Dictionary, reason: String) -> void:
	if skin_scans.size() >= MAX_SKIN_SCANS or not bool(track.reader.get("valid", false)):
		return
	var reader: Dictionary = track.reader
	var rig: Skeleton3D = reader.rig
	var mesh: MeshInstance3D = reader.mesh
	var bone_poses: Array[Transform3D] = []
	var pose_rows: Array[Dictionary] = []
	var unchanged := (rig.global_transform.affine_inverse() * mesh.global_transform).is_equal_approx(Transform3D.IDENTITY)
	for index: int in range(rig.get_bone_count()):
		var pose: Transform3D = rig.get_bone_global_pose(index)
		bone_poses.append(pose)
		pose_rows.append({"bone": index, "name": rig.get_bone_name(index), "origin": pose.origin,
			"basis_x": pose.basis.x, "basis_y": pose.basis.y, "basis_z": pose.basis.z})
		unchanged = unchanged and rig.get_bone_pose_position(index).is_equal_approx(reader.original_positions[index]) and rig.get_bone_pose_scale(index).is_equal_approx(reader.original_scales[index])
	var minimum: Dictionary = {}
	var torso_minimum: Dictionary = {}
	var lowest: Array[Dictionary] = []
	var count := 0
	var valid := unchanged
	for vertex: Dictionary in reader.records:
		var point := Vector3.ZERO
		for link: Dictionary in vertex.links:
			point += (bone_poses[int(link.bone)] * (link.local as Vector3)) * float(link.weight)
		point = rig.global_transform * point
		var solid: Dictionary = solid_under(point)
		var clearance: float = point.y - float(solid.top_m) if not solid.is_empty() else INF
		var value := {"vertex": vertex.vertex, "point": point, "clearance_m": clearance,
			"solid": solid.get("label", "none"), "solid_top_m": solid.get("top_m", INF),
			"collider_id": solid.get("collider_id", -1), "torso": vertex.torso}
		valid = valid and point.is_finite() and is_finite(clearance)
		if minimum.is_empty() or clearance < float(minimum.clearance_m):
			minimum = value
		if bool(vertex.torso) and (torso_minimum.is_empty() or clearance < float(torso_minimum.clearance_m)):
			torso_minimum = value
		lowest.append(value)
		lowest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.clearance_m) < float(b.clearance_m))
		if lowest.size() > 3:
			lowest.pop_back()
		count += 1
	if not torso_minimum.is_empty() and not lowest.has(torso_minimum):
		lowest.append(torso_minimum)
	var confirmations: Array[Dictionary] = []
	for candidate: Dictionary in lowest:
		var point: Vector3 = candidate.point
		var observed: Dictionary = ray(Vector3(point.x, maxf(0.25, point.y + 0.10), point.z), Vector3(point.x, minf(-0.20, point.y - 0.15), point.z))
		var agrees := bool(observed.hit)
		var native_gap := INF
		if agrees:
			native_gap = (point - (observed.position as Vector3)).dot(observed.normal)
			agrees = int(observed.collider_id) == int(candidate.collider_id) and absf((observed.position as Vector3).y - float(candidate.solid_top_m)) <= 0.0001 and (observed.normal as Vector3).dot(Vector3.UP) > 0.999
		valid = valid and agrees
		confirmations.append({"vertex": candidate.vertex, "actual_point": point, "ray": observed,
			"native_gap_m": native_gap, "analytic_box_and_native_solid_agree": agrees})
	valid = valid and count == 840 and not minimum.is_empty() and not torso_minimum.is_empty()
	var clearance_ok := valid and float(minimum.get("clearance_m", -INF)) >= -TOLERANCE_M and float(torso_minimum.get("clearance_m", -INF)) >= -TOLERANCE_M
	skin_scans.append({"bird": track.label, "reason": reason, "process_frame": row.process_frame,
		"physics_frame": row.physics_frame, "clock": row.clock, "peck_weight": row.peck_weight,
		"vertices_evaluated": count, "minimum_full_skin": minimum, "minimum_spine_weighted_torso": torso_minimum,
		"independent_solid_rays": confirmations, "unchanged_imported_translations_scales_and_frames": unchanged,
		"calculation_valid": valid, "solid_clearance_valid": clearance_ok, "bone_poses": pose_rows,
		"skeleton_world_origin": rig.global_transform.origin, "skeleton_world_basis_x": rig.global_basis.x,
		"skeleton_world_basis_y": rig.global_basis.y, "skeleton_world_basis_z": rig.global_basis.z})
	track.positive_skin_scans = int(track.positive_skin_scans) + 1


func sample_frame(delta: float) -> void:
	if not observing:
		return
	phase_process_deltas.append(delta)
	var observed_usec: int = Time.get_ticks_usec()
	if phase_previous_usec > 0:
		phase_wall_intervals.append(float(observed_usec - phase_previous_usec) / 1000000.0)
	phase_previous_usec = observed_usec
	for track: Dictionary in tracks:
		var specimen: Bird = track.bird
		var quality: Dictionary = specimen.quality_snapshot()
		var contact: Dictionary = quality.get("contact", {})
		var metrics: Dictionary = quality.get("metrics", {})
		var previous: Dictionary = track.previous_metrics
		var food_delta: int = int(metrics.get("food_bites", -999)) - int(previous.get("food_bites", 0))
		var water_delta: int = int(metrics.get("water_sips", -999)) - int(previous.get("water_sips", 0))
		var row := {"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames(),
			"clock": ecosystem.clock_seconds, "delta": delta, "state": specimen.state,
			"position": specimen.global_position, "goal": specimen.goal,
			"hunger": specimen.hunger, "thirst": specimen.thirst,
			"hunger_delta": specimen.hunger - float(track.previous_hunger), "thirst_delta": specimen.thirst - float(track.previous_thirst),
			"food_delta": food_delta, "water_delta": water_delta, "food_bites": metrics.get("food_bites", -1),
			"water_sips": metrics.get("water_sips", -1), "food_seconds": metrics.get("food_seconds", -1.0),
			"drink_seconds": metrics.get("drink_seconds", -1.0), "peck_weight": quality.get("peck_weight", 0.0),
			"crouch_m": quality.get("crouch_m", 0.0), "food_contact": quality.get("food_contact", false),
			"water_contact": quality.get("water_contact", false), "contact_valid": contact.get("contact_valid", false),
			"supported": contact.get("supported", false), "footprint_ready": contact.get("footprint_ready", false),
			"calibrated": contact.get("calibrated", false), "mode": contact.get("mode", ""),
			"bill": (contact.get("bill", {}) as Dictionary).duplicate(true)}
		var eligible := float(row.peck_weight) >= 0.25 and specimen.state == String(track.activity)
		if eligible and not bool(track.peck_active):
			track.episode = int(track.episode) + 1
			track.episode_food = 0
			track.episode_water = 0
		track.peck_active = eligible
		row.episode = track.episode
		track.episode_food = int(track.episode_food) + food_delta
		track.episode_water = int(track.episode_water) + water_delta
		track.maximum_peck = maxf(float(track.maximum_peck), float(row.peck_weight))
		track.frames = int(track.frames) + 1
		track.eligible_frames = int(track.eligible_frames) + (1 if eligible else 0)
		track.contacts = int(track.contacts) + (1 if bool(row.contact_valid) else 0)
		if eligible and bool(row.supported) and not bool(row.footprint_ready):
			track.unsupported_pecks = int(track.unsupported_pecks) + 1
		var decreased := float(row.hunger_delta) < -0.000001 or float(row.thirst_delta) < -0.000001
		track.negative_need_frames = int(track.negative_need_frames) + (1 if decreased else 0)
		if not metrics.has_all(["food_bites", "water_sips", "food_seconds", "drink_seconds"]):
			violation(track, "production feeding metrics are missing", row)
		if food_delta < 0 or food_delta > 1 or water_delta < 0 or water_delta > 1 or int(track.episode_food) > 1 or int(track.episode_water) > 1:
			violation(track, "more than one credit per observed peck episode or a counter reversal", row)
		if (float(row.hunger_delta) < -0.000001 and food_delta != 1) or (float(row.thirst_delta) < -0.000001 and water_delta != 1):
			violation(track, "need decreased without its same-frame contact event", row)
		if food_delta == 1 and (not bool(row.food_contact) or not bool(row.contact_valid) or specimen.state != "forage" or not eligible):
			violation(track, "grain was credited without actual eligible contact", row)
		if water_delta == 1 and (not bool(row.water_contact) or not bool(row.contact_valid) or specimen.state != "drink" or not eligible):
			violation(track, "sip was credited without actual eligible contact", row)
		if (food_delta == 1 and absf(float(row.hunger_delta) - (delta * 0.006 - 0.035)) > 0.00001) or (water_delta == 1 and absf(float(row.thirst_delta) - (delta * 0.004 - 0.055)) > 0.00001):
			violation(track, "observed discrete credit differs from one grain or sip", row)
		var event := food_delta != 0 or water_delta != 0 or decreased
		if event or (eligible and ecosystem.clock_seconds - float(track.last_audit) >= 0.4):
			var audit: Dictionary = audit_geometry(track, row, contact)
			if eligible and bool(row.supported) and int(audit.toe_count) == 8 and not bool(audit.all_eight_supported):
				track.unsupported_audits = int(track.unsupported_audits) + 1
			if eligible and bool(row.contact_valid) and bool(audit.all_eight_supported) and bool(audit.bill_ray.hit) and is_finite(float(audit.water_y)) and not bool(audit.water_exposed):
				if int(audit.bill_ray.get("collider_id", -2)) == int(track.get("cover_id", -1)):
					track.covered_pecks = int(track.covered_pecks) + 1
			if (food_delta > 0 and not bool(audit.food_geometry_valid)) or (water_delta > 0 and not bool(audit.water_geometry_valid)):
				violation(track, "same-frame independent rays reject the accepted resource geometry", row)
			if event:
				track.events.append({"sample": row.duplicate(true), "geometry": audit.duplicate(true),
					"production_feeding_surface": quality.get("feeding_surface", {}).duplicate(true)})
		if bool(track.positive) and bool(track.reader.get("valid", false)):
			var near_peak := float(row.peck_weight) >= 0.99 and not bool(track.peak_scanned)
			var contact_event := (food_delta == 1 or water_delta == 1) and int(track.event_scans) < 2
			if near_peak or contact_event:
				scan_skin(track, row, "near_peak_and_contact" if near_peak and contact_event else ("near_peak" if near_peak else "accepted_contact"))
				track.peak_scanned = bool(track.peak_scanned) or near_peak
				track.event_scans = int(track.event_scans) + (1 if contact_event else 0)
		if bool(track.positive) and (specimen.state != String(track.activity) or not specimen.goal.is_equal_approx(track.start_goal)):
			violation(track, "positive initial activity or goal changed during the observation", row)
		track.history.append(row)
		track.last = row
		track.previous_hunger = specimen.hunger
		track.previous_thirst = specimen.thirst
		track.previous_metrics = metrics.duplicate(true)


func track_report(track: Dictionary) -> Dictionary:
	var row: Dictionary = track.last
	var metrics: Dictionary = track.previous_metrics
	return {"label": track.label, "positive": track.positive, "activity": track.activity,
		"start_hunger": track.start_hunger, "end_hunger": row.get("hunger", track.start_hunger),
		"start_thirst": track.start_thirst, "end_thirst": row.get("thirst", track.start_thirst),
		"start_metrics": track.start_metrics, "end_metrics": metrics, "frames": track.frames,
		"contacts": track.contacts, "eligible_frames": track.eligible_frames,
		"unsupported_pecks": track.unsupported_pecks, "unsupported_audits": track.unsupported_audits, "covered_pecks": track.covered_pecks,
		"negative_need_frames": track.negative_need_frames, "peak_scanned": track.peak_scanned,
		"maximum_peck": track.maximum_peck, "skin_scans": track.positive_skin_scans,
		"skin_reader": track.reader.get("proof", {"valid": false}), "violation_count": track.violation_count,
		"violations": track.violations, "history": track.history, "audits": track.audits, "events": track.events}


func interval_summary(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"count": 0, "mean_seconds": 0.0, "median_seconds": 0.0, "minimum_seconds": 0.0, "maximum_seconds": 0.0}
	var ordered: Array[float] = values.duplicate()
	ordered.sort()
	var total := 0.0
	for value: float in values:
		total += value
	var middle: int = int(float(ordered.size()) * 0.5)
	var median: float = ordered[middle] if ordered.size() % 2 == 1 else (ordered[middle - 1] + ordered[middle]) * 0.5
	return {"count": values.size(), "mean_seconds": total / float(values.size()),
		"median_seconds": median, "minimum_seconds": ordered[0], "maximum_seconds": ordered[-1]}


func observe_phase(label: String) -> void:
	var begin_clock: float = ecosystem.clock_seconds
	var begin_usec: int = Time.get_ticks_usec()
	var begin_physics: int = Engine.get_physics_frames()
	var phase_cap: int = Engine.max_fps
	phase_process_deltas = []
	phase_wall_intervals = []
	phase_previous_usec = 0
	var samples := 0
	observing = true
	while ecosystem.clock_seconds - begin_clock < WINDOW_SECONDS and samples < MAX_SAMPLES and float(Time.get_ticks_usec() - begin_usec) / 1000000.0 < WINDOW_WALL_SECONDS:
		await observer.sampled
		samples += 1
	observing = false
	var results: Array[Dictionary] = []
	for track: Dictionary in tracks:
		results.append(track_report(track))
	var elapsed: float = ecosystem.clock_seconds - begin_clock
	var process_summary: Dictionary = interval_summary(phase_process_deltas)
	var wall_summary: Dictionary = interval_summary(phase_wall_intervals)
	phases.append({"label": label, "start_clock": begin_clock, "end_clock": ecosystem.clock_seconds,
		"simulation_seconds": elapsed, "wall_seconds": float(Time.get_ticks_usec() - begin_usec) / 1000000.0,
		"process_samples": samples, "physics_frames": Engine.get_physics_frames() - begin_physics,
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "configured_max_fps": phase_cap,
		"actual_process_deltas_seconds": phase_process_deltas, "process_interval_summary": process_summary,
		"observer_wall_intervals_seconds": phase_wall_intervals, "wall_interval_summary": wall_summary,
		"results": results})
	check(label + ": the bounded ordinary observation reaches its disclosed twelve-second window",
		elapsed >= WINDOW_SECONDS and samples < MAX_SAMPLES, {"simulation_seconds": elapsed, "samples": samples})
	if label == "positive_food_and_water":
		var fixed_fps_requested := false
		for argument: String in OS.get_cmdline_args():
			fixed_fps_requested = fixed_fps_requested or argument == "--fixed-fps" or argument.begins_with("--fixed-fps=")
		check("positive feeding actually advances with mean ordinary process intervals of at least90ms",
			phase_cap == 10 and int(process_summary.count) > 0 and float(process_summary.mean_seconds) >= 0.09 and not fixed_fps_requested,
			{"configured_max_fps": phase_cap, "actual_process_intervals": process_summary,
				"observer_wall_intervals": wall_summary, "fixed_fps_requested": fixed_fps_requested,
				"limit": "Cadence correctness under an intentional work cap, not a device performance measurement."})
	for track: Dictionary in tracks:
		check(String(track.label) + ": every recorded decrement is contact-locked and independently supported",
			int(track.violation_count) == 0 and int(track.frames) > 0,
			{"violations": track.violation_count, "first_failures": track.violations})


func verify_positive(track: Dictionary, metric: String, duration: String, need: String) -> void:
	var after: Dictionary = track.previous_metrics
	var before: Dictionary = track.start_metrics
	var count: int = int(after.get(metric, -1)) - int(before.get(metric, 0))
	var contact_seconds: float = float(after.get(duration, -1.0)) - float(before.get(duration, 0.0))
	var need_delta: float = float(track.last.get(need, INF)) - float(track["start_" + need])
	check(String(track.label) + ": real contact produces positive discrete consumption and reduced need",
		count > 0 and contact_seconds > 0.0 and need_delta < -0.000001 and int(track.negative_need_frames) > 0,
		{"accepted_count": count, "actual_contact_seconds": contact_seconds, "net_need_delta": need_delta,
			"recorded_events": track.events.size(), "same_frame_decrements": track.negative_need_frames})
	check(String(track.label) + ": an ordinary peak and actual skin checkpoints were observed",
		bool(track.peak_scanned) and int(track.positive_skin_scans) > 0,
		{"maximum_peck": track.maximum_peck, "skin_checkpoints": track.positive_skin_scans})


func _run() -> void:
	started_usec = Time.get_ticks_usec()
	Engine.max_fps = 60 # Work cap, not performance evidence. Physics settings unchanged.
	var run_tag := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):
			run_tag = argument.trim_prefix("--fauna-quality-run=")
	for index: int in range(run_tag.length()):
		var code: int = run_tag.unicode_at(index)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 95]):
			push_error("Bird feeding QA run tag requires letters, digits, hyphen or underscore")
			quit(2)
			return
	if run_tag.length() > 64:
		push_error("Bird feeding QA run tag exceeds 64 characters")
		quit(2)
		return
	output_path = "res://build/fauna-quality-bird-feeding" + ("-" + run_tag if not run_tag.is_empty() else "") + ".json"
	if FileAccess.file_exists(output_path) or FileAccess.file_exists(output_path + ".part"):
		push_error("Bird feeding QA requires a fresh report path: " + output_path)
		quit(2)
		return
	source_before = hashes()
	check("the immutable actual sparrow GLB is present and pinned", FileAccess.file_exists(Contact.SOURCE_ASSET) and FileAccess.get_sha256(Contact.SOURCE_ASSET) == SPARROW_SHA256 and Contact.SOURCE_SHA256 == SPARROW_SHA256)
	check("the imported actual visual scene is available", ResourceLoader.exists(Contact.SOURCE_ASSET))
	check("all required source and original QA files are available for byte comparison", not source_before.values().has("MISSING"))
	if not bool(checks[0].passed) or not bool(checks[1].passed) or not bool(checks[2].passed):
		await finish()
		return
	world = Node3D.new()
	root.add_child(world)
	ecosystem = FixtureEcosystem.new()
	ecosystem.process_priority = -100
	world.add_child(ecosystem)
	ecosystem.solids = geometry
	ecosystem.player = Node3D.new()
	ecosystem.player.position = Vector3(0.0, 1.0, 12.0)
	world.add_child(ecosystem.player)
	box("underwater_bottom", Vector3(2.0, -0.20, 1.0), Vector3(12.0, 0.20, 6.0))
	var forage_floor: Dictionary = box("forage_floor", Vector3(-2.0, (FORAGE_TOP_M + BOTTOM_TOP_M) * 0.5, 2.0), Vector3(1.2, FORAGE_TOP_M - BOTTOM_TOP_M, 1.2))
	var bank: Dictionary = box("dry_bank", Vector3(2.0, (BANK_TOP_M + BOTTOM_TOP_M) * 0.5, 0.4), Vector3(1.2, BANK_TOP_M - BOTTOM_TOP_M, 0.8))
	check("fixture keeps the real water authority and a lower solid bottom", Water.water_height(2.0, -0.04) == 0.0 and BANK_TOP_M > Water.water_height(2.0, 0.03) and BOTTOM_TOP_M < Water.water_height(2.0, -0.04), {"bank_top_m": BANK_TOP_M, "bottom_top_m": BOTTOM_TOP_M, "water_y": Water.water_height(2.0, -0.04)})
	await frames(2) # Register disclosed real solids before creating any Bird.
	var feeding: Bird = add_bird(0, Vector3(-2.0, FORAGE_TOP_M + 0.02, 2.0), "forage")
	var drinking: Bird = add_bird(1, Vector3(2.0, BANK_TOP_M + 0.02, 0.055), "drink")
	tracks = [begin_track("flat_forage", feeding, true, forage_floor, "forage"), begin_track("open_water_bank", drinking, true, bank, "drink")]
	observer = FrameObserver.new()
	observer.process_priority = 100
	observer.sample = sample_frame
	world.add_child(observer)
	Engine.max_fps = 10 # Ordinary long deltas exercise the stale-surface path.
	await observe_phase("positive_food_and_water")
	Engine.max_fps = 60 # The unchanged negative controls keep their original cap.
	verify_positive(tracks[0], "food_bites", "food_seconds", "hunger")
	verify_positive(tracks[1], "water_sips", "drink_seconds", "thirst")
	tracks.clear()
	feeding.queue_free()
	var transition_before := {"clock": ecosystem.clock_seconds, "hunger": drinking.hunger,
		"thirst": drinking.thirst, "quality": drinking.quality_snapshot()}
	var cover: Dictionary = box("dry_cover_over_water", Vector3(2.0, (BANK_TOP_M + BOTTOM_TOP_M) * 0.5, -0.25), Vector3(1.2, BANK_TOP_M - BOTTOM_TOP_M, 0.5))
	var narrow: Dictionary = box("incomplete_footprint", Vector3(6.0, (BANK_TOP_M + BOTTOM_TOP_M) * 0.5, 0.035), Vector3(0.16, BANK_TOP_M - BOTTOM_TOP_M, 0.024))
	await frames(2) # No accepted observation is claimed before collider registration.
	staging.append({"transition": "add_dry_water_cover_without_reposing_existing_drinker",
		"clock": ecosystem.clock_seconds, "before": transition_before,
		"after": {"hunger": drinking.hunger, "thirst": drinking.thirst, "quality": drinking.quality_snapshot()},
		"registered_cover": cover, "unobserved_registration_physics_frames": 2})
	var unsupported: Bird = add_bird(2, Vector3(6.0, BANK_TOP_M + 0.02, 0.055), "drink")
	tracks = [begin_track("covered_water", drinking, false, bank, "drink"), begin_track("unsupported_footprint", unsupported, false, narrow, "drink")]
	tracks[0].cover_id = int(cover.collider_id)
	await observe_phase("physical_negative_controls")
	for track: Dictionary in tracks:
		var water_sips: int = int(track.previous_metrics.get("water_sips", -1)) - int(track.start_metrics.get("water_sips", 0))
		var thirst_delta: float = float(track.last.get("thirst", -INF)) - float(track.start_thirst)
		check(String(track.label) + ": no drinking is credited through a solid or incomplete footprint",
			water_sips == 0 and int(track.negative_need_frames) == 0 and thirst_delta >= -0.000001,
			{"water_sips": water_sips, "thirst_delta": thirst_delta, "negative_need_frames": track.negative_need_frames})
	check("covered water is actually tested above the dry platform while all eight toes remain supported", int(tracks[0].covered_pecks) > 0, tracks[0].covered_pecks)
	check("the narrow support exposes supported centres and an independently rejected toe footprint during pecks", int(tracks[1].unsupported_pecks) > 0 and int(tracks[1].unsupported_audits) > 0, {"unsupported_pecks": tracks[1].unsupported_pecks, "fresh_toe_audits": tracks[1].unsupported_audits})
	var skins_ok := not skin_scans.is_empty() and skin_scans.size() <= MAX_SKIN_SCANS
	var minima: Array[Dictionary] = []
	for scan: Dictionary in skin_scans:
		skins_ok = skins_ok and bool(scan.solid_clearance_valid)
		minima.append({"bird": scan.bird, "frame": scan.process_frame, "reason": scan.reason,
			"full_skin": scan.minimum_full_skin, "torso": scan.minimum_spine_weighted_torso})
	check("bounded independent full-skin checkpoints clear the actual solids including the breast", skins_ok, minima)
	await finish()


func finish() -> void:
	observing = false
	tracks.clear()
	if is_instance_valid(observer):
		observer.set_process(false)
		observer.sample = Callable()
	if is_instance_valid(world):
		var retired: WeakRef = weakref(world)
		world.queue_free()
		await frames(6)
		check("the actual fixture world retires after queued teardown", retired.get_ref() == null)
	var source_after: Dictionary = hashes()
	check("all recorded production and original QA source bytes remain unchanged", source_before == source_after, {"before": source_before, "after": source_after})
	var failed: int = checks.filter(func(row: Dictionary) -> bool: return not bool(row.passed)).size()
	var passed := not checks.is_empty() and failed == 0
	DirAccess.make_dir_recursive_absolute("res://build")
	var receipt: Dictionary = Writer.write_atomic(output_path, {"passed": passed, "complete": true,
		"checks": checks, "failed": failed, "phases": phases, "staging": staging, "solid_geometry": geometry,
		"full_skin_checkpoints": skin_scans, "qa_rays": qa_rays, "full_skin_scan_limit": MAX_SKIN_SCANS,
		"engine": Engine.get_version_info(), "argv": OS.get_cmdline_args(), "user_args": OS.get_cmdline_user_args(),
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "max_fps_work_cap": Engine.max_fps,
		"wall_seconds": float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		"source_before": source_before, "source_after": source_after, "source_unchanged": source_before == source_after,
		"scope": "Ordinary visual Bird feeding/drinking after disclosed initial states, needs and poses. Two twelve-second simulation windows plus one actual process tick at the deadline, each capped at35 wall seconds/1500 samples; the external native child deadline remains90 seconds. Positive feeding uses an intentional10FPS work cap and must observe mean actual process delta at least90ms without --fixed-fps; negative controls retain60FPS. Every actual process delta and observer wall interval is retained per phase. This checks cadence correctness, not device speed. Actual immutable named skin, Water authority and registered box solids are used. Same-frame need changes and counters are paired with posed bill/toe observations and fresh QA rays. At most six independent 840-vertex skin evaluations read named binds/current poses without writing them; lowest full-skin and Spine-weighted torso vertices are checked against actual box geometry and fresh native rays. This is a bounded physical-contact fixture, not a whole-world shoreline/navigation, render, mixer, listening, LAN or device-performance claim. Original QA is untouched. The earlier13mm bank was rejected by static reach analysis and is not a native failure."})
	if not bool(receipt.get("ok", false)):
		push_error("Bird feeding QA report write failed: " + str(receipt))
		quit(2)
		return
	print(("OROM_FAUNA_QUALITY_BIRD_FEEDING_OK" if passed else "OROM_FAUNA_QUALITY_BIRD_FEEDING_FAILED") + " checks=" + str(checks.size()) + " failures=" + str(failed))
	quit(0 if passed else 1)
