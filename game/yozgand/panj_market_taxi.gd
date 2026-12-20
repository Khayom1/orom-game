extends Node
## One civilian taxi in Solo. Real routes are the two authored public carriageways,
## not the bazaar's pedestrian spine. No changes to playable vehicles, HUD, seats,
## district time, networking, payment or saves.
const Rural:=preload("res://game/rural_layout.gd")
const Day:=preload("res://game/yozgand/market_day.gd")
const Driver:=preload("res://game/character_visual.gd")
const ServiceTraffic := preload("res://game/yozgand/panj_service_traffic.gd")
const MODEL:="opel_astra_g"
const MAX_SPEED:=3.35
const ACCEL:=1.25
const BRAKE:=2.6
const BASE_DWELL:=7.
const STOP_DWELL:=9.
const CENTRE:=Vector3(0,0,-45)
const HULL:=Vector3(1.70,1.27,4.11)
const HULL_UP:=Vector3(0,.85,0)
const CLOSE_RAD:=108.
const FAR_RAD:=132.
var visit:CanvasLayer
var clock:RefCounted
var town:Node3D
var body:AnimatableBody3D
var driver:Node3D
var shell:Node3D
var mode:StringName=&"closed"
var station:=0.
var speed:=0.
var service_stops:=0
var loop_length:=0.
var road:=Curve3D.new()
var second_stop:=0.
var deployment_count:=0
var _dwell:=0.
var _target:=0.
var _dispatch:=-1
var _second_served:=false
var _in_service:=false
var _scan:=0.
var _hull:=BoxShape3D.new()
var _probe:=PhysicsShapeQueryParameters3D.new()
var _next_poll:=0.
var _blocked:=false
var _detail:=false
var _wheels:Array[Node3D]=[]
var _phase:=0.
var _wheel_rest:Array[Basis]=[]
var wheel_travel:=0.

func setup(s:CanvasLayer,day:RefCounted)->void:
	visit=s
	clock=day
	_hull.size=HULL
	_probe.shape=_hull
	_probe.collision_mask=1|2|4|8|16
	_probe.margin=.035
	town=visit.world.panj
	_build_path()
	var service:=ServiceTraffic.new()
	service.name="PanjServiceTraffic"
	add_child(service)
	service.setup(self)
	var village:=preload("res://game/yozgand/west_shared_taxi.gd").new()
	village.name="WestSharedTaxi"
	add_child(village)
	village.setup(visit,clock)

func _build_path()->void:
	var east:Array=Rural.CHASHMASOR_STREETS[1].points
	var west:Array=Rural.CHASHMASOR_STREETS[0].points
	# Start at the east stand; circle via the south junction, return via the north.
	# Rounded corners stay within the asphalt strip, not a U-turn on a footpath.
	var knots:=PackedVector3Array()
	for i in range(5,east.size()):knots.append(east[i]-town.LEGACY_ARRIVAL)
	for i in range(west.size()-2,-1,-1):knots.append(west[i]-town.LEGACY_ARRIVAL)
	for i in range(1,5):knots.append(east[i]-town.LEGACY_ARRIVAL)
	for _pass in 2:
		var next:=PackedVector3Array()
		for i in knots.size():
			var a:=knots[i];var b:=knots[(i+1)%knots.size()]
			next.append(a.lerp(b,.24));next.append(a.lerp(b,.76))
		knots=next
	road.bake_interval=.28
	for p:Vector3 in knots:road.add_point(p)
	road.add_point(knots[0])
	loop_length=road.get_baked_length()
	second_stop=road.get_closest_offset(Vector3(-13.05,0,-34.5))

func _pose(s:float)->Transform3D:
	var a:=road.sample_baked(fposmod(s,loop_length))
	var back:=road.sample_baked(fposmod(s-.58,loop_length))
	var ahead:=road.sample_baked(fposmod(s+.58,loop_length))
	return town.global_transform*Transform3D(Basis.looking_at((ahead-back).normalized(),Vector3.UP),a+Vector3.UP*.025)

func _clear(pose:Transform3D)->bool:
	_probe.transform=Transform3D(pose.basis,pose*HULL_UP)
	return town.get_world_3d().direct_space_state.intersect_shape(_probe,1).is_empty()

func _service_window(minute:int)->Vector2i:
	return Day.taxi_service_window(minute)

func _physics_process(dt:float)->void:
	if not is_instance_valid(visit) or not is_instance_valid(town) or not visit.active():return
	if visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open:return
	_scan-=dt
	if _scan<=0:
		_scan=.32
		if not town.built:return
		var dist:float=visit.visitor.global_position.distance_to(town.to_global(CENTRE))
		if is_instance_valid(body) and dist>FAR_RAD:
			_release()
		elif is_instance_valid(body):
			var range_to_taxi:float=visit.visitor.global_position.distance_to(body.global_position)
			# Finish a delayed live loop even after closing. A parked taxi
			# only streams out of view; never pop out beside a waiting player.
			if not _in_service and _service_window(clock.now()).x<0 and range_to_taxi>19.:
				var director:Node=visit.world.get_node_or_null("DistrictMarketLife")
				if not is_instance_valid(director) or not director._watched(body.global_position):
					_release()
					return
			if range_to_taxi<19. and not _detail:_set_model(true)
			elif range_to_taxi>26. and _detail:_set_model(false)
		elif not is_instance_valid(body) and dist<CLOSE_RAD:
			var w:=_service_window(clock.now())
			if w.x>=0:_mount(w)
	if not is_instance_valid(body):return
	var window:=_service_window(clock.now())
	if not _in_service:
		if window.x<0:mode=&"closed";return
		if window.x<=_dispatch:mode=&"waiting";return
		_dispatch=window.x;_second_served=false;_in_service=true;_dwell=BASE_DWELL
		station=0.;_target=second_stop
	if _dwell>0:
		_dwell=maxf(0.,_dwell-dt);mode=&"waiting";return
	var remaining:=maxf(_target-station,0.)
	var target_speed:=minf(MAX_SPEED,sqrt(2.*BRAKE*remaining))
	_next_poll-=dt
	if _next_poll<=0:
		_next_poll=.12
		# Conservative forward occupancy: hull length plus braking space and margin.
		# The near check handles someone stepping out directly beside the bonnet.
		var lead:=clampf(.9+speed*.25+speed*speed/(2.*BRAKE),.9,4.2)
		_blocked=not _clear(_pose(station+lead)) or not _clear(_pose(station+lead*.47))
	speed=move_toward(speed,0. if _blocked else target_speed,(BRAKE if _blocked or speed>target_speed else ACCEL)*dt)
	var step:=minf(speed*dt,remaining)
	if step>.00001:
		var pose:=_pose(station+step)
		if not _clear(pose):
			_blocked=true;speed=0.;mode=&"yielding";return
		body.global_transform=pose
		station+=step
		wheel_travel+=step
		_phase=fmod(_phase+step/.301,TAU)
		var face_a:Vector3=-pose.basis.z
		var face_b:Vector3=-_pose(station+1.4).basis.z
		var steering:=clampf(atan(2.61*face_a.signed_angle_to(face_b,Vector3.UP)/1.4),-.51,.51)
		for i in _wheels.size():
			_wheels[i].basis=(Basis(Vector3.UP,steering) if i<2 else Basis.IDENTITY)*Basis(Vector3.RIGHT,-_phase)*_wheel_rest[i]
	mode=&"yielding" if _blocked else &"driving"
	if remaining<.025 and not _blocked:
		speed=0.;service_stops+=1;mode=&"waiting"
		if not _second_served:
			_dwell=STOP_DWELL;_second_served=true;_target=loop_length
		else:_in_service=false

func _mount(w:Vector2i)->void:
	if visit.fleet.visual==null or clock.dispatcher_present():return
	# Resolve the coarse schedule when far away; never jump a visible taxi forward
	# because it spent time waiting for the player, a shopper, or another vehicle.
	var age:=float(w.y)
	var rough_leg:=second_stop/MAX_SPEED+2.
	var second_end:=BASE_DWELL+rough_leg+STOP_DWELL
	var nominal_end:=second_end+(loop_length-second_stop)/MAX_SPEED+2.
	_dispatch=w.x;_second_served=false;_dwell=0.;station=0.;speed=0.
	_in_service=age<nominal_end
	if age<BASE_DWELL:_dwell=BASE_DWELL-age
	elif age<BASE_DWELL+rough_leg:station=clampf((age-BASE_DWELL)*second_stop/rough_leg,0.,second_stop)
	elif age<second_end:station=second_stop;_second_served=true;_dwell=second_end-age
	elif _in_service:station=lerpf(second_stop,loop_length,(age-second_end)/(nominal_end-second_end));_second_served=true
	_target=loop_length if _second_served else second_stop
	var pose:=_pose(station)
	if not _clear(pose):return

	body=AnimatableBody3D.new()
	body.name="MarketRouteTaxi";body.sync_to_physics=false
	body.collision_layer=16;body.collision_mask=0
	town.add_child(body);body.global_transform=pose
	body.set_meta(&"impact_material",&"metal")
	preload("res://game/yozgand/panj_service_car.gd").attach_grounding(body,.047)
	var c:=CollisionShape3D.new();c.name="TaxiBody";c.shape=_hull;c.position=HULL_UP;body.add_child(c)
	_probe.exclude=[body.get_rid()]
	if not _set_model(visit.visitor.global_position.distance_to(body.global_position)<19.):
		_release()
		return
	driver=Driver.new();driver.name="BusDispatcher";driver.model_index=Day.BUS_DISPATCHER_MODEL
	driver.set_meta(&"actor_id",Day.BUS_DISPATCHER)
	driver.set_meta(&"district_job",Day.BUS_DISPATCHER)
	driver.set_meta(&"market_duty",&"taxi_shift")
	driver.position=Vector3(-.36,.446,.005)+Vector3(0,-.51,-.46)
	driver.rotation.y=PI
	body.add_child(driver)
	if not driver.ready_for_animation:
		_release()
		return
	driver.set_instant_vehicle_pose(true,true)
	clock.set_dispatcher_body(driver)
	var roof:=MeshInstance3D.new();roof.name="TaxiSign"
	var box:=BoxMesh.new();box.size=Vector3(.48,.15,.18);roof.mesh=box
	var tint:=StandardMaterial3D.new();tint.albedo_color=Color("#d5ac43");tint.roughness=.72
	roof.material_override=tint;roof.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.position=Vector3(0,1.485,-.10);body.add_child(roof)
	for side:float in [-1.,1.]:
		var label:=Label3D.new();label.text="ТАКСӢ";label.font_size=68;label.pixel_size=.0016
		label.outline_size=0;label.modulate=Color("#201b13");label.position.z=side*.092
		if side<0:label.rotation.y=PI
		roof.add_child(label)
	_next_poll=0.;_blocked=false;deployment_count+=1

# At a stand use the same detailed Astra and its four genuine authored wheel pivots.
# On exiting the near radius discard the whole close mesh; depot parking and the
# civilian reuse the same decoded PackedScene cache, not another packaged model.
func _set_model(near_model:bool)->bool:
	var model:Node3D=visit.fleet.visual._premium(MODEL,"premium_near" if near_model else "premium_far")
	if model==null:return false
	if is_instance_valid(shell):
		shell.hide()
		shell.queue_free()
	shell=model;shell.position.z-=.037;body.add_child(shell)
	_detail=near_model;_wheels.clear();_wheel_rest.clear()
	for mesh:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if near_model:
		for part:String in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
			var node:=shell.find_child(part,true,false) as Node3D
			if is_instance_valid(node):_wheels.append(node);_wheel_rest.append(node.basis)
	return true

func _release()->void:
	_probe.exclude=[]
	body.queue_free();body=null;driver=null;shell=null
	_wheels.clear();_wheel_rest.clear();speed=0.;mode=&"closed"
