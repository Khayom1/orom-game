extends SceneTree
## Additive FAUNA-05 native herd fixtures. Source-only until a coordinated run.
## Initial rows, weather, observer moves and a removable physical barrier are
## disclosed fixtures. After each start, only the normal manager/controllers
## move goats or change their needs/arrival; this script never poses a bone.
## Independent witness: indexed imported coat vertices, actual Skin binds and
## current Skeleton poses -> world-XZ convex hulls. Projection overlap is a
## conservative torso warning, not proof of whole solid-mesh penetration.
## https://docs.godotengine.org/en/4.6/classes/class_skin.html
## https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html
## https://docs.godotengine.org/en/4.6/classes/class_geometry2d.html
## https://docs.godotengine.org/en/4.6/classes/class_geometry3d.html
const Fauna = preload("res://game/rural_fauna.gd")
const Layout = preload("res://game/rural_layout.gd")
const Writer = preload("res://qa/fauna_quality_json.gd")
const Launch = preload("res://qa/fauna_quality_herd_launch.gd")
const IDS := ["pasture_01", "pasture_02", "pasture_03", "pasture_04"]
const ASSET := "res://assets/rural_fauna/goat.glb"
const ASSET_SHA := "d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036"
const SOURCE_PATHS := ["res://qa/fauna_quality_herd_spacing_test.gd", "res://qa/fauna_quality_herd_launch.gd", "res://qa/fauna_quality_json.gd", "res://game/rural_fauna.gd", "res://game/rural_goat.gd", "res://game/fauna_quality_gait.gd", "res://game/fauna_quality_navigation.gd", "res://game/fauna_quality_audio.gd", "res://game/rural_layout.gd", "res://project.godot", "res://shaders/goat_coat.gdshader", "res://shaders/goat_details.gdshader", "res://assets/rural_fauna/manifest.json", ASSET]
const MAX_WALL_MSEC := 90000
const MAX_STEPS := 7200
const POSE_EVERY := 12
const TORSO_OVERLAP_ALLOWANCE := .005
const CAPSULE_OVERLAP_ALLOWANCE := .010
const EXPECTED_TORSO_MIN := Vector3(-.2693306, .5025516, -.5994520)
const EXPECTED_TORSO_MAX := Vector3(.2693284, 1.0677345, .6925496)
var world: Node3D
var fauna: Node3D
var observer: Node3D
var blocker: StaticBody3D
var blocker_shape: CollisionShape3D
var run_tag := ""
var source_label := "not supplied"
var report_path := ""
var progress_path := ""
var launch_path := ""
var launch_proof: Dictionary = {}
var started_msec := 0
var steps := 0
var expired := false
var checks: Array[Dictionary] = []
var scenarios: Array[Dictionary] = []
var current: Dictionary = {}
var source_hashes: Dictionary = {}
var process_deltas: Array[float] = []
var mesh_template: Dictionary = {}
var body_cache: Dictionary = {}
var expected_goals: Dictionary = {}
var previous_rows: Dictionary = {}
var previous_bodies: Dictionary = {}
var pair_streaks: Dictionary = {}
var schema: Array = []
var observed_clock := 0.0
var stage := ""
var sample_due := 0

func _initialize() -> void:
	_run.call_deferred()

func _process(delta: float) -> bool:
	if is_instance_valid(world): process_deltas.append(delta)
	if started_msec > 0 and Time.get_ticks_msec() - started_msec > MAX_WALL_MSEC: expired = true
	return false

func portable(value: Variant) -> Variant:
	if value is Vector3: return [value.x, value.y, value.z]
	if value is Vector2: return [value.x, value.y]
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value: result[str(key)] = portable(value[key])
		return result
	if value is Array or value is PackedVector2Array or value is PackedVector3Array or value is PackedInt32Array or value is PackedFloat32Array:
		var result: Array = []
		for item in value: result.append(portable(item))
		return result
	if value is float and not is_finite(value): return str(value)
	return value

func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"test": label, "passed": passed, "detail": portable(detail)})
	print("PASS " if passed else "FAIL ", label, " ", detail)

func xz(value: Vector3) -> Vector2:
	return Vector2(value.x, value.z)

func step() -> bool:
	if expired or steps >= MAX_STEPS:
		expired = true
		return false
	await process_frame
	await create_timer(0.0).timeout
	steps += 1
	if not current.is_empty() and is_instance_valid(fauna):
		observe_tick()
		if steps >= sample_due:
			observe_pose()
			sample_due = steps + POSE_EVERY
	return not expired

func terrain() -> void:
	var points := PackedVector3Array()
	for x in range(348, 385):
		for z in range(1350, 1398):
			var a := Vector3(x, Layout.height(x, z), z)
			var b := Vector3(x + 1, Layout.height(x + 1, z), z)
			var c := Vector3(x, Layout.height(x, z + 1), z + 1)
			var d := Vector3(x + 1, Layout.height(x + 1, z + 1), z + 1)
			points.append_array(PackedVector3Array([a, b, c, b, d, c]))
	var ground := StaticBody3D.new()
	ground.name = "DisclosedLayoutTriangleFloor"
	ground.collision_layer = 1
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	mesh.set_faces(points)
	shape.shape = mesh
	ground.add_child(shape)
	world.add_child(ground)

func begin_fixture(label: String, starts: Array[Vector3], goals: Array[Vector3], shelter := false) -> void:
	world = Node3D.new()
	world.name = "HerdSpacing_" + label
	root.add_child(world)
	terrain()
	observer = Node3D.new()
	observer.position = Vector3(349, Layout.walk_height(349, 1380), 1380)
	world.add_child(observer)
	fauna = Fauna.new()
	world.add_child(fauna)
	var state: Dictionary = fauna.default_state()
	schema = []
	expected_goals.clear()
	previous_rows.clear()
	previous_bodies.clear()
	pair_streaks.clear()
	body_cache.clear()
	for index in 4:
		var row: Dictionary = state.goats[index]
		row.position = fauna.ground(starts[index])
		row.goal = fauna.ground(goals[index])
		row.velocity = Vector3.ZERO
		row.state = "shelter" if shelter else ("walk" if xz(row.goal - row.position).length() > .1 else "rest")
		row.arrived = xz(row.goal - row.position).length() <= .1
		row.yaw = atan2(-(row.goal.x - row.position.x), -(row.goal.z - row.position.z)) if not row.arrived else 0.0
		row.until = 180.0
		row.hunger = .35
		row.thirst = .20
		row.fatigue = .55 if shelter else .30
		expected_goals[row.id] = row.goal
		previous_rows[row.id] = row.duplicate(true)
		var keys: Array = row.keys()
		keys.sort()
		schema.append(keys)
	check(label + " initial disclosed four-ID v1 placement is valid", fauna.restore_state(state), state)
	fauna.setup(observer, null, null)
	fauna.apply_conditions({"hour": 12.0, "rain": .65 if shelter else 0.0, "wind": .2, "shelter": shelter})
	observed_clock = float(state.clock)
	stage = "initial"
	sample_due = steps
	current = {"name": label, "initial_state": portable(state), "weather": portable(fauna.conditions),
		"fixture": "All start positions/routes/needs/weather assigned before observation. No subsequent goat/goal/pose writes.",
		"started_physics_frame": Engine.get_physics_frames(), "started_clock": fauna.clock,
		"stable_contract": true, "goals_preserved": true, "clock_monotonic": true,
		"bounded_motion": true, "largest_body_step_m": 0.0, "largest_logical_step_m": 0.0,
		"actual_arrivals": {}, "floor_samples": 0, "lost_floor_after_ready": 0, "native_ready": false,
		"capsule_contract": true, "maximum_capsule_penetration_m": 0.0, "capsule_pair_contacts": 0,
		"slide_contacts": {}, "geometry_available_samples": 0, "geometry_unavailable_samples": 0,
		"geometry_valid": true, "minimum_torso_projected_gap_m": INF, "maximum_torso_projection_overlap_m": 0.0,
		"persistent_projection_overlap": false, "maximum_blocker_vertex_depth_m": 0.0,
		"persistent_blocker_vertex_penetration": false, "observations": [], "new_body_observations": []}
	blocker = null
	blocker_shape = null

func observe_tick() -> void:
	var captured: Dictionary = fauna.capture_state()
	current.stable_contract = current.stable_contract and int(captured.get("version", 0)) == 1 and fauna.valid_state(captured) and not bool(fauna.diagnostics().get("replica", true))
	current.clock_monotonic = current.clock_monotonic and fauna.clock >= observed_clock
	var clock_delta: float = maxf(0.0, fauna.clock - observed_clock)
	observed_clock = fauna.clock
	for index in fauna.records.size():
		var row: Dictionary = fauna.records[index]
		var keys: Array = row.keys()
		keys.sort()
		current.stable_contract = current.stable_contract and index < 4 and row.id == IDS[index] and int(row.index) == index and keys == schema[index]
		current.goals_preserved = current.goals_preserved and (row.goal as Vector3).distance_to(expected_goals[row.id]) < .001
		var prior: Dictionary = previous_rows[row.id]
		var moved: float = xz(row.position - prior.position).length()
		if not fauna.bodies.has(row.id):
			var logical_delta: float = maxf(0.0, float(row.phase) - float(prior.phase))
			current.largest_logical_step_m = maxf(current.largest_logical_step_m, moved)
			current.bounded_motion = current.bounded_motion and moved <= 2.2 * maxf(logical_delta, clock_delta) + .025
		else:
			var body: CharacterBody3D = fauna.bodies[row.id]
			var instance: int = body.get_instance_id()
			var supported_once := false
			if previous_bodies.has(row.id) and int(previous_bodies[row.id].instance) == instance:
				var before: Dictionary = previous_bodies[row.id]
				supported_once = bool(before.supported_once)
				var distance: float = xz(body.global_position - before.position).length()
				current.largest_body_step_m = maxf(current.largest_body_step_m, distance)
				current.bounded_motion = current.bounded_motion and distance <= 2.2 * maxf(.001, fauna.clock - float(before.clock)) + .025
			else:
				current.new_body_observations.append(portable({"stage": stage, "id": row.id, "instance": instance,
					"physics_frame": Engine.get_physics_frames(), "clock": fauna.clock, "position": body.global_position,
					"prior_row_position": prior.position, "prior_row_phase": prior.phase, "row_phase": row.phase,
					"row_position": row.position, "goal": row.goal, "hunger": row.hunger, "thirst": row.thirst, "fatigue": row.fatigue}))
			previous_bodies[row.id] = {"instance": instance, "clock": fauna.clock, "position": body.global_position,
				"supported_once": supported_once or body.is_on_floor()}
			current.floor_samples += 1
			# A freshly streamed instance has its own ordinary settling interval.
			# Once that instance actually contacts the floor, later losses count.
			if supported_once and not body.is_on_floor(): current.lost_floor_after_ready += 1
			current.capsule_contract = current.capsule_contract and body.collision_layer == 4 and body.collision_mask == (1 | 4 | 16) and body.is_physics_processing() and not body.replica and body.manager == fauna and body._herd_guarded
			for collision_index in body.get_slide_collision_count():
				var hit: KinematicCollision3D = body.get_slide_collision(collision_index)
				var other: Object = hit.get_collider()
				var key := "floor_or_prop"
				if other is Node and (other as Node).is_in_group("orom_rural_goat"): key = "goat"
				if is_instance_valid(blocker) and other == blocker: key = "removable_barrier"
				current.slide_contacts[key] = int(current.slide_contacts.get(key, 0)) + 1
			if row.arrived and body.is_on_floor() and xz(body.global_position - row.goal).length() < .24 and not current.actual_arrivals.has(row.id):
				current.actual_arrivals[row.id] = portable({"clock": fauna.clock, "physics_frame": Engine.get_physics_frames(),
					"position": body.global_position, "goal_distance_m": xz(body.global_position - row.goal).length(),
					"on_floor": body.is_on_floor(), "state": row.state, "roof": fauna.has_physical_roof(body.global_position)})
		previous_rows[row.id] = row.duplicate(true)

func skin_mesh(body: Node3D) -> MeshInstance3D:
	var pending: Array[Node] = [body]
	var count := 0
	while not pending.is_empty() and count < 96:
		var node: Node = pending.pop_back()
		count += 1
		if node is MeshInstance3D:
			var mesh := node as MeshInstance3D
			if mesh.skin != null and mesh.mesh is ArrayMesh and mesh.get_node_or_null(mesh.skeleton) == body.skeleton: return mesh
		for child in node.get_children(): pending.append(child)
	return null

func imported_geometry_bytes(mesh: Mesh) -> PackedByteArray:
	for surface in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(surface)
		if material == null or not material.resource_name.to_lower().contains("coat"): continue
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty() or vertices.size() > 6000: return PackedByteArray()
		return var_to_bytes([arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS]])
	return PackedByteArray()

func calibrate_body(body: CharacterBody3D) -> Dictionary:
	var rig: Skeleton3D = body.skeleton
	var mesh := skin_mesh(body)
	if rig == null or rig.get_bone_count() != 15 or mesh == null or mesh.skin.get_bind_count() != 15 or mesh.mesh.get_surface_count() != 2: return {"valid": false, "reason": "missing original imported rig/skin/two surfaces"}
	if not (rig.global_transform.affine_inverse() * mesh.global_transform).is_equal_approx(Transform3D.IDENTITY): return {"valid": false, "reason": "mesh and skeleton frames differ; refusing guessed correction"}
	var skin: Skin = mesh.skin
	var bones: Array[int] = []
	var names: Array[String] = []
	var binds: Array[Transform3D] = []
	var rests: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var name := String(skin.get_bind_name(bind))
		var bone: int = rig.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind)
		if bone < 0 or bone >= 15: return {"valid": false, "reason": "unresolved native bind"}
		bones.append(bone)
		names.append(rig.get_bone_name(bone))
		binds.append(skin.get_bind_pose(bind))
		rests.append(rig.get_bone_global_rest(bone))
	if not mesh_template.is_empty():
		# Scene cache retirement may create an equal resource with a new RID.
		# Reuse only after exact indexed geometry/weight bytes agree, not merely
		# because a later instance has the same asset name or bounding box.
		if mesh.mesh != mesh_template.mesh_resource:
			if imported_geometry_bytes(mesh.mesh) != mesh_template.geometry_bytes: return {"valid": false, "reason": "later imported geometry/weights differ"}
			mesh_template.mesh_resource = mesh.mesh
		if names != mesh_template.names: return {"valid": false, "reason": "per-body bind order changed"}
		for bind in binds.size():
			if not binds[bind].is_equal_approx(mesh_template.binds[bind]): return {"valid": false, "reason": "per-body inverse bind changed"}
			if not rests[bind].is_equal_approx(mesh_template.rests[bind]): return {"valid": false, "reason": "per-body rest transform changed"}
		return {"valid": true, "rig": rig, "bones": bones, "instance": body.get_instance_id()}
	var surface := -1
	for index in mesh.mesh.get_surface_count():
		var material: Material = mesh.mesh.surface_get_material(index)
		if material != null and material.resource_name.to_lower().contains("coat"): surface = index
	if surface < 0: return {"valid": false, "reason": "coat surface unavailable"}
	var arrays: Array = mesh.mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bone_indices: Variant = arrays[Mesh.ARRAY_BONES]
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	var influences := 8 if (mesh.mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	if vertices.is_empty() or vertices.size() > 6000 or indices.is_empty() or bone_indices.size() != vertices.size() * influences or weights.size() != bone_indices.size(): return {"valid": false, "reason": "unexpected bounded skin arrays"}
	var referenced: Dictionary = {}
	for index in indices:
		if index < 0 or index >= vertices.size(): return {"valid": false, "reason": "bad imported index"}
		referenced[index] = true
	var selected: Array[Dictionary] = []
	var minimum := Vector3.INF
	var maximum := -Vector3.INF
	for index in referenced:
		var links: Array[Dictionary] = []
		var rest := Vector3.ZERO
		var total := 0.0
		var accessory := false
		for slot in influences:
			var offset: int = int(index) * influences + slot
			var weight := float(weights[offset])
			if weight <= 0.0: continue
			var bind := int(bone_indices[offset])
			if bind < 0 or bind >= bones.size() or not is_finite(weight): return {"valid": false, "reason": "invalid influence"}
			var local: Vector3 = binds[bind] * vertices[int(index)]
			rest += (rig.get_bone_global_rest(bones[bind]) * local) * weight
			total += weight
			accessory = accessory or names[bind] == "tail" or names[bind].begins_with("ear_")
			links.append({"bind": bind, "local": local, "weight": weight})
		if not rest.is_finite() or absf(total - 1.0) > .001: return {"valid": false, "reason": "nonfinite/nonunit skin weights"}
		if accessory or rest.y < .50 or rest.y > 1.07 or rest.z < -.60: continue
		selected.append({"vertex": int(index), "links": links})
		minimum = minimum.min(rest)
		maximum = maximum.max(rest)
	var valid: bool = selected.size() == 2444 and minimum.distance_to(EXPECTED_TORSO_MIN) < .0005 and maximum.distance_to(EXPECTED_TORSO_MAX) < .0005
	check("independent imported torso selection matches reviewed03 rest count and bounds", valid, {"selected_vertices": selected.size(), "min_m": minimum, "max_m": maximum, "scanned_indexed_vertices": referenced.size(), "surface": surface, "asset_sha256": ASSET_SHA, "cache_binding": "Parent requires actual source/destination MD5 and exact cache bytes before and after; count/bounds alone are not a full geometry digest."})
	if not valid: return {"valid": false, "reason": "imported rest torso does not match decoded mesh02"}
	mesh_template = {"names": names, "binds": binds, "rests": rests, "vertices": selected, "mesh_resource": mesh.mesh,
		"geometry_bytes": var_to_bytes([vertices, indices, bone_indices, weights]),
		"report": portable({"count": selected.size(), "rest_min_m": minimum, "rest_max_m": maximum, "bone_names": names,
			"selection": "Indexed coat vertices; restY in[.50,1.07], restZ>=-.60; excludes ear/tail influences. This is an actual torso surface subset, not the production planning capsule.",
			"skin_formula": "Skeleton.global_transform * sum(current bone global pose * actual Skin inverse-bind * imported vertex * weight)",
			"limits": "Current CPU skeleton pose; no GPU skin readback, closed-volume or full head/neck/ear/horn/leg/hoof coverage. Projected hull convexification and merged Y ranges may conservatively overlap without solid surfaces intersecting."})}
	return {"valid": true, "rig": rig, "bones": bones, "instance": body.get_instance_id()}

func capsule(body: CharacterBody3D) -> Dictionary:
	var found: Dictionary = {}
	var count := 0
	for owner in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner): continue
		var local: Transform3D = body.shape_owner_get_transform(owner)
		for index in body.shape_owner_get_shape_count(owner):
			count += 1
			var shape: Shape3D = body.shape_owner_get_shape(owner, index)
			if not shape is CapsuleShape3D: continue
			var cap := shape as CapsuleShape3D
			if absf(cap.radius - .23) > .00001 or absf(cap.height - .92) > .00001 or local.origin.distance_to(Vector3(0, .47, 0)) > .00001: continue
			var world_transform := body.global_transform * local
			if not world_transform.basis.get_scale().is_equal_approx(Vector3.ONE): continue
			var half_line := maxf(0.0, cap.height * .5 - cap.radius)
			found = {"radius": cap.radius, "height": cap.height, "center": world_transform.origin,
				"a": world_transform * Vector3(0, -half_line, 0), "b": world_transform * Vector3(0, half_line, 0)}
	if not found.is_empty(): found.enabled_shape_count = count
	return found

func torso(body: CharacterBody3D) -> Dictionary:
	var id: int = body.get_instance_id()
	if not body_cache.has(id): body_cache[id] = calibrate_body(body)
	var cached: Dictionary = body_cache[id]
	if not bool(cached.get("valid", false)): return cached
	var rig: Skeleton3D = cached.rig
	var palette: Array[Transform3D] = []
	for bone in cached.bones: palette.append(rig.global_transform * rig.get_bone_global_pose(int(bone)))
	var projected := PackedVector2Array()
	var minimum := Vector3.INF
	var maximum := -Vector3.INF
	var depth := 0.0
	var embedded: Dictionary = {}
	var test_barrier: bool = is_instance_valid(blocker_shape) and blocker_shape.shape is BoxShape3D and xz(body.global_position - blocker.global_position).length() < 3.0
	var barrier_inverse := Transform3D.IDENTITY
	var half := Vector3.ZERO
	if test_barrier:
		barrier_inverse = blocker_shape.global_transform.affine_inverse()
		half = (blocker_shape.shape as BoxShape3D).size * .5
	for vertex: Dictionary in mesh_template.vertices:
		var point := Vector3.ZERO
		for link: Dictionary in vertex.links: point += (palette[int(link.bind)] * Vector3(link.local)) * float(link.weight)
		if not point.is_finite(): return {"valid": false, "reason": "nonfinite evaluated torso"}
		minimum = minimum.min(point)
		maximum = maximum.max(point)
		projected.append(xz(point))
		if test_barrier:
			var local: Vector3 = barrier_inverse * point
			var clearance := half - local.abs()
			var inside := minf(clearance.x, minf(clearance.y, clearance.z))
			if inside > depth:
				depth = inside
				embedded = {"vertex": vertex.vertex, "world_point": point, "barrier_local": local, "depth_m": inside}
	var hull := Geometry2D.convex_hull(projected)
	if hull.size() > 1 and hull[0].is_equal_approx(hull[hull.size() - 1]): hull.resize(hull.size() - 1)
	return {"valid": hull.size() >= 3, "hull_xz": hull, "world_min": minimum, "world_max": maximum,
		"vertices_evaluated": projected.size(), "blocker_vertex_depth_m": depth, "embedded_vertex": embedded,
		"pose_calls": body.gait_diagnostics().get("pose_calls", 0), "visible": body.visible}

func projected_gap(a: PackedVector2Array, b: PackedVector2Array) -> Dictionary:
	var best := -INF
	var separating_axis := Vector2.ZERO
	for polygon in [a, b]:
		for index in polygon.size():
			var edge: Vector2 = polygon[(index + 1) % polygon.size()] - polygon[index]
			if edge.length_squared() < .00000001: continue
			var axis := Vector2(-edge.y, edge.x).normalized()
			var amin := INF
			var amax := -INF
			var bmin := INF
			var bmax := -INF
			for point in a:
				amin = minf(amin, point.dot(axis)); amax = maxf(amax, point.dot(axis))
			for point in b:
				bmin = minf(bmin, point.dot(axis)); bmax = maxf(bmax, point.dot(axis))
			var gap := maxf(bmin - amax, amin - bmax)
			if gap > best: best = gap; separating_axis = axis
	return {"signed_gap_m": best, "axis": separating_axis}

func observe_pose() -> void:
	var observed_frame := Engine.get_process_frames()
	if int(current.get("last_pose_process_frame", -1)) == observed_frame: return
	current.last_pose_process_frame = observed_frame
	var cadence: bool = steps - int(current.get("last_cadence_step", -POSE_EVERY)) >= POSE_EVERY
	if cadence: current.last_cadence_step = steps
	var diagnostics: Dictionary = fauna.diagnostics()
	var sample: Dictionary = {"stage": stage, "physics_frame": Engine.get_physics_frames(), "process_frame": Engine.get_process_frames(),
		"clock": fauna.clock, "observer": observer.global_position, "physical_count": fauna.bodies.size(), "rows": fauna.capture_state().goats,
		"persistence_cadence_sample": cadence, "bodies": {}, "pairs": [], "navigation": diagnostics.get("navigation", {}), "herd": diagnostics.get("herd", {})}
	var measurements: Dictionary = {}
	for id in IDS:
		if not fauna.bodies.has(id):
			pair_streaks[id + ":barrier"] = 0
			continue
		var body: CharacterBody3D = fauna.bodies[id]
		var cap := capsule(body)
		var skin := torso(body)
		current.capsule_contract = current.capsule_contract and not cap.is_empty()
		current.geometry_valid = current.geometry_valid and bool(skin.get("valid", false))
		measurements[id] = {"capsule": cap, "torso": skin}
		sample.bodies[id] = {"position": body.global_position, "velocity": body.velocity, "yaw": body.rotation.y,
			"observer_distance_m": fauna.observer_distance(body.global_position), "on_floor": body.is_on_floor(),
			"capsule": cap, "torso": skin, "gait": body.gait_diagnostics()}
		var depth: float = skin.get("blocker_vertex_depth_m", 0.0)
		current.maximum_blocker_vertex_depth_m = maxf(current.maximum_blocker_vertex_depth_m, depth)
		var key: String = id + ":barrier"
		if depth <= TORSO_OVERLAP_ALLOWANCE: pair_streaks[key] = 0
		elif cadence: pair_streaks[key] = int(pair_streaks.get(key, 0)) + 1
		if int(pair_streaks.get(key, 0)) >= 2: current.persistent_blocker_vertex_penetration = true
	if measurements.size() == 4: current.geometry_available_samples += 1
	else: current.geometry_unavailable_samples += 1
	for first in 4:
		for second in range(first + 1, 4):
			var a: String = IDS[first]
			var b: String = IDS[second]
			if not measurements.has(a) or not measurements.has(b):
				pair_streaks[a + ":" + b] = 0
				continue
			var ma: Dictionary = measurements[a]
			var mb: Dictionary = measurements[b]
			var item: Dictionary = {"a": a, "b": b}
			if not ma.capsule.is_empty() and not mb.capsule.is_empty():
				var closest := Geometry3D.get_closest_points_between_segments(ma.capsule.a, ma.capsule.b, mb.capsule.a, mb.capsule.b)
				var gap: float = closest[0].distance_to(closest[1]) - float(ma.capsule.radius) - float(mb.capsule.radius)
				item.capsule_gap_m = gap
				current.maximum_capsule_penetration_m = maxf(current.maximum_capsule_penetration_m, -gap)
				if gap <= .02: current.capsule_pair_contacts += 1
			if bool(ma.torso.get("valid", false)) and bool(mb.torso.get("valid", false)):
				var separation := projected_gap(ma.torso.hull_xz, mb.torso.hull_xz)
				var y_overlap: float = minf(ma.torso.world_max.y, mb.torso.world_max.y) - maxf(ma.torso.world_min.y, mb.torso.world_min.y)
				item.torso_projection = separation
				item.torso_y_overlap_m = y_overlap
				var gap: float = separation.signed_gap_m
				current.minimum_torso_projected_gap_m = minf(current.minimum_torso_projected_gap_m, gap)
				if y_overlap > 0.0: current.maximum_torso_projection_overlap_m = maxf(current.maximum_torso_projection_overlap_m, -gap)
				var key: String = a + ":" + b
				if y_overlap <= 0.0 or gap >= -TORSO_OVERLAP_ALLOWANCE: pair_streaks[key] = 0
				elif cadence: pair_streaks[key] = int(pair_streaks.get(key, 0)) + 1
				if int(pair_streaks.get(key, 0)) >= 2: current.persistent_projection_overlap = true
			sample.pairs.append(item)
	current.observations.append(portable(sample))

func ready() -> bool:
	for index in 90:
		if not await step(): return false
		var complete: bool = fauna.bodies.size() == 4
		for body in fauna.bodies.values(): complete = complete and body.skeleton != null and body.skeleton.get_bone_count() == 15 and body.is_on_floor()
		if complete:
			current.native_ready = true
			stage = "normal_travel"
			return true
	return false

func all_arrived(shelter := false) -> bool:
	if fauna.bodies.size() != 4: return false
	for row: Dictionary in fauna.records:
		var body: CharacterBody3D = fauna.bodies[row.id]
		if not row.arrived or xz(body.global_position - expected_goals[row.id]).length() >= .24 or not body.is_on_floor(): return false
		if shelter and row.state != "shelter": return false
	# Issue fresh QA roof rays only after all four actually arrived.
	if shelter:
		for body in fauna.bodies.values():
			if not fauna.has_physical_roof(body.global_position): return false
	return true

func await_arrivals(bound: int, shelter := false) -> bool:
	for index in bound:
		if not await step(): return false
		if all_arrived(shelter):
			observe_pose()
			return true
	return false

func end_fixture() -> void:
	if current.is_empty(): return
	observe_pose()
	var label: String = current.name
	check(label + " preserves exact v1 identities, row fields, destinations and clock", current.stable_contract and current.goals_preserved and current.clock_monotonic)
	check(label + " retains actual supported native capsules and bounded movement", current.native_ready and current.capsule_contract and current.bounded_motion and int(current.lost_floor_after_ready) == 0, {"largest_body_step_m": current.largest_body_step_m, "largest_logical_step_m": current.largest_logical_step_m, "lost_floor_samples": current.lost_floor_after_ready, "slide_contacts": current.slide_contacts})
	check(label + " has independent actual imported torso observations", current.geometry_valid and int(current.geometry_available_samples) > 0, {"available": current.geometry_available_samples, "unavailable": current.geometry_unavailable_samples})
	check(label + " keeps the real support capsules from deep interpenetration", float(current.maximum_capsule_penetration_m) <= CAPSULE_OVERLAP_ALLOWANCE, {"maximum_penetration_m": current.maximum_capsule_penetration_m, "allowance_m": CAPSULE_OVERLAP_ALLOWANCE, "near_capsule_pair_samples": current.capsule_pair_contacts})
	check(label + " has no persistent overlap in the measured torso projections", not current.persistent_projection_overlap, {"minimum_signed_gap_m": current.minimum_torso_projected_gap_m, "maximum_overlap_m": current.maximum_torso_projection_overlap_m, "allowance_m": TORSO_OVERLAP_ALLOWANCE, "persistence": "two consecutive 12-process-step samples; conservative XZ projection with overlapping Y bounds"})
	check(label + " has no persistent actual torso vertex inside the physical barrier", not current.persistent_blocker_vertex_penetration, {"maximum_vertex_depth_m": current.maximum_blocker_vertex_depth_m, "allowance_m": TORSO_OVERLAP_ALLOWANCE})
	if not is_finite(float(current.minimum_torso_projected_gap_m)): current.minimum_torso_projected_gap_m = null
	current.final_state = portable(fauna.capture_state())
	current.ended_physics_frame = Engine.get_physics_frames()
	current.ended_clock = fauna.clock
	fauna.shutdown_audio()
	var deadline := Time.get_ticks_msec() + 1000
	while not fauna.audio_retired() and Time.get_ticks_msec() < deadline: await process_frame
	check(label + " audio retires before world teardown", fauna.audio_retired())
	scenarios.append(current)
	current = {}
	body_cache.clear()
	var old: WeakRef = weakref(world)
	world.queue_free()
	world = null
	fauna = null
	observer = null
	blocker = null
	blocker_shape = null
	for index in 6: await process_frame
	check(label + " native fixture world is actually freed", old.get_ref() == null)
	var saved: Dictionary = Writer.write_atomic(progress_path, {"complete": false, "run": run_tag, "run_tag": run_tag,
		"source_commit": source_label, "gate": "herd-spacing", "fixture_script": "res://qa/fauna_quality_herd_spacing_test.gd",
		"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", ""),
		"checks": checks, "scenarios": scenarios, "source_hashes": source_hashes, "source_before": source_hashes})
	check(label + " bounded progress receipt is durable", bool(saved.get("ok", false)), saved)

func crowded_routes() -> void:
	var starts: Array[Vector3] = [Vector3(364.6, 0, 1382.5), Vector3(365.4, 0, 1382.5), Vector3(364.6, 0, 1376.8), Vector3(365.4, 0, 1376.8)]
	var goals: Array[Vector3] = [starts[3], starts[2], starts[1], starts[0]]
	begin_fixture("crowded_opposing_routes", starts, goals)
	check("crowded four-controller fixture becomes physically ready", await ready())
	check("all four crowded ordinary routes reach their durable destinations", await await_arrivals(1320), fauna.capture_state())
	check("crowding actually presents a close measured torso encounter", float(current.minimum_torso_projected_gap_m) < .35, current.minimum_torso_projected_gap_m)
	await end_fixture()

func refuge_entries(staggered: bool) -> void:
	var starts: Array[Vector3] = []
	var goals: Array[Vector3] = []
	for index in 4:
		var x := 357.0 + (-.85 if index % 2 == 0 else .85)
		var z := 1371.5 + float(index) * 2.0 if staggered else 1374.0 + (1.7 if index >= 2 else 0.0)
		starts.append(Vector3(x, 0, z))
		goals.append(Vector3(x, 0, 1367.0 + (-.8 if index < 2 else .8)))
	var label := "refuge_staggered_distances" if staggered else "refuge_simultaneous_start"
	begin_fixture(label, starts, goals, true)
	current.fixture = "Four shelter intents and rain staged before start. Simultaneous control start; staggered variant uses different disclosed approach distances, not delayed private timers or forced arrival. Original80-frame full-main refuge gate is unchanged."
	check(label + " starts with four physical controllers", await ready())
	check(label + " all four actually arrive beneath the existing physical roof", await await_arrivals(1920 if staggered else 1440, true), fauna.capture_state())
	if staggered:
		var first := INF
		var last := -INF
		for event: Dictionary in current.actual_arrivals.values(): first = minf(first, float(event.clock)); last = maxf(last, float(event.clock))
		check("staggered fixture yields distinct observed arrival times", current.actual_arrivals.size() == 4 and last - first > .8, {"first_clock": first, "last_clock": last, "events": current.actual_arrivals})
	await end_fixture()

func observer_offset(distance: float) -> void:
	var center := Vector3.ZERO
	for row: Dictionary in fauna.records: center += row.position * .25
	observer.position = Vector3(center.x - distance, Layout.walk_height(center.x - distance, center.z), center.z)
	fauna.set_observers([observer.global_position])

func band(expected_count: int, minimum: float, maximum: float, count: int) -> Dictionary:
	var low := INF
	var high := 0.0
	var physical := true
	for index in count:
		if not await step(): break
		for row: Dictionary in fauna.records:
			var distance: float = fauna.observer_distance(row.position)
			low = minf(low, distance); high = maxf(high, distance)
		if index >= 18: physical = physical and fauna.bodies.size() == expected_count
	return {"passed": low > minimum and high < maximum and physical and not expired, "minimum_distance_m": low, "maximum_distance_m": high, "expected_physical": expected_count, "actual_physical": fauna.bodies.size(), "state": fauna.capture_state()}

func streaming_hysteresis() -> void:
	var starts: Array[Vector3] = [Vector3(365, 0, 1381), Vector3(369, 0, 1381), Vector3(365, 0, 1386), Vector3(369, 0, 1386)]
	var goals: Array[Vector3] = []
	for start in starts: goals.append(start + Vector3(0, 0, -8))
	begin_fixture("streaming_hysteresis", starts, goals)
	check("streaming starts with all four physical identities", await ready())
	var old_instances: Dictionary = {}
	var old_refs: Array[WeakRef] = []
	for id in IDS:
		if fauna.bodies.has(id): old_instances[id] = fauna.bodies[id].get_instance_id(); old_refs.append(weakref(fauna.bodies[id]))
	stage = "loaded_70m_band"
	observer_offset(70.0)
	var held: Dictionary = await band(4, 64.0, 76.0, 36)
	check("loaded goats remain physical inside the actual64-to76m hysteresis band", held.passed, held)
	stage = "unloaded_beyond76"
	observer_offset(85.0)
	var far: Dictionary = await band(0, 76.0, 95.0, 42)
	var freed := true
	for reference in old_refs: freed = freed and reference.get_ref() == null
	check("all four bodies actually retire beyond76m while rows remain valid", far.passed and freed, far)
	stage = "unloaded_70m_band"
	observer_offset(70.0)
	var waiting: Dictionary = await band(0, 64.0, 76.0, 36)
	check("unloaded rows do not create bodies inside the hysteresis band", waiting.passed, waiting)
	var before: Dictionary = fauna.capture_state()
	current.last_far_checkpoint = portable(before)
	stage = "physical_reentry_below64"
	observer_offset(14.0)
	var returned: Dictionary = await band(4, 6.0, 64.0, 54)
	var continuous: bool = returned.passed
	for index in 4:
		var row: Dictionary = fauna.records[index]
		if not fauna.bodies.has(row.id): continuous = false; continue
		var body: CharacterBody3D = fauna.bodies[row.id]
		var prior: Dictionary = before.goats[index]
		continuous = continuous and body.get_instance_id() != int(old_instances.get(row.id, 0)) and body.record.id == prior.id and body.global_position.distance_to(row.position) < .01
		continuous = continuous and xz(row.position - prior.position).length() <= 2.2 * (fauna.clock - float(before.clock)) + .12
		continuous = continuous and float(row.hunger) >= float(prior.hunger) and float(row.thirst) >= float(prior.thirst) and body.is_on_floor()
	check("near reentry keeps the same four IDs goals needs and bounded logical positions", continuous, {"before": before, "after": fauna.capture_state(), "old_instances": old_instances, "new_body_observations": current.new_body_observations})
	await end_fixture()

func removable_barrier() -> void:
	var starts: Array[Vector3] = [Vector3(365, 0, 1380), Vector3(375, 0, 1385), Vector3(378, 0, 1385), Vector3(375, 0, 1389)]
	var goals: Array[Vector3] = starts.duplicate()
	goals[0] = Vector3(365, 0, 1375)
	begin_fixture("removed_physical_barrier", starts, goals)
	blocker = StaticBody3D.new()
	blocker.name = "DisclosedRemovableBarrier"
	blocker.collision_layer = 1
	blocker.position = Vector3(365, Layout.walk_height(365, 1378.5) + .8, 1378.5)
	blocker_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 1.6, .25)
	blocker_shape.shape = box
	blocker.add_child(blocker_shape)
	world.add_child(blocker)
	current.blocker_fixture = portable({"position": blocker.global_position, "size": box.size, "body_id": blocker.get_instance_id()})
	check("barrier fixture starts with ordinary imported physical goats", await ready())
	stage = "barrier_present"
	var began: Dictionary = {}
	for index in 180:
		if not await step(): break
		var nav: Dictionary = fauna.diagnostics().get("navigation", {}).get("pasture_01", {})
		if bool(nav.get("waiting", false)) and bool(nav.get("searching", false)):
			began = {"clock": fauna.clock, "physics_frame": Engine.get_physics_frames(), "navigation": nav}
			break
	check("real physical barrier starts an observed waiting navigation job", not began.is_empty() and is_instance_valid(blocker), began)
	observe_pose()
	var removed_clock: float = fauna.clock
	var removed_position: Vector3 = fauna.records[0].position
	current.removal = portable({"clock": removed_clock, "physics_frame": Engine.get_physics_frames(), "position": removed_position, "body_id": blocker.get_instance_id()})
	blocker.queue_free()
	stage = "barrier_removed"
	var resumed: Dictionary = {}
	var arrived := false
	for index in 960:
		if not await step(): break
		var body: CharacterBody3D = fauna.bodies.get("pasture_01")
		if body == null: continue
		if resumed.is_empty() and not is_instance_valid(blocker) and xz(body.global_position - removed_position).length() > .03 and xz(body.velocity).length() > .12:
			resumed = {"clock_delta_s": fauna.clock - removed_clock, "position": body.global_position, "velocity": body.velocity, "physics_frame": Engine.get_physics_frames()}
		if body.record.arrived and xz(body.global_position - expected_goals.pasture_01).length() < .24:
			arrived = true
			break
	check("barrier removal resumes real movement within0.65 simulation seconds", not resumed.is_empty() and float(resumed.get("clock_delta_s", INF)) <= .65, resumed)
	check("recovery physically reaches the unchanged durable goal", arrived, fauna.capture_state())
	current.resume = portable(resumed)
	await end_fixture()

func _run() -> void:
	Engine.max_fps = 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="): run_tag = argument.get_slice("=", 1)
		if argument.begins_with("--fauna-quality-source="): source_label = argument.get_slice("=", 1)
		if argument.begins_with("--fauna-quality-launch="): launch_path = argument.trim_prefix("--fauna-quality-launch=")
	var valid_tag := not run_tag.is_empty() and run_tag.length() <= 64
	for index in run_tag.length():
		var code := run_tag.unicode_at(index)
		valid_tag = valid_tag and ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 95])
	if not valid_tag:
		push_error("A fresh --fauna-quality-run tag (letters/digits/hyphen/underscore) is required")
		quit(2)
		return
	report_path = "res://build/fauna-quality-herd-spacing-" + run_tag + ".json"
	progress_path = "res://build/fauna-quality-herd-spacing-" + run_tag + "-progress.json"
	for path in [report_path, progress_path, report_path + ".part", progress_path + ".part"]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			push_error("Refusing to reuse herd QA evidence path " + path)
			quit(2)
			return
	var made: int = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	if made != OK:
		push_error("Cannot create herd evidence directory: " + error_string(made))
		quit(2)
		return
	for path in SOURCE_PATHS: source_hashes[path] = FileAccess.get_sha256(path)
	launch_proof = Launch.read_manifest("herd-spacing", "res://qa/fauna_quality_herd_spacing_test.gd", run_tag, source_label, launch_path, report_path, progress_path)
	check("exact parent launch receipt binds fixed60 source and fixture arguments", bool(launch_proof.get("ok", false)), launch_proof)
	var asset_ready: bool = source_hashes[ASSET] == ASSET_SHA
	check("exact pinned03 goat source is present for independent skin evidence", asset_ready, {"actual": source_hashes[ASSET], "expected": ASSET_SHA})
	if not asset_ready or not bool(launch_proof.get("ok", false)):
		Writer.write_atomic(report_path, {"complete": false, "passed": false, "checks": checks, "source_hashes": source_hashes})
		quit(2)
		return
	started_msec = Time.get_ticks_msec()
	await crowded_routes()
	if not expired: await refuge_entries(false)
	if not expired: await refuge_entries(true)
	if not expired: await streaming_hysteresis()
	if not expired: await removable_barrier()
	check("all five scenarios finish inside the explicit wall and observation bounds", not expired and scenarios.size() == 5 and steps < MAX_STEPS, {"scenarios": scenarios.size(), "steps": steps, "max_steps": MAX_STEPS, "wall_msec": Time.get_ticks_msec() - started_msec, "max_wall_msec": MAX_WALL_MSEC})
	var unchanged := true
	var source_after: Dictionary = {}
	for path in SOURCE_PATHS:
		source_after[path] = FileAccess.get_sha256(path)
		unchanged = unchanged and source_hashes[path] == source_after[path]
	check("all observed runtime QA and pinned asset bytes stayed unchanged", unchanged, source_hashes)
	check("parent launch manifest bytes stayed unchanged", FileAccess.get_sha256(launch_path) == str(launch_proof.get("sha256", "")))
	var fixed60 := not process_deltas.is_empty() and Engine.physics_ticks_per_second == 60
	for delta in process_deltas: fixed60 = fixed60 and absf(delta - 1.0 / 60.0) < .00001
	check("actual process deltas use the declared fixed60 fixture cadence", fixed60, {"count": process_deltas.size(), "min": process_deltas.min() if not process_deltas.is_empty() else null, "max": process_deltas.max() if not process_deltas.is_empty() else null, "physics_ticks_per_second": Engine.physics_ticks_per_second})
	var failed := 0
	for entry in checks: failed += int(not entry.passed)
	var report: Dictionary = {"complete": true, "passed": failed == 0, "failed": failed, "checks": checks, "run": run_tag,
		"run_tag": run_tag, "source_commit": source_label, "gate": "herd-spacing", "fixture_script": "res://qa/fauna_quality_herd_spacing_test.gd",
		"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", ""), "launch_proof": launch_proof,
		"source_before": source_hashes, "source_after": source_after,
		"source_label_from_launcher": source_label, "source_hashes": source_hashes, "engine": Engine.get_version_info(),
		"engine_sha256": FileAccess.get_sha256(OS.get_executable_path()), "physics_ticks_per_second": Engine.physics_ticks_per_second,
		"process_deltas": process_deltas, "steps": steps, "wall_msec": Time.get_ticks_msec() - started_msec,
		"torso_calibration": mesh_template.get("report", {}), "scenarios": scenarios,
		"scope": "Native headless fixed60 simulation of four ordinary imported goats on actual Layout triangles/refuge. Initial routes/needs/weather, observer relocation and a removable actual barrier are disclosed. No post-start goat teleport, manual bone pose, arrival assignment, direct controller call or new physical body collider. Existing tests and80-frame full-main refuge criterion remain unchanged. No device/render FPS or subjective art/audio claim.",
		"limits": "5Hz torso snapshots use actual CPU skeleton/bind evaluation of2444 indexed vertices. Convex projected overlap is a conservative witness, not full solid-mesh intersection; nonoverlap does not prove head/neck/horns/ears/legs/hooves, inter-sample motion, GPU readback or all-slope clearance. Far rows have no invented geometry. QA skin/SAT/box checks are instrumentation, not runtime performance cost.",
		"api_sources": ["https://docs.godotengine.org/en/4.6/classes/class_skin.html", "https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html", "https://docs.godotengine.org/en/4.6/classes/class_geometry2d.html", "https://docs.godotengine.org/en/4.6/classes/class_geometry3d.html"]}
	var receipt: Dictionary = Writer.write_atomic(report_path, report)
	if not bool(receipt.get("ok", false)):
		push_error("Herd QA final report could not be written: " + str(receipt))
		quit(2)
		return
	var completion: Dictionary = {"complete": true, "passed": failed == 0, "failed": failed,
		"sha256": FileAccess.get_sha256(report_path), "run_tag": run_tag, "source_commit": source_label,
		"gate": "herd-spacing", "fixture_script": "res://qa/fauna_quality_herd_spacing_test.gd",
		"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", "")}
	var completed: Dictionary = Writer.write_atomic(progress_path, completion)
	var passed: bool = failed == 0 and bool(completed.get("ok", false))
	print("OROM_FAUNA_QUALITY_HERD_SPACING_" + ("OK" if passed else "FAILED"), " checks=", checks.size(), " failures=", failed, " report=", report_path)
	quit(0 if passed else 1)
