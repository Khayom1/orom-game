extends RefCounted
## Only the registered Solo player fleet; no traffic, taxi, proxy or guest car.
const Save:=preload("res://game/yozgand/district_solo_checkpoint.gd")
const Resume:=preload("res://game/yozgand/district_resume.gd")
const WORLD_MASK:=1|2|4|8|16
const LAND_MASK:=1

static func capture(fleet:Node3D,pending:Array)->Array:
	var out:Array=[]
	var live_ids:Dictionary={}
	if not is_instance_valid(fleet):return pending.duplicate(true)
	for car:RigidBody3D in fleet.cars:
		if not is_instance_valid(car) or out.size()>=Save.MAX_CARS or live_ids.has(car.instance_id):continue
		var t:=car.global_transform
		if not Resume.transform_ok(fleet.land,t):continue
		var basis:=t.basis.orthonormalized()
		var anchor:Vector3=t*car.get_visual_datum_local_m()-basis.y*.016
		var raw:PackedByteArray=fleet.condition.checkpoint_one(car.instance_id)
		var driving:bool=fleet.is_driver() and fleet.current==car
		live_ids[car.instance_id]=true
		out.append({"id":car.instance_id,"at":Save.values(anchor),"origin":Save.values(t.origin),
			"basis":[Save.values(basis.x),Save.values(basis.y),Save.values(basis.z)],"yaw":wrapf(car.global_rotation.y,-PI,PI),
			"linear":Save.values(car.linear_velocity),"angular":Save.values(car.angular_velocity),
			"beam":int(car.get_meta(&"beam_mode",0)),"condition":raw.hex_encode(),
			"interior":fleet.aboard and fleet.current==car and fleet._interior,"engine":driving and car.ignition_requested,
			"gear":int(car.driver_range) if driving else 0})
	for row:Dictionary in pending:
		if out.size()>=Save.MAX_CARS:break
		if not live_ids.has(row.id):out.append(row.duplicate(true));live_ids[row.id]=true
	return out

static func restore(fleet:Node3D,row:Dictionary,seat:int)->RigidBody3D:
	if not is_instance_valid(fleet) or not is_instance_valid(fleet.actor) or not fleet.lan_role.is_empty():return null
	var identity:String=row.id
	var car:RigidBody3D
	for existing:RigidBody3D in fleet.cars:
		if is_instance_valid(existing) and existing.instance_id==identity:
			car=existing
			break
	if seat<0 and is_instance_valid(car) and (car==fleet.current or not car.freeze):return null
	var anchor:=Save.vector(row.at)
	# Do not publish raw transforms outside the known geography or restore a
	# far parked car by streaming the whole world around it.
	if not Resume.position_ok(fleet.land,anchor):return null
	var basis:=Basis(Save.vector(row.basis[0]),Save.vector(row.basis[1]),Save.vector(row.basis[2]))
	var t:=Transform3D(basis,Save.vector(row.origin))
	if not Resume.transform_ok(fleet.land,t):return null
	var created:=not is_instance_valid(car)
	if created and fleet.has_method("restore_ordered_vehicle"):
		car=fleet.call("restore_ordered_vehicle",identity,anchor,float(row.yaw)) as RigidBody3D
	if not is_instance_valid(car):return null
	if not car.freeze or not _clear(fleet,car,t):
		if created and fleet.has_method("discard_unpublished_order"):fleet.discard_unpublished_order(car)
		return null
	car.global_transform=t
	car.reset_physics_interpolation()
	car.resume_after_recovery(t.origin)
	fleet._set_beam_mode(car,int(row.beam))
	var condition:String=row.condition
	if not condition.is_empty() and not car.restore_condition_checkpoint(condition.hex_decode()):
		if created and fleet.has_method("discard_unpublished_order"):fleet.discard_unpublished_order(car)
		return null
	if seat>=0:
		fleet._board(car,seat)
		if not fleet.aboard or fleet.current!=car:
			if created and fleet.has_method("discard_unpublished_order"):fleet.discard_unpublished_order(car)
			return null
		# No vehicle movement or input while the covered viewport is still
		# compiling shaders. Continue executes the saved gear on release.
		car.freeze=true
		car.set_process(false)
		if row.interior:fleet.input_action(&"camera")
	return car

static func activate(fleet:Node3D,row:Dictionary)->void:
	if row.is_empty() or not is_instance_valid(fleet) or not fleet.is_driver() or not is_instance_valid(fleet.current):return
	var car:RigidBody3D=fleet.current
	car.ignition_requested=bool(row.engine)
	car.driver_range=int(row.gear)
	car.request_control(0.,0.,0.,car.driver_range==0,0.)
	car.freeze=false
	car.sleeping=false
	car.set_process(true)
	car.linear_velocity=Save.vector(row.linear)
	car.angular_velocity=Save.vector(row.angular)
	fleet.controls.show_drive_range(car.driver_range)

static func supported(fleet:Node3D)->bool:
	if not is_instance_valid(fleet) or not fleet.aboard or not is_instance_valid(fleet.current):return false
	return _grounded(fleet,fleet.current,fleet.current.global_position)

static func _grounded(fleet:Node3D,car:RigidBody3D,at:Vector3)->bool:
	var support:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.65,at-Vector3.UP*2.9,LAND_MASK,[fleet.actor.get_rid(),car.get_rid()])
	var hit:Dictionary=fleet.land.get_world_3d().direct_space_state.intersect_ray(support)
	return not hit.is_empty() and hit.normal.y>.58

static func clear_supported(fleet:Node3D,car:RigidBody3D,t:Transform3D)->bool:
	return Resume.transform_ok(fleet.land,t) and _clear(fleet,car,t)

static func _clear(fleet:Node3D,car:RigidBody3D,t:Transform3D)->bool:
	var hull:Vector3=car.get_meta("hull_dims")
	var box:=BoxShape3D.new()
	box.size=Vector3(hull.x*.91,maxf(.4,hull.y-.32),hull.z*.93)
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=box;q.collision_mask=WORLD_MASK
	q.exclude=[fleet.actor.get_rid(),car.get_rid()]
	q.transform=Transform3D(t.basis,t*car.get_visual_datum_local_m()+t.basis.y*(hull.y*.5+.12))
	var space:PhysicsDirectSpaceState3D=fleet.land.get_world_3d().direct_space_state
	return space.intersect_shape(q,1).is_empty() and _grounded(fleet,car,t.origin)
