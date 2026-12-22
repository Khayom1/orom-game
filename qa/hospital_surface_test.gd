extends SceneTree
## Test-only ray probes compare imported Godot vertices against native support.
## This concave shape is never created or used by the game.
const Site = preload("res://assets/hospital/hospital_site.gd")
var site := Site.new()
var checks: Array[Dictionary] = []
var failed: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func probe(label: String, start: Vector3, finish: Vector3, tolerance: float) -> void:
	var space := site.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(site.to_global(start), site.to_global(finish), 1)
	var collision := space.intersect_ray(query)
	query.collision_mask = 8
	var model := space.intersect_ray(query)
	var gap := INF
	var shape_label := ""
	if not collision.is_empty():
		shape_label = collision.collider.shape_owner_get_owner(collision.collider.shape_find_owner(collision.shape)).name
		if not model.is_empty():
			gap = collision.position.distance_to(model.position)
	if gap > tolerance:
		failed.append(label)
	checks.append({"sample": label, "gap_mm": snappedf(gap * 1000, .01) if gap < INF else -1, "box": shape_label, "tol_mm": tolerance * 1000})

# Test-only: sweep the standing capsule just clear of the intended floor.
# This checks the imported faces as well as the persistent primitive proxies.
# The side passes on the ramp deliberately run 62 cm off the center line.
func clearance(label: String, a: Vector3, b: Vector3) -> void:
	var space := site.get_world_3d().direct_space_state
	var hull := CapsuleShape3D.new()
	hull.radius = .29
	hull.height = 1.74
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull
	query.collision_mask = 1 | 8
	query.transform = Transform3D(Basis.IDENTITY, site.to_global(a + Vector3.UP * .888))
	query.motion = site.global_basis * (b - a)
	var travel := space.cast_motion(query)
	var blocked := travel.size() != 2 or travel[0] < 1.0
	if blocked: failed.append("clearance " + label)
	checks.append({"corridor": label, "clear": not blocked})

func test_clearance() -> void:
	for x in [-.62, 0.0, .62]:
		clearance("slope %.2f" % x, Vector3(x, 0, 7.80), Vector3(x, .18, 5.80))
		clearance("entry %.2f" % x, Vector3(x, .18, 5.80), Vector3(x, .18, 1.63))
	clearance("lobby", Vector3(-2.51, .18, 1.63), Vector3(2.51, .18, 1.63))
	clearance("exam doorway", Vector3(-1.85, .18, 1.63), Vector3(-1.85, .18, -3.64))
	clearance("exam aisle", Vector3(-1.85, .18, -.55), Vector3(-6.12, .18, -.55))
	clearance("ward doorway", Vector3(1.85, .18, 1.63), Vector3(1.85, .18, -.82))
	clearance("ward aisle", Vector3(1.85, .18, -.82), Vector3(6.70, .18, -.82))
	clearance("waiting aisle", Vector3(1.85, .18, 2.41), Vector3(6.70, .18, 2.41))

func run() -> void:
	site.position = Vector3(255, 92, 1491.5)
	site.rotation.y = PI
	root.add_child(site)
	site.update_for_observer(site.position)
	for _i in 2400:
		if site.get_node_or_null("HospitalNear") != null: break
		await process_frame
	var near := site.get_node_or_null("HospitalNear")
	if near == null:
		printerr("missing hospital near")
		quit(1)
		return
	var triangles := PackedVector3Array()
	for node in near.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var local_transform := site.global_transform.affine_inverse() * instance.global_transform
		triangles.append_array(local_transform * instance.mesh.get_faces())
	var test_body := StaticBody3D.new()
	test_body.collision_layer = 8
	test_body.collision_mask = 0
	var actual := ConcavePolygonShape3D.new()
	actual.backface_collision = true
	actual.set_faces(triangles)
	var shape := CollisionShape3D.new()
	shape.shape = actual
	test_body.add_child(shape)
	site.add_child(test_body)
	await physics_frame
	await physics_frame
	# Probe away from individual tile joints. A mat and a thin metal threshold
	# intentionally sit a few millimetres above the uniform lobby support.
	for z in [7.74, 7.46, 7.20, 6.90, 6.76, 6.32, 6.14, 5.96, 5.74, 5.43, 5.12, 4.89, 4.765, 4.57, 4.41, 4.27, 3.95, 3.15, 2.35, 1.57]:
		for x in [-.64, .16, .64]:
			probe("entry %.2f %.2f" % [x, z], Vector3(x, .58, z), Vector3(x, -.2, z), .007 if (z >= 3.5 and z <= 4.3) or z == 4.765 else .003)
	for side in [-1.0, 1.0]:
		var x: float = 1.85 * side
		for z in [1.63, .57, .15, -.43, -.87, -1.15]:
			probe("room %.2f %.2f" % [x, z], Vector3(x, .58, z), Vector3(x, -.2, z), .003)
		for test_x in [3.2, 4.8, 6.1]:
			probe("aisle %.2f" % (test_x*side), Vector3(test_x*side, .58, -.75), Vector3(test_x*side, -.2, -.75), .003)
		probe("door %d" % side, Vector3(0, 1.132, 5.26), Vector3(1.75*side, 1.132, 5.26), .008)
		probe("rail %d" % side, Vector3(1.16*side, 1.5, 6.42), Vector3(1.16*side, .68, 6.42), .006)
		probe("column %d" % side, Vector3(2.02*side, 1.24, 6.59), Vector3(2.02*side, 1.24, 5.35), .031)
		probe("side wall %d" % side, Vector3(8.8*side, 1.65, -.16), Vector3(7.2*side, 1.65, -.16), .017)
		probe("side pane %d" % side, Vector3(8.8*side, 1.69, -2.75), Vector3(7.2*side, 1.69, -2.75), .145)
		probe("hip %d" % side, Vector3(6.97*side, 5.3, -.72), Vector3(6.97*side, 3.0, -.72), .038)
		probe("roof %d" % side, Vector3(2.11, 5.3, 3.29*side), Vector3(2.11, 3.0, 3.29*side), .038)
		probe("partition %d" % side, Vector3(7.1*side, 1.68, 1.21), Vector3(7.1*side, 1.68, -.12), .01)
		probe("lintel %d" % side, Vector3(x, 2.0, .15), Vector3(x, 2.88, .15), .006)
	probe("front lintel", Vector3(.58, 2.0, 4.55), Vector3(.58, 2.88, 4.55), .006)
	probe("rear wall", Vector3(.29, 1.71, -5.30), Vector3(.29, 1.71, -4.10), .015)
	probe("canopy", Vector3(.31, 4.5, 5.72), Vector3(.31, 2.2, 5.72), .009)
	probe("sign", Vector3(1.23, 4.15, 6.67), Vector3(1.23, 4.15, 5.56), .015)
	probe("ceiling", Vector3(1.20, 2.85, 2.25), Vector3(1.20, 4.20, 2.25), .009)
	probe("counter", Vector3(-4.65, 1.7, 2.21), Vector3(-4.65, .36, 2.21), .008)
	probe("low desk", Vector3(-3.45, 1.64, 1.96), Vector3(-3.45, .36, 1.96), .009)
	probe("storage", Vector3(-5.47, 1.57, .62), Vector3(-5.47, .36, .62), .008)
	probe("water", Vector3(7.25, 1.94, .653), Vector3(7.25, .28, .653), .009)
	probe("chair", Vector3(-5.244, 1.83, 1.27), Vector3(-5.244, .36, 1.27), .008)
	probe("backrest", Vector3(-5.244, .94, 1.39), Vector3(-5.244, .94, .66), .009)
	for i in 5:
		var x := 4.885 + (i - 2) * .71
		probe("waiting A%d" % i, Vector3(x, 1.5, .78), Vector3(x, .24, .78), .006)
		if i < 4:
			x = 5.575 + (i - 1.5) * .71
			probe("waiting B%d" % i, Vector3(x, 1.5, 3.82), Vector3(x, .24, 3.82), .006)
	probe("magazines", Vector3(3.76, 1.66, 4.06), Vector3(3.76, .21, 4.06), .006)
	probe("exam desk", Vector3(-3.30, 1.68, -2.20), Vector3(-3.30, .2, -2.20), .009)
	# Minor tabletop clutter deliberately has no extra game collision.
	probe("lamp base on desk", Vector3(-2.91, 1.68, -2.24), Vector3(-2.91, .2, -2.24), .031)
	probe("linen shelf", Vector3(-5.82, 1.764, -1.20), Vector3(-5.82, 1.764, .13), .022)
	probe("wayfinding blade", Vector3(4.77, 2.6, 5.88), Vector3(4.77, 2.6, 4.82), .009)
	for x in [-4.1, 4.1]:
		probe("rear cooling %.1f" % x, Vector3(x, 2.625, -5.45), Vector3(x, 2.625, -4.42), .023)
	probe("exam seat", Vector3(-3.41, 1.5, -3.178), Vector3(-3.41, .24, -3.178), .006)
	probe("patient seat", Vector3(-3.41, 1.5, -1.512), Vector3(-3.41, .24, -1.512), .006)
	probe("exam couch", Vector3(-5.58, 1.72, -3.51), Vector3(-5.58, .32, -3.51), .012)
	probe("locker", Vector3(-.69, 2.8, -3.85), Vector3(-.69, 1.9, -3.85), .009)
	probe("basin ledge", Vector3(-7.12, 1.8, -1.606), Vector3(-7.12, .24, -1.606), .009)
	for i in 3:
		var x := 1.45 + i * 2.40
		probe("bed %d" % i, Vector3(x, 1.78, -2.66), Vector3(x, .32, -2.66), .009)
		probe("footboard %d" % i, Vector3(x, 1.78, -1.923), Vector3(x, .2, -1.923), .009)
		probe("headboard %d" % i, Vector3(x, 1.78, -4.007), Vector3(x, .2, -4.007), .009)
		probe("bedside %d" % i, Vector3(x+.99, 1.78, -3.58), Vector3(x+.99, .36, -3.58), .009)
	test_clearance()
	print("HOSPITAL_SURFACES ", JSON.stringify({"count": checks.size(), "triangles": triangles.size()/3, "failed": failed, "checks": checks}))
	site.free()
	await process_frame
	quit(0 if failed.is_empty() else 1)
