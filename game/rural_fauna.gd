extends Node3D
## Four persistent pasture identities. Near animals use physical capsules;
## distant records keep needs and bounded travel without invisible physics.
const Layout=preload("res://game/rural_layout.gd")
const Goat=preload("res://game/rural_goat.gd")
const Model=preload("res://game/model.gd")
const Navigation=preload("res://game/fauna_quality_navigation.gd")
const FaunaAudio=preload("res://game/fauna_quality_audio.gd")
const REGION:=Rect2(338,1342,80,90)
const REFUGE:=Vector2(357,1367)
const STATES:=["walk","graze","drink","rest","shelter","flee"]
const LOAD_DISTANCE:=64.0
const UNLOAD_DISTANCE:=76.0
const MAX_HAZARD_VEHICLES:=4
const MAX_VEHICLE_INPUTS:=16
const MAX_VEHICLE_PANELS:=6
# The loaded pickup has 12 chassis + 6 cargo + 6 panel boxes; the SUV has 14.
const MAX_VEHICLE_SHAPES:=24
const HAZARD_HORIZON:=2.8
const HAZARD_RANGE:=72.0
const HERD_LOOKAHEAD:=.65
const HERD_CLEARANCE:=.10
const HERD_STEP_CLEARANCE:=.015
var player:Node3D
var climate:RefCounted
var stream:Node3D
var observers:Array[Vector3]=[]
var records:Array=[]
var bodies:Dictionary={}
var clock:=0.0
var visuals_enabled:=true
var conditions:Dictionary={"hour":12.0,"rain":0.0,"wind":.2,"shelter":false}
var _replica:=false
var _timer:=0.0
var _refuge:Node3D
var _roof_y:=0.0
# Disposable simulation aids deliberately stay outside the v1 save/LAN rows.
var _navigation:Dictionary={}
var _arrival_seen:Dictionary={}
var _dwell:Dictionary={}
var _flee_reconsider:Dictionary={}
var _moving_vehicles:Array[Dictionary]=[]
# These aids are rebuilt from current authoritative rows. They never enter
# capture_state(), accepted LAN data or the four persistent identities.
var _motion_intents:Dictionary={}
var _herd_snapshot:Array[Dictionary]=[]
var _logical_reservations:Dictionary={}
var _yield_since:Dictionary={}
var _herd_decisions:=0
var _hazard_decisions:=0
var _yield_decisions:=0
var audio:Node3D

func setup(observer:Node3D,climate_model:RefCounted,terrain_stream:Node3D) -> void:
	player=observer;climate=climate_model;stream=terrain_stream
	if records.is_empty():restore_state(default_state())
	if player!=null:observers=[player.global_position]
	if climate!=null:apply_conditions(climate.conditions)
	add_to_group("orom_fauna_manager")
	add_to_group("orom_map_provider")
	if audio==null:
		audio=FaunaAudio.new();audio.name="PastureAudio";add_child(audio)
		var parent:=get_parent()
		var soundscape:Variant=parent.get("soundscape") if parent!=null else null
		audio.setup(player,bool(soundscape.enabled) if soundscape is Node else true)

func ground(at:Vector3) -> Vector3:
	return Vector3(at.x,Layout.walk_height(at.x,at.z)+.018,at.z)

func default_state() -> Dictionary:
	var goats:Array=[]
	for i in 4:
		var at:=ground(Vector3(365+(i%2)*4,0,1380+floori(i/2.0)*5))
		goats.append({"id":"pasture_%02d"%(i+1),"index":i,"position":at,"goal":at,"velocity":Vector3.ZERO,
			"state":"graze","hunger":.35+float(i)*.09,"thirst":.28+float(i)*.07,"fatigue":.15,
			"phase":float(i)*1.7,"yaw":float(i)*.65,"until":6.0+float(i)*2.0,"arrived":true})
	return {"version":1,"clock":0.0,"goats":goats}

func set_observers(values:Array) -> void:
	observers.clear()
	for value in values:
		if value is Vector3 and Layout.contains_position(value,6) and observers.size()<8:observers.append(value)
	if observers.is_empty() and is_instance_valid(player):observers.append(player.global_position)

func observer_distance(at:Vector3) -> float:
	var value:=INF
	for observer in observers:value=minf(value,Vector2(at.x-observer.x,at.z-observer.z).length())
	return value

func apply_conditions(value:Dictionary) -> void:
	conditions=value.duplicate()

func _physics_process(delta:float) -> void:
	if records.is_empty() or not is_finite(delta) or delta<=0.0:return
	if not _replica:clock+=delta
	_timer+=delta
	if _timer<.20:return
	var elapsed:=minf(_timer,.5);_timer=0.0
	_reconcile()
	if audio!=null:audio.update_context(records,bodies.keys(),conditions,elapsed)
	if _replica:return
	_refresh_vehicle_hazards()
	for row:Dictionary in records:
		row.phase=float(row.phase)+elapsed
		_observe_arrival(row)
		_update_needs(row,elapsed)
		var shelter:=_wants_shelter()
		if shelter and row.state!="shelter":_set_goal(row,"shelter",shelter_point(int(row.index)),20.0)
		elif not shelter and row.state=="shelter":_choose(row)
		var threat:=_near_person(row.position,2.2)
		if threat.is_finite() and row.state!="shelter":
			# Hold a real escape target briefly instead of moving it every 200 ms.
			if row.state!="flee" or clock>=float(_flee_reconsider.get(row.id,0.0)):_flee(row,threat)
		elif bool(row.arrived) and clock>=float(row.until):_choose(row)
		elif not shelter and row.state not in ["drink","flee"] and float(row.thirst)>.92:
			_set_goal(row,"drink",drink_point(int(row.index)),65.0)
	# Take one immutable four-row decision snapshot before moving any far row.
	# Sequential logical updates must not give later IDs a different world.
	_plan_herd_motion()
	for row:Dictionary in records:
		if not bodies.has(row.id):
			_logical_move(row,elapsed)
		else:
			var goat:CharacterBody3D=bodies[row.id]
			if not _navigation.has(row.id):_navigation[row.id]=Navigation.new()
			_navigation[row.id].tick(goat,_motion_target(row),elapsed,_path_supported.bind(row))

func _near_person(at:Vector3,radius:float) -> Vector3:
	var closest:=Vector3.INF
	var best:=radius
	for observer in observers:
		var distance:=Vector2(at.x-observer.x,at.z-observer.z).length()
		if distance<best:best=distance;closest=observer
	return closest

func _refresh_vehicle_hazards() -> void:
	_moving_vehicles.clear()
	var inputs:=get_tree().get_nodes_in_group("orom_vehicle")
	for index in mini(inputs.size(),MAX_VEHICLE_INPUTS):
		var car:RigidBody3D=inputs[index] as RigidBody3D
		if not is_instance_valid(car) or not car.is_inside_tree() or car.is_queued_for_deletion() or car.freeze:continue
		if not bool(car.get("network_authority")) or not car.has_method("movement_speed"):continue
		if not car.global_transform.is_finite() or not car.linear_velocity.is_finite() or not car.angular_velocity.is_finite():continue
		var velocity:=Navigation.horizontal(car.linear_velocity)
		if not is_finite(velocity.length_squared()):continue
		if velocity.length_squared()<.0225 and car.angular_velocity.length_squared()<.0025:continue
		var nearest:=INF
		for row:Dictionary in records:nearest=minf(nearest,Navigation.horizontal(row.position-car.global_position).length())
		if nearest>HAZARD_RANGE:continue
		var bounds:=_vehicle_bounds(car)
		if bounds.is_empty():continue
		bounds.merge({"body":weakref(car),"velocity":velocity,"vertical_velocity":car.linear_velocity.y,"distance":nearest,"clock":clock})
		_moving_vehicles.append(bounds)
	_moving_vehicles.sort_custom(func(a:Dictionary,b:Dictionary):return float(a.distance)<float(b.distance))
	if _moving_vehicles.size()>MAX_HAZARD_VEHICLES:_moving_vehicles.resize(MAX_HAZARD_VEHICLES)

func _vehicle_bounds(car:RigidBody3D) -> Dictionary:
	# Read only the actual chassis and its six owned panel leaves. A moving panel
	# is a separate AnimatableBody3D, not one of the chassis's shape owners.
	if not is_instance_valid(car) or not car.is_inside_tree() or car.is_queued_for_deletion():return {}
	if not car.global_transform.is_finite() or not car.angular_velocity.is_finite() or not car.center_of_mass.is_finite():return {}
	var angular_speed:float=car.angular_velocity.length()
	if not is_finite(angular_speed):return {}
	var collision_bodies:Array[CollisionObject3D]=[car]
	var seen:Dictionary={}
	seen[car.get_instance_id()]=true
	var panels:Variant=car.get("doors")
	if panels!=null:
		if not panels is Array or panels.size()>MAX_VEHICLE_PANELS:return {}
		for value:Variant in panels:
			if not value is Node3D:return {}
			var door:Node3D=value
			if not is_instance_valid(door) or door.is_queued_for_deletion():continue
			if not door.is_inside_tree() or not car.is_ancestor_of(door) or door.get("vehicle")!=car:return {}
			var leaf:AnimatableBody3D=door.get("leaf") as AnimatableBody3D
			if not is_instance_valid(leaf) or leaf.is_queued_for_deletion():continue
			if not leaf.is_inside_tree() or not door.is_ancestor_of(leaf) or not car.is_ancestor_of(leaf):return {}
			if not seen.has(leaf.get_instance_id()):
				seen[leaf.get_instance_id()]=true;collision_bodies.append(leaf)
	# Project every enabled BoxShape, including current suspension and hinge
	# transforms, into a yaw-aligned rectangle. No model dimensions are guessed.
	var forward:=Navigation.horizontal(-car.global_basis.z)
	if not forward.is_finite() or forward.length_squared()<.0001:return {}
	forward=forward.normalized()
	var right:=Vector2(-forward.y,forward.x)
	var minimum:=Vector2(INF,INF);var maximum:=Vector2(-INF,-INF)
	var min_y:=INF;var max_y:=-INF;var count:=0;var owners_seen:=0
	var radius:=0.0
	var pivot:Vector3=car.global_transform*car.center_of_mass
	for body:CollisionObject3D in collision_bodies:
		if (body.collision_layer&(1|4|16))==0:continue
		var owners:PackedInt32Array=body.get_shape_owners()
		owners_seen+=owners.size()
		# Old pickup cargo owners can coexist briefly with their six replacements.
		if owners_seen>MAX_VEHICLE_SHAPES+MAX_VEHICLE_PANELS:return {}
		for owner in owners:
			if body.is_shape_owner_disabled(owner):continue
			var owner_node:Node=body.shape_owner_get_owner(owner) as Node
			if not is_instance_valid(owner_node):return {}
			if owner_node.is_queued_for_deletion():continue
			if owner_node!=body and not body.is_ancestor_of(owner_node):return {}
			var transform:Transform3D=body.global_transform*body.shape_owner_get_transform(owner)
			for shape_index in body.shape_owner_get_shape_count(owner):
				count+=1
				if count>MAX_VEHICLE_SHAPES:return {}
				var shape:BoxShape3D=body.shape_owner_get_shape(owner,shape_index) as BoxShape3D
				# Unsupported types are rejected, never silently partially covered.
				if shape==null or not shape.size.is_finite():return {}
				var box_half:Vector3=shape.size*.5
				for x in [-1.0,1.0]:
					for y in [-1.0,1.0]:
						for z in [-1.0,1.0]:
							var point:Vector3=transform*Vector3(x*box_half.x,y*box_half.y,z*box_half.z)
							if not point.is_finite():return {}
							var horizontal:=Navigation.horizontal(point-car.global_position)
							var projected:=Vector2(horizontal.dot(right),horizontal.dot(forward))
							minimum=minimum.min(projected);maximum=maximum.max(projected)
							min_y=minf(min_y,point.y);max_y=maxf(max_y,point.y)
							radius=maxf(radius,point.distance_to(pivot))
	if count==0:return {}
	var local_center:=(minimum+maximum)*.5
	var center:=Navigation.horizontal(car.global_position)+right*local_center.x+forward*local_center.y
	var rectangle_half:=(maximum-minimum)*.5
	# A conservative bound for the orientation change over the finite horizon.
	# Translation prediction still uses measured rigid-body velocity, not input.
	# Use the full measured angular speed and radius about the actual custom COM,
	# rather than an asymmetric rectangle's centre or only its yaw component.
	if not is_finite(radius):return {}
	var angle:=minf(PI,angular_speed*HAZARD_HORIZON)
	var turn_padding:=2.0*radius*sin(angle*.5)
	return {"center":center,"half":rectangle_half+Vector2.ONE*(.18+turn_padding),"right":right,"forward":forward,
		"min_y":min_y-turn_padding,"max_y":max_y+turn_padding,"shape_count":count,"panel_bodies":collision_bodies.size()-1,
		"turn_padding":turn_padding,"angular_speed":angular_speed,"body_id":car.get_instance_id()}

func _vehicle_time(row:Dictionary,at:Vector3,velocity:Vector3,vehicle:Dictionary,stop_after:float=HAZARD_HORIZON) -> float:
	var body:RigidBody3D=(vehicle.body as WeakRef).get_ref() as RigidBody3D
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() or body.freeze or not bool(body.get("network_authority")):return INF
	if not at.is_finite() or not velocity.is_finite() or not body.global_transform.is_finite() or not body.linear_velocity.is_finite() or not body.angular_velocity.is_finite():return INF
	var age:=clock-float(vehicle.clock)
	if not is_finite(age) or age<0.0 or age>.50 or not is_finite(stop_after):return INF
	var vertical:float=float(vehicle.vertical_velocity)
	var low:float=float(vehicle.min_y)+vertical*age+minf(0.0,vertical*HAZARD_HORIZON)
	var high:float=float(vehicle.max_y)+vertical*age+maxf(0.0,vertical*HAZARD_HORIZON)
	if at.y+1.60<low or at.y>.10+high:return INF
	var yaw:=float(row.yaw)
	if not is_finite(yaw):return INF
	var forward:=Vector2(-sin(yaw),-cos(yaw));var right:=Vector2(-forward.y,forward.x)
	# Nose/torso rest projection of mesh02, plus a small planning margin.
	# This prediction does not replace real capsule collision or skin QA.
	var center:=Navigation.horizontal(at)+forward*.22
	var car_center:Vector2=vehicle.center+vehicle.velocity*age
	var moving_until:=clampf(stop_after,0.0,HAZARD_HORIZON)
	var motion:=Navigation.horizontal(velocity)
	var moving_hit:=Navigation.swept_box_time(center,Vector2(.32,.98),right,forward,motion,
		car_center,vehicle.half,vehicle.right,vehicle.forward,vehicle.velocity,moving_until)
	if is_finite(moving_hit) or moving_until>=HAZARD_HORIZON:return moving_hit
	# A short side step or nearly reached goal is not an infinite escape ray.
	# Also check the remainder of the horizon at its intended stopping place.
	var stopped_hit:=Navigation.swept_box_time(center+motion*moving_until,Vector2(.32,.98),right,forward,Vector2.ZERO,
		car_center+vehicle.velocity*moving_until,vehicle.half,vehicle.right,vehicle.forward,vehicle.velocity,HAZARD_HORIZON-moving_until)
	return moving_until+stopped_hit if is_finite(stopped_hit) else INF

func _route_stop_time(row:Dictionary,target:Vector3,velocity:Vector3) -> float:
	var speed:=Navigation.horizontal(velocity).length()
	var remaining:=maxf(0.0,Navigation.horizontal(target-row.position).length()-_target_radius(row,target))
	return minf(HAZARD_HORIZON,remaining/speed) if speed>.001 else 0.0

func _all_vehicle_time(row:Dictionary,target:Vector3,velocity:Vector3) -> float:
	var soonest:=INF
	var stop_after:=_route_stop_time(row,target,velocity)
	for vehicle:Dictionary in _moving_vehicles:
		soonest=minf(soonest,_vehicle_time(row,row.position,velocity,vehicle,stop_after))
	return soonest

func _vehicle_exposure(row:Dictionary,target:Vector3,proposed:Vector3) -> Dictionary:
	# A desired route is not a measurement of travel. The real last body move
	# also participates; a waiting navigator additionally promises no progress.
	var measured:Vector3=row.measured_velocity
	var waiting:bool=row.navigation_waiting
	var soonest:=INF;var threat:Dictionary={}
	var stationary_time:=INF;var stationary_threat:Dictionary={}
	var stop_after:=_route_stop_time(row,target,proposed)
	for vehicle:Dictionary in _moving_vehicles:
		var stopped:=_vehicle_time(row,row.position,Vector3.ZERO,vehicle)
		if stopped<stationary_time:stationary_time=stopped;stationary_threat=vehicle
		var time:=minf(_vehicle_time(row,row.position,proposed,vehicle,stop_after),
			_vehicle_time(row,row.position,measured,vehicle))
		if waiting:time=minf(time,stopped)
		if time<soonest:soonest=time;threat=vehicle
	return {"vehicle":threat,"time":soonest,"stationary_vehicle":stationary_threat,"stationary_time":stationary_time}

func _respond_to_vehicle(row:Dictionary,exposure:Dictionary,previous:Dictionary) -> void:
	_hazard_decisions+=1
	if not is_finite(float(exposure.stationary_time)):
		_motion_intents[row.id]={"target":row.position,"speed":0.0,"kind":"vehicle_wait","until":clock+.4,"goal":row.goal}
	else:
		# Even a clear proposed route cannot justify waiting in a vehicle's
		# measured path when this body or a peer decision has stopped progress.
		_plan_vehicle_escape(row,exposure.stationary_vehicle,previous)

func _base_velocity(row:Dictionary,target:Vector3) -> Vector3:
	var delta:Vector3=target-row.position;delta.y=0.0
	if delta.length()<_target_radius(row,target):return Vector3.ZERO
	return delta.normalized()*minf(2.2 if row.state=="flee" else .85,delta.length()*5.0)

func _target_radius(row:Dictionary,target:Vector3) -> float:
	# Match the controller's actual final-goal arrival band. A stopped goat at
	# .20m must not be predicted as walking merely because waypoints use .16m.
	if Navigation.horizontal(target-row.goal).length_squared()<.0001:return .22 if bodies.has(row.id) else .18
	return .16

func _motion_target(row:Dictionary) -> Vector3:
	if _motion_intents.has(row.id):return _motion_intents[row.id].target
	return _travel_target(row)

func _plan_herd_motion() -> void:
	_herd_decisions+=1
	_herd_snapshot.clear()
	_logical_reservations.clear()
	for row:Dictionary in records:
		var measured:Vector3=row.velocity
		var waiting:bool=_navigation.has(row.id) and bool(_navigation[row.id].waiting)
		if bodies.has(row.id):
			var body:CharacterBody3D=bodies[row.id] as CharacterBody3D
			if is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion() and not bool(body.get("replica")):
				var actual:Vector3=body.get_real_velocity()
				if actual.is_finite():measured=actual
				else:waiting=true
		if not measured.is_finite():measured=Vector3.ZERO;waiting=true
		measured.y=0.0
		_herd_snapshot.append({"id":row.id,"index":row.index,"position":row.position,"yaw":row.yaw,
			"velocity":row.velocity,"goal":row.goal,"state":row.state,"arrived":row.arrived,
			"measured_velocity":measured,"navigation_waiting":waiting})
	var old:=_motion_intents
	_motion_intents={}
	for row:Dictionary in _herd_snapshot:
		var target:=_travel_target(row)
		var velocity:=_base_velocity(row,target)
		var exposure:=_vehicle_exposure(row,target,velocity)
		if not (exposure.vehicle as Dictionary).is_empty():
			_respond_to_vehicle(row,exposure,old.get(row.id,{}))
			continue
		# Finish a short, already selected escape before returning through the
		# vehicle's wake. Revalidate its current path/occupancy every decision.
		var previous:Dictionary=old.get(row.id,{})
		if str(previous.get("kind","")) in ["vehicle_yield","herd_yield"] and clock<float(previous.get("until",0.0)):
			var still_same:bool=(previous.goal as Vector3).distance_squared_to(row.goal)<.0001
			if still_same and Navigation.horizontal(previous.target-row.position).length()>.16 and _free_yield_target(row,previous.target):
				var continuing:Vector3=previous.target-row.position;continuing.y=0.0
				continuing=continuing.normalized()*minf(float(previous.speed),continuing.length()*5.0)
				# A safe durable route does not prove that the previous side step is
				# still clear of a newly approaching car on a different heading.
				if not is_finite(_all_vehicle_time(row,previous.target,continuing)):_motion_intents[row.id]=previous
	# At most six pair decisions, using the same four-row snapshot.
	for first in _herd_snapshot.size():
		for second in range(first+1,_herd_snapshot.size()):
			_plan_pair(_herd_snapshot[first],_herd_snapshot[second])
	# A peer wait or side step may invalidate the initially clear route. Recheck
	# the final non-vehicle intent once, without another pair/replan loop. Pair
	# decisions preserve vehicle intents, so each row selects at most one escape
	# per decision and an urgent escape cannot be replaced by an unsafe wait.
	for row:Dictionary in _herd_snapshot:
		if str(_motion_intents.get(row.id,{}).get("kind","")).begins_with("vehicle"):continue
		var exposure:=_vehicle_exposure(row,_motion_target(row),_intent_velocity(row))
		if not (exposure.vehicle as Dictionary).is_empty():
			_respond_to_vehicle(row,exposure,old.get(row.id,{}))
	for row:Dictionary in records:
		if _motion_intents.has(row.id):
			row.arrived=false
			if not str(_motion_intents[row.id].kind).begins_with("herd"):_yield_since.erase(row.id)
		else:
			_yield_since.erase(row.id)

func _free_yield_target(row:Dictionary,target:Vector3) -> bool:
	if not target.is_finite() or not _path_supported(row.position,target,row):return false
	for other:Dictionary in _herd_snapshot:
		if other.id==row.id:continue
		if Navigation.torso_clearance(target,float(row.yaw),other.position,float(other.yaw))<HERD_CLEARANCE:return false
		# The endpoint alone is insufficient if this short escape crosses a
		# stationary herd member. This uses the same bounded arithmetic guard.
		if not _pair_step_allowed(row.position,target,float(row.yaw),float(row.yaw),other.position,other.position,float(other.yaw),float(other.yaw)):return false
	return true

func _plan_vehicle_escape(row:Dictionary,vehicle:Dictionary,previous:Dictionary) -> void:
	if previous.get("kind")=="vehicle_yield" and clock<float(previous.get("until",0.0)) and (previous.goal as Vector3).distance_squared_to(row.goal)<.0001:
		if _free_yield_target(row,previous.target):
			var continuing:Vector3=previous.target-row.position;continuing.y=0.0
			continuing=continuing.normalized()*2.2 if continuing.length()>.16 else Vector3.ZERO
			var retained_time:=_all_vehicle_time(row,previous.target,continuing)
			var stopped_time:=_all_vehicle_time(row,row.position,Vector3.ZERO)
			if not is_finite(retained_time) or retained_time>stopped_time+.10:
				_motion_intents[row.id]=previous;return
	var right2:Vector2=vehicle.right
	var right:=Vector3(right2.x,0,right2.y)
	var relative:Vector2=Navigation.horizontal(row.position)-vehicle.center
	var side:=1.0 if relative.dot(right2)>=0.0 else -1.0
	var chosen:=Vector3.INF;var best_time:=-1.0
	# Both sides and two finite distances are considered, on supported dry land.
	for direction in [side,-side]:
		for distance in [2.2,3.3]:
			var target:=ground(row.position+right*direction*distance)
			if not _free_yield_target(row,target):continue
			var velocity:Vector3=(target-row.position);velocity.y=0.0;velocity=velocity.normalized()*2.2
			var time:=_all_vehicle_time(row,target,velocity)
			# Prefer a complete finite-horizon avoidance; otherwise maximize time
			# to contact while actual physics/path guards continue to constrain it.
			if time>best_time:chosen=target;best_time=time
			if not is_finite(time):break
		if chosen.is_finite() and not is_finite(best_time):break
	if chosen.is_finite():
		_motion_intents[row.id]={"target":chosen,"speed":2.2,"kind":"vehicle_yield","until":clock+2.4,"goal":row.goal,"vehicle":vehicle.body_id}
	else:
		_motion_intents[row.id]={"target":row.position,"speed":0.0,"kind":"vehicle_blocked","until":clock+.4,"goal":row.goal}

func _intent_velocity(row:Dictionary) -> Vector3:
	var target:=_motion_target(row)
	var offset:Vector3=target-row.position;offset.y=0.0
	if offset.length()<_target_radius(row,target):return Vector3.ZERO
	var speed:=2.2 if row.state=="flee" else .85
	if _motion_intents.has(row.id):speed=float(_motion_intents[row.id].speed)
	return offset.normalized()*minf(speed,offset.length()*5.0)

func _pair_horizon_clearance(first:Dictionary,second:Dictionary,first_velocity:Vector3,second_velocity:Vector3) -> float:
	var minimum:=INF
	var first_stop:=_route_stop_time(first,_motion_target(first),first_velocity)
	var second_stop:=_route_stop_time(second,_motion_target(second),second_velocity)
	# Nine fixed arithmetic observations bound work independently of frame rate.
	# A short goal stops its predicted travel. The between-sample bound includes
	# the relative speeds before and after either stop, rather than assuming two
	# equally fast followers keep their initial separation beyond one arrival.
	var relative:=Navigation.horizontal(first_velocity-second_velocity).length()
	if first_stop<HERD_LOOKAHEAD:relative=maxf(relative,Navigation.horizontal(second_velocity).length())
	if second_stop<HERD_LOOKAHEAD:relative=maxf(relative,Navigation.horizontal(first_velocity).length())
	var between:=relative*HERD_LOOKAHEAD/16.0
	for step in 9:
		var time:=HERD_LOOKAHEAD*float(step)/8.0
		var distance:=Navigation.torso_clearance(first.position+first_velocity*minf(time,first_stop),float(first.yaw),second.position+second_velocity*minf(time,second_stop),float(second.yaw))
		minimum=minf(minimum,distance-between)
	return minimum

func _plan_pair(first:Dictionary,second:Dictionary) -> void:
	if Navigation.horizontal(first.position-second.position).length()>4.8:return
	var first_velocity:=_intent_velocity(first);var second_velocity:=_intent_velocity(second)
	if _pair_horizon_clearance(first,second,first_velocity,second_velocity)>=HERD_CLEARANCE:return
	var winner:=first;var loser:=second
	var first_vehicle:bool=str(_motion_intents.get(first.id,{}).get("kind","")).begins_with("vehicle")
	var second_vehicle:bool=str(_motion_intents.get(second.id,{}).get("kind","")).begins_with("vehicle")
	if second_vehicle and not first_vehicle:winner=second;loser=first
	elif not first_vehicle and not second_vehicle:
		# A settled body yields a short side step to a traveller, rather than
		# forcing a permanent detour around its own unchanging activity goal.
		var first_travels:bool=_base_velocity(first,_travel_target(first)).length_squared()>.0025
		var second_travels:bool=_base_velocity(second,_travel_target(second)).length_squared()>.0025
		if not first_travels and second_travels:winner=second;loser=first
	# Do not replace a selected urgent car escape with a peer's low-speed wait.
	if str(_motion_intents.get(loser.id,{}).get("kind","")).begins_with("vehicle"):return
	var existing:Dictionary=_motion_intents.get(loser.id,{})
	# Do not turn an already retained, finite side step into a wait halfway
	# through it merely because its first few centimetres opened a small gap.
	if existing.get("kind")=="herd_yield" and _free_yield_target(loser,existing.target):return
	var current:=Navigation.torso_clearance(first.position,float(first.yaw),second.position,float(second.yaw))
	var stopped:=_pair_horizon_clearance(winner,loser,_intent_velocity(winner),Vector3.ZERO)
	var since:=float(_yield_since.get(loser.id,clock))
	if not is_finite(since) or since>clock:since=clock
	_yield_since[loser.id]=since
	var separation:=Navigation.segment_separation(Navigation.torso_segment(winner.position,float(winner.yaw)),Navigation.torso_segment(loser.position,float(loser.yaw)))
	var winning_motion:=Navigation.horizontal(_intent_velocity(winner))
	# A following goat can brake while its leader moves away even if the comfort
	# gap is not yet .10m. Convex segment distance cannot decrease along a fixed
	# translation whose initial distance gradient is nonnegative.
	var opening:bool=winning_motion.length_squared()>.0025 and separation.dot(winning_motion)>.00001
	if clock-since<1.2 and ((current>=HERD_STEP_CLEARANCE and stopped>=HERD_STEP_CLEARANCE) or opening):
		_motion_intents[loser.id]={"target":loser.position,"speed":0.0,"kind":"herd_wait","until":clock+.4,"goal":loser.goal,"peer":winner.id}
		return
	var route:=_intent_velocity(winner)
	if Navigation.horizontal(route).length()<.05:route=Vector3(-sin(float(winner.yaw)),0,-cos(float(winner.yaw)))
	var right:=Vector3(-route.z,0,route.x).normalized()
	var side:=1.0 if right.dot(loser.position-winner.position)>=0.0 else -1.0
	for direction in [side,-side]:
		for distance in [1.0,1.6]:
			var target:=ground(loser.position+right*direction*distance)
			if not _free_yield_target(loser,target):continue
			if Navigation.torso_clearance(target,float(loser.yaw),winner.position,float(winner.yaw))<current+.08:continue
			var yielding:Vector3=target-loser.position;yielding.y=0.0;yielding=yielding.normalized()*.95
			if is_finite(_all_vehicle_time(loser,target,yielding)):continue
			_motion_intents[loser.id]={"target":target,"speed":.95,"kind":"herd_yield","until":clock+2.1,"goal":loser.goal,"peer":winner.id}
			_yield_decisions+=1
			return
	# Impossible local clearance is exposed as blocked, never resolved by a
	# teleport or a fabricated arrived flag. Ordinary re-planning sees removal.
	_motion_intents[loser.id]={"target":loser.position,"speed":0.0,"kind":"herd_blocked","until":clock+.4,"goal":loser.goal}

func _pair_step_allowed(a_from:Vector3,a_to:Vector3,a_yaw:float,a_next_yaw:float,
		b_from:Vector3,b_to:Vector3,b_yaw:float,b_next_yaw:float) -> bool:
	if not a_from.is_finite() or not a_to.is_finite() or not b_from.is_finite() or not b_to.is_finite():return false
	if not is_finite(a_yaw) or not is_finite(a_next_yaw) or not is_finite(b_yaw) or not is_finite(b_next_yaw):return false
	var relative_start:=Navigation.horizontal(a_from-b_from)
	var relative_end:=Navigation.horizontal(a_to-b_to)
	var envelope:float=2.0*(maxf(Navigation.HERD_TORSO_FRONT,Navigation.HERD_TORSO_REAR)+Navigation.HERD_TORSO_RADIUS)+HERD_STEP_CLEARANCE
	# Every orientation fits this circle. This cheap swept-centre rejection is
	# sufficient for the usual separated herd and does not sample extra poses.
	if Navigation.nearest_segment_point(Vector2.ZERO,relative_start,relative_end).length()>envelope:return true
	var a_turn:=wrapf(a_next_yaw-a_yaw,-PI,PI)
	var b_turn:=wrapf(b_next_yaw-b_yaw,-PI,PI)
	var separation:=Navigation.segment_separation(Navigation.torso_segment(a_from,a_yaw),Navigation.torso_segment(b_from,b_yaw))
	var relative_motion:=relative_end-relative_start
	if absf(a_turn)<.000001 and absf(b_turn)<.000001 and separation.dot(relative_motion)>=0.0:
		# Distance between translated convex segments is convex. With no heading
		# change, a nonnegative initial derivative cannot deepen even an accepted
		# save's existing overlap. Recovery still uses ordinary body movement.
		return true
	var first:=separation.length()-2.0*Navigation.HERD_TORSO_RADIUS
	var middle:=Navigation.torso_clearance(a_from.lerp(a_to,.5),a_yaw+a_turn*.5,b_from.lerp(b_to,.5),b_yaw+b_turn*.5)
	var last:=Navigation.torso_clearance(a_to,a_next_yaw,b_to,b_next_yaw)
	# Nearest of three observations is at most a quarter-step away. Translation
	# and both endpoint arcs bound the distance change between observations.
	var radius:float=maxf(Navigation.HERD_TORSO_FRONT,Navigation.HERD_TORSO_REAR)
	var between:=relative_motion.length()*.25+2.0*radius*(sin(absf(a_turn)*.125)+sin(absf(b_turn)*.125))
	return minf(first,minf(middle,last))-between>=HERD_STEP_CLEARANCE

func _spacing_step_allowed(row:Dictionary,from:Vector3,to:Vector3,yaw:float,live:bool) -> bool:
	var start_yaw:=float(row.yaw)
	if live and bodies.has(row.id):start_yaw=float(bodies[row.id].rotation.y)
	for other:Dictionary in _herd_snapshot:
		if other.id==row.id:continue
		var at:Vector3=other.position;var next:Vector3=at
		var heading:=float(other.yaw);var next_heading:=heading
		if live and bodies.has(other.id):
			var body:Node3D=bodies[other.id]
			at=body.global_position;next=at;heading=body.rotation.y;next_heading=heading
		elif _logical_reservations.has(other.id):
			var accepted:Dictionary=_logical_reservations[other.id]
			next=accepted.to;next_heading=float(accepted.to_yaw)
			# Logical rows have already completed their decision step when a near
			# body moves. Other logical rows instead compare both admitted sweeps.
			at=next if live else accepted.from
			heading=next_heading if live else float(accepted.from_yaw)
		if not _pair_step_allowed(from,to,start_yaw,yaw,at,next,heading,next_heading):return false
	return true

func turn_allowed(goat:CharacterBody3D,wanted_yaw:float) -> bool:
	return _spacing_step_allowed(goat.record,goat.global_position,goat.global_position,wanted_yaw,true)

func activity_unobstructed(row:Dictionary) -> bool:
	return not _motion_intents.has(row.id)

func _wants_shelter() -> bool:
	var hour:=fposmod(float(conditions.get("hour",12.0)),24.0)
	return bool(conditions.get("shelter",false)) or bool(conditions.get("night",false)) or hour<5.5 or hour>=20.0 or float(conditions.get("rain",0.0))>.08 or float(conditions.get("wind",.2))>.73

func _flee(row:Dictionary,threat:Vector3) -> void:
	var away:Vector3=row.position-threat;away.y=0
	if away.length_squared()<.0025:
		var angle:=float(row.index)*1.7+float(row.yaw)
		away=Vector3(cos(angle),0,sin(angle))
	away=away.normalized()
	# Try a small bounded fan, retaining dry land and the refuge's real posts.
	# All samples are arithmetic; no distant invisible body or ray is created.
	var target:Vector3=row.position
	for angle in [0.0,.65,-.65,1.3,-1.3,PI]:
		var candidate:Vector3=row.position+away.rotated(Vector3.UP,angle)*5.0
		candidate.x=clampf(candidate.x,REGION.position.x+1.0,REGION.end.x-1.0)
		candidate.z=clampf(candidate.z,REGION.position.y+1.0,REGION.end.y-1.0)
		candidate=ground(candidate)
		if _path_supported(row.position,candidate,row):target=candidate;break
	_set_goal(row,"flee",target,4.0)
	_flee_reconsider[row.id]=clock+.8

func shelter_point(index:int) -> Vector3:
	return ground(Vector3(REFUGE.x+(-.85 if index%2==0 else .85),0,REFUGE.y+(-.8 if index<2 else .8)))

func drink_point(index:int) -> Vector3:
	# West of the surveyed channel, with the muzzle reaching real exposed water.
	var z:=1361.0+float(index)*1.3
	var center:=385.0+(z-1325.0)/90.0*30.0
	return ground(Vector3(center-1.95,0,z))

func _set_goal(row:Dictionary,state:String,at:Vector3,duration:float) -> void:
	_dwell[row.id]=duration
	if row.state==state and bool(row.arrived) and (row.goal as Vector3).distance_squared_to(at)<.0001:
		# Renew an arrived night/refuge stay without a false walking transition.
		row.until=clock+duration;return
	row.state=state;row.goal=at;row.arrived=false;row.until=clock+duration
	_arrival_seen[row.id]=false
	_motion_intents.erase(row.id);_yield_since.erase(row.id)
	if _navigation.has(row.id):_navigation[row.id].reset()

func _observe_arrival(row:Dictionary) -> void:
	var arrived:bool=row.arrived
	if arrived and not bool(_arrival_seen.get(row.id,arrived)):
		# Activity time belongs to actual eating/rest/drinking, not the commute.
		row.until=maxf(float(row.until),clock+float(_dwell.get(row.id,_activity_duration(row))))
	_arrival_seen[row.id]=arrived

func _activity_duration(row:Dictionary) -> float:
	match str(row.state):
		"drink":return 65.0
		"shelter":return 20.0
		"rest":return 12.0
		"flee":return 4.0
	return 18.0+float(row.index)*3.0

func _choose(row:Dictionary) -> void:
	if _wants_shelter():
		_set_goal(row,"shelter",shelter_point(int(row.index)),20);return
	if float(row.thirst)>.64:
		_set_goal(row,"drink",drink_point(int(row.index)),65);return
	if float(row.fatigue)>.72:
		_set_goal(row,"rest",row.position,12);return
	var angle:=float(row.phase)*.31+float(row.index)*1.9
	var at:=Vector3(367.0+sin(angle)*10.0,0,1380.0+cos(angle*.73)*13.0)
	_set_goal(row,"graze",ground(at),18.0+float(row.index)*3.0)

func _update_needs(row:Dictionary,delta:float) -> void:
	var arrived:bool=row.arrived
	row.hunger=clampf(float(row.hunger)+delta*(-.022 if arrived and row.state=="graze" else .0018),0,1)
	var drinking:bool=arrived and row.state=="drink" and _water_contact(row)
	row.thirst=clampf(float(row.thirst)+delta*(-.07 if drinking else .0015),0,1)
	row.fatigue=clampf(float(row.fatigue)+delta*(-.025 if arrived and row.state in ["rest","shelter"] else .0013),0,1)
	if drinking and float(row.thirst)<.12:row.until=clock

func _water_contact(row:Dictionary) -> bool:
	var muzzle:Vector3=row.position+Vector3(.88,.17,0)
	if bodies.has(row.id):
		muzzle=bodies[row.id].muzzle_position()
		var water:=Layout.water_height(muzzle.x,muzzle.z)
		return is_finite(water) and absf(muzzle.y-water)<.18
	# Far records represent the same arrived bank activity without an invisible rig.
	return is_finite(Layout.water_height(muzzle.x,muzzle.z)) and row.position.distance_to(drink_point(int(row.index)))<.25

func _logical_move(row:Dictionary,delta:float) -> void:
	var start:Vector3=row.position
	var start_yaw:=float(row.yaw)
	_logical_reservations[row.id]={"from":start,"to":start,"from_yaw":start_yaw,"to_yaw":start_yaw}
	if not is_finite(delta) or delta<=0.0:return
	var final:Vector3=row.goal-row.position;final.y=0
	if final.length()<.18 and activity_unobstructed(row):
		row.arrived=true;row.velocity=Vector3.ZERO
		if row.state=="drink":
			var facing:=wrapf(lerp_angle(start_yaw,-PI*.5,minf(delta*4.0,1.0)),-PI,PI)
			if _spacing_step_allowed(row,start,start,facing,false):row.yaw=facing
		_logical_reservations[row.id].to_yaw=row.yaw
		return
	var offset:Vector3=_motion_target(row)-row.position;offset.y=0
	if offset.length_squared()<.000001:
		row.velocity=Vector3.ZERO;row.arrived=false;return
	var velocity:=_intent_velocity(row)
	if velocity.length_squared()<.000001:
		row.velocity=Vector3.ZERO;row.arrived=false;return
	var next:Vector3=ground(row.position+velocity*minf(delta,offset.length()/velocity.length()))
	var yaw:=wrapf(lerp_angle(start_yaw,atan2(-velocity.x,-velocity.z),minf(delta*5.0,1.0)),-PI,PI)
	if not _path_supported(start,next,row):
		row.velocity=Vector3.ZERO;row.arrived=false;return
	if not _spacing_step_allowed(row,start,next,yaw,false):
		# Preserve an outward translation when a tight turn is not yet clear.
		# No artificial rotation or positional separation is applied.
		yaw=start_yaw
		if not _spacing_step_allowed(row,start,next,yaw,false):
			row.velocity=Vector3.ZERO;row.arrived=false;return
	row.position=next;row.velocity=Vector3(next.x-start.x,0,next.z-start.z)/delta;row.yaw=yaw;row.arrived=false
	_logical_reservations[row.id]={"from":start,"to":next,"from_yaw":start_yaw,"to_yaw":yaw}

func _travel_target(row:Dictionary) -> Vector3:
	var at:Vector3=row.position
	if row.state=="shelter" and (absf(at.x-REFUGE.x)>1.6 or at.z>REFUGE.y+3.3):
		# Each left/right pair has its own existing goal lane. Converging all
		# four bodies at the same centre point creates an artificial bottleneck.
		return ground(Vector3(shelter_point(int(row.index)).x,0,REFUGE.y+3.0))
	return row.goal

func _path_supported(from:Vector3,to:Vector3,_row:Dictionary) -> bool:
	if not from.is_finite() or not to.is_finite() or not REGION.grow(-.35).has_point(Vector2(to.x,to.z)):return false
	var distance:=Vector2(to.x-from.x,to.z-from.z).length()
	if absf(to.y-from.y)>maxf(.22,distance*.70):return false
	var samples:=clampi(ceili(distance/.40),1,16)
	var previous:=from
	for sample in range(1,samples+1):
		var point:=from.lerp(to,float(sample)/float(samples))
		var support:=Layout.walk_height(point.x,point.z)
		var water:=Layout.water_height(point.x,point.z)
		if is_finite(water) and support<water+.035:
			# An already wet record may leave the channel, never deepen its entry.
			var leaving:=Layout.stream_sample(previous.x,previous.z).x<2.4 and Layout.stream_sample(point.x,point.z).x>Layout.stream_sample(previous.x,previous.z).x+.0001
			if not leaving:return false
		for x in [-2.0,2.0]:
			for z in [-2.0,2.0]:
				if Vector2(point.x-REFUGE.x-x,point.z-REFUGE.y-z).length()<.41:return false
		previous=point
	return true

func steer(goat:CharacterBody3D,desired:Vector3) -> Vector3:
	var position:=goat.global_position
	var speed:=desired.length()
	if _motion_intents.has(goat.record.id):speed=float(_motion_intents[goat.record.id].speed)
	if speed<.001:return Vector3.ZERO
	if _navigation.has(goat.record.id):
		desired=_navigation[goat.record.id].direction(position,speed)
		# Keep the sampled search origin stable while the bounded job runs.
		if _navigation[goat.record.id].waiting:return Vector3.ZERO
	else:
		var offset:=_motion_target(goat.record)-position;offset.y=0
		desired=offset.normalized()*minf(speed,offset.length()*5.0)
	var next:=ground(position+desired.normalized()*.30)
	if not _path_supported(position,next,goat.record):return Vector3.ZERO
	return desired

func constrain_motion(goat:CharacterBody3D,proposed:Vector3,delta:float) -> Vector3:
	# Apply this after acceleration, so braking inertia cannot silently carry a
	# torso through its neighbour. It changes velocity, never body position.
	if not proposed.is_finite() or not is_finite(delta) or delta<=0.0:return Vector3.ZERO
	if proposed.length_squared()<.000001:return Vector3.ZERO
	var current:=goat.global_position
	var next:=ground(current+proposed*delta)
	var loaded:bool=stream==null or stream.is_area_ready(current+proposed*.5,1.2)
	if loaded and _path_supported(current,next,goat.record) and _spacing_step_allowed(goat.record,current,next,goat.rotation.y,true):return proposed
	# Preserve a free tangential component when only one component approaches
	# the occupied body, instead of discarding all useful recovery motion.
	for tangent in [Vector3(proposed.x,0,0),Vector3(0,0,proposed.z)]:
		if tangent.length_squared()<.000001:continue
		next=ground(current+tangent*delta)
		loaded=stream==null or stream.is_area_ready(current+tangent*.5,1.2)
		if loaded and _path_supported(current,next,goat.record) and _spacing_step_allowed(goat.record,current,next,goat.rotation.y,true):return tangent
	return Vector3.ZERO

func _reconcile() -> void:
	var refuge_at:=ground(Vector3(REFUGE.x,0,REFUGE.y))
	if observer_distance(refuge_at)<85 and _refuge==null and (stream==null or stream.is_area_ready(refuge_at,4.0)):_build_refuge()
	elif observer_distance(refuge_at)>100 and _refuge!=null:_refuge.queue_free();_refuge=null
	for row:Dictionary in records:
		var distance:=observer_distance(row.position)
		if bodies.has(row.id):
			if distance>UNLOAD_DISTANCE:_retire(str(row.id))
		elif distance<LOAD_DISTANCE and (stream==null or stream.is_area_ready(row.position,2.0)):
			var goat:=Goat.new();goat.manager=self;goat.record=row;goat.replica=_replica;goat.visuals_enabled=visuals_enabled
			goat.position=row.position;goat.rotation.y=float(row.yaw);add_child(goat);bodies[row.id]=goat

func _retire(id:String) -> void:
	if audio!=null:audio.retire_id(id)
	var goat:Node=bodies[id];goat.set_physics_process(false);goat.queue_free();bodies.erase(id)
	_navigation.erase(id)
	_motion_intents.erase(id);_yield_since.erase(id);_logical_reservations.erase(id)

func _exit_tree() -> void:
	_navigation.clear()
	_motion_intents.clear();_herd_snapshot.clear();_yield_since.clear();_moving_vehicles.clear();_logical_reservations.clear()
	shutdown_audio()

func hoof_contact(id:String,at:Vector3,speed:float) -> void:
	if audio==null:return
	var water:=Layout.water_height(at.x,at.z)
	var surface:StringName=&"water" if is_finite(water) and at.y<water+.025 else Layout.surface(at)
	audio.hoof_contact(id,at,speed,surface)

func shutdown_audio() -> int:
	return audio.shutdown() if is_instance_valid(audio) else 0

func audio_retired() -> bool:
	return audio.playbacks_retired() if is_instance_valid(audio) else true

func _build_refuge() -> void:
	_refuge=Node3D.new();_refuge.name="PastureTimberRefuge";add_child(_refuge)
	var model:=Model.new();var wood:Material=model.material("cedar");var roof_material:Material=model.material("slate")
	_roof_y=-INF
	for x in [-2.0,2.0]:
		for z in [-2.0,2.0]:_roof_y=maxf(_roof_y,Layout.height(REFUGE.x+x,REFUGE.y+z)+1.85)
	var posts:=MultiMesh.new();var post_mesh:=CylinderMesh.new();post_mesh.top_radius=.085;post_mesh.bottom_radius=.11;post_mesh.height=1;post_mesh.radial_segments=8
	posts.transform_format=MultiMesh.TRANSFORM_3D;posts.mesh=post_mesh;posts.instance_count=4
	var index:=0
	for x in [-2.0,2.0]:
		for z in [-2.0,2.0]:
			var base:=Layout.height(REFUGE.x+x,REFUGE.y+z);var height:=_roof_y-base
			var at:=Vector3(REFUGE.x+x,base+height*.5,REFUGE.y+z)
			posts.set_instance_transform(index,Transform3D(Basis().scaled(Vector3(1,height,1)),at));index+=1
			_box_collision(at,Vector3(.20,height,.20))
	var pillars:=MultiMeshInstance3D.new();pillars.multimesh=posts;pillars.material_override=wood;_refuge.add_child(pillars)
	var roof:=MeshInstance3D.new();var roof_mesh:=BoxMesh.new();roof_mesh.size=Vector3(4.9,.16,4.9);roof.mesh=roof_mesh
	roof.position=Vector3(REFUGE.x,_roof_y,REFUGE.y);roof.material_override=roof_material;_refuge.add_child(roof);_box_collision(roof.position,roof_mesh.size)

func _box_collision(at:Vector3,size:Vector3) -> void:
	var body:=StaticBody3D.new();body.collision_layer=1;body.position=at
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;shape.shape=box;body.add_child(shape);_refuge.add_child(body)

func has_physical_roof(at:Vector3) -> bool:
	if not is_inside_tree() or _refuge==null:return false
	var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.4,at+Vector3.UP*6.0,1))
	return not hit.is_empty() and _refuge.is_ancestor_of(hit.collider)

func capture_state() -> Dictionary:
	return {"version":1,"clock":clock,"goats":records.duplicate(true)}

func _decode(value:Dictionary) -> Dictionary:
	if var_to_bytes(value).size()>8192 or not value.get("version") is int or value.get("version")!=1:return {}
	if not _number(value.get("clock"),0,1e10):return {}
	var rows:Variant=value.get("goats");if not rows is Array or rows.size()!=4:return {}
	var decoded:Array=[]
	for i in 4:
		if not rows[i] is Dictionary:return {}
		var row:Dictionary=rows[i]
		if row.get("id")!="pasture_%02d"%(i+1) or not row.get("index") is int or row.index!=i:return {}
		if not row.get("state") is String or not STATES.has(row.state) or not row.get("arrived") is bool:return {}
		for key in ["position","goal"]:
			var at:Variant=row.get(key)
			if not at is Vector3 or not at.is_finite() or not REGION.grow(2).has_point(Vector2(at.x,at.z)):return {}
			if absf(at.y-Layout.walk_height(at.x,at.z))>2.0:return {}
		if not row.get("velocity") is Vector3 or not row.velocity.is_finite() or row.velocity.length()>5:return {}
		for key in ["hunger","thirst","fatigue"]:
			if not _number(row.get(key),0,1):return {}
		if not _number(row.get("phase"),0,1e9) or not _number(row.get("yaw"),-TAU*2,TAU*2) or not _number(row.get("until"),0,float(value.clock)+600):return {}
		var clean:Dictionary={}
		for key in ["id","index","position","goal","velocity","state","hunger","thirst","fatigue","phase","yaw","until","arrived"]:clean[key]=row[key]
		decoded.append(clean)
	return {"version":1,"clock":float(value.clock),"goats":decoded}

func _number(value:Variant,minimum:float,maximum:float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=minimum and float(value)<=maximum

func valid_state(value:Dictionary) -> bool:return not _decode(value).is_empty()

func receive_state(value:Dictionary) -> bool:
	var decoded:=_decode(value)
	if decoded.is_empty():return false
	clock=decoded.clock
	if records.size()!=4:records=decoded.goats
	else:
		for i in 4:
			records[i].clear();records[i].merge(decoded.goats[i])
	return true

func restore_state(value:Dictionary) -> bool:
	var decoded:=_decode(value)
	if decoded.is_empty():return false
	for id in bodies.keys():_retire(id)
	records=decoded.goats;clock=decoded.clock
	_arrival_seen.clear();_dwell.clear();_flee_reconsider.clear()
	_motion_intents.clear();_herd_snapshot.clear();_yield_since.clear();_moving_vehicles.clear();_logical_reservations.clear()
	for row:Dictionary in records:
		_arrival_seen[row.id]=bool(row.arrived);_dwell[row.id]=_activity_duration(row)
	return true

func role_changed(is_replica:bool) -> void:
	if _replica==is_replica:return
	for id in bodies.keys():_retire(id)
	_replica=is_replica
	_motion_intents.clear();_herd_snapshot.clear();_yield_since.clear();_moving_vehicles.clear();_logical_reservations.clear()

func diagnostics() -> Dictionary:
	var navigation:Dictionary={}
	for id in _navigation:navigation[id]=_navigation[id].diagnostics()
	return {"records":records.size(),"physical":bodies.size(),"clock":clock,"replica":_replica,"refuge":_refuge!=null,"packet_bytes":var_to_bytes(capture_state()).size(),"navigation":navigation,"audio":audio.diagnostics() if audio!=null else {},
		"herd":{"decisions":_herd_decisions,"hazard_decisions":_hazard_decisions,"yield_decisions":_yield_decisions,"active_intents":_motion_intents.duplicate(true),"vehicles":_moving_vehicles.size(),"snapshot_rows":_herd_snapshot.size(),"pair_limit":6,"vehicle_limit":MAX_HAZARD_VEHICLES,"vehicle_shape_limit":MAX_VEHICLE_SHAPES,"vehicle_panel_limit":MAX_VEHICLE_PANELS,"logical_reservations":_logical_reservations.size(),"step_clearance_m":HERD_STEP_CLEARANCE,"physics_queries":0}}

func map_points() -> Array[Dictionary]:
	return [{"id":"pasture_refuge","name":"Паноҳгоҳи бузҳо","position":ground(Vector3(REFUGE.x,0,REFUGE.y)),"kind":"pasture"}]
