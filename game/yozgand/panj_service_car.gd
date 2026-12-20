extends RefCounted
## A real, finite near-world vehicle. The guide is the same authored bypass as
## the civilian taxi. No peer ownership, seats, HUD, siren or AI pursuit.
const TimeTable := preload("res://game/yozgand/panj_service_timetable.gd")
const Driver := preload("res://game/character_visual.gd")
const GROUNDING := preload("res://game/yozgand/panj_service_contact.gdshader")
static var _contact_mesh:PlaneMesh
const SIZE := Vector3(1.73,1.29,4.14)
const UP := Vector3(0,.85,0)
const ACCEL := 1.22
const BRAKE := 2.75
const LATERAL_LIMIT := 1.8
const ROLL_RADIUS := .301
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
var _phase:=0.
var _steer:=0.
var complete:=false
var body:AnimatableBody3D
var shell:Node3D
var driver:Node3D
var near_model:=false
var _wheels:Array[Node3D]=[]
var _wheel_bases:Array[Basis]=[]
var _lamps:Array[MeshInstance3D]=[]
var _lamp_state:=false
var _probe:=PhysicsShapeQueryParameters3D.new()
var _shape:=BoxShape3D.new()
var _cross:=PhysicsShapeQueryParameters3D.new()
var _cross_shape:=BoxShape3D.new()
var cross_offsets:PackedFloat32Array

func pose(trip_station:float)->Transform3D:
	return guide._pose(plan.origin+trip_station)

func clear_at(p:Transform3D)->bool:
	_probe.transform=Transform3D(p.basis,p*UP)
	return guide.town.get_world_3d().direct_space_state.intersect_shape(_probe,1).is_empty()

func start(ref_guide:Node,key:StringName,w:Vector2i,route:Dictionary,crossings:PackedFloat32Array,at_start:bool=false)->bool:
	guide=ref_guide;role=key;spec=TimeTable.RUNS[key];plan=route;departure=w.x
	cross_offsets=crossings
	_shape.size=SIZE;_probe.shape=_shape;_probe.margin=.045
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
	var col:=CollisionShape3D.new();col.name="ServiceBody";col.shape=_shape;col.position=UP
	body.add_child(col);_probe.exclude=[body.get_rid()]
	if not set_detail(false):
		release()
		return false
	_decorate()
	_poll=.05 if key==&"clinic_transport" else .10
	return true

# Far schedule has no car node or collision. On first approach only, estimate
# elapsed station; after visibility, never jump through queues or people.
func _resolve_far(age:float)->void:
	var far:=TimeTable.virtual_trip(plan,float(spec.speed),age)
	station=far.s;_next=far.next;_dwell=far.wait;complete=far.complete
	for i in _next:served.append(plan.stops[i].key)

func set_detail(want_near:bool)->bool:
	if is_instance_valid(shell) and near_model==want_near:return true
	var visual:RefCounted=guide.visit.fleet.visual
	var shape:Node3D=visual._premium("opel_astra_g","premium_near" if want_near else "premium_far")
	if shape==null:return false
	if is_instance_valid(shell):
		shell.hide();shell.queue_free()
	shell=shape;shell.position.z=-.037;body.add_child(shell)
	near_model=want_near;_wheels.clear();_wheel_bases.clear()
	for mesh:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual._paint(mesh,"Enamel",str(spec.tint),false)
	if want_near:
		for label:String in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
			var part:=shell.find_child(label,true,false) as Node3D
			if is_instance_valid(part):_wheels.append(part);_wheel_bases.append(part.basis)
		_roll(0.,_steer)
		if not is_instance_valid(driver):
			driver=Driver.new();driver.name="ServiceDriver";driver.model_index=int(spec.driver_model)
			driver.position=Vector3(-.36,.446,.005)+Vector3(0,-.51,-.46)
			driver.rotation.y=PI
			driver.set_meta(&"actor_id",spec.driver_id);body.add_child(driver)
			if driver.ready_for_animation:driver.set_instant_vehicle_pose(true,true)
	elif is_instance_valid(driver):
		driver.hide();driver.queue_free();driver=null
	return true

static func attach_grounding(chassis:Node3D,offset_y:float)->void:
	if _contact_mesh==null:
		_contact_mesh=PlaneMesh.new();_contact_mesh.size=Vector2(2.32,4.46)
		var finish:=ShaderMaterial.new();finish.shader=GROUNDING;_contact_mesh.material=finish
	var patch:=MeshInstance3D.new();patch.name="GroundContactShade";patch.mesh=_contact_mesh
	patch.position.y=offset_y;patch.visibility_range_end=40.
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;chassis.add_child(patch)

func _decorate()->void:
	attach_grounding(body,.016 if role==&"western_shared_taxi" else .047)
	# Original door strip, Cyrillic lettering, four small wheel-safe extents;
	# never load another car texture or place a real-world emergency emblem.
	var ink:=StandardMaterial3D.new();ink.albedo_color=Color(spec.stripe);ink.roughness=.65
	var stripe:=BoxMesh.new();stripe.size=Vector3(.013,.092,1.48);stripe.material=ink
	for side:float in [-1.,1.]:
		var band:=MeshInstance3D.new();band.name="ServiceStripe";band.mesh=stripe
		band.position=Vector3(side*.843,.797,.08)
		band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(band)
		var text:=Label3D.new();text.text=str(spec.label);text.font_size=52
		text.pixel_size=.00144;text.outline_size=1;text.modulate=Color.WHITE
		text.position=Vector3(side*.852,.801,.06);text.rotation.y=side*PI*.5
		text.visibility_range_end=27.;text.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;body.add_child(text)
	# Brake indicators are unlit surfaces, not real lights: no new lights or shadows.
	var red:=StandardMaterial3D.new();red.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color=Color("#ff6551");var lens:=BoxMesh.new()
	lens.size=Vector3(.19,.048,.014);lens.material=red
	for side:float in [-1.,1.]:
		var m:=MeshInstance3D.new();m.mesh=lens;m.position=Vector3(side*.66,.74,2.004)
		m.visible=false;m.visibility_range_end=29.;m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(m);_lamps.append(m)

func _braking(on:bool)->void:
	if _lamp_state==on:return
	_lamp_state=on
	for m in _lamps:m.visible=on

func _roll(step:float,steer:float)->void:
	_phase=fmod(_phase+step/ROLL_RADIUS,TAU)
	for i in _wheels.size():
		_wheels[i].basis=(Basis(Vector3.UP,steer) if i<2 else Basis.IDENTITY)*Basis(Vector3.RIGHT,-_phase)*_wheel_bases[i]

func _approach_cap()->float:
	var current:=pose(station)
	var front:=pose(station+2.4)
	var theta:=(-current.basis.z).signed_angle_to(-front.basis.z,Vector3.UP)/2.4
	_steer=clampf(atan(2.61*theta),-.50,.50)
	return clampf(sqrt(LATERAL_LIMIT/maxf(.012,absf(theta))),1.3,float(spec.speed))

func _pedestrian_crossing_ahead()->float:
	# Look on both approaches to the actual crossing before entering. Someone
	# standing well down the sidewalk or behind us does not block the street.
	for original:float in cross_offsets:
		var dist:=fposmod(original-fposmod(float(plan.origin)+station,float(plan.length)),float(plan.length))
		if dist>9.2:continue
		var p:Transform3D=guide._pose(original)
		_cross.transform=Transform3D(p.basis,p*Vector3(0,.90,0))
		if not guide.town.get_world_3d().direct_space_state.intersect_shape(_cross,1).is_empty():
			return maxf(0.,dist-SIZE.z*.5-1.05)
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
	if is_instance_valid(body):
		body.collision_layer=0;body.hide();body.queue_free()
	body=null;shell=null;driver=null;_wheels.clear();_wheel_bases.clear();_lamps.clear()

func snapshot()->Dictionary:
	return {"role":role,"dispatch":departure,"station":station,"speed":speed,"phase":mode,
		"near":near_model,"complete":complete,"served":served.duplicate()}
