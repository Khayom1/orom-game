extends RefCounted
## Near-site startup only. The logical walker can already be on the far side of
## a threshold when its building streams in with the sliding leaf closed.
const RETRY_FRAMES := 6
var _query := PhysicsShapeQueryParameters3D.new()
var _retry_at: Dictionary = {}
var probes := 0

func _init() -> void:
	# Retain the existing activation clearance above the floor and mask. This
	# check never substitutes for CharacterBody3D collision during walking.
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.29
	capsule.height = 1.65
	_query.shape = capsule
	_query.collision_mask = 1 | 16

func due(id: String) -> bool:
	return Engine.get_physics_frames() >= int(_retry_at.get(id, 0))

func clear_to_resume(person: CharacterBody3D, settlement: Node3D) -> bool:
	var at := person.global_position
	_query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.87)
	probes += 1
	# One extra result distinguishes a lone door from a simultaneous blockage.
	var hits := person.get_world_3d().direct_space_state.intersect_shape(_query, 2)
	if hits.is_empty():
		_retry_at.erase(person.actor_id)
		return true
	_retry_at[person.actor_id] = Engine.get_physics_frames() + RETRY_FRAMES
	if hits.size() == 1 and hits[0].collider is AnimatableBody3D:
		# Only the actual registered leaf, never a vehicle panel or wall. Pass
		# the threshold to the ordinary door policy because the real waypoint
		# can point away. Do not edit that waypoint or force the leaf open.
		for door in settlement.doors:
			if is_instance_valid(door) and door.leaf == hits[0].collider:
				if not door.is_open:
					settlement.passage(at, door.global_position)
				break
	# Even after requesting passage, wait for physical clearance on a later tick.
	return false
