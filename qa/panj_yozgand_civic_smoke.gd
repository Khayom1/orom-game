extends SceneTree
## Checks all three local Yozgand amenity scenes. Does not mount them in the live game.
const PATHS := [
	"res://assets/panj_yozgand/shop/shop.tscn",
	"res://assets/panj_yozgand/small_school/school.tscn",
	"res://assets/panj_yozgand/mosque/mosque.tscn",
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var passed := 0
	for path in PATHS:
		var packed := load(path) as PackedScene
		if packed == null:
			push_error("Missing or invalid scene: " + path)
			continue
		var building := packed.instantiate() as Node3D
		if building == null:
			push_error("Expected Node3D at: " + path)
			continue
		root.add_child(building)
		await physics_frame
		await physics_frame
		var meshes := 0
		var colliders := 0
		for node in building.find_children("*", "MeshInstance3D", true, false):
			if (node as MeshInstance3D).mesh != null:
				meshes += 1
		for node in building.find_children("*", "CollisionShape3D", true, false):
			var collider := node as CollisionShape3D
			if collider.shape != null and not collider.disabled and collider.get_parent() is CollisionObject3D:
				colliders += 1
		print(path, " meshes=", meshes, " shapes=", colliders)
		if meshes > 0 and colliders > 0:
			passed += 1
		building.free()
	print("YOZGAND_CIVIC_SMOKE ", passed, "/", PATHS.size())
	quit(0 if passed == PATHS.size() else 1)
