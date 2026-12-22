extends RefCounted
## Only the local grounded Solo walker negotiates low authored static edges.
## The usual character move keeps horizontal ownership. Probes are asleep
## without a native wall contact. No new bodies, global ray polling or geometry.
const MAX_RISE := .185
const MIN_RISE := .025
const SKIN := .008
const WORLD := 1

var _top := PhysicsRayQueryParameters3D.new()
var _blocked := KinematicCollision3D.new()

func _immutable_world(collider:Object)->bool:
	return collider is StaticBody3D and not collider is AnimatableBody3D and (collider.collision_layer & WORLD)!=0

func try_lift(body:CharacterBody3D,motion:Vector3,radius:float)->Vector3:
	if not body.is_on_floor() or not body.is_on_wall() or motion.length_squared()<.000004 or Engine.get_physics_frames()%3!=0:return Vector3.ZERO
	var direction:=motion.normalized()
	# A blocked wall cancels normal horizontal velocity. A real next tick
	# may need one brief 4.5cm advance to place the curved sole over the
	# rim, still through the same full capsule sweep and normal slide call.
	var reach:=direction*maxf(motion.length(),.045)
	var obstacle:StaticBody3D
	for i in body.get_slide_collision_count():
		var collision:=body.get_slide_collision(i)
		if collision.get_normal().dot(direction)<-.42 and _immutable_world(collision.get_collider()):
			obstacle=collision.get_collider() as StaticBody3D
			break
	if not is_instance_valid(obstacle):return Vector3.ZERO
	var start:=body.global_transform
	# A point just beyond the leading capsule must be the walkable top of the
	# SAME immutable solid that the solver actually hit; never a visual-only
	# surface or a second unseen platform beyond the blockage.
	var ahead:=start.origin+direction*(radius+minf(.07,motion.length()+.02))
	_top.from=ahead+Vector3.UP*(MAX_RISE+SKIN)
	_top.to=ahead-Vector3.UP*.035
	_top.collision_mask=WORLD
	var hit:=body.get_world_3d().direct_space_state.intersect_ray(_top)
	if hit.is_empty() or hit.collider!=obstacle or hit.normal.y<.82:return Vector3.ZERO
	var rise:float=hit.position.y-start.origin.y
	if rise<MIN_RISE or rise>MAX_RISE:return Vector3.ZERO
	# Sweep the full capsule for overhead and forward clearance. For contact
	# validation use the actual next-tick displacement, not the look-ahead.
	var lift:=Vector3.UP*(rise+SKIN)
	if body.test_move(start,lift):return Vector3.ZERO
	var raised:=start
	raised.origin+=lift
	if body.test_move(raised,reach):return Vector3.ZERO
	var endpoint:=raised
	endpoint.origin+=reach
	if not body.test_move(endpoint,-lift*1.15,_blocked) or _blocked.get_collider()!=obstacle or _blocked.get_normal().y<.66:return Vector3.ZERO
	body.global_transform=raised
	return reach
