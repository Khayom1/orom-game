extends SceneTree
## Physical car control and real live cockpit state across the entire phone order catalogue.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Instruments=preload("res://game/yozgand/district_live_instruments.gd")
var checked:=0
var failed:=0
func _initialize():run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checked+=1;if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label);return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func cabin_kind(car:RigidBody3D)->String:
	if car._art.has("bmw_cluster"):return "BMW"
	if car._art.has("instruments"):return "Astra"
	if car._art.get("corolla_needles",[]).size()==2:return "Corolla"
	if not car._art.get("live_panels",[]).is_empty():return "panel"
	return ""
func check_reading(car:RigidBody3D,kind:String,expected_on:bool)->void:
	car._refresh_bmw_cluster();car.sync_visual_wheels(.016)
	var speed:=Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
	var rpm:float=car.observed().engine_rpm
	match kind:
		"panel":
			var good:=true
			for n:MeshInstance3D in car._art.live_panels:
				var mat:=n.material_override as ShaderMaterial
				var displayed:float=mat.get_shader_parameter("speed_kmh")
				var ratio:float=mat.get_shader_parameter("rpm_ratio")
				good=good and absf(displayed-speed)<.03 and absf(ratio-(clampf(rpm/float(car._drivetrain.limiter_rpm),0.,1.) if expected_on else 0.))<.01 and bool(mat.get_shader_parameter("running"))==expected_on
				good=good and absf(float(mat.get_shader_parameter("fuel_ratio"))-float(car._view.fuel_gauge_bp)/10000.)<.001
			ck(good,car.model_key+" physical gauges have real speed, RPM, fuel and engine state")
		"BMW":
			ck(car._art.bmw_cluster.powered==expected_on and absf(float(car._art.bmw_cluster.kph)-speed)<1. and (car._art.bmw_cluster.rpm>0 if expected_on else car._art.bmw_cluster.rpm==0),car.model_key+" authentic live driver cluster")
		"Astra":
			ck(absf(car._art.instruments.NeedleSpeed.rotation.z-deg_to_rad(240.)*clampf(speed/220.,0.,1.))<.015,car.model_key+" existing native rotating speed needle")
		"Corolla":
			var needle:Node3D=car._art.corolla_needles[0]
			var b:=Basis(Instruments.NORMAL.normalized(),-deg_to_rad(240.*clampf(speed/220.,0.,1.)))
			ck(needle.basis.is_equal_approx(b) and car._art.corolla_needles[1].get_child(0).mesh.surface_get_array_index_len(0)==24,car.model_key+" original red source needles actually pivot")
		_:ck(false,car.model_key+" no live cabin")
func run()->void:
	var art:=Visual.new();var store:=Store.new(true)
	var ground:=StaticBody3D.new();var shape:=CollisionShape3D.new();var slab:=BoxShape3D.new();slab.size=Vector3(30.,1.,2000.);shape.shape=slab;ground.add_child(shape);ground.position.y=-.5;root.add_child(ground)
	for row:Dictionary in Orders.new().rows():
		var car:=Stage.new()
		if not ck(car.init_stage(row,art,store),str(row.model_key)+" actual source art and chassis"):car.free();continue
		car.position=Vector3(0.,car.get_spawn_origin_height_m()+.02,400.);car.collision_layer=16;car.collision_mask=1;car.road_query_mask=1;root.add_child(car)
		car.far_visual(false)
		var kind:=cabin_kind(car)
		if not ck(not kind.is_empty(),car.model_key+" near physical instrument cluster registered"):car.queue_free();await ticks(3);continue
		car.request_control(0.,1.,0.,true,0.);await ticks(100)
		car.begin_driver_range();await ticks(45)
		ck(car.driver_engine_running(),car.model_key+" real ignition/combustion starts")
		check_reading(car,kind,true)
		ck(car.set_driver_ignition(false),car.model_key+" ordinary stationary contact turns off")
		await ticks(50)
		ck(not car.driver_engine_running(),car.model_key+" engine state off");check_reading(car,kind,false)
		ck(car.set_driver_ignition(true),car.model_key+" ordinary contact turns on")
		await ticks(80)
		ck(car.driver_engine_running() and car.select_driver_range(1),car.model_key+" restart and real drive selection")
		car.request_control(1.,0.,0.,false,0.);await ticks(155)
		ck(car.get_longitudinal_speed_mps()>.45,car.model_key+" native driving readback")
		check_reading(car,kind,true)
		car.set_drive_lamps(2,true)
		if kind=="panel":
			ck(car._art.live_panels.all(func(n:MeshInstance3D)->bool:return n.material_override.get_shader_parameter("beam")==1.),car.model_key+" dashboard reads selected lamps")
		elif kind=="BMW":ck(car._art.bmw_cluster.lamps==2,car.model_key+" original dashboard reads selected lamps")
		car.far_visual(true)
		if kind!="BMW":ck(not car._art.has("live_panels") and not car._art.has("corolla_needles") and not car._art.has("instruments"),car.model_key+" detailed cabin released at far LOD")
		car.far_visual(false)
		ck(cabin_kind(car)==kind,car.model_key+" detailed live gauges restored")
		check_reading(car,kind,true)
		car.queue_free();await ticks(3)
	print("VEYLROAD_LIVE_CABIN ",checked-failed,"/",checked)
	quit(1 if failed else 0)
