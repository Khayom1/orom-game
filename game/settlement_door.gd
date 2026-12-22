extends "res://game/sliding_door.gd"
## The same working sliding leaf, with correctly rotated reach and safety volume.

func interaction_point() -> Vector3:
	return to_global(Vector3(side * width * (fraction - 0.35), 1.13, 0))

func _passage_busy() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(width+0.24,2.16,0.65)
	query.shape = volume
	query.transform = global_transform * Transform3D(Basis.IDENTITY,Vector3.UP*1.1)
	query.collision_mask = 2|4|8
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
