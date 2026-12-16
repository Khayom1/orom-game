extends SceneTree
## Production chassis, registered triangle road and driver seat/input path.
## Scope: static road compression/rebound; no real vehicle or mobile claim.
const SUV = preload("res://game/vehicle.gd")
const Pickup = preload("res://game/rural_pickup.gd")
const START := Vector3(0, 10, 80)
const SOURCES := ["game/vehicle.gd", "game/rural_pickup.gd", "game/village_vehicle.gd", "qa/vehicle_rough_contact_test.gd"]
var checks: Array[Dictionary] = []
var scenarios: Dictionary = {}
var world: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _lane(rough: bool) -> void:
	# Clockwise winding when the road is seen from above.
	var profile := [Vector2(135, 0), Vector2(68, 0), Vector2(66, 0.55),
		Vector2(64, 0.55), Vector2(62, 0), Vector2(-55, 0)]
	var triangles := PackedVector3Array()
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i+1]
		var y0 := START.y + (a.y if rough else 0.0)
		var y1 := START.y + (b.y if rough else 0.0)
		var l0 := Vector3(-22, y0, a.x)
		var r0 := Vector3(22, y0, a.x)
		var l1 := Vector3(-22, y1, b.x)
		var r1 := Vector3(22, y1, b.x)
		triangles.append_array(PackedVector3Array([l1, r1, r0, l1, r0, l0]))
	var road := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(triangles)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	road.add_child(collider)
	world.add_child(road)

func _drive(kind: String, rough: bool) -> Dictionary:
	world = Node3D.new()
	root.add_child(world)
	_lane(rough)
	var car: RigidBody3D = SUV.new() if kind == "SUV" else Pickup.new()
	car.position = START + Vector3.UP * 0.68
	car.audio_enabled = false
	world.add_child(car)
	var driver := Node3D.new()
	world.add_child(driver)
	driver.position = car.get_seat_position(0)
	if kind != "SUV":
		car.set_observer(START)
		car.home_id = "rough_contact_home"
		driver.set_meta("home_id", car.home_id)
	if kind == "loaded pickup":
		var cargo: Array[Dictionary] = []
		for i in 6:
			cargo.append({"slot": i, "item_id": "fixture_%d" % i, "label": "Test crate", "mass_kg": 125.0})
		car.restore_cargo_manifest(cargo)
	await _frames(180)
	var boarded: bool = car.board(driver, 0)
	if boarded and not car.doors.is_empty():
		car.doors[0].set_open(false, 1.8)
	await _frames(75)
	var settled := car.position
	var static_compression: Array = car.compression.duplicate()
	var static_contacts: int = car.wheel_contacts.count(true)
	car.set_drive_input(0.85, 0, 0)
	var front_offset: Vector3 = SUV.ANCHORS[0] if kind == "SUV" else Pickup.PICKUP_ANCHORS[0]
	var rows: Array[Dictionary] = []
	var passed_entry := false
	var passed_exit := false
	var entered_tick := -1
	var entry_speed := 0.0
	var front_max := 0.0
	var front_min := 1.0
	var peak_up := 0.0
	var min_contacts := 4
	var min_upright := 1.0
	for i in 480:
		await physics_frame
		var front: Vector3 = car.global_transform * front_offset
		var front_z: float = front.z
		if front_z < 68.0 and not passed_entry:
			passed_entry = true
			entered_tick = i
			entry_speed = car.speed_mps
		if passed_entry:
			var row := {"tick": i, "front_anchor_z": front_z, "body_z": car.position.z, "body_y": car.position.y,
				"velocity": car.linear_velocity, "speed_mps": car.speed_mps, "contacts": car.wheel_contacts.duplicate(),
				"compression_m": car.compression.duplicate(), "up": car.global_basis.y.y}
			rows.append(row)
			min_upright = minf(min_upright, row.up)
			min_contacts = mini(min_contacts, row.contacts.count(true))
			if front_z > 66.0:
				front_max = maxf(front_max, (row.compression_m[0] + row.compression_m[1]) * 0.5)
				if i - entered_tick <= 5: peak_up = maxf(peak_up, car.linear_velocity.y)
			elif front_z < 64.0 and front_z > 62.0:
				front_min = minf(front_min, (row.compression_m[0] + row.compression_m[1]) * 0.5)
		if front_z < 57.0:
			passed_exit = true
			break
	var brake_start := car.position
	var yaw_initial := car.rotation.y
	# Hold a modest steering input during the first 0.3 s of braking.
	car.set_drive_input(0, 0.22, 1)
	await _frames(18)
	var braking_yaw := absf(angle_difference(yaw_initial, car.rotation.y))
	car.set_drive_input(0, 0, 1)
	await _frames(170)
	var result := {"boarded": boarded and car.seat_of(driver) == 0 and not car.allow_unoccupied_input,
		"authority": car.network_authority, "mass_kg": car.mass, "settled_y": settled.y,
		"settled_contacts": static_contacts, "static_compression": static_compression, "entry_speed_mps": entry_speed,
		"entry_tick": entered_tick, "complete": passed_exit, "front_climb_peak_compression_m": front_max,
		"front_descent_min_compression_m": front_min, "initial_climb_peak_up_mps": peak_up,
		"min_contacts": min_contacts, "min_upright": min_upright,
		"braking_yaw_rad": braking_yaw, "braking_displacement_m": brake_start.distance_to(car.position),
		"stopped_mps": car.linear_velocity.length(), "final_contacts": car.wheel_contacts.count(true),
		"rows": rows}
	world.queue_free()
	await _frames(8)
	return result

func _hashes() -> Dictionary:
	var result := {}
	for path: String in SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func _run() -> void:
	Engine.max_fps = 0
	var initial := _hashes()
	for kind in ["SUV", "pickup", "loaded pickup"]:
		var flat := await _drive(kind, false)
		var rough := await _drive(kind, true)
		scenarios[kind] = {"flat": flat, "rough": rough}
		var summary := rough.duplicate()
		summary.erase("rows")
		print("RESULT ", kind, " ", summary)
		_check(kind + " uses an occupied authoritative chassis with all four settled rays", rough.boarded and rough.authority and rough.settled_contacts == 4 and flat.settled_contacts == 4 and absf(rough.settled_y - flat.settled_y) < 0.0005)
		_check(kind + " crosses both slopes at matched approach speed", rough.complete and flat.complete and rough.entry_speed_mps > 5 and absf(rough.entry_speed_mps - flat.entry_speed_mps) < 0.3)
		_check(kind + " damper reacts to closing wheel clearance", rough.initial_climb_peak_up_mps > 0.30 and rough.front_climb_peak_compression_m < 0.22)
		_check(kind + " rebounds on descent and keeps grounded stability", rough.front_descent_min_compression_m < rough.static_compression[0] and rough.min_contacts >= 2 and rough.min_upright > 0.9)
		_check(kind + " can steer then brake without a pose or velocity lock", rough.braking_yaw_rad > 0.008 and rough.braking_displacement_m > 2.0 and rough.braking_displacement_m < 14.0 and rough.stopped_mps < 0.05 and rough.final_contacts == 4)
	_check("physics and test sources unchanged", initial == _hashes())
	var passed := checks.all(func(item): return item.passed)
	var output := FileAccess.open("res://build/vehicle-rough-contact.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks": checks, "scenarios": scenarios, "passed": passed,
		"engine": Engine.get_version_info().string, "tick_rate_hz": Engine.physics_ticks_per_second,
		"source_sha256": initial}, "\t"))
	print("OROM_VEHICLE_ROUGH_CONTACT_" + ("OK" if passed else "FAIL"))
	quit(0 if passed else 1)
