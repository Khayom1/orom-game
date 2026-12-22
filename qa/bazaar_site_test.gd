extends SceneTree
## Run after import:
## godot --headless --path . --fixed-fps 60 --script res://qa/bazaar_site_test.gd
## A temporary test-only triangle body makes both the imported art and the
## permanent primitives participate in each sweep. No runtime mesh collider.
const Site = preload("res://assets/bazaar/bazaar_site.gd")
var site := Site.new()
var checks := 0
var failed: Array[String] = []
var sweeps := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed.append(label)

func position_at(x: float, z: float, y := 0.0) -> Vector3:
	return site.to_global(Vector3(x, y, z))

func require_near() -> bool:
	for _tick in 2400:
		if site.has_node("BazaarNear"):
			return true
		await process_frame
	return false

func expect_clear(a: Vector3, b: Vector3, label: String) -> void:
	var space := site.get_world_3d().direct_space_state
	var player := CapsuleShape3D.new()
	player.radius = .29
	player.height = 1.74
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player
	query.collision_mask = 1 | 8
	# Standing height plus 3 cm to clear the 2.1 cm decorative paving.
	query.transform = Transform3D(Basis.IDENTITY, a + Vector3.UP * .90)
	var initial := space.intersect_shape(query, 1)
	query.motion = b - a
	var travel := space.cast_motion(query)
	check(initial.is_empty() and travel.size() == 2 and travel[0] == 1.0, label)
	sweeps += 1

func compare_counter(x: float, z: float, dest: float) -> void:
	var space := site.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(position_at(x, z, .5), position_at(x, dest, .5), 1)
	var solid := space.intersect_ray(query)
	query.collision_mask = 8
	var art := space.intersect_ray(query)
	var ok := not solid.is_empty() and not art.is_empty()
	if ok:
		ok = solid.position.distance_to(art.position) < .060
	check(ok, "counter x=%.2f z=%.2f" % [x, z])

func run() -> void:
	# Standalone matching the town's world-scale coordinates; terrain, NPCs,
	# callers and nearby plots remain the responsibility of the game replay.
	site.position = Vector3(280, 92, 1519.25)
	root.add_child(site)
	var far := site.get_node("BazaarFar") as Node3D
	var body := site.get_node("BazaarCollision") as StaticBody3D
	check(far.visible and not site.has_node("BazaarNear"), "starts distant")
	check(body.collision_layer == 1 and body.collision_mask == 0, "static collision layer")
	check(body.get_child_count() == 52, "physical proxy count")
	site.update_for_observer(position_at(0, 38.25))
	check(far.visible and not site.has_node("BazaarNear"), "outer approach")
	site.update_for_observer(position_at(0, 37.98))
	if not await require_near():
		printerr("Missing close bazaar")
		quit(1)
		return
	check(not far.visible, "near hides distant")
	site.update_for_observer(position_at(0, 48.99))
	check(not far.visible, "stream hysteresis")
	var distant := Camera3D.new()
	distant.position = position_at(0, 56.0, 2.0)
	root.add_child(distant)
	distant.current = true
	var phone := Camera3D.new()
	phone.position = position_at(0, 12.0, 1.75)
	root.add_child(phone)
	site.set_camera_sources([phone])
	site.update_for_observer(position_at(0, 49.05))
	check(not far.visible, "local photo camera")
	phone.free()
	site.update_for_observer(position_at(0, 49.05))
	await process_frame
	check(far.visible and not site.has_node("BazaarNear"), "distant restored")
	check(body == site.get_node("BazaarCollision"), "stable collision instance")
	distant.position = position_at(0, 12.0, 2.0)
	site.update_for_observer(position_at(0, 56.0))
	if not await require_near():
		printerr("Primary camera did not restore close bazaar")
		quit(1)
		return
	check(not far.visible, "primary camera override")
	site.update_for_observer(site.position)
	var faces := PackedVector3Array()
	for child in site.get_node("BazaarNear").find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		faces.append_array((site.global_transform.affine_inverse() * mesh.global_transform) * mesh.mesh.get_faces())
	var visual := StaticBody3D.new()
	visual.collision_layer = 8
	visual.collision_mask = 0
	var triangles := ConcavePolygonShape3D.new()
	triangles.backface_collision = true
	triangles.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = triangles
	visual.add_child(shape)
	site.add_child(visual)
	await physics_frame
	await physics_frame
	for x in [-10.25, -1.78, -.9, 0., .9, 1.78, 10.25]:
		expect_clear(position_at(x, 8.6), position_at(x, -8.6), "N to S %.2f" % x)
		expect_clear(position_at(x, -8.6), position_at(x, 8.6), "S to N %.2f" % x)
	for z in [-7.05, -1.48, -.9, 0., .9, 1.48, 7.05]:
		expect_clear(position_at(11.5, z), position_at(-11.5, z), "E to W %.2f" % z)
		expect_clear(position_at(-11.5, z), position_at(11.5, z), "W to E %.2f" % z)
	for side in [-1.0, 1.0]:
		for dir in [-1.0, 1.0]:
			for x_base in [3.31, 4.94, 6.92, 8.87]:
				var x: float = side * x_base
				compare_counter(x, 7.0 * dir, 5.0 * dir)
				compare_counter(x, 0.0, 3.0 * dir)
				check(site.under_roof(position_at(x, 3.2 * dir, 1.7)), "stall cover %.2f %.2f" % [x, dir])
			for z in [3.30, 4.70]:
				expect_clear(position_at(0, z * dir), position_at(10.4 * side, z * dir),
					"service row %.2f %.2f" % [z * dir, side])
	check(site.under_roof(position_at(0, 4, 1.7)), "gateway covered")
	check(not site.under_roof(position_at(0, 0, 1.7)), "open middle")
	check(not site.under_roof(position_at(0, 8, 1.7)), "approach uncovered")
	check(site.floor_height_at(position_at(0, 0)) == 92., "flat ground")
	check(site.floor_height_at(position_at(12, 0)) == -INF, "no ground override outside market")
	print("BAZAAR_SITE ", JSON.stringify({"checks":checks, "sweeps":sweeps,
		"test_triangles":faces.size()/3, "physical_shapes":body.get_child_count(), "failures":failed}))
	distant.free()
	site.free()
	await process_frame
	quit(0 if failed.is_empty() else 1)
