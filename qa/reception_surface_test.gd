extends SceneTree
## Test-only ray probes compare imported Godot vertices against native support.
## This concave shape is never created or used by the game.
const Site = preload("res://assets/reception/reception_site.gd")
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

func run() -> void:
	site.position = Vector3(309, 92, 1530)
	site.rotation.y = -PI * .5
	root.add_child(site)
	site.update_for_observer(site.position)
	for _i in 2400:
		if site.get_node_or_null("ReceptionNear") != null: break
		await process_frame
	var near := site.get_node_or_null("ReceptionNear")
	if near == null:
		printerr("missing reception near")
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
	for z in [7.87, 7.54, 7.11, 6.68, 6.30, 5.49, 5.05, 4.71, 4.57, 4.11, 3.42, 3.01, 2.84, 2.72, 2.21, 1.38, .7]:
		for x in [-.48, .16, .48]:
			probe("surface %.2f %.2f" % [x, z], Vector3(x, .58, z), Vector3(x, -.2, z), .009 if z < 1.07 else .003)
	probe("desk", Vector3(.15, 1.7, -.75), Vector3(.15, 0, -.75), .008)
	probe("accessible desk", Vector3(1.10, 1.64, -.65), Vector3(1.10, 0, -.65), .009)
	probe("paper tray", Vector3(1.3, 1.64, -.96), Vector3(1.3, 0, -.96), .023)
	probe("sideboard", Vector3(-2.85, 1.58, -2.49), Vector3(-2.85, 0, -2.49), .008)
	probe("back wall", Vector3(0, 1.7, -5), Vector3(0, 1.7, -1), .015)
	probe("east wall", Vector3(5, 1.3, -.9), Vector3(3, 1.3, -.9), .015)
	probe("west pane", Vector3(-5, 1.86, 1.19), Vector3(-3, 1.86, 1.19), .23)
	probe("front pane", Vector3(-2.29, 1.54, 5), Vector3(-2.29, 1.54, 2), .23)
	probe("door L", Vector3(0, 1.79, 3.71), Vector3(-1.8, 1.79, 3.71), .07)
	probe("door R", Vector3(0, 1.79, 3.71), Vector3(1.8, 1.79, 3.71), .07)
	probe("roof L", Vector3(-2.36, 5.0, -.7), Vector3(-2.36, 3.0, -.7), .04)
	probe("roof R", Vector3(2.36, 5.0, -.7), Vector3(2.36, 3.0, -.7), .04)
	probe("canopy", Vector3(.68, 4.0, 4.12), Vector3(.68, 2.3, 4.12), .04)
	probe("seat back", Vector3(3.62, .945, .86), Vector3(3.98, .945, .86), .008)
	probe("cushion", Vector3(3.66, 1.7, .86), Vector3(3.66, .2, .86), .007)
	probe("chair", Vector3(-.62, 1.7, -1.874), Vector3(-.62, .2, -1.874), .007)
	probe("chair back", Vector3(-.62, 1.04, -1.874), Vector3(-.62, 1.04, -2.4), .007)
	probe("outside seat", Vector3(2.88, 1.5, 3.645), Vector3(2.88, .1, 3.645), .007)
	probe("outside back", Vector3(2.88, .79, 3.98), Vector3(2.88, .79, 3.2), .013)
	print("RECEPTION_SURFACES ", JSON.stringify({"count": checks.size(), "triangles": triangles.size()/3, "failed": failed, "checks": checks}))
	site.free()
	await process_frame
	quit(0 if failed.is_empty() else 1)
