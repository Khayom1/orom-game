extends RefCounted
## A transient offline QA adapter for two reviewed rigs and movers. Does not
## register in the gameplay scene, assign ownership, run a gait or handle saves.
const Mover = preload("res://game/lr060_cattle_mover.gd")
const Rig = preload("res://game/fauna_art/cattle_rig.gd")
const HOUSEHOLD := "bog_family_01"
const HOME := "bog_home_01"
const ADULT := "lr060_bog_family_01_cattle_01"
const CALF := "lr060_bog_family_01_cattle_02"
const YARD := Rect2(-295.0, 756.2, 8.0, 6.0)
const STALL := Rect2(-293.0, 753.2, 4.0, 3.0)
const AISLE := Rect2(-291.9, 750.8, 1.8, 6.2)
const WEST_STRIP := Rect2(-294.35, 756.2, 1.60, 6.0)
const ROUTE_X := -293.55
const ADULT_START := 0
const ADULT_FORAGE := 1
const CALF_START := 2
const INTERMEDIATE := 3
const ROUTE_Z := [759.07, 757.65, 761.48, 759.65]
const WALK_HOUR := 9.0
const PLAYER_X := -289.45
const PLAYER_START_Z := 761.30
const PLAYER_STOP_Z := 759.05
const PLAYER_STRIP := Rect2(-289.83, 758.45, .76, 3.25)
const WORLD_BODIES := 1 | 2 | 4 | 8 | 16
const PREVIEW_GROUP := &"lr060_qa_preview"

var stage: Node3D
var adult: CharacterBody3D
var calf: CharacterBody3D
var adult_rig: Node3D
var calf_rig: Node3D
var swept := Rect2()
var heights := PackedFloat32Array()
var support := {}

func release_unstaged() -> void:
	if is_instance_valid(adult_rig) and adult_rig.get_parent() == null:
		adult_rig.free()
	if is_instance_valid(calf_rig) and calf_rig.get_parent() == null:
		calf_rig.free()

static func _as_rect(bounds: AABB) -> Rect2:
	return Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))

static func _sweep_shape(local: Rect2, z_a: float, z_b: float) -> Rect2:
	var start := Rect2(local.position + Vector2(ROUTE_X, z_a), local.size)
	var finish := Rect2(local.position + Vector2(ROUTE_X, z_b), local.size)
	return start.merge(finish)

static func _shape_envelope(rig: Node3D, radius: float, length_m: float) -> Rect2:
	var envelope: Dictionary = rig.visual_envelope()
	if not envelope.has("rest_bounds"):
		return Rect2()
	var rest: AABB = envelope.rest_bounds
	# Capsule conservative enclosing rectangle and every rest mesh vertex.
	return _as_rect(rest).merge(Rect2(-radius, -length_m * .5, radius * 2.0, length_m)).grow(.07)

static func _ground(game: Node3D, xy: Vector2) -> Dictionary:
	if is_finite(game.player.water_surface_at(xy.x, xy.y)):
		return {}
	var guess: float = game.player.water_bed_height.call(xy.x, xy.y)
	var point := Vector3(xy.x, guess, xy.y)
	if not game.world_stream.is_ground_ready(point):
		return {}
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.50, point - Vector3.UP * 2.50, 1 | 16)
	ray.exclude = [game.player.get_rid()]
	var foot := game.get_world_3d().direct_space_state.intersect_ray(ray)
	if foot.is_empty() or not foot.collider is StaticBody3D or foot.normal.y < .90 or absf(foot.position.y - guess) > .24:
		return {}
	return foot

static func _survey(game: Node3D, rect: Rect2, height_m: float) -> Dictionary:
	var low := INF
	var high := -INF
	var count := 0
	# Bounded preflight grid; never registered as a gameplay processing loop.
	var grid := Vector2i(ceili(rect.size.x / .24), ceili(rect.size.y / .24))
	for x in range(grid.x + 1):
		for z in range(grid.y + 1):
			var xy := rect.position + rect.size * Vector2(float(x) / grid.x, float(z) / grid.y)
			var foot := _ground(game, xy)
			if foot.is_empty():
				return {"ok":false, "at":xy, "reason":"unloaded, wet, steep or unexpected support"}
			low = minf(low, foot.position.y)
			high = maxf(high, foot.position.y)
			count += 1
	var cube := BoxShape3D.new()
	cube.size = Vector3(rect.size.x, height_m, rect.size.y)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = cube
	query.transform = Transform3D(Basis.IDENTITY, Vector3(rect.get_center().x, high + .10 + height_m * .5, rect.get_center().y))
	query.collision_mask = WORLD_BODIES
	query.exclude = [game.player.get_rid()]
	var hits := game.get_world_3d().direct_space_state.intersect_shape(query, 6)
	var labels: Array[String] = []
	for hit: Dictionary in hits:
		var body: Object = hit.get("collider")
		labels.append(str(body.name) if body is Node else "unidentified body")
	return {"ok":labels.is_empty() and high - low <= .18, "xz":rect,
		"rays":count, "min_y":low, "max_y":high, "blockers":labels}

func preflight(game: Node3D) -> bool:
	if is_instance_valid(stage) or not game.inspection or game.products.lan.state != "offline":
		return false
	adult_rig = Rig.new()
	calf_rig = Rig.new()
	if not adult_rig.configure(&"adult", 0, true) or not calf_rig.configure(&"calf", 0, true):
		return false
	var adult_rect := _shape_envelope(adult_rig, .43, 1.55)
	var calf_rect := _shape_envelope(calf_rig, .29, 1.04)
	if not adult_rect.has_area() or not calf_rect.has_area():
		return false
	var dam_route := _sweep_shape(adult_rect, ROUTE_Z[ADULT_START], ROUTE_Z[ADULT_FORAGE])
	var young_route := _sweep_shape(calf_rect, ROUTE_Z[CALF_START], ROUTE_Z[ADULT_FORAGE])
	swept = dam_route.merge(young_route)
	support = {"swept":swept, "player":PLAYER_STRIP, "timeline":WALK_HOUR}
	if not YARD.encloses(swept) or not WEST_STRIP.encloses(swept) or swept.intersects(AISLE, true) \
			or swept.intersects(STALL, true) or not YARD.encloses(PLAYER_STRIP) \
			or PLAYER_STRIP.intersects(AISLE, true) or PLAYER_STRIP.intersects(swept, true):
		support["reason"] = "exact rest mesh or physical hull consumes protected clearance"
		return false
	support["cattle_floor"] = _survey(game, swept, 1.55)
	support["player_floor"] = _survey(game, PLAYER_STRIP, 1.74)
	if not support.cattle_floor.ok or not support.player_floor.ok:
		return false
	heights.clear()
	for z: float in ROUTE_Z:
		var foot := _ground(game, Vector2(ROUTE_X, z))
		if foot.is_empty():
			return false
		heights.append(foot.position.y)
	return true

func spawn(game: Node3D) -> bool:
	if is_instance_valid(stage) or not is_instance_valid(adult_rig) or not is_instance_valid(calf_rig) \
			or not game.inspection or game.products.lan.state != "offline" or heights.size() != ROUTE_Z.size():
		return false
	var nodes := PackedVector3Array()
	for i in ROUTE_Z.size():
		nodes.append(Vector3(ROUTE_X, heights[i], ROUTE_Z[i]))
	var edges: Array[Vector2i] = [Vector2i(ADULT_FORAGE, ADULT_START),
		Vector2i(ADULT_START, INTERMEDIATE), Vector2i(INTERMEDIATE, CALF_START)]
	adult = Mover.new()
	calf = Mover.new()
	# This test only enables the 09:00 game branch. Other entries stay at each
	# actor's origin; they are not real stations or a claim of indoor shelter.
	if not adult.configure_profile(ADULT, HOUSEHOLD, "adult", "", nodes, edges,
			PackedInt32Array([ADULT_FORAGE, ADULT_START, ADULT_START, ADULT_START]), ADULT_START) \
			or not calf.configure_profile(CALF, HOUSEHOLD, "calf", ADULT, nodes, edges,
			PackedInt32Array([CALF_START, CALF_START, CALF_START, CALF_START]), CALF_START):
		adult.free()
		calf.free()
		return false
	stage = Node3D.new()
	stage.name = "QAOnlyBovinePair"
	game.add_child(stage)
	_install(adult, adult_rig, nodes[ADULT_START], "QAAdult")
	_install(calf, calf_rig, nodes[CALF_START], "QACalf")
	if adult.reached_node != ADULT_START or calf.reached_node != CALF_START or not calf.bind_dam(adult):
		return false
	if not adult.set_clock_context(WALK_HOUR) or not calf.set_clock_context(WALK_HOUR):
		return false
	adult.set_local_authority(true)
	calf.set_local_authority(true)
	return true

func _install(body: CharacterBody3D, rig: Node3D, at: Vector3, label: String) -> void:
	body.name = label
	body.position = stage.to_local(at + Vector3.UP * .06)
	body.add_child(rig)
	body.add_to_group(PREVIEW_GROUP)
	stage.add_child(body)

func stop() -> void:
	if is_instance_valid(adult):
		adult.set_local_authority(false)
	if is_instance_valid(calf):
		calf.set_local_authority(false)

static func ground_on_route(game: Node3D, actor: CharacterBody3D) -> bool:
	var p := actor.global_position
	var foot := _ground(game, Vector2(p.x, p.z))
	return not foot.is_empty() and actor.is_on_floor() and absf(p.y - foot.position.y) <= .09

static func world_bounds(rig: Node3D) -> AABB:
	var envelope: Dictionary = rig.visual_envelope()
	var local: AABB = envelope.rest_bounds
	return rig.global_transform * local

static func matches_enclosure(rig: Node3D) -> bool:
	var bounds := _as_rect(world_bounds(rig))
	return WEST_STRIP.encloses(bounds) and not bounds.intersects(AISLE, true)

static func separation(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
