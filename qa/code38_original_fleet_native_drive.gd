extends SceneTree
## The three original phone catalogue families; real data and high-detail
## native art, no test art substitutions, flat-ground fixture only.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label);return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func run()->void:
	for model:String in ["opel_astra_g","toyota_corolla_s_2012","bmw_m5_cs"]:
		await run_model(model)
	print("ORIGINAL_FLEET_NATIVE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
func run_model(model:String)->void:
	var order:=Orders.new();var visual:=Visual.new();var condition:=Condition.new(true);var car:=Stage.new()
	if not ck(car.init_stage(order._row_for(model),visual,condition),model+" actual order row, native chassis and art"):
		car.free();return
	var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var slab:=BoxShape3D.new();slab.size=Vector3(220,1,1500);shape.shape=slab;floor.add_child(shape);floor.position.y=-.5;root.add_child(floor)
	car.position=Vector3(0,car.get_spawn_origin_height_m()+.02,200);car.collision_layer=16;car.collision_mask=1;car.road_query_mask=1;root.add_child(car)
	car.far_visual(false)
	ck(car.has_near_visual() and car._art.rolls.size()==4 and car._art.rolls.all(func(n:Node3D)->bool:return n.get_child_count()>0),model+" real detailed car/four native wheel assemblies")
	car.request_control(0.,1.,0.,true,0.);await ticks(100)
	ck(car.observed().contact_count==4 and car.observed().hold.is_empty(),model+" stable four wheel ground contact")
	car.begin_driver_range();await ticks(30);ck(car.select_driver_range(1),model+" stationary P to D")
	var start:=car.global_position
	car.request_control(1.,0.,0.,false,0.)
	var peak:=0.
	for i in 240:
		await physics_frame;peak=maxf(peak,car.get_longitudinal_speed_mps())
	ck(peak>5. and car.global_position.distance_to(start)>5. and car.observed().hold.is_empty(),model+" actual forward physics")
	ck(not car.select_driver_range(-1),model+" rejects unsafe gear reversal")
	var facing:=car.global_basis.z
	car.request_control(.28,0.,.32,false,0.)
	await ticks(50)
	ck(absf(facing.signed_angle_to(car.global_basis.z,Vector3.UP))>.025 and car.global_basis.y.dot(Vector3.UP)>.7,model+" physical steering and upright chassis")
	car.request_control(0.,1.,0.,false,0.)
	await ticks(300)
	ck(absf(car.get_longitudinal_speed_mps())<.3 and car.linear_velocity.length()<.45,model+" real service brake")
	ck(car.select_driver_range(-1),model+" stationary reverse permitted")
	car.request_control(-.55,0.,0.,false,0.)
	await ticks(160)
	ck(car.get_longitudinal_speed_mps()<-.5 and car.observed().hold.is_empty(),model+" physically reverses")
	car.sync_visual_wheels(.016)
	ck(absf(car._art.rolls[0].rotation.x)>.0001,model+" wheel animation uses solver telemetry")
	print("NATIVE_METRIC ",model," forward_peak_kmh=",peak*3.6," reverse_mps=",car.get_longitudinal_speed_mps())
	car.queue_free();floor.queue_free();await ticks(3)
