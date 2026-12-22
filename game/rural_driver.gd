extends Node
## Host-only, bounded road driver. It walks a real resident to a real vehicle,
## drives only through the tyre-force API, and restores the resident after a
## supported exit. The scheduler owns destinations and the session seat grant.
const Layout=preload("res://game/rural_layout.gd")
const Vehicle=preload("res://game/vehicle.gd")
signal state_changed(value: String)
signal trip_finished(actor_id: String, completed: bool, reason: String)
var reserved_driver := ""
var state := "idle"
var last_reason := ""
var driver: CharacterBody3D
var vehicle: RigidBody3D
var maximum_speed := 6.0:
	set(value): maximum_speed=clampf(value,1.5,7.0)
var blocked := false
var block_reason := ""
var walked_metres := 0.0
var driven_metres := 0.0
var maximum_path_error := 0.0
var obstacle_stops := 0
var _height: Callable
var _walking_route: Callable
var _ground_ready: Callable
var _pin_ground: Callable
var _walk: Array[Vector3]=[]
var _path: Array[Vector3]=[]
var _segment := 0
var _age := 0.0
var _stall := 0.0
var _transition := 0.0
var _from := Vector3.ZERO
var _exit := Vector3.ZERO
var _last_driver := Vector3.ZERO
var _last_vehicle := Vector3.ZERO
var _saved := {}
var _properties := {}
var _cancelling := false
var _focused := true
var _resumed := true
var _scan_timer := 0.0
var _obstacle_distance := INF
var _obstacle_shape: BoxShape3D
var _walk_shape: CapsuleShape3D
var _approach := Vector3.ZERO
var _terrain_ok := true
var _obstacle_hold := false

func configure(height_function: Callable, walking_route:=Callable(), ground_ready:=Callable(), pin_ground:=Callable()) -> void:
	_height=height_function
	_walking_route=walking_route
	_ground_ready=ground_ready
	_pin_ground=pin_ground

func _ready() -> void:
	_obstacle_shape=BoxShape3D.new()
	_obstacle_shape.size=Vector3(2.06,.92,.66)
	_walk_shape=CapsuleShape3D.new()
	_walk_shape.radius=.33
	_walk_shape.height=1.66

func is_active() -> bool:
	return state!="idle"

func begin_trip(actor: CharacterBody3D, car: RigidBody3D, waypoints: Array[Vector3]) -> bool:
	if is_active() or not is_instance_valid(actor) or not is_instance_valid(car) or not _focused or not _resumed:return false
	if not car.has_method("set_drive_input") or not car.network_authority or car.movement_speed()>.15 or not car.is_seat_available(0):return false
	if not str(car.get_meta("npc_driver_reserved","")).is_empty() or bool(actor.get_meta("npc_driving",false)):return false
	if actor.global_position.distance_to(car.global_position)>24.0 or waypoints.size()<2 or waypoints.size()>256:return false
	if car.has_method("can_guest_board") and not car.can_guest_board(actor):return false
	var length:=0.0
	for i in waypoints.size():
		if not Layout.contains_position(waypoints[i],1.0):return false
		if i>0:
			var step:=waypoints[i].distance_to(waypoints[i-1])
			if step<.1 or step>350.0:return false
			length+=step
	if length>5000 or car.global_position.distance_to(waypoints[0])>8.0:return false
	var initial:=waypoints[1]-waypoints[0];initial.y=0
	if initial.normalized().dot(-car.global_basis.z)<.35:return false
	# Stand outside the complete door arc; its swept shape deliberately still
	# detects people even if the rigid bodies have a boarding exception.
	var approach: Vector3=car.global_transform*Vector3(-2.50,0,-.03)
	approach.y=_ground(approach)+.045
	if not _has_ground(approach,1.2):return false
	var walk: Array[Vector3]=[]
	if _walking_route.is_valid():
		var route: Variant=_walking_route.call(actor,approach)
		if not route is Array or route.is_empty() or route.size()>256:return false
		for point in route:
			if not point is Vector3 or not Layout.contains_position(point,1.0):return false
			walk.append(point)
		if walk.back().distance_to(approach)>.7:return false
	else:
		if not _clear_approach(actor,approach):return false
		walk.append(approach)
	_bind_driver(actor,car)
	_walk=walk;_path=waypoints.duplicate();_segment=0;_approach=approach
	_set_state("approach")
	return true

func _bind_driver(actor: CharacterBody3D, car: RigidBody3D) -> void:
	driver=actor;vehicle=car
	_properties.clear()
	for property in actor.get_property_list():_properties[property.name]=true
	reserved_driver=str(_actor_value("actor_id",actor.name))
	_saved={"physics":bool(actor.get_meta("npc_restore_physics",actor.is_physics_processing())),"layer":int(actor.get_meta("npc_restore_layer",actor.collision_layer)),"mask":int(actor.get_meta("npc_restore_mask",actor.collision_mask)),"facing":float(_actor_value("facing",0.0))}
	var avatar: Node3D=_actor_value("avatar",null)
	if avatar!=null:_saved["visual_position"]=actor.get_meta("npc_restore_visual",avatar.position)
	var ecosystem: Node=_actor_value("ecosystem",null)
	if ecosystem!=null and ecosystem.has_method("release_reservation"):ecosystem.release_reservation(actor)
	_actor_set("has_seat",false)
	_actor_set("seated",false)
	_actor_set("swimming",false)
	_actor_set("state","car_approach")
	if _properties.has("route"):driver.route.clear()
	actor.set_meta("npc_driving",true)
	actor.set_meta("npc_driver_reserved",true)
	actor.set_meta("npc_trip_active",true)
	actor.set_meta("npc_vehicle_id",str(car.get_meta("vehicle_id",car.name)))
	actor.set_meta("npc_vehicle_seat",-1)
	actor.set_meta("npc_restore_physics",_saved.physics)
	actor.set_meta("npc_restore_layer",_saved.layer)
	actor.set_meta("npc_restore_mask",_saved.mask)
	if _saved.has("visual_position"):actor.set_meta("npc_restore_visual",_saved.visual_position)
	actor.remove_meta("npc_recovery_required")
	car.set_meta("npc_driver_reserved",reserved_driver)
	actor.set_physics_process(false)
	_age=0;_stall=0;_transition=0;_cancelling=false;_scan_timer=0
	blocked=false;block_reason="";last_reason="";_obstacle_distance=INF;_terrain_ok=true;_obstacle_hold=false
	walked_metres=0;driven_metres=0;maximum_path_error=0;obstacle_stops=0
	_last_driver=actor.global_position;_last_vehicle=car.global_position
	car.reset_controls()

func capture_state() -> Dictionary:
	if not is_active() or not is_instance_valid(driver) or not is_instance_valid(vehicle):return {}
	return {"version":1,"actor_id":reserved_driver,"vehicle_id":str(vehicle.get_meta("vehicle_id",vehicle.name)),"phase":state,"seated":vehicle.seat_of(driver)==0,"position":[driver.global_position.x,driver.global_position.y,driver.global_position.z]}

## A restored host checkpoint keeps the actual car/owner location. It may
## recover a saved seated owner, brake, then leave through the supported exit.
## This is not a client RPC or permission to move an arbitrary remote person.
func recover_seated(actor: CharacterBody3D, car: RigidBody3D) -> bool:
	if is_active() or not is_instance_valid(actor) or not is_instance_valid(car):return false
	if not car.has_method("assign_network_occupant") or not car.network_authority or car.movement_speed()>.15:return false
	if not Layout.contains_position(car.global_position) or actor.global_position.distance_to(car.get_seat_position(0))>3.5:return false
	var owner: String=str(car.get_meta("owner_id",""))
	var id: String=str(actor.get("actor_id"))
	if id.is_empty() or id!=owner or not car.is_seat_available(0,actor):return false
	if not _has_ground(car.global_position,3.0):return false
	_bind_driver(actor,car)
	car.assign_network_occupant(actor,0)
	actor.set_meta("npc_vehicle_seat",0)
	actor.collision_layer=0;actor.collision_mask=0
	_actor_set("seated",true);_actor_set("state","car_drive")
	_cancelling=true;last_reason="restored_interrupted_trip"
	_set_state("parking")
	return true

func _clear_approach(actor: CharacterBody3D, to: Vector3) -> bool:
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=_walk_shape
	query.transform=Transform3D(Basis.IDENTITY,actor.global_position+Vector3.UP*.88)
	query.motion=to-actor.global_position
	query.collision_mask=1|2|4|8|16
	query.exclude=[actor.get_rid()]
	var hit:=actor.get_world_3d().direct_space_state.cast_motion(query)
	return hit[0]>.98

func _actor_value(key: String, fallback: Variant) -> Variant:
	return driver.get(key) if _properties.has(key) else fallback

func _actor_set(key: String, value: Variant) -> void:
	if _properties.has(key):driver.set(key,value)

func _ground(at: Vector3) -> float:
	return float(_height.call(at.x,at.z)) if _height.is_valid() else Layout.height(at.x,at.z)

func _has_ground(at: Vector3, radius: float) -> bool:
	if _pin_ground.is_valid():_pin_ground.call(at,radius,3.0)
	return bool(_ground_ready.call(at,radius)) if _ground_ready.is_valid() else true

func cancel(reason: String="cancelled") -> void:
	if not is_active():return
	_cancelling=true;last_reason=reason
	if is_instance_valid(vehicle):vehicle.reset_controls()
	if state=="approach":_finish(false,reason)
	elif state=="drive":_set_state("parking")

func _set_state(value: String) -> void:
	state=value
	_age=0
	state_changed.emit(value)

func _physics_process(delta: float) -> void:
	if not is_active():return
	if not is_instance_valid(driver) or not is_instance_valid(vehicle):
		_finish(false,"actor_removed")
		return
	if not vehicle.network_authority:
		vehicle.reset_controls()
		if vehicle.seat_of(driver)==0:
			# A role change must not put an enabled capsule inside a moving
			# replicated car. Retain its explicit seat and follow the host pose.
			_cancelling=true;last_reason="authority_lost"
			if state!="replica":_set_state("replica")
			_attach_driver(delta)
		else:_finish(false,"authority_lost")
		return
	if state=="replica":_set_state("parking")
	_age+=delta
	if not _focused or not _resumed:
		vehicle.reset_controls()
		driver.velocity=Vector3.ZERO
		if state!="approach":_seated_pose(delta,1.0)
		return
	match state:
		"approach":_approach_step(delta)
		"opening":
			vehicle.reset_controls()
			_animate(delta,false)
			if vehicle.doors[0].fraction>.94:
				driver.collision_layer=0;driver.collision_mask=0
				_from=driver.global_position;_transition=0
				_actor_set("seated",true);_actor_set("state","car_board")
				_set_state("boarding")
			elif _age>6:_finish(false,"door_obstructed")
		"boarding":
			vehicle.reset_controls()
			_transition=minf(1.0,_transition+delta/1.15)
			var blend:=smoothstep(0,1,_transition)
			driver.global_position=_from.lerp(vehicle.seat_transform(0).origin,blend)+Vector3.UP*sin(blend*PI)*.10
			_seated_pose(delta,blend)
			if _transition>=1:
				vehicle.doors[0].set_open(false)
				_set_state("closing")
		"closing":
			vehicle.reset_controls();_attach_driver(delta)
			if vehicle.doors.all(func(door):return door.fraction<.02):
				_actor_set("state","car_drive")
				_set_state("parking" if _cancelling else "drive")
			elif _age>7:cancel("open_panel");_set_state("parking")
		"drive":_drive_step(delta);_attach_driver(delta)
		"parking":
			vehicle.reset_controls();_attach_driver(delta)
			if vehicle.movement_speed()<.10:
				_exit=vehicle.safe_exit_position(driver,0)
				if _exit.is_finite():
					vehicle.doors[0].set_open(true)
					_set_state("exit_opening")
				else:block_reason="exit_obstructed";blocked=true
		"exit_opening":
			vehicle.reset_controls();_attach_driver(delta)
			if vehicle.doors[0].fraction>.94:
				var safe: Vector3=vehicle.safe_exit_position(driver,0)
				if safe.is_finite():
					_exit=safe;_from=driver.global_position;_transition=0
					_actor_set("seated",false);_actor_set("state","car_exit")
					_set_state("exiting")
				else:_set_state("parking")
		"exiting":
			vehicle.reset_controls()
			_transition=minf(1.0,_transition+delta/1.1)
			var blend:=smoothstep(0,1,_transition)
			driver.global_position=_from.lerp(_exit,blend)+Vector3.UP*sin(blend*PI)*.10
			_seated_pose(delta,1.0-blend,false)
			if _transition>=1:
				# Actor already stands at the supported clear marker before collision
				# exclusions are removed, so it cannot kick the car out from inside.
				vehicle.leave(driver)
				vehicle.doors[0].set_open(false)
				_finish(not _cancelling,last_reason if _cancelling else "arrived")

func _approach_step(delta: float) -> void:
	if vehicle.movement_speed()>.20 or driver.global_position.distance_to(vehicle.global_position)>28:
		_finish(false,"vehicle_moved");return
	vehicle.reset_controls()
	while not _walk.is_empty():
		var distance:=_walk[0]-driver.global_position;distance.y=0
		if distance.length()<.15:_walk.pop_front()
		else:break
	if _walk.is_empty():
		driver.velocity=Vector3.ZERO
		# The same validated board contract as the player reserves the seat. The
		# resident stands beyond the leaf arc until it has physically opened.
		if not vehicle.board(driver,0):_finish(false,"seat_unavailable");return
		driver.set_meta("npc_vehicle_seat",0)
		_set_state("opening")
		return
	var next:=_walk[0]
	var ecosystem: Node=_actor_value("ecosystem",null)
	if ecosystem!=null:
		var lodges: Variant=ecosystem.get("lodges")
		if lodges!=null and lodges.has_method("passage"):lodges.passage(driver.global_position,next)
	var difference:=next-driver.global_position;difference.y=0
	var velocity:=difference.normalized()*minf(1.40,difference.length()*3.5)
	driver.velocity.x=move_toward(driver.velocity.x,velocity.x,delta*5.0)
	driver.velocity.z=move_toward(driver.velocity.z,velocity.z,delta*5.0)
	driver.velocity.y=-.5 if driver.is_on_floor() else driver.velocity.y-18*delta
	_actor_set("facing",atan2(-difference.x,-difference.z))
	driver.move_and_slide()
	var moved:=driver.global_position.distance_to(_last_driver)
	walked_metres+=moved
	_stall=_stall+delta if moved<.001 else 0.0
	_last_driver=driver.global_position
	_animate(delta,false)
	if _stall>4 or _age>45:_finish(false,"approach_obstructed")

func _drive_step(delta: float) -> void:
	var position: Vector3=vehicle.global_position
	driven_metres+=minf(position.distance_to(_last_vehicle),1.0)
	_last_vehicle=position
	var progress:=_route_progress(position)
	maximum_path_error=maxf(maximum_path_error,float(progress.error))
	var remaining:=float(progress.remaining)
	if float(progress.error)>7.0:
		cancel("off_route");return
	var target:=_point_ahead(float(progress.along),clampf(3.2+vehicle.movement_speed()*.65,3.2,7.0))
	var local: Vector3=vehicle.global_basis.inverse()*(target-position)
	var curvature:=2.0*local.x/maxf(local.x*local.x+local.z*local.z,1.0)
	var wheelbase:=3.35 if vehicle.has_method("cargo_manifest") else 2.97
	var max_angle:=lerpf(.52,.26,clampf(vehicle.movement_speed()/16.0,0,1))
	var steer:=clampf(atan(wheelbase*curvature)/max_angle,-1,1)
	var desired:=minf(maximum_speed,sqrt(1.25/maxf(absf(curvature),.025)))
	desired=minf(desired,sqrt(maxf(0,remaining-.65)*2.0*1.25))
	var stopping: float=vehicle.movement_speed()*vehicle.movement_speed()/3.4+2.3
	_scan_timer-=delta
	if _scan_timer<=0:
		_scan_timer=.10
		_obstacle_distance=_scan_obstacles()
		var ahead:=_point_ahead(float(progress.along),maxf(8.0,stopping+5.0))
		_terrain_ok=_has_ground(position,3.0) and _has_ground(ahead,4.5)
		if _obstacle_distance<2.6:_obstacle_hold=true
		elif not is_finite(_obstacle_distance):_obstacle_hold=false
	var was_blocked:=blocked
	# A continuous stopping envelope avoids alternating full brake/gas as the
	# same pedestrian makes the speed-dependent threshold shrink and grow.
	if is_finite(_obstacle_distance):desired=minf(desired,sqrt(maxf(0,_obstacle_distance-2.4)*2.0*1.1))
	blocked=_obstacle_hold
	block_reason="pedestrian_or_obstacle" if blocked else ""
	if not _terrain_ok or vehicle.streaming_blocked:
		blocked=true;block_reason="terrain_loading"
	if blocked and not was_blocked:obstacle_stops+=1
	if blocked:desired=0.0
	var speed: float=vehicle.speed_mps
	var error:=desired-maxf(0,speed)
	var gas:=clampf(.14+error*.35,0,.82)
	var brake:=clampf(-error*.65,0,1)
	if desired<.08:gas=0;brake=1
	vehicle.set_drive_input(gas,steer,brake)
	if remaining<1.0 and vehicle.movement_speed()<.22:
		_set_state("parking")
	# A blocked route waits. It never teleports, deletes people, or changes road
	# ownership to force progress; caller may cancel after its own schedule delay.

func _route_progress(position: Vector3) -> Dictionary:
	var point:=Vector2(position.x,position.z)
	while _segment<_path.size()-2:
		var a:=Vector2(_path[_segment].x,_path[_segment].z)
		var b:=Vector2(_path[_segment+1].x,_path[_segment+1].z)
		if (point-a).dot(b-a)>(b-a).length_squared():_segment+=1
		else:break
	var start:=Vector2(_path[_segment].x,_path[_segment].z)
	var end:=Vector2(_path[_segment+1].x,_path[_segment+1].z)
	var ratio:=clampf((point-start).dot(end-start)/maxf((end-start).length_squared(),.01),0,1)
	var along:=start.distance_to(end)*ratio
	var error:=point.distance_to(start.lerp(end,ratio))
	var remaining:=start.distance_to(end)-along
	for i in range(_segment+1,_path.size()-1):remaining+=_path[i].distance_to(_path[i+1])
	return {"along":along,"remaining":remaining,"error":error}

func _point_ahead(along: float, distance: float) -> Vector3:
	var wanted:=along+distance
	for i in range(_segment,_path.size()-1):
		var a:=_path[i];var b:=_path[i+1]
		var length:=a.distance_to(b)
		if wanted<=length:return a.lerp(b,wanted/maxf(length,.01))
		wanted-=length
	return _path.back()

func _scan_obstacles() -> float:
	var speed: float=vehicle.movement_speed()
	var reach:=clampf(3.2+speed*speed/3.4+speed*.45,12.0,23.0)
	var excluded: Array[RID]=[vehicle.get_rid(),driver.get_rid()]
	for door in vehicle.doors:excluded.append(door.leaf.get_rid())
	for actor in vehicle.occupants.values():
		if is_instance_valid(actor) and actor is PhysicsBody3D:excluded.append(actor.get_rid())
	var forward: Vector3=-vehicle.global_basis.z
	forward.y=0;forward=forward.normalized()
	var yaw:=Basis.looking_at(forward,Vector3.UP)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=_obstacle_shape;query.collision_mask=1|2|4|8|16;query.exclude=excluded
	# Each short cell follows graded terrain height. A long level ray falsely
	# treats a normal uphill surface as a wall and can miss a low obstacle.
	for step in range(0,int(ceil(reach/.55))+1):
		var distance:=2.6+float(step)*.55
		var at:=vehicle.global_position+forward*distance
		at.y=_ground(at)+.72
		query.transform=Transform3D(yaw,at)
		if not vehicle.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return distance-2.6
	return INF

func _attach_driver(delta: float) -> void:
	driver.global_position=vehicle.seat_transform(0).origin
	_seated_pose(delta,1.0)

func _seated_pose(delta: float, blend: float, sitting:=true) -> void:
	driver.velocity=Vector3.ZERO
	_actor_set("facing",vehicle.global_rotation.y)
	_actor_set("seated",sitting)
	var avatar: Node3D=_actor_value("avatar",null)
	if avatar!=null:
		avatar.global_position=driver.global_position+vehicle.global_basis*Vehicle.SEAT_ANIMATION_OFFSET*blend
		if avatar.has_method("set_driving_pose"):
			var hands: Array=vehicle.steering_hand_targets()
			avatar.set_driving_pose(hands[0],hands[1],blend if sitting else 0.0,.72,vehicle.steering_hand_bases(),true,vehicle.steering_grip_frame())
	_animate(delta,sitting)

func _animate(delta: float, sitting: bool) -> void:
	var avatar: Node3D=_actor_value("avatar",null)
	if avatar!=null and avatar.has_method("update_motion"):
		avatar.update_motion(delta,Vector3.ZERO if sitting else driver.velocity,sitting,false,true,float(_actor_value("facing",0.0)),false)

func _finish(completed: bool, reason: String) -> void:
	var id:=reserved_driver
	last_reason=reason
	if is_instance_valid(vehicle):
		vehicle.reset_controls()
		if is_instance_valid(driver) and vehicle.seat_of(driver)>=0:
			# This path is teardown/authority loss only. Normal completion always
			# passes through supported exit before restoring actor collisions.
			vehicle.assign_network_occupant(null,0)
		vehicle.remove_meta("npc_driver_reserved")
	if is_instance_valid(driver):
		driver.velocity=Vector3.ZERO
		driver.collision_layer=int(_saved.get("layer",4));driver.collision_mask=int(_saved.get("mask",1|2|4|16))
		driver.set_physics_process(bool(_saved.get("physics",true)))
		driver.remove_meta("npc_driving")
		for key in ["npc_driver_reserved","npc_trip_active","npc_vehicle_id","npc_vehicle_seat","npc_restore_physics","npc_restore_layer","npc_restore_mask","npc_restore_visual","npc_recovery_required"]:driver.remove_meta(key)
		_actor_set("seated",false);_actor_set("has_seat",false);_actor_set("state","walk")
		_actor_set("_decision_timer",0.0)
		var avatar: Node3D=_actor_value("avatar",null)
		if avatar!=null:
			avatar.position=_saved.get("visual_position",Vector3.ZERO)
			if avatar.has_method("set_driving_pose"):avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
	reserved_driver="";blocked=false;block_reason=""
	driver=null;vehicle=null;_path.clear();_walk.clear()
	_set_state("idle")
	trip_finished.emit(id,completed,reason)

func diagnostics() -> Dictionary:
	return {"state":state,"driver":reserved_driver,"blocked":blocked,"block_reason":block_reason,"reason":last_reason,"walked_m":walked_metres,"driven_m":driven_metres,"maximum_path_error_m":maximum_path_error,"segment":_segment,"obstacle_distance_m":_obstacle_distance,"obstacle_stops":obstacle_stops,"focused":_focused,"resumed":_resumed}

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_focused=false
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:_focused=true
	elif what==NOTIFICATION_APPLICATION_PAUSED:_resumed=false
	elif what==NOTIFICATION_APPLICATION_RESUMED:_resumed=true
	if is_instance_valid(vehicle) and (not _focused or not _resumed):vehicle.reset_controls()

func _exit_tree() -> void:
	if not is_active():return
	if is_instance_valid(vehicle) and is_instance_valid(driver) and vehicle.seat_of(driver)==0:
		# The live coordinator should cancel and wait for idle. If its node is
		# nevertheless removed, retain an explicit recoverable seat instead of
		# enabling an overlapping capsule. Cold/world teardown frees both bodies;
		# a replacement coordinator may call recover_seated after brakes stop it.
		vehicle.reset_controls()
		driver.collision_layer=0;driver.collision_mask=0
		driver.set_physics_process(false)
		driver.set_meta("npc_recovery_required",true)
		return
	_finish(false,"controller_removed")
