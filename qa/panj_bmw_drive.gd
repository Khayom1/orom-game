extends SceneTree
## Exercises the shipped stage chassis, actual imported BMW, physical support,
## wheel animation, throttle, brakes and declared limits without a phone.
const BMW := preload("res://game/yozgand/bmw_m5_cs.gd")
const Catalog := preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Vehicle := preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual := preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store := preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
var tests:=0
var fails:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	tests+=1
	if not ok:fails+=1;printerr("BMW_FAIL ",label)
	else:print("BMW_PASS ",label)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame

func run()->void:
	var art:=Visual.new();var store:=Store.new(true)
	var c:=Vehicle.new()
	if not ck(c.init_stage(BMW.ROW,art,store),"real glTF, factory trim and condition are all attachable"):
		c.free();quit(2);return
	var s:Dictionary=c.get_vehicle_spec()
	ck(s.mass==1825. and s.wb==2.982 and c._drivetrain.gear_ratios.size()==8 and c._drivetrain.power_kw==467. and c._drivetrain.peak_torque_nm==750.,"real model factory anchors and eight gears")
	ck(c.get_driven_wheel_shares()==PackedFloat64Array([.25,.25,.25,.25]),"all wheel propulsion; fixed split game calibration")
	ck(c.get_node("LowerCollision") is CollisionShape3D and c.get_node("UpperCollision") is CollisionShape3D,"actual native chassis hulls")
	var ground:=StaticBody3D.new()
	var support:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(28.,2.,1600.);support.shape=box;ground.add_child(support)
	ground.position.y=-1.;root.add_child(ground)
	c.position=Vector3(0,s.cg+.02,200.);root.add_child(c)
	c.collision_layer=16;c.collision_mask=1;c.road_query_mask=1
	c.far_visual(false)
	ck(c.has_near_visual() and c._art.near.size()==5 and c._art.far.is_empty(),"one body and four wheel hierarchies, not a duplicate")
	for i in 4:
		var pivot:Node3D=c._art.rolls[i].get_child(0)
		ck(str(pivot.name)==BMW.WHEEL_NAMES[i] and pivot.position.length()<.0001,"mapped native roll node "+BMW.WHEEL_NAMES[i])
	var body=c._art.bmw_body
	for i in 4:c.far_visual(true);c.far_visual(false)
	ck(is_instance_valid(body) and c._art.bmw_body==body,"interest transitions retain one native model")
	c.set_drive_lamps(1,false)
	ck(c._art.bmw_lamp_materials.size()>=2,"self-lit optics use the actual model's material slots")
	c.request_control(0.,1.,0.,true,0.);await ticks(100)
	ck(c.observed().contact_count==4 and c.observed().hold.is_empty(),"all wheels stand on real physical ground")
	c.request_control(1.,0.,0.,false,0.)
	var peak:=0.;var gears:={}
	for i in 420:
		await physics_frame
		var obs:Dictionary=c.observed()
		peak=maxf(peak,obs.forward_speed_m_s)
		gears[obs.gear]=true
		if not obs.hold.is_empty():break
	ck(peak>10. and c.observed().hold.is_empty(),"actual acceleration and no solver safety hold: "+str(peak))
	ck(gears.size()>1,"actual gearbox changes under throttle")
	c.sync_visual_wheels(.016)
	ck(absf(c._art.rolls[0].rotation.x)>0.01,"native wheel spin fed by actual physics telemetry")
	c.request_control(0.,1.,0.,false,0.)
	await ticks(250)
	ck(absf(c.get_longitudinal_speed_mps())<1.2 and c.observed().engine_running,"service brake stops without throwing the motor to dead state")
	print("PANJ_BMW_TEST ",tests-fails,"/",tests," speed_peak_kmh=",peak*3.6," gears=",gears.keys()," engine=",Engine.get_version_info().string)
	c.queue_free();ground.queue_free();await process_frame
	quit(1 if fails else 0)
