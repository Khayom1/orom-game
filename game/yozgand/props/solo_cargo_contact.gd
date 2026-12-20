extends RefCounted
## Dedicated actor contact for the approved Solo package bodies. Keep their
## original loose-object bit for vehicle hulls, door sweeps and scenery rays;
## do not make these packages a drivable road or broaden legacy actor masks.
const LAYER := 1 << 5

const GROUP := &"orom_solo_reactive"
const MAX_WALK_PUSH_SPEED := .78
const MAX_WALK_PUSH_FORCE := 72.0

static func push_grounded(walker:CharacterBody3D,intent:Vector3,delta:float)->void:
	# No new queries, wall probing or body integration. A regular directional
	# foot input can shift one genuinely touched package along its own native
	# side normal; the engine still owns floor, mass and collision response.
	if not intent.is_finite() or intent.length_squared()<.09 or delta<=0. or delta>.05:return
	for i in walker.get_slide_collision_count():
		var hit:=walker.get_slide_collision(i)
		var parcel:=hit.get_collider() as RigidBody3D
		if not is_instance_valid(parcel) or parcel.freeze or (parcel.collision_layer&LAYER)==0 or not parcel.is_in_group(GROUP):continue
		var n:=hit.get_normal()
		if not n.is_finite() or absf(n.y)>.38:continue
		var side:=Vector3(-n.x,0.,-n.z).normalized()
		var approach:=intent.dot(side)
		if approach<.32:continue
		var planar:=parcel.linear_velocity.slide(Vector3.UP)
		if not planar.is_finite() or planar.length_squared()>1.0:continue
		var ceiling:=minf(MAX_WALK_PUSH_SPEED,approach*.55)
		var budget:=minf(MAX_WALK_PUSH_FORCE*delta,(ceiling-planar.dot(side))*parcel.mass)
		if budget<=.02:continue
		parcel.sleeping=false
		parcel.apply_central_impulse(side*budget)
		return
