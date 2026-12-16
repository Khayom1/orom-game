extends SceneTree
## Actual Main inspection session. One initial player position, only ordinary
## W and stock context sit/stand thereafter. Never enables a residency hook.
const Main = preload("res://game/main.tscn")
const Court = preload("res://game/lr049_chashmasor_court_home.gd")
const ROSTER := "res://assets/population/roster.v1.json"
const ROSTER_BLOB := "7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"

var _game: Node3D
var _house: Node3D
var _limit := 0
var _passed := 0
var _failed := 0
var _ticks := 0
var _grounded := 0
var _max_stride := 0.0
var _walked := 0.0
var _stats: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(name: String, ok: bool, note: Variant = "") -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print(("PASS " if ok else "FAIL ")+name+" "+str(note))
	return ok

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _hold_walk(active: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = active
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func _walk(to: Vector3) -> bool:
	var previous: Vector3 = _game.player.global_position
	_hold_walk(true)
	for i in 950:
		if Time.get_ticks_msec()>=_limit:
			break
		var left: Vector3 = to-_game.player.global_position
		left.y = 0.0
		if left.length()<.16:
			_hold_walk(false)
			await _frames(8)
			return _game.player.is_on_floor() and not _game.player.in_water
		_game.player.yaw = atan2(-left.x,-left.z)
		await physics_frame
		var current: Vector3 = _game.player.global_position
		var d: float = current.distance_to(previous)
		if d>.003:
			_ticks += 1
			_walked += d
			_grounded += int(_game.player.is_on_floor() and not _game.player.in_water)
		_max_stride = maxf(_max_stride,d)
		previous = current
	_hold_walk(false)
	return false

func _path(points: Array[Vector3]) -> bool:
	for p in points:
		if not await _walk(_house.to_global(p)):
			print("Route blocked at ",_house.to_local(_game.player.global_position),"; planned waypoint ",p)
			return false
	return true

func _wait_ready() -> bool:
	var due := mini(_limit,Time.get_ticks_msec()+40000)
	while Time.get_ticks_msec()<due:
		await physics_frame
		if _game.world_stream.is_area_ready(Court.ANCHOR,10.5) \
				and _game.rural_world.sites.has("chashmasor"):
			return true
	return false

func _occupied_negative(court: RefCounted, at: Vector3) -> Dictionary:
	# Represents the actual vehicle collision mask, including a corner which
	# would not be caught by a test of a nominal parking center alone.
	var obstacle := StaticBody3D.new()
	obstacle.name = "InspectionVehicleEnvelopeControl"
	obstacle.collision_layer = 16
	obstacle.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85,1.46,3.7)
	shape.shape = box
	shape.rotation.y = 0.44
	obstacle.add_child(shape)
	_game.add_child(obstacle)
	await _frames(4)
	var result: Dictionary = court.attach_for_inspection(_game)
	obstacle.queue_free()
	await _frames(6)
	if result.get("ok",false):
		var premature: Node3D = result["house"]
		premature.queue_free()
		await _frames(6)
	return result

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(_house.to_global(a),_house.to_global(b),
		1,[_game.player.get_rid()])
	return _game.get_world_3d().direct_space_state.intersect_ray(query)

func _owned_hit(a: Vector3,b: Vector3) -> bool:
	var hit := _ray(a,b)
	return not hit.is_empty() and _house.is_ancestor_of(hit["collider"])

func _rest() -> bool:
	var seat: Node3D = _house.sitting
	var toward: Vector3 = seat.global_position+Vector3.UP*.25-_game.player.camera.global_position
	_game.player.yaw = atan2(-toward.x,-toward.z)
	_game.player.pitch = atan2(toward.y,Vector2(toward.x,toward.z).length())
	await _frames(28)
	_game.interaction.refresh_context()
	var seated: bool = _game.interaction.target==seat and _game.interaction.execute(&"sit") and _game.player.sitting
	if not seated:
		return false
	var stood: bool = _game.interaction.execute(&"stand") and not _game.player.sitting
	await _frames(10)
	_game.player.pitch = 0.0
	return stood and _game.player.is_on_floor()

static func _candidate_exists() -> bool:
	var bytes := FileAccess.get_file_as_bytes(ROSTER)
	var hasher := HashingContext.new()
	if bytes.is_empty() or hasher.start(HashingContext.HASH_SHA1)!=OK \
			or hasher.update(("blob %d"%bytes.size()).to_utf8_buffer())!=OK \
			or hasher.update(PackedByteArray([0]))!=OK or hasher.update(bytes)!=OK \
			or hasher.finish().hex_encode()!=ROSTER_BLOB:
		return false
	var roster: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not roster is Dictionary or not roster.get("households") is Array:
		return false
	for row: Dictionary in roster["households"]:
		if row["id"]==Court.CANDIDATE:
			return row["site_id"]==Court.SITE and row["home_binding"]["state"]=="awaiting_placement" \
				and not row["home_binding"].has("home_id") and row["members"].size()==3
	return false

func _run() -> void:
	root.size = Vector2i(1280,720)
	Engine.max_fps = 0
	_limit = Time.get_ticks_msec()+170000
	if not _check("exact p033 household still unplaced in source calendar roster",_candidate_exists()):
		await _finish()
		return
	_game = Main.instantiate()
	_game.inspection = true
	root.add_child(_game)
	_game.frame_sampling_active = false
	_game.player.enabled = false
	_game.player.set_physics_process(false)
	_game.player.first_person = true
	_game.player.position = Court.ROAD_START
	_game.player.reset_motion()
	_game._update_rural_observers()
	if not _check("original native Chashmasor and raised sector are loaded once",await _wait_ready()):
		await _finish()
		return
	var stock: Node3D = _game.rural_world.sites[Court.SITE]
	var stock_homes: Array = stock.homes.duplicate(true)
	var before_rural: Array = _game.rural_life.records.keys()
	before_rural.sort()
	_check("no default new house or WorldCheckpoint writer",not _game.rural_world.has_node("P033InspectionCourt")
		and not _game.world_save.enabled and stock_homes.size()==3)
	var factory := Court.new()
	var overlap := await _occupied_negative(factory,Vector3(257.20,92.74,1536.20))
	var approach := await _occupied_negative(factory,Vector3(271.20,92.74,1537.51))
	_check("passes neither a stock body inside nor its physical obstruction on approach",
		overlap.get("reason")=="stock_body_or_vehicle_overlaps_site_or_approach" \
			and approach.get("reason")=="stock_body_or_vehicle_overlaps_site_or_approach",[overlap.get("reason"),approach.get("reason")])
	var placed := factory.attach_for_inspection(_game)
	if not _check("survey and actual collider/floor checks permit the isolated parcel",placed.get("ok",false),placed.get("reason")):
		await _finish()
		return
	_house = placed["house"]
	_stats["site"] = placed["parcel"]
	_stats["geometry"] = placed["proxy_budget"]
	await _frames(9)
	var geometry: Dictionary = placed["proxy_budget"]
	_check("small batched visual/physics budget",geometry.triangles<=Court.MAX_TRIANGLES
		and geometry.mesh_instances<=Court.MAX_MESH_INSTANCES and geometry.surfaces<=Court.MAX_SURFACES
		and geometry.colliders<=Court.MAX_COLLIDERS and geometry.colliders>=27,geometry)
	_check("a second placement is refused without disturbing the same physical structure",
		factory.attach_for_inspection(_game).get("reason")=="already_staged")
	_check("native roof over room and shaded ayvon, open sky over court",
		_owned_hit(Vector3(-.45,1.40,.70),Vector3(-.45,3.66,.70))
		and _owned_hit(Vector3(2.52,1.45,.80),Vector3(2.52,3.32,.80))
		and not _owned_hit(Vector3(4.62,1.45,1.45),Vector3(4.62,3.32,1.45)))
	_check("exterior wall is solid and regular walk-in gap is unobstructed",
		_owned_hit(Vector3(1.42,1.30,-1.12),Vector3(.77,1.30,-1.12))
		and not _owned_hit(Vector3(1.43,1.10,.58),Vector3(.79,1.10,.58)))
	var bed_caps: Array[float] = []
	for mark in Court.BED_TOPS:
		var hit := _ray(mark+Vector3.UP*.32,mark-Vector3.UP*.18)
		if not hit.is_empty() and _house.is_ancestor_of(hit["collider"]):
			var pos: Vector3 = _house.to_local(hit["position"])
			if absf(pos.y-mark.y)<.018:
				bed_caps.append(pos.y)
	_check("three separately reachable physical sleeping footprints, not a sleep action",bed_caps.size()==3,bed_caps)
	_stats["bed_support_y"] = bed_caps
	_game.player.enabled = true
	_game.player.set_physics_process(true)
	await _frames(12)
	if not _check("ordinary W from original road through open court, sloped threshold and actual entrance",
			await _path([Vector3(5.36,0,1.61),Vector3(4.37,0,1.55),Vector3(3.10,0,1.16),
				Vector3(2.07,0,.62),Vector3(.52,0,.58),Vector3(-.54,0,.58)])):
		await _finish()
		return
	_check("north privacy opening and first bed approached on native interior floor",
		await _path([Vector3(-.62,0,-1.21),Vector3(-2.40,0,-1.21),Vector3(-2.48,0,-2.62)])
		and _game.player.is_on_floor())
	_check("physical sleeping wing and both separate south feet reached without another spawn",
		await _path([Vector3(-2.46,0,-1.20),Vector3(-.62,0,-1.19),Vector3(-.61,0,1.17),
			Vector3(-2.43,0,1.18),Vector3(-2.42,0,1.61),Vector3(-3.93,0,1.61)])
		and _game.player.is_on_floor())
	var rest_route := await _path([Vector3(-2.43,0,1.57),Vector3(-2.42,0,1.18),Vector3(-.63,0,1.17),
		Vector3(-.46,0,2.18),Vector3(-.02,0,2.26)])
	_check("regular contextual indoor rest is a real sit and stand",
		rest_route and await _rest())
	_check("ordinary W returns from hall via the same threshold and courtyard to the same stock road",
		await _path([Vector3(-.47,0,2.16),Vector3(-.46,0,.58),Vector3(.65,0,.59),Vector3(2.06,0,.65),
			Vector3(3.10,0,1.16),Vector3(4.39,0,1.61),Vector3(5.39,0,1.61)]) \
			and await _walk(Court.ROAD_START))
	var ratio := float(_grounded)/maxf(1.0,float(_ticks))
	_stats["walk"] = {"m":_walked,"moving_ticks":_ticks,"grounded_ticks":_grounded,"floor_ratio":ratio,"max_step_m":_max_stride}
	_check("continuous native strides; no reset/drop/teleport credited as walkway",
		_walked>40.0 and _ticks>580 and ratio>=.96 and _max_stride<.13,_stats["walk"])
	var after_rural: Array = _game.rural_life.records.keys()
	after_rural.sort()
	_check("no resident/home/owner registration, save write, or stock site replacement",
		stock.homes==stock_homes and after_rural==before_rural and not _game.rural_life.records.has(Court.CANDIDATE)
		and _game.world_save.saves==0 and not _game.world_save.enabled)
	await _finish()

func _finish() -> void:
	_hold_walk(false)
	if is_instance_valid(_game):
		_game.queue_free()
		await _frames(4)
	print("LR049_CHASHMASOR_COURT_NATIVE ",JSON.stringify({"passed":_passed,"failed":_failed,"evidence":_stats}))
	quit(0 if _failed==0 else 1)
