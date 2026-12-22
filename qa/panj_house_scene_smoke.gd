extends SceneTree
## Regression test for standalone Panj housing assets in the OROM project.
## godot --headless --path . --script res://qa/panj_house_scene_smoke.gd
## No production placements, phone benchmarks or visual ratings are tested here.
const HOUSES := ["H01", "H02", "H18", "H06", "H07", "H22"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var failed := 0
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = PackedStringArray(HOUSES)
	for id in ids:
		var path := "res://assets/panj_housing/%s/house.tscn" % id
		var scene := load(path) as PackedScene
		if scene == null:
			push_error("Missing or invalid PackedScene: " + path)
			failed += 1
			continue
		var house := scene.instantiate() as Node3D
		if house == null:
			push_error("House root must be a Node3D: " + id)
			failed += 1
			continue
		root.add_child(house)
		await physics_frame
		await physics_frame
		var meshes := 0
		var shapes := 0
		for node in house.find_children("*", "MeshInstance3D", true, false):
			if (node as MeshInstance3D).mesh != null:
				meshes += 1
		for node in house.find_children("*", "CollisionShape3D", true, false):
			var shape := node as CollisionShape3D
			if shape.shape != null and not shape.disabled and shape.get_parent() is CollisionObject3D:
				shapes += 1
		for node in house.find_children("*", "CollisionPolygon3D", true, false):
			var shape := node as CollisionPolygon3D
			if shape.polygon.size() >= 3 and not shape.disabled and shape.get_parent() is CollisionObject3D:
				shapes += 1
		print("PANJ_HOUSE ", id, " meshes=", meshes, " active_shapes=", shapes)
		if meshes == 0 or shapes == 0:
			failed += 1
		house.free()
	print("PANJ_HOUSE_SMOKE ", ids.size() - failed, "/", ids.size())
	quit(0 if failed == 0 else 1)
