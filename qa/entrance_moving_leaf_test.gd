extends SceneTree
## Actual sliding-door script and collider, including a rotated settlement door.
const Door := preload("res://game/sliding_door.gd")
const SettlementDoor := preload("res://game/settlement_door.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var checks := 0
	var failures := 0
	for index in 2:
		var door: Node3D = Door.new() if index == 0 else SettlementDoor.new()
		root.add_child(door)
		door.position = Vector3(12.0, 2.0, 8.0)
		if index == 1:
			door.rotation.y = deg_to_rad(73.0)
		door.setup(1.64, 1.0 if index == 0 else -1.0, Color.BROWN)
		door.request_passage()
		door.set_physics_process(false)
		for direction in [true, false]:
			door._set_open(direction, 8.0 if direction else 0.0)
			door.set_physics_process(false)
			for frame in 41:
				door._physics_process(1.0 / 60.0)
				var relative: Vector3 = door.leaf.to_local(door.interaction_point())
				var valid := relative.distance_to(Vector3(-door.side * door.width * 0.35, 1.13, 0.0)) < 0.0001
				checks += 1
				failures += int(not valid)
		door.queue_free()
	await process_frame
	print("ENTRANCE_LEAF_TARGET ", checks - failures, "/", checks)
	quit(0 if failures == 0 else 1)
