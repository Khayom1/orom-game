extends RefCounted
## A real, finite near-world vehicle. The guide is the same authored bypass as
## the civilian taxi. No peer ownership, seats, HUD, siren or AI pursuit.
const TimeTable := preload("res://game/yozgand/panj_service_timetable.gd")
const TransitSkin := preload("res://game/yozgand/panj_service_skin.gd")
const SIZE := Vector3(1.73,1.29,4.14)
const UP := Vector3(0,.85,0)
const ACCEL := 1.22
const BRAKE := 2.75
const LATERAL_LIMIT := 1.8
var collider_center:=UP
var collider_size:=SIZE
var guide:Node
var role:StringName
var spec:Dictionary
var plan:Dictionary
var departure:int
var station:=0.
var speed:=0.
var wheel_travel:=0.
var mode:StringName=&"dispatch"
var served:Array[StringName]=[]
var _next:=0
var _dwell:=0.
var _poll:=0.
var _brake_cap:=99.
var _waiting:=false
var _turn_cap:=99.
var _steer:=0.
var complete:=false
var body:AnimatableBody3D
var skin:=TransitSkin.new()
var near_model:bool:
	get:return skin.near_model
var driver:Node3D:
	get:return skin.driver
var _wheels:Array[Node3D]:
	get:return skin._wheels
var _probe:=PhysicsShapeQueryParameters3D.new()
var _shape:=BoxShape3D.new()
var _cross:=PhysicsShapeQueryParameters3D.new()
var _cross_shape:=BoxShape3D.new()
var cross_offsets:PackedFloat32Array

func pose(trip_station:float)->Transform3D:
	return guide._pose(plan.origin+trip_station)

func clear_at(p:Transform3D)->bool:
	if guide.has_method("remote_road_occupied") and guide.remote_road_occupied(p):return false
	_probe.transform=Transform3D(p.basis,p*collider_center)
	return guide.town.get_world_3d().direct_space_state.intersect_shape(_probe,1).is_empty()

func start(ref_guide:Node,key:StringName,w:Vector2i,route:Dictionary,crossings:PackedFloat32Array,at_start:bool=false)->bool:
	guide=ref_guide;role=key;spec=TimeTable.RUNS[key];plan=route;departure=w.x
	cross_offsets=crossings
	if role==&"clinic_transport" or role==&"market_supply":
		# Allows both mirrors, high roof and rear step. The same box drives
		# the visible chassis and the look-ahead admission/yield query.
		collider_size=Vector3(1.84,1.90 if role==&"clinic_transport" else 1.74,4.24)
		collider_center=Vector3(0,0.14+collider_size.y*.5,0)
	_shape.size=collider_size;_probe.shape=_shape;_probe.margin=.045
	_probe.collision_mask=1|2|4|8|16
	_cross_shape.size=Vector3(5.0,1.75,2.35)
	_cross.shape=_cross_shape;_cross.margin=.025;_cross.collision_mask=2|4
	_dwell=TimeTable.START_DWELL
	if not at_start: _resolve_far(w.y)
	if complete: return false
	var p:=pose(station)
	if not clear_at(p): return false
	# Do not conjure a new car in the player's/phone's watched near field.
	# A blocked spawn remains an abstract scheduled trip; the next poll may
	# join it farther along before it enters view. Live cars never use this.
	if guide.visit.visitor.global_position.distance_squared_to(p.origin)<19.*19.:
		var director:Node=guide.visit.world.get_node_or_null("DistrictMarketLife")
		if is_instance_valid(director) and director._watched(p.origin):return false
	body=AnimatableBody3D.new()
	body.name="CivicRoute_"+str(role);body.sync_to_physics=false
	body.collision_layer=16;body.collision_mask=0
	body.set_meta(&"impact_material",&"metal")
	body.set_meta(&"district_service",role)
	body.set_meta(&"district_job",role)
	body.set_meta(&"dispatch_minute",departure)
	guide.town.add_child(body);body.global_transform=p
	var col:=CollisionShape3D.new();col.name="ServiceBody";col.shape=_shape;col.position=collider_center
	body.add_child(col);_probe.exclude=[body.get_rid()]
	if not skin.mount(body,guide.visit.fleet.visual,key,spec):
		release()
		return false
	_poll=.05 if key==&"clinic_transport" else .10
	return true

# Far schedule has no car node or collision. On first approach only, estimate
# elapsed station; after visibility, never jump through queues or people.
func _resolve_far(age:float)->void:
	var far:=TimeTable.virtual_trip(plan,float(spec.speed),age)
	station=far.s;_next=far.next;_dwell=far.wait;complete=far.complete
	for i in _next:served.append(plan.stops[i].key)

func set_detail(near:bool)->bool:return skin.set_detail(near)
func _braking(on:bool)->void:skin._braking(on)
func _roll(step:float,angle:float)->void:skin._roll(step,angle)

func _approach_cap()->float:
	var current:=pose(station)
	var front:=pose(station+2.4)
	var theta:=(-current.basis.z).signed_angle_to(-front.basis.z,Vector3.UP)/2.4
	_steer=clampf(atan(2.61*theta),-.50,.50)
	var preferred:=float(spec.speed)
	if role==&"western_shared_taxi":preferred*=.95+.05*sin(station/65.+float(posmod(departure,17)))
	return clampf(sqrt(LATERAL_LIMIT/maxf(.012,absf(theta))),1.3,preferred)

func _pedestrian_crossing_ahead()->float:
	# Look on both approaches to the actual crossing before entering. Someone
	# standing well down the sidewalk or behind us does not block the street.
	for original:float in cross_offsets:
		var dist:=fposmod(original-fposmod(float(plan.origin)+station,float(plan.length)),float(plan.length))
		if dist>9.2:continue
		var p:Transform3D=guide._pose(original)
		_cross.transform=Transform3D(p.basis,p*Vector3(0,.90,0))
		if not guide.town.get_world_3d().direct_space_state.intersect_shape(_cross,1).is_empty():
			return maxf(0.,dist-collider_size.z*.5-1.05)
	return INF

func tick(dt:float)->void:
	if not is_instance_valid(body):return
	if _dwell>0.:
		_dwell=maxf(_dwell-dt,0.);mode=&"servicing";_braking(true)
		return
	if _next>=plan.stops.size():
		complete=true
	# Once the route has returned to base, continue out of view rather than
	# standing indefinitely in a live lane or vanishing beside a spectator.
	var remaining:float=99999. if complete else maxf(0.,float(plan.stops[_next].offset)-station)
	_poll-=dt
	if _poll<=0.:
		_poll=.12
		_turn_cap=_approach_cap()
		var safe:=_pedestrian_crossing_ahead()
		var reach:=clampf(1.4+speed*.30+speed*speed/(2.*BRAKE),1.4,6.2)
		for ahead:float in [reach*.45,reach]:
			if not clear_at(pose(station+ahead)):
				safe=minf(safe,maxf(0.,ahead-1.34-speed*.27));break
		_waiting=is_finite(safe)
		_brake_cap=sqrt(maxf(0.,2.*BRAKE*safe)) if _waiting else 99.
		if guide.has_method("opposing_lane_gap"):
			var gap:float=guide.opposing_lane_gap(self)
			if is_finite(gap):
				_brake_cap=minf(_brake_cap,.76*sqrt(2.*BRAKE*maxf(0.,gap-6.35)))
				_waiting=true
		if guide.has_method("junction_speed_limit"):
			var priority_cap:float=guide.junction_speed_limit(self)
			if priority_cap<_brake_cap:
				_brake_cap=priority_cap;_waiting=priority_cap<1.0 or _waiting
	var target:=minf(_turn_cap,minf(_brake_cap,sqrt(2.*BRAKE*remaining)))
	_braking(speed>target+.11 or _waiting and speed<.24)
	speed=move_toward(speed,target,(BRAKE if speed>target else ACCEL)*dt)
	var travel:=minf(remaining,speed*dt)
	if travel>.00001:
		var p:=pose(station+travel)
		if not clear_at(p):
			speed=0.;mode=&"yielding";_braking(true);return
		body.global_transform=p;station+=travel;wheel_travel+=travel;_roll(travel,_steer)
	mode=&"yielding" if _waiting else (&"returning" if complete else &"driving")
	if not complete and remaining<=.025 and not _waiting:
		speed=0.;served.append(plan.stops[_next].key);_dwell=plan.stops[_next].dwell;_next+=1
		mode=&"servicing";_braking(true)

func release()->void:
	skin.retire()
	if is_instance_valid(body):
		body.collision_layer=0;body.hide();body.queue_free()
	body=null

func snapshot()->Dictionary:
	return {"role":role,"dispatch":departure,"station":station,"speed":speed,"phase":mode,
		"near":near_model,"complete":complete,"served":served.duplicate()}
