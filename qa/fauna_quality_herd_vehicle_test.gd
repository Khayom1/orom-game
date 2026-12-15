extends SceneTree
## Additive FAUNA-05 fixture; no original capture, fixture or deadline changes.
## A separate synchronous synthetic component probe precedes both worlds.
## Two fresh worlds stage a travelling/resting goat and the shipped physical SUV.
## After the measured start the fixture writes only normal vehicle drive inputs.
## Every measured focus-goat shape and every SUV chassis/panel shape is read from
## CollisionObject3D shape owners. No assumed single-capsule animal envelope.
## Independent signed geometry and native overlaps/contacts must all be clear.
## A frozen compound-shape query at the durable goal proves the vehicle's route
## crosses a real threat location; it never moves/adds an animal or a collider.
## QA geometry/queries are observer cost, not production performance evidence.
## https://docs.godotengine.org/en/4.6/classes/class_collisionobject3d.html
## https://docs.godotengine.org/en/4.6/classes/class_capsuleshape3d.html
## https://docs.godotengine.org/en/4.6/classes/class_physicsshapequeryparameters3d.html
## https://docs.godotengine.org/en/4.6/classes/class_node.html#class-node-property-process-physics-priority

const Fauna = preload("res://game/rural_fauna.gd")
const Layout = preload("res://game/rural_layout.gd")
const SUV = preload("res://game/vehicle.gd")
const Writer = preload("res://qa/fauna_quality_json.gd")
const Launch = preload("res://qa/fauna_quality_herd_launch.gd")
const DecisionProbe = preload("res://qa/fauna_quality_herd_decision_probe.gd")
const IDS: Array[String] = ["pasture_01", "pasture_02", "pasture_03", "pasture_04"]
const GOAT_PATH := "res://assets/rural_fauna/goat.glb"
const SUV_PATH := "res://assets/vehicles/sarband_4x4.glb"
const GOAT_SHA := "d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036"
const SUV_SHA := "aded79603ca2a40901d9441605398f7d27fb074565933463057939bf2b63edea"
const CHILD_WALL_SECONDS := 150.0
const SETTLE_TICKS := 300
const SETTLE_WALL_SECONDS := 8.0
const MEASURE_TICKS := 2400
const MEASURE_WALL_SECONDS := 45.0
const MAX_GOAT_SHAPES := 8
const MAX_VEHICLE_SHAPES := 24
const GEOMETRY_EPSILON_M := 0.001
const CRUISE_MPS := 3.0
const CLEAR_BEYOND_GOAL_M := 6.0
const LANE_X := 365.0
const LANE_FORWARD := Vector3.FORWARD
const SOURCE_PATHS: Array[String] = ["game/rural_fauna.gd", "game/rural_goat.gd",
	"game/fauna_quality_navigation.gd", "game/fauna_quality_gait.gd", "game/fauna_quality_audio.gd",
	"game/vehicle.gd", "game/vehicle_door.gd", "game/rural_layout.gd", "game/shore.gd",
	"shaders/goat_coat.gdshader", "shaders/goat_details.gdshader", "project.godot",
	"qa/fauna_quality_herd_vehicle_test.gd", "qa/fauna_quality_herd_launch.gd", "qa/fauna_quality_herd_decision_probe.gd", "qa/fauna_quality_json.gd",
	"qa/fauna_quality_recovery_test.gd", "qa/fauna_quality_behavior_test.gd",
	"qa/fauna_quality_capture.gd", "qa/vehicle_dynamics_test.gd",
	"assets/rural_fauna/goat.glb", "assets/rural_fauna/manifest.json",
	"assets/vehicles/sarband_4x4.glb", "assets/vehicles/manifest.json"]

var world: Node3D
var fauna: Node3D
var observer: PhysicsObserver
var car: RigidBody3D
var goat: CharacterBody3D
var checks: Array[Dictionary] = []
var phases: Array[Dictionary] = []
var phase: Dictionary = {}
var samples: Array[Dictionary] = []
var goat_shapes: Array[Dictionary] = []
var vehicle_shapes: Array[Dictionary] = []
var vehicle_ids: Dictionary = {}
var goat_ids: Dictionary = {}
var expected_schemas: Array = []
var phase_issues: Dictionary = {}
var source_before: Dictionary = {}
var imports_before: Array[Dictionary] = []
var import_paths: Array[String] = []
var output_path := ""
var progress_path := ""
var run_tag := ""
var source_commit := ""
var launch_path := ""
var launch_proof: Dictionary = {}
var component_probe: Dictionary = {}
var started_utc := ""
var started_usec := 0
var phase_started_usec := 0
var previous_sample_usec := 0
var previous_goat_position := Vector3.ZERO
var previous_car_position := Vector3.ZERO
var goat_start := Vector3.ZERO
var car_start := Vector3.ZERO
var destination := Vector3.ZERO
var destination_basis := Basis.IDENTITY
var expected_state := ""
var measuring := false
var braking := false
var stable_recovered_seconds := 0.0
var qa_shape_queries := 0


class PhysicsObserver extends Node:
	signal sampled
	var sample: Callable
	func _physics_process(delta: float) -> void:
		if sample.is_valid():
			sample.call(delta)
		sampled.emit()


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))


func utc_now() -> String:
	return Time.get_datetime_string_from_system(true, false) + "Z"


func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCE_PATHS:
		result[path] = FileAccess.get_sha256("res://" + path) if FileAccess.file_exists("res://" + path) else "MISSING"
	for path: String in import_paths:
		result[path] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "MISSING"
	return result


func md5_field(text: String, field: String) -> String:
	var found: Array[String] = []
	for line: String in text.split("\n"):
		var parts: PackedStringArray = line.split("=", true, 1)
		if parts.size() == 2 and parts[0].strip_edges() == field:
			var value: Variant = JSON.parse_string(parts[1].strip_edges())
			if value is String:
				found.append(value)
	return found[0] if found.size() == 1 else ""


func import_proof(path: String, expected_sha: String) -> Dictionary:
	# Read-only binding to the actual PackedScene cache. No import/reconfiguration.
	var result := {"path": path, "expected_raw_sha256": expected_sha, "passed": false}
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".import"):
		result.error = "Required original raw asset/import remap is absent"; return result
	result.raw_sha256 = FileAccess.get_sha256(path)
	var remap := ConfigFile.new()
	var error: int = remap.load(path + ".import")
	if error != OK:
		result.error = "Unreadable import remap: " + error_string(error); return result
	var scene_path := str(remap.get_value("remap", "path", ""))
	var destinations: Variant = remap.get_value("deps", "dest_files", [])
	var mapped: bool = (destinations is Array or destinations is PackedStringArray) and destinations.size() == 1
	mapped = mapped and str(destinations[0]) == scene_path
	mapped = mapped and str(remap.get_value("deps", "source_file", "")) == path
	mapped = mapped and str(remap.get_value("remap", "type", "")) == "PackedScene"
	mapped = mapped and str(remap.get_value("remap", "importer", "")) == "scene"
	mapped = mapped and scene_path.begins_with("res://.godot/imported/") and not scene_path.contains("..")
	mapped = mapped and scene_path.get_file().begins_with(path.get_file() + "-") and scene_path.ends_with(".scn")
	if not mapped or not FileAccess.file_exists(scene_path):
		result.error = "Expected exactly one scoped PackedScene cache destination"; return result
	var md5_path := scene_path.get_basename() + ".md5"
	if not FileAccess.file_exists(md5_path):
		result.error = "Required scene MD5 binding is absent"; return result
	var metadata := FileAccess.get_file_as_string(md5_path)
	result.source_md5_recorded = md5_field(metadata, "source_md5")
	result.source_md5_actual = FileAccess.get_md5(path)
	result.scene_md5_recorded = md5_field(metadata, "dest_md5")
	result.scene_md5_actual = FileAccess.get_md5(scene_path)
	result.cache_files = {}
	for filename: String in [path + ".import", scene_path, md5_path]:
		result.cache_files[filename] = FileAccess.get_sha256(filename)
		if not import_paths.has(filename):
			import_paths.append(filename)
	result.passed = result.raw_sha256 == expected_sha and result.source_md5_recorded == result.source_md5_actual and result.scene_md5_recorded == result.scene_md5_actual and not str(result.scene_md5_actual).is_empty()
	return result


func terrain() -> void:
	# Same Layout/native-triangle method as the original behavior/recovery tests.
	# Bounds include the starting SUV, both durable goals and the full brake zone.
	var vertices := PackedVector3Array()
	for x: int in range(348, 393):
		for z: int in range(1350, 1411):
			var a := Vector3(x, Layout.height(x, z), z)
			var b := Vector3(x + 1, Layout.height(x + 1, z), z)
			var c := Vector3(x, Layout.height(x, z + 1), z + 1)
			var d := Vector3(x + 1, Layout.height(x + 1, z + 1), z + 1)
			vertices.append_array(PackedVector3Array([a, b, c, b, d, c]))
	var body := StaticBody3D.new(); body.name = "DisclosedLayoutTriangleGround"; body.collision_layer = 1
	var collision := CollisionShape3D.new(); var mesh := ConcavePolygonShape3D.new()
	mesh.set_faces(vertices); collision.shape = mesh; body.add_child(collision); world.add_child(body)


func transform_value(value: Transform3D) -> Dictionary:
	return {"origin": value.origin, "basis_x": value.basis.x, "basis_y": value.basis.y, "basis_z": value.basis.z}


func rigid_transform(value: Transform3D) -> bool:
	if not value.origin.is_finite() or not value.basis.is_finite():
		return false
	var axes: Array[Vector3] = [value.basis.x, value.basis.y, value.basis.z]
	for axis: Vector3 in axes:
		if absf(axis.length_squared() - 1.0) > 0.0001:
			return false
	return absf(axes[0].dot(axes[1])) < 0.0001 and absf(axes[1].dot(axes[2])) < 0.0001 and absf(axes[2].dot(axes[0])) < 0.0001 and absf(value.basis.determinant() - 1.0) < 0.0001


func physical_bodies(node: Node, result: Array[PhysicsBody3D]) -> void:
	if node is PhysicsBody3D:
		result.append(node)
	for child: Node in node.get_children():
		physical_bodies(child, result)


func shape_dimensions(shape: Shape3D) -> Dictionary:
	if shape is CapsuleShape3D:
		return {"kind": "CapsuleShape3D", "radius": shape.radius, "height": shape.height}
	if shape is BoxShape3D:
		return {"kind": "BoxShape3D", "size": shape.size}
	return {"kind": shape.get_class() if shape != null else "null", "unsupported": true}


func inventory(node: Node3D, vehicle: bool) -> Dictionary:
	var bodies: Array[PhysicsBody3D] = []; physical_bodies(node, bodies)
	var entries: Array[Dictionary] = []; var proof: Array[Dictionary] = []; var errors: Array[String] = []
	for body: PhysicsBody3D in bodies:
		for owner: int in body.get_shape_owners():
			if body.is_shape_owner_disabled(owner):
				continue
			for slot: int in range(body.shape_owner_get_shape_count(owner)):
				var shape: Shape3D = body.shape_owner_get_shape(owner, slot)
				var dimensions := shape_dimensions(shape)
				var at: Transform3D = body.global_transform * body.shape_owner_get_transform(owner)
				var label := str(node.get_path_to(body)) + ":owner=" + str(owner) + ":slot=" + str(slot)
				if dimensions.get("unsupported", false) or (vehicle and not shape is BoxShape3D):
					errors.append(label + " unsupported physical shape: " + str(dimensions))
				if not rigid_transform(at):
					errors.append(label + " has a non-rigid or non-finite transform")
				var entry := {"body": body, "owner": owner, "slot": slot, "shape": shape, "label": label,
					"dimensions": dimensions, "shape_id": shape.get_instance_id() if shape != null else 0,
					"layer": body.collision_layer, "mask": body.collision_mask,
					"relative": node.global_transform.affine_inverse() * at}
				entries.append(entry)
				proof.append({"label": label, "body_id": body.get_instance_id(), "body_class": body.get_class(),
					"resource_id": entry.shape_id, "dimensions": dimensions, "world": transform_value(at),
					"root_relative": transform_value(entry.relative), "layer": body.collision_layer, "mask": body.collision_mask})
	var maximum: int = MAX_VEHICLE_SHAPES if vehicle else MAX_GOAT_SHAPES
	if entries.is_empty() or entries.size() > maximum:
		errors.append("Enabled shape count outside the disclosed QA observer cap: " + str(entries.size()))
	return {"passed": errors.is_empty(), "entries": entries, "proof": proof, "errors": errors, "body_count": bodies.size()}


func current_shape_transform(entry: Dictionary) -> Transform3D:
	var body: PhysicsBody3D = entry.body
	return body.global_transform * body.shape_owner_get_transform(int(entry.owner))


func shape_contract(entry: Dictionary) -> bool:
	var body: PhysicsBody3D = entry.body
	if not is_instance_valid(body) or body.is_queued_for_deletion() or not body.get_shape_owners().has(int(entry.owner)):
		return false
	if body.is_shape_owner_disabled(int(entry.owner)):
		return false
	if body.collision_layer != int(entry.layer) or body.collision_mask != int(entry.mask):
		return false
	if body.shape_owner_get_shape_count(int(entry.owner)) <= int(entry.slot):
		return false
	var shape: Shape3D = body.shape_owner_get_shape(int(entry.owner), int(entry.slot))
	return shape != null and shape.get_instance_id() == int(entry.shape_id) and shape_dimensions(shape) == entry.dimensions and rigid_transform(current_shape_transform(entry))


func enabled_shape_count(node: Node3D) -> int:
	var bodies: Array[PhysicsBody3D] = []; physical_bodies(node, bodies)
	var count := 0
	for body: PhysicsBody3D in bodies:
		for owner: int in body.get_shape_owners():
			if not body.is_shape_owner_disabled(owner):
				count += body.shape_owner_get_shape_count(owner)
	return count


func segment_box(a: Vector3, b: Vector3, half: Vector3) -> Dictionary:
	# Exact segment-to-AABB distance: each interval between boundary crossings has
	# a convex quadratic squared distance. Evaluate its clamped stationary point.
	var delta := b - a
	var cuts: Array[float] = [0.0, 1.0]
	for axis: int in range(3):
		if absf(delta[axis]) > 0.0000001:
			for side: float in [-1.0, 1.0]:
				var at: float = (side * half[axis] - a[axis]) / delta[axis]
				if at > 0.0 and at < 1.0:
					cuts.append(at)
	cuts.sort()
	var best := INF; var best_point := a; var best_box := a.clamp(-half, half)
	for index: int in range(cuts.size() - 1):
		var low: float = cuts[index]; var high: float = cuts[index + 1]
		var middle := a + delta * ((low + high) * 0.5)
		var quadratic := 0.0; var linear := 0.0
		for axis: int in range(3):
			if middle[axis] < -half[axis] or middle[axis] > half[axis]:
				var boundary: float = -half[axis] if middle[axis] < 0.0 else half[axis]
				quadratic += delta[axis] * delta[axis]
				linear += delta[axis] * (a[axis] - boundary)
		var at: float = clampf(-linear / quadratic, low, high) if quadratic > 0.0 else low
		var point := a + delta * at; var on_box := point.clamp(-half, half)
		var distance := point.distance_squared_to(on_box)
		if distance < best:
			best = distance; best_point = point; best_box = on_box
	return {"distance": sqrt(best), "segment_point": best_point, "box_point": best_box}


func signed_separation(entry: Dictionary, at: Transform3D, vehicle_entry: Dictionary, box_at: Transform3D) -> Dictionary:
	var box: BoxShape3D = vehicle_entry.shape
	var half := box.size * 0.5
	if entry.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = entry.shape
		var half_line := maxf(0.0, capsule.height * 0.5 - capsule.radius)
		var inverse := box_at.affine_inverse()
		var a := inverse * (at.origin - at.basis.y * half_line)
		var b := inverse * (at.origin + at.basis.y * half_line)
		var result := segment_box(a, b, half)
		return {"gap_m": float(result.distance) - capsule.radius, "metric": "exact segment-box distance minus capsule radius; negative is penetration sign, not full MTD",
			"segment_point": box_at * Vector3(result.segment_point), "box_point": box_at * Vector3(result.box_point)}
	var first: BoxShape3D = entry.shape
	var first_half := first.size * 0.5
	var a_axes: Array[Vector3] = [at.basis.x, at.basis.y, at.basis.z]
	var b_axes: Array[Vector3] = [box_at.basis.x, box_at.basis.y, box_at.basis.z]
	var axes: Array[Vector3] = []; axes.append_array(a_axes); axes.append_array(b_axes)
	for a_axis: Vector3 in a_axes:
		for b_axis: Vector3 in b_axes:
			var cross := a_axis.cross(b_axis)
			if cross.length_squared() > 0.00000001:
				axes.append(cross.normalized())
	var best := -INF; var winning_axis := Vector3.ZERO
	for axis: Vector3 in axes:
		var radius_a := 0.0; var radius_b := 0.0
		for index: int in range(3):
			radius_a += first_half[index] * absf(axis.dot(a_axes[index]))
			radius_b += half[index] * absf(axis.dot(b_axes[index]))
		var gap := absf((box_at.origin - at.origin).dot(axis)) - radius_a - radius_b
		if gap > best:
			best = gap; winning_axis = axis
	return {"gap_m": best, "axis": winning_axis, "metric": "15-axis OBB SAT signed separating-projection lower bound; positive is not Euclidean distance"}


func pair_minimum(witness: bool, car_transforms: Array[Transform3D]) -> Dictionary:
	var best: Dictionary = {"gap_m": INF}
	var witness_root := Transform3D(destination_basis, destination)
	for entry: Dictionary in goat_shapes:
		var at: Transform3D = witness_root * Transform3D(entry.relative) if witness else current_shape_transform(entry)
		for index: int in range(vehicle_shapes.size()):
			var value := signed_separation(entry, at, vehicle_shapes[index], car_transforms[index])
			if float(value.gap_m) < float(best.gap_m):
				best = value; best.goat_shape = entry.label; best.vehicle_shape = vehicle_shapes[index].label
				best.goat_transform = transform_value(at); best.vehicle_transform = transform_value(car_transforms[index])
	return best


func native_overlaps(witness: bool) -> Dictionary:
	var hits: Array[Dictionary] = []
	var truncated := false
	var witness_root := Transform3D(destination_basis, destination)
	for entry: Dictionary in goat_shapes:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = entry.shape
		query.transform = witness_root * Transform3D(entry.relative) if witness else current_shape_transform(entry)
		query.collision_mask = 16; query.collide_with_bodies = true; query.collide_with_areas = false
		query.margin = 0.0; query.motion = Vector3.ZERO
		qa_shape_queries += 1
		var results: Array[Dictionary] = world.get_world_3d().direct_space_state.intersect_shape(query, 32)
		truncated = truncated or results.size() >= 32
		for hit: Dictionary in results:
			var collider: Object = hit.get("collider")
			if is_instance_valid(collider) and vehicle_ids.has(collider.get_instance_id()):
				hits.append({"goat_shape": entry.label, "vehicle_id": collider.get_instance_id(), "vehicle_shape_index": hit.get("shape", -1)})
	return {"hits": hits, "result_cap_reached": truncated}


func vehicle_extent(car_transforms: Array[Transform3D]) -> Dictionary:
	var rear := INF; var front := -INF
	for index: int in range(vehicle_shapes.size()):
		var shape: BoxShape3D = vehicle_shapes[index].shape
		var at: Transform3D = car_transforms[index]
		var half := shape.size * 0.5
		var center := (at.origin - destination).dot(LANE_FORWARD)
		var radius := absf(at.basis.x.dot(LANE_FORWARD)) * half.x + absf(at.basis.y.dot(LANE_FORWARD)) * half.y + absf(at.basis.z.dot(LANE_FORWARD)) * half.z
		rear = minf(rear, center - radius); front = maxf(front, center + radius)
	return {"rear_projection_m": rear, "front_projection_m": front}


func issue(label: String, detail: Variant) -> void:
	# Keep the first complete failing observation; do not flood per-frame errors.
	if not phase_issues.has(label):
		var frozen: Variant = detail.duplicate(true) if detail is Dictionary or detail is Array else detail
		phase_issues[label] = {"frame": Engine.get_physics_frames(), "detail": frozen}


func ordinary_contract() -> void:
	var captured: Dictionary = fauna.capture_state()
	if int(captured.get("version", 0)) != 1 or not fauna.valid_state(captured) or fauna.bodies.size() != 4 or fauna._replica:
		issue("authority_or_v1_contract", captured)
	if fauna.records.size() != 4:
		issue("record_count", fauna.records.size()); return
	for index: int in range(4):
		var row: Dictionary = fauna.records[index]
		var keys: Array = row.keys(); keys.sort()
		if row.id != IDS[index] or int(row.index) != index or keys != expected_schemas[index]:
			issue("stable_ids_schema", row)
		var body: CharacterBody3D = fauna.bodies.get(IDS[index])
		if not is_instance_valid(body) or body.get_instance_id() != int(goat_ids.get(IDS[index], -1)):
			issue("body_identity", IDS[index]); continue
		if body.replica or not body.is_physics_processing() or body.collision_layer != 4 or body.collision_mask != (1 | 4 | 16) or body.manager != fauna or not body._herd_guarded:
			issue("physical_authority_and_masks", {"id": IDS[index], "layer": body.collision_layer, "mask": body.collision_mask})
		if not body.global_position.is_finite() or not body.velocity.is_finite():
			issue("finite_goat_motion", IDS[index])
		for contact_index: int in range(body.get_slide_collision_count()):
			var contact: KinematicCollision3D = body.get_slide_collision(contact_index)
			if vehicle_ids.has(contact.get_collider_id()):
				issue("goat_slide_vehicle_contact", {"id": IDS[index], "vehicle_id": contact.get_collider_id(), "position": contact.get_position()})
		for exception: PhysicsBody3D in body.get_collision_exceptions():
			if vehicle_ids.has(exception.get_instance_id()):
				issue("goat_vehicle_collision_exception", IDS[index])
	if (goat.record.goal as Vector3).distance_to(destination) >= 0.001 or str(goat.record.state) != expected_state:
		issue("durable_activity_or_goal_changed", {"state": goat.record.state, "goal": goat.record.goal, "expected_state": expected_state, "expected_goal": destination})
	var stats: Dictionary = fauna.diagnostics()
	var navigation: Dictionary = stats.get("navigation", {})
	for actor: String in IDS:
		var nav: Dictionary = navigation.get(actor, {})
		if nav.is_empty() or int(nav.get("peak_reserved_queries", 1000)) > 40 or int(nav.get("query_limit", 0)) != 40 or int(nav.get("grid_cells", 0)) != 169 or int(nav.get("active_job_limit", 0)) != 1:
			issue("existing_navigation_bounds", {"id": actor, "diagnostics": nav})
	var audio: Dictionary = stats.get("audio", {})
	if audio.is_empty() or int(audio.get("pool", 999)) > 4 or int(audio.get("active", 999)) > 4 or int(audio.get("peak_active", 999)) > 4 or int(audio.get("cached_streams", 999)) > 9:
		issue("existing_audio_bounds", audio)
	if car.freeze or car.sleeping or not car.network_authority or not car.continuous_cd or not car.is_physics_processing():
		issue("ordinary_rigid_body_disabled", {"freeze": car.freeze, "sleeping": car.sleeping, "authority": car.network_authority, "continuous_cd": car.continuous_cd})
	for contact: Node3D in car.get_colliding_bodies():
		if goat_ids.values().has(contact.get_instance_id()):
			issue("rigid_body_goat_contact", {"body_id": contact.get_instance_id(), "position": contact.global_position})
	for entry: Dictionary in vehicle_shapes:
		var body: PhysicsBody3D = entry.body
		for exception: PhysicsBody3D in body.get_collision_exceptions():
			if goat_ids.values().has(exception.get_instance_id()):
				issue("vehicle_goat_collision_exception", str(body.get_path()))
	for entry: Dictionary in goat_shapes + vehicle_shapes:
		if not shape_contract(entry):
			issue("enabled_shape_contract_changed", entry.label)
	if enabled_shape_count(goat) != goat_shapes.size() or enabled_shape_count(car) != vehicle_shapes.size():
		issue("enabled_shape_contract_changed", "An enabled physical shape was added or removed")


func drive_input(extent: Dictionary) -> Vector3:
	if float(extent.rear_projection_m) >= CLEAR_BEYOND_GOAL_M:
		braking = true
	if braking or not car.global_transform.is_finite() or not car.linear_velocity.is_finite():
		return Vector3(0.0, 0.0, 1.0)
	var forward := -car.global_basis.z; forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, 1.0)
	forward = forward.normalized()
	var wanted := Vector3(LANE_X, 0.0, car.global_position.z - 4.0) - Vector3(car.global_position.x, 0.0, car.global_position.z)
	wanted = wanted.normalized()
	var heading := atan2(-forward.x, -forward.z)
	var wanted_heading := atan2(-wanted.x, -wanted.z)
	var steer := clampf(-1.8 * angle_difference(heading, wanted_heading), -0.35, 0.35)
	var forward_speed := car.linear_velocity.dot(forward)
	var pedal := clampf((CRUISE_MPS - forward_speed) * 0.55, 0.0, 0.65)
	var brake := clampf((forward_speed - CRUISE_MPS) * 0.4, 0.0, 0.8)
	return Vector3(pedal, steer, brake)


func sample_physics(delta: float) -> void:
	if not measuring:
		return
	if not is_instance_valid(goat) or not is_instance_valid(car) or not is_instance_valid(fauna):
		issue("measured_actor_lost", null)
		if is_instance_valid(car):
			car.set_drive_input(0.0, 0.0, 1.0)
		measuring = false; return
	var now := Time.get_ticks_usec()
	var interval := float(now - previous_sample_usec) / 1000000.0
	previous_sample_usec = now
	ordinary_contract()
	if not goat.global_position.is_finite() or not car.global_transform.is_finite() or not car.linear_velocity.is_finite() or phase_issues.has("enabled_shape_contract_changed"):
		issue("measurement_not_finite_or_shape_changed", null)
		car.set_drive_input(0.0, 0.0, 1.0); measuring = false; return
	var car_transforms: Array[Transform3D] = []
	for entry: Dictionary in vehicle_shapes:
		car_transforms.append(current_shape_transform(entry))
	var separation := pair_minimum(false, car_transforms)
	var witness := pair_minimum(true, car_transforms)
	var overlaps := native_overlaps(false)
	var witness_overlaps := native_overlaps(true)
	var extent := vehicle_extent(car_transforms)
	var signed_gap := float(separation.gap_m)
	var witness_gap := float(witness.gap_m)
	var goal_distance := Vector2(goat.global_position.x - destination.x, goat.global_position.z - destination.z).length()
	var speed := Vector2(goat.velocity.x, goat.velocity.z).length()
	var car_forward_speed := car.linear_velocity.dot(LANE_FORWARD)
	var step := previous_goat_position.distance_to(goat.global_position)
	var car_step := previous_car_position.distance_to(car.global_position)
	phase.maximum_goat_step_m = maxf(float(phase.maximum_goat_step_m), step)
	phase.maximum_vehicle_step_m = maxf(float(phase.maximum_vehicle_step_m), car_step)
	phase.maximum_car_speed_mps = maxf(float(phase.maximum_car_speed_mps), car.linear_velocity.length())
	phase.maximum_goal_progress_m = maxf(float(phase.maximum_goal_progress_m), float(phase.initial_goal_distance_m) - goal_distance)
	phase.maximum_goat_displacement_m = maxf(float(phase.maximum_goat_displacement_m), Vector2(goat.global_position.x - goat_start.x, goat.global_position.z - goat_start.z).length())
	phase.measured_car_path_m = float(phase.measured_car_path_m) + car_step
	if signed_gap < float(phase.minimum_actual_gap_m):
		phase.minimum_actual_gap_m = signed_gap
		phase.minimum_actual_pair = {"frame": Engine.get_physics_frames(), "geometry": separation}
	if witness_gap < float(phase.minimum_witness_gap_m):
		phase.minimum_witness_gap_m = witness_gap
		phase.minimum_witness_pair = {"frame": Engine.get_physics_frames(), "geometry": witness}
	if signed_gap < -GEOMETRY_EPSILON_M:
		issue("signed_shape_penetration", separation)
	if not overlaps.hits.is_empty():
		issue("native_shape_overlap", overlaps)
	if overlaps.result_cap_reached or witness_overlaps.result_cap_reached:
		issue("native_shape_query_truncated", {"actual": overlaps, "witness": witness_overlaps})
	if not goat.is_on_floor():
		issue("focus_left_ground_support", {"position": goat.global_position, "velocity": goat.velocity})
	var row := {"physics_frame": Engine.get_physics_frames(), "simulation_delta_s": delta,
		"wall_interval_s": interval, "wall_since_start_s": float(now - phase_started_usec) / 1000000.0,
		"clock": fauna.clock, "goat_position": goat.global_position, "goat_velocity": goat.velocity,
		"goal": goat.record.goal, "state": goat.record.state, "arrived": goat.record.arrived,
		"goal_distance_m": goal_distance, "on_floor": goat.is_on_floor(), "actual_gap_m": signed_gap,
		"actual_nearest_shapes": [separation.goat_shape, separation.vehicle_shape],
		"native_actual_hits": overlaps.hits, "witness_gap_m": witness_gap, "native_witness_hits": witness_overlaps.hits,
		"car_position": car.global_position, "car_velocity": car.linear_velocity,
		"car_angular_velocity": car.angular_velocity, "car_forward_speed_mps": car_forward_speed,
		"car_wheel_contacts": car.wheel_contacts.duplicate(), "car_extent_from_goal": extent,
		"applied_controls": Vector3(car.throttle, car.steering_input, car.brake_input)}
	if phase.approach.is_empty() and car_forward_speed > 0.5 and float(extent.front_projection_m) < 0.0 and witness_gap < float(phase.initial_witness_gap_m) - 0.25:
		phase.approach = row.duplicate(true)
	if phase.crossing.is_empty() and car_forward_speed > 0.5 and witness_gap < -GEOMETRY_EPSILON_M and not witness_overlaps.hits.is_empty():
		phase.crossing = row.duplicate(true)
	if phase.crossing.is_empty():
		phase.maximum_pre_cross_goat_speed_mps = maxf(float(phase.maximum_pre_cross_goat_speed_mps), speed)
	if not phase.crossing.is_empty() and phase.receding.is_empty() and float(extent.rear_projection_m) > 0.0 and witness_gap > GEOMETRY_EPSILON_M and witness_overlaps.hits.is_empty() and car_forward_speed > 0.5:
		phase.receding = row.duplicate(true)
	if phase.cleared.is_empty() and float(extent.rear_projection_m) >= CLEAR_BEYOND_GOAL_M and witness_overlaps.hits.is_empty():
		phase.cleared = row.duplicate(true)
	if not phase.cleared.is_empty() and float(extent.rear_projection_m) >= CLEAR_BEYOND_GOAL_M and car.movement_speed() < 0.15 and goat.record.arrived and goal_distance < 0.23:
		stable_recovered_seconds += delta
		if phase.recovered.is_empty():
			phase.recovered = row.duplicate(true)
	else:
		stable_recovered_seconds = 0.0
	row.next_controls = drive_input(extent)
	# The only post-start fixture control write. No root, goal, velocity, freeze,
	# collision exception, private navigation state or animation pose is changed.
	car.set_drive_input(row.next_controls.x, row.next_controls.y, row.next_controls.z)
	samples.append(row)
	previous_goat_position = goat.global_position; previous_car_position = car.global_position
	if stable_recovered_seconds >= 1.0:
		measuring = false


func settle_ready() -> bool:
	if fauna.bodies.size() != 4 or car.art == null or car.doors.size() != 6 or car.wheels.size() != 4:
		return false
	if not car.wheel_contacts.all(func(value: bool) -> bool: return value) or car.movement_speed() >= 0.1:
		return false
	for body: CharacterBody3D in fauna.bodies.values():
		if not body.is_on_floor() or body.skeleton == null or body.skeleton.get_bone_count() != 15 or body.meshes.is_empty():
			return false
	return true


func cleanup(label: String) -> void:
	measuring = false
	if is_instance_valid(observer):
		observer.sample = Callable(); observer.set_physics_process(false)
	if is_instance_valid(car):
		car.set_drive_input(0.0, 0.0, 1.0)
	var retire_start := Time.get_ticks_usec()
	if is_instance_valid(fauna):
		fauna.shutdown_audio()
		while not fauna.audio_retired() and Time.get_ticks_usec() - retire_start < 1000000:
			await process_frame
		check(label + ": native fauna audio retires before world deletion", fauna.audio_retired(), {"elapsed_usec": Time.get_ticks_usec() - retire_start})
	var weak: WeakRef = weakref(world)
	goat_shapes.clear(); vehicle_shapes.clear(); vehicle_ids.clear(); goat_ids.clear()
	goat = null; car = null; fauna = null; observer = null
	world.queue_free(); world = null
	for _index: int in range(6):
		await physics_frame
	check(label + ": world is actually released after six cleanup frames", weak.get_ref() == null)


func run_phase(travelling: bool) -> void:
	var label := "travelling" if travelling else "arrived"
	phase_issues = {}; samples = []; expected_schemas = []; stable_recovered_seconds = 0.0; braking = false
	phase = {"name": label, "approach": {}, "crossing": {}, "receding": {}, "cleared": {}, "recovered": {},
		"maximum_goat_step_m": 0.0, "maximum_vehicle_step_m": 0.0, "maximum_car_speed_mps": 0.0,
		"maximum_goal_progress_m": 0.0, "maximum_goat_displacement_m": 0.0,
		"maximum_pre_cross_goat_speed_mps": 0.0, "measured_car_path_m": 0.0,
		"minimum_actual_gap_m": INF, "minimum_witness_gap_m": INF,
		"settle_tick_limit": SETTLE_TICKS, "settle_wall_limit_s": SETTLE_WALL_SECONDS,
		"measurement_tick_limit": MEASURE_TICKS, "measurement_wall_limit_s": MEASURE_WALL_SECONDS}
	world = Node3D.new(); world.name = "HerdVehicle_" + label; root.add_child(world); terrain()
	var player := Node3D.new(); player.position = Vector3(353.0, Layout.walk_height(353.0, 1390.0), 1390.0); world.add_child(player)
	fauna = Fauna.new(); world.add_child(fauna); fauna.setup(player, null, null)
	fauna.apply_conditions({"hour": 12.0, "shelter": false, "rain": 0.0, "wind": 0.2})
	var state: Dictionary = fauna.default_state()
	for row: Dictionary in state.goats:
		var index := int(row.index)
		row.position = fauna.ground(Vector3(LANE_X, 0.0, 1385.0) if index == 0 else Vector3(379.0 + float(index % 2) * 4.0, 0.0, 1387.0 + float(index) * 3.0))
		row.goal = row.position; row.velocity = Vector3.ZERO; row.state = "rest"; row.arrived = true
		row.until = 240.0; row.thirst = 0.2; row.hunger = 0.2; row.fatigue = 0.3; row.yaw = 0.0
	check(label + ": disclosed staging is the original four-ID v1 state", fauna.restore_state(state), state)
	car = SUV.new(); car.audio_enabled = false; car.contact_monitor = true; car.max_contacts_reported = 32
	car.configure(func(x: float, z: float) -> float: return Layout.walk_height(x, z))
	car.position = Vector3(LANE_X, Layout.walk_height(LANE_X, 1394.0) + 1.1, 1394.0)
	world.add_child(car); car.set_drive_input(0.0, 0.0, 1.0)
	phase.staging = {"goats": state, "suv_spawn": car.global_position, "observer": player.global_position,
		"terrain_x": [348, 393], "terrain_z": [1350, 1411], "vehicle_audio_enabled": false,
		"placement_scope": "Transforms and public record values are staged only before native settlement; the normal four-goat authority and imported SUV then process ordinarily."}
	var settle_start := Time.get_ticks_usec(); var settled_ticks := 0; var consecutive := 0
	for index: int in range(SETTLE_TICKS):
		await physics_frame
		settled_ticks = index + 1
		consecutive = consecutive + 1 if settle_ready() else 0
		if settled_ticks >= 240 and consecutive >= 30:
			break
		if float(Time.get_ticks_usec() - settle_start) / 1000000.0 >= SETTLE_WALL_SECONDS:
			break
	phase.settlement = {"ticks": settled_ticks, "consecutive_ready_ticks": consecutive,
		"wall_s": float(Time.get_ticks_usec() - settle_start) / 1000000.0,
		"wheel_contacts": car.wheel_contacts.duplicate(), "car_velocity": car.linear_velocity}
	var settled: bool = settle_ready() and settled_ticks >= 240 and consecutive >= 30 and float(phase.settlement.wall_s) < SETTLE_WALL_SECONDS
	check(label + ": real imported goats and unmodified SUV settle within the fixed bounds", settled, phase.settlement)
	if not settled:
		phases.append(phase); await cleanup(label); return
	goat = fauna.bodies.get("pasture_01")
	var herd_proof: Dictionary = {}; var inventories_valid := true
	for index: int in range(4):
		var row: Dictionary = fauna.records[index]
		var keys: Array = row.keys(); keys.sort(); expected_schemas.append(keys)
		var body: CharacterBody3D = fauna.bodies[IDS[index]]
		goat_ids[IDS[index]] = body.get_instance_id()
		var animal_inventory := inventory(body, false)
		herd_proof[IDS[index]] = {"passed": animal_inventory.passed, "shapes": animal_inventory.proof, "errors": animal_inventory.errors}
		inventories_valid = inventories_valid and bool(animal_inventory.passed)
		if index == 0:
			goat_shapes = animal_inventory.entries
	var vehicle_inventory := inventory(car, true); vehicle_shapes = vehicle_inventory.entries
	for entry: Dictionary in vehicle_shapes:
		vehicle_ids[(entry.body as PhysicsBody3D).get_instance_id()] = true
	phase.shape_proofs = {"herd": herd_proof, "vehicle": vehicle_inventory.proof, "vehicle_errors": vehicle_inventory.errors}
	var original_capsule := false
	for entry: Dictionary in goat_shapes:
		if entry.shape is CapsuleShape3D:
			var shape: CapsuleShape3D = entry.shape
			var relative: Transform3D = entry.relative
			original_capsule = original_capsule or (absf(shape.radius - 0.23) < 0.00001 and absf(shape.height - 0.92) < 0.00001 and relative.origin.distance_to(Vector3(0.0, 0.47, 0.0)) < 0.0001)
	inventories_valid = inventories_valid and bool(vehicle_inventory.passed) and original_capsule and vehicle_ids.size() == 7 and vehicle_shapes.size() == 14
	check(label + ": every enabled animal shape and all fourteen shipped chassis/panel boxes are observed", inventories_valid,
		{"original_ground_capsule_retained": original_capsule, "goat_shapes": goat_shapes.size(), "vehicle_shapes": vehicle_shapes.size(), "vehicle_bodies": vehicle_ids.size(), "errors": vehicle_inventory.errors, "herd": herd_proof})
	if not inventories_valid:
		phases.append(phase); await cleanup(label); return
	expected_state = "walk" if travelling else "rest"
	if travelling:
		destination = fauna.ground(Vector3(LANE_X, 0.0, 1377.0))
		fauna._set_goal(goat.record, "walk", destination, 180.0)
	else:
		destination = goat.record.goal
	goat_start = goat.global_position; car_start = car.global_position; destination_basis = goat.global_basis
	previous_goat_position = goat_start; previous_car_position = car_start
	phase.initial_goal_distance_m = Vector2(goat_start.x - destination.x, goat_start.z - destination.z).length()
	phase.initial = {"goat_position": goat_start, "car_position": car_start, "goal": destination,
		"state": goat.record.state, "arrived": goat.record.arrived, "record": goat.record.duplicate(true),
		"witness_root": transform_value(Transform3D(destination_basis, destination)), "schema": expected_schemas}
	var initial_transforms: Array[Transform3D] = []
	for entry: Dictionary in vehicle_shapes:
		initial_transforms.append(current_shape_transform(entry))
	var initial_pair := pair_minimum(false, initial_transforms)
	var initial_witness := pair_minimum(true, initial_transforms)
	var initial_extent := vehicle_extent(initial_transforms)
	phase.initial_witness_gap_m = initial_witness.gap_m
	phase.initial.actual_pair = initial_pair; phase.initial.witness_pair = initial_witness; phase.initial.vehicle_extent = initial_extent
	var initial_native := native_overlaps(false)
	var starts_correctly: bool = float(initial_pair.gap_m) > GEOMETRY_EPSILON_M and float(initial_witness.gap_m) > GEOMETRY_EPSILON_M and float(initial_extent.front_projection_m) < 0.0 and initial_native.hits.is_empty()
	starts_correctly = starts_correctly and (not bool(goat.record.arrived) if travelling else bool(goat.record.arrived))
	check(label + ": settled start has the intended activity and separated vehicle behind its frozen goal witness", starts_correctly, phase.initial)
	if not starts_correctly:
		phases.append(phase); await cleanup(label); return
	# Staging ends here. These public input permissions are never used to move,
	# freeze or sleep a body; ordinary tyre/suspension forces cause every motion.
	car.allow_unoccupied_input = true; car.engine_running = true
	observer = PhysicsObserver.new(); observer.process_physics_priority = 100; observer.sample = sample_physics
	world.add_child(observer)
	phase_started_usec = Time.get_ticks_usec(); previous_sample_usec = phase_started_usec
	phase.started_utc = utc_now(); phase.start_physics_frame = Engine.get_physics_frames()
	phase.vehicle_travelled_before_m = car.travelled_metres
	measuring = true
	car.set_drive_input(0.65, 0.0, 0.0)
	for _index: int in range(MEASURE_TICKS):
		await observer.sampled
		if not measuring or float(Time.get_ticks_usec() - phase_started_usec) / 1000000.0 >= MEASURE_WALL_SECONDS:
			break
	measuring = false; observer.sample = Callable(); observer.set_physics_process(false)
	if not is_instance_valid(goat) or not is_instance_valid(car) or not is_instance_valid(fauna):
		phase.issues = phase_issues; phase.samples = samples
		check(label + ": measured actors remain available through the finite window", false, phase_issues)
		phases.append(phase); await cleanup(label); return
	car.set_drive_input(0.0, 0.0, 1.0)
	phase.finished_utc = utc_now(); phase.wall_s = float(Time.get_ticks_usec() - phase_started_usec) / 1000000.0
	phase.physics_ticks = samples.size(); phase.end_physics_frame = Engine.get_physics_frames()
	phase.vehicle_travelled_after_m = car.travelled_metres
	phase.vehicle_displacement_m = car_start.distance_to(car.global_position)
	phase.final = {"goat_position": goat.global_position, "car_position": car.global_position, "car_velocity": car.linear_velocity,
		"goal": goat.record.goal, "arrived": goat.record.arrived, "state": goat.record.state, "diagnostics": fauna.diagnostics(),
		"vehicle_extent": samples[-1].car_extent_from_goal if not samples.is_empty() else {}}
	phase.stable_recovered_simulation_s = stable_recovered_seconds; phase.issues = phase_issues; phase.samples = samples
	var ordered_passage: bool = not phase.approach.is_empty() and not phase.crossing.is_empty() and not phase.receding.is_empty()
	ordered_passage = ordered_passage and int(phase.approach.physics_frame) < int(phase.crossing.physics_frame) and int(phase.crossing.physics_frame) < int(phase.receding.physics_frame)
	check(label + ": physical SUV approaches, crosses the native goal witness and recedes", ordered_passage,
		{"approach": phase.approach, "crossing": phase.crossing, "receding": phase.receding, "minimum_witness_gap_m": phase.minimum_witness_gap_m})
	check(label + ": actual whole vehicle clears the goal and brakes with normal inputs", not phase.cleared.is_empty() and float(phase.final.vehicle_extent.get("rear_projection_m", -INF)) >= CLEAR_BEYOND_GOAL_M and braking and car.movement_speed() < 0.15 and float(phase.maximum_car_speed_mps) > 0.5 and float(phase.vehicle_travelled_after_m) > float(phase.vehicle_travelled_before_m) + 1.0 and float(phase.measured_car_path_m) > 1.0,
		{"cleared": phase.cleared, "final_extent": phase.final.vehicle_extent, "final_velocity": car.linear_velocity, "path_m": phase.measured_car_path_m, "reported_travel_m": float(phase.vehicle_travelled_after_m) - float(phase.vehicle_travelled_before_m)})
	check(label + ": all focus-body shapes remain physically separated throughout the encounter", not phase_issues.has("signed_shape_penetration") and not phase_issues.has("native_shape_overlap") and not phase_issues.has("goat_slide_vehicle_contact") and not phase_issues.has("rigid_body_goat_contact") and not phase_issues.has("native_shape_query_truncated") and not samples.is_empty(),
		{"minimum_actual_gap_m": phase.minimum_actual_gap_m, "worst_pair": phase.get("minimum_actual_pair", {}), "issues": phase_issues})
	var responded: bool = float(phase.maximum_pre_cross_goat_speed_mps) > 0.18 and float(phase.maximum_goal_progress_m) > 0.23 if travelling else float(phase.maximum_goat_displacement_m) > 0.23
	check(label + ": ordinary animal motion is nonvacuous for the staged activity", responded,
		{"pre_cross_speed_mps": phase.maximum_pre_cross_goat_speed_mps, "goal_progress_m": phase.maximum_goal_progress_m, "displacement_m": phase.maximum_goat_displacement_m, "ground_capsule_radius_m": 0.23})
	check(label + ": unchanged durable activity and goal recover within the finite ordinary window", stable_recovered_seconds >= 1.0 and not phase.recovered.is_empty() and not phase_issues.has("durable_activity_or_goal_changed") and float(phase.wall_s) < MEASURE_WALL_SECONDS and samples.size() <= MEASURE_TICKS,
		{"first_recovered": phase.recovered, "stable_recovered_s": stable_recovered_seconds, "wall_s": phase.wall_s, "physics_ticks": samples.size(), "final": phase.final})
	check(label + ": existing continuous capsule step bound, identities, resources and authority remain intact", phase_issues.is_empty() and float(phase.maximum_goat_step_m) < 0.08,
		{"issues": phase_issues, "maximum_goat_step_m": phase.maximum_goat_step_m, "diagnostics": phase.final.diagnostics})
	phases.append(phase)
	await cleanup(label)


func finish() -> void:
	var source_after := hashes()
	check("source and actual imported cache bytes remain unchanged during component and both phases", source_before == source_after, {"before": source_before, "after": source_after})
	check("exact parent launch manifest bytes remain unchanged", not launch_path.is_empty() and FileAccess.get_sha256(launch_path) == str(launch_proof.get("sha256", "")))
	check("bounded fixture finishes within its unchanged 150-second child allocation", float(Time.get_ticks_usec() - started_usec) / 1000000.0 < CHILD_WALL_SECONDS)
	var failed: int = checks.filter(func(row: Dictionary) -> bool: return not bool(row.passed)).size()
	var report := {"complete": true, "passed": failed == 0, "checks": checks, "failed": failed,
		"run_tag": run_tag, "source_commit": source_commit, "gate": "herd-vehicle", "fixture_script": "res://qa/fauna_quality_herd_vehicle_test.gd",
		"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", ""), "launch_proof": launch_proof,
		"started_utc": started_utc, "finished_utc": utc_now(), "wall_seconds": float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		"engine": Engine.get_version_info(), "engine_executable": OS.get_executable_path(),
		"engine_sha256": FileAccess.get_sha256(OS.get_executable_path()), "arguments": OS.get_cmdline_args(),
		"user_arguments": OS.get_cmdline_user_args(), "physics_hz": Engine.physics_ticks_per_second, "max_fps": Engine.max_fps,
		"source_before": source_before, "source_after": source_after, "imports": imports_before,
		"component_probe": component_probe, "phases": phases, "qa_shape_queries": qa_shape_queries,
		"bounds": {"child_wall_seconds": CHILD_WALL_SECONDS, "phases": 2, "settle_ticks_each": SETTLE_TICKS,
			"settle_wall_seconds_each": SETTLE_WALL_SECONDS, "measured_ticks_each": MEASURE_TICKS,
			"measured_wall_seconds_each": MEASURE_WALL_SECONDS, "maximum_focus_shapes": MAX_GOAT_SHAPES,
			"maximum_vehicle_shapes": MAX_VEHICLE_SHAPES, "native_shape_query_result_cap": 32,
			"negative_separation_epsilon_m": GEOMETRY_EPSILON_M, "audio_retirement_wall_seconds_each": 1.0},
		"scope": "Two fresh native Layout-ground worlds, ordinary 60Hz physics/max_fps60, actual unchanged imported 03 goat and shipped SUV with chassis plus six closed panel bodies. Staged starting records/transforms are disclosed. After measured start only real accelerator/steering/brake inputs are written; no animal goals, root transforms, velocities, poses, private intent flags, helpers or collision exceptions are forced. All enabled physical focus-goat shapes are compared with all vehicle shapes; this is physical-collider separation, not a visible-skin envelope proof. Capsule-box uses exact segment-box separation; box-box uses signed SAT projection lower bounds, not Euclidean distance. Native shape queries and all four goats' slide/car contact reports corroborate geometry. A frozen compound query at the original durable goal is a counterfactual route witness only. Passing requires actual ordered approach, native witness crossing, recession, whole-body clearance, physical braking and stable ordinary goal recovery with the vehicle remaining clear. Query cost is QA-only; no whole-world refuge, LAN, device speed, rendered art or audible/mixer claim. Original refuge80-frame and all other original gates remain unchanged."}
	var written: Dictionary = Writer.write_atomic(output_path, report)
	print("OROM_FAUNA_QUALITY_HERD_VEHICLE_WRITE ", JSON.stringify(written))
	var completed: Dictionary = {"ok": false, "reason": "final report write failed"}
	if bool(written.get("ok", false)):
		completed = Writer.write_atomic(progress_path, {"complete": true, "passed": failed == 0, "failed": failed,
			"sha256": FileAccess.get_sha256(output_path), "run_tag": run_tag, "source_commit": source_commit,
			"gate": "herd-vehicle", "fixture_script": "res://qa/fauna_quality_herd_vehicle_test.gd",
			"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", "")})
	var passed: bool = failed == 0 and bool(written.get("ok", false)) and bool(completed.get("ok", false))
	print("OROM_FAUNA_QUALITY_HERD_VEHICLE_" + ("OK" if passed else "FAILED") + " checks=" + str(checks.size()) + " failures=" + str(failed) + " report=" + output_path)
	quit(0 if passed else 1)


func _run() -> void:
	started_usec = Time.get_ticks_usec(); started_utc = utc_now()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):
			run_tag = argument.trim_prefix("--fauna-quality-run=")
		if argument.begins_with("--fauna-quality-source="):
			source_commit = argument.trim_prefix("--fauna-quality-source=")
		if argument.begins_with("--fauna-quality-launch="):
			launch_path = argument.trim_prefix("--fauna-quality-launch=")
	var tag_valid := not run_tag.is_empty() and run_tag.length() <= 64
	for index: int in range(run_tag.length()):
		var code: int = run_tag.unicode_at(index)
		tag_valid = tag_valid and ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 95])
	if not tag_valid:
		push_error("A fresh --fauna-quality-run tag of 1..64 ASCII letters/digits/hyphen/underscore is required"); quit(2); return
	output_path = "res://build/fauna-quality-herd-vehicle-" + run_tag + ".json"
	progress_path = "res://build/fauna-quality-herd-vehicle-" + run_tag + "-progress.json"
	for path: String in [output_path, progress_path, output_path + ".part", progress_path + ".part"]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			push_error("Refusing an existing report/progress/part: " + path); quit(2); return
	var made: int = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	if made != OK:
		push_error("Cannot create build evidence directory: " + error_string(made)); quit(2); return
	Engine.max_fps = 60
	var version: Dictionary = Engine.get_version_info()
	launch_proof = Launch.read_manifest("herd-vehicle", "res://qa/fauna_quality_herd_vehicle_test.gd", run_tag, source_commit, launch_path, output_path, progress_path)
	# Godot consumes engine flags; absence of fixed-fps is established by the
	# exact parent-executed argv, bound here by receipt hash and checked again
	# after native release. Reported cmdline_args alone cannot prove that fact.
	var ordinary: bool = bool(launch_proof.get("ok", false)) and Engine.physics_ticks_per_second == 60 and int(version.major) == 4 and int(version.minor) == 6 and int(version.patch) == 3
	check("required4.6.3 ordinary60Hz is bound to exact parent argv without fixed-fps", ordinary, {"engine": version, "physics_hz": Engine.physics_ticks_per_second, "parent_launch": launch_proof})
	imports_before = [import_proof(GOAT_PATH, GOAT_SHA), import_proof(SUV_PATH, SUV_SHA)]
	source_before = hashes()
	var sources_present := true
	for value: Variant in source_before.values():
		sources_present = sources_present and value != "MISSING" and not str(value).is_empty()
	var assets_ready: bool = sources_present and bool(imports_before[0].passed) and bool(imports_before[1].passed)
	assets_ready = assets_ready and ResourceLoader.exists(GOAT_PATH, "PackedScene") and ResourceLoader.exists(SUV_PATH, "PackedScene")
	check("unchanged original asset bytes and both current PackedScene import caches are available", assets_ready, {"imports": imports_before, "sources_present": sources_present})
	if ordinary and assets_ready:
		# Synchronous synthetic inputs exercise the production decision branches;
		# these are separate from the two unchanged ordinary physical SUV worlds.
		component_probe = DecisionProbe.run(get_root())
		for row: Dictionary in component_probe.get("checks", []):
			check(str(row.get("test", "missing component check")), bool(row.get("passed", false)), row.get("detail"))
		check("all twelve synthetic component checks and both exposure cases complete without simulation advancement",
			bool(component_probe.get("passed", false)) and component_probe.get("checks", []).size() == 12
			and component_probe.get("cases", []).size() == 2 and int(component_probe.get("planner_calls", 0)) == 3
			and int(component_probe.get("physics_frames_elapsed", -1)) == 0 and int(component_probe.get("process_frames_elapsed", -1)) == 0
			and bool(component_probe.get("owned_nodes_released", false)), component_probe)
		var component_saved: Dictionary = Writer.write_atomic(progress_path, {"complete": false, "run_tag": run_tag, "source_commit": source_commit,
			"gate": "herd-vehicle", "fixture_script": "res://qa/fauna_quality_herd_vehicle_test.gd",
			"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", ""),
			"checks": checks, "component_probe": component_probe, "phases": phases, "source_before": source_before})
		check("component evidence is retained before either ordinary world", bool(component_saved.get("ok", false)), component_saved)
		await run_phase(true)
		var saved: Dictionary = Writer.write_atomic(progress_path, {"complete": false, "run_tag": run_tag, "source_commit": source_commit,
			"gate": "herd-vehicle", "fixture_script": "res://qa/fauna_quality_herd_vehicle_test.gd",
			"launch_manifest_path": launch_path, "launch_manifest_sha256": launch_proof.get("sha256", ""),
			"checks": checks, "component_probe": component_probe, "phases": phases, "source_before": source_before})
		check("first completed phase evidence is retained before the second world", bool(saved.get("ok", false)), saved)
		await run_phase(false)
	finish()
