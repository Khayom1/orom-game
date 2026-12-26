extends SceneTree
## Native road-art conversion only: no APK or physical Android benchmark.
const Nexia=preload("res://game/yozgand/district_nexia_player.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Registry=preload("res://game/yozgand/district_seat_registry.gd")
const Constraint=preload("res://game/yozgand/chassis_seat_constraint.gd")
const Orders=preload("res://game/yozgand/district_car_orders.gd")
var checked:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checked+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label);return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func run()->void:
	var visual:=Visual.new();var store:=Condition.new(true);var vehicle:=Stage.new()
	var order:=Orders.new()
	ck(Nexia.available() and order._row_for(Nexia.MODEL)==Nexia.ROW,"actual sourced model in private order catalogue")
	ck(absf(Catalog.get_spec(Nexia.MODEL).wb-2.520)<.00001,"unchanged named original trim calibration")
	if not ck(vehicle.init_stage(Nexia.ROW,visual,store),"actual imported far vehicle and native powertrain attach"):
		vehicle.free();quit(1);return
	var ground:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30,1,1600);shape.shape=box;ground.add_child(shape);ground.position.y=-.5;root.add_child(ground)
	vehicle.position=Vector3(0,vehicle.get_spawn_origin_height_m()+.02,200);vehicle.collision_layer=16;vehicle.collision_mask=1;vehicle.road_query_mask=1;root.add_child(vehicle)
	var spec:=vehicle.get_vehicle_spec()
	ck(absf(spec.wb-Nexia.WB)<.00001 and spec.track==Nexia.TRACK and absf(spec.radius-Nexia.RADIUS)<.00001,"stage tire and axle align measured source mesh")
	ck(vehicle.get_driven_wheel_shares()==PackedFloat64Array([.5,.5,0.,0.]),"front drive uses real solver not an NPC path")
	for j in 3:
		vehicle.far_visual(false)
		if not ck(vehicle.has_near_visual() and vehicle._art.near.size()==5 and vehicle._art.far.is_empty(),"real near body and four independent wheels, no doubled LOD "+str(j)):
			quit(1);return
		for i in 4:
			var w:Node3D=vehicle._art.rolls[i].get_node_or_null(Nexia.WHEELS[i]);ck(is_instance_valid(w) and w.position.length()<.0001,"wheel pivots centred on real native roll "+Nexia.WHEELS[i])
		vehicle.far_visual(true);ck(vehicle._art.far.size()==1 and vehicle._art.near.is_empty(),"single baked far body when parked")
	vehicle.far_visual(false);Registry.register(vehicle,Nexia.SEATS)
	ck(Registry.capacity(vehicle)==1 and Registry.exit_candidates(vehicle,0,false,true)==[0],"no fabricated passenger sockets")
	var feet:=Constraint.foot_points(vehicle,0,Registry.local(vehicle,0));ck(feet.size()==2,"driver uses dedicated real source foot anchors")
	vehicle.request_control(0.,1.,0.,true,0.);await ticks(120)
	ck(vehicle.observed().contact_count==4 and vehicle.observed().hold.is_empty(),"four grounded tires")
	vehicle.begin_driver_range();await ticks(30);ck(vehicle.select_driver_range(1),"real native range selection")
	vehicle.request_control(1.,0.,0.,false,0.)
	var peak:=0.
	for i in 360:
		await physics_frame;peak=maxf(peak,vehicle.get_longitudinal_speed_mps())
	ck(peak>7. and vehicle.observed().hold.is_empty(),"native forward driving speed "+str(peak))
	ck(not vehicle.select_driver_range(-1),"moving vehicle refuses reverse")
	vehicle.sync_visual_wheels(.016);ck(absf(vehicle._art.rolls[0].rotation.x)>.0001,"actual wheel rotates from solver telemetry")
	vehicle.request_control(0.,1.,0.,false,0.);await ticks(330)
	ck(absf(vehicle.get_longitudinal_speed_mps())<.3,"native brake brings car to stop")
	ck(vehicle.select_driver_range(-1),"native stationary reverse admitted")
	vehicle.request_control(-1.,0.,0.,false,0.);await ticks(200)
	ck(vehicle.get_longitudinal_speed_mps() < -.8,"native drives in reverse")
	print("NEXIA_NATIVE ",checked-failed,"/",checked," passed (not full-world or Android)");quit(0 if failed==0 else 1)
