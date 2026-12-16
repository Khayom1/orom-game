extends "res://qa/vehicle_rough_contact_test.gd"
## Independent rounded speed hump. Driver, tyres, physics and vehicle mass use
## the unchanged original fixture. No pose injection after initial spawn.
func _lane(rough: bool) -> void:
	var triangles := PackedVector3Array()
	# A 0.18 m × 6 m cosine profile at 0.375 m intervals, not the abrupt
	# 0.55 m trapezoid. The local grade and surface normal change continuously.
	var profile: Array[Vector2] = [Vector2(135,0), Vector2(68,0)]
	for i in range(1,17):
		var ratio := float(i) / 16.0
		profile.append(Vector2(68.0 - 6.0 * ratio, 0.09 * (1.0 - cos(TAU * ratio))))
	profile.append(Vector2(-55,0))
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i+1]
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


func _run() -> void:
	Engine.max_fps = 0
	var flat := await _drive("SUV", false)
	var hump := await _drive("SUV", true)
	var max_compression := 0.0
	var peak_abs_vertical := 0.0
	for row in hump.rows:
		if row.front_anchor_z < 68.0 and row.front_anchor_z > 57.0:
			var speed: Vector3 = row.velocity
			max_compression = maxf(max_compression, row.compression_m.max())
			peak_abs_vertical = maxf(peak_abs_vertical, absf(speed.y))
	_check("occupied real SUV crosses independent rounded hump", hump.boarded and hump.authority and hump.complete and flat.complete)
	_check("normal approach is matched, all four rays settle", hump.settled_contacts == 4 and flat.settled_contacts == 4 and absf(hump.entry_speed_mps - flat.entry_speed_mps) < 0.1)
	_check("rounded hump retains four contacts without hard jounce or tilt", hump.min_contacts == 4 and hump.min_upright > 0.96 and max_compression < 0.29, [hump.min_contacts, hump.min_upright, max_compression])
	_check("real turn and brake complete after gentle hump", hump.braking_yaw_rad > 0.008 and hump.stopped_mps < 0.05 and hump.final_contacts == 4 and hump.braking_displacement_m > 2.0)
	var passed := checks.all(func(item): return item.passed)
	var output := FileAccess.open("res://build/vehicle-suv-smooth-road.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"passed": passed, "checks": checks, "peak_compression_m": max_compression, "peak_abs_vertical_mps": peak_abs_vertical, "flat": flat, "hump": hump, "tick_rate_hz": Engine.physics_ticks_per_second, "source_sha256": _hashes()}, "\t"))
	print("OROM_SUV_SMOOTH_ROAD_" + ("OK" if passed else "FAIL"))
	quit(0 if passed else 1)
