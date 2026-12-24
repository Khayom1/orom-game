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
	var art:=Visual.new();var store:=Store.new(true);var c:=Vehicle.new()
	if not ck(c.init_stage(BMW.ROW,art,store),"stock M5 drivetrain / glTF loaded"):quit(2);return
	var ground:=StaticBody3D.new();var col:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(40.,2.,1600.);col.shape=box;ground.add_child(col);ground.position.y=-1.;root.add_child(ground)
	c.position=Vector3(0,c.get_vehicle_spec().cg+.03,200.);root.add_child(c);c.collision_layer=16;c.collision_mask=1;c.road_query_mask=1;c.far_visual(false)
	var dash:MeshInstance3D=c._art.bmw_cluster
	ck(dash.get_parent()==c._art.bmw_body and dash.mesh is QuadMesh and not dash.powered,"physical driver panel powered down at construction")
	var sound:=preload("res://game/yozgand/district_vehicle_sound.gd").new()
	c.add_child(sound);sound.setup(c,func(_p:Vector3)->StringName:return &"asphalt")
	AudioServer.add_bus();var idx:=AudioServer.bus_count-1;AudioServer.set_bus_name(idx,"BMWRoadTest")
	sound.set_exterior_bus(&"BMWRoadTest");sound.boarded(0,c.global_position)
	c.request_control(0.,1.,0.,true,0.);await ticks(130)
	ck(dash.powered and dash.kph==0 and dash.rpm>450 and absf(dash.rpm-c.observed().engine_rpm)<90,"idle: 0 km/h, lit, real RPM "+str(dash.rpm))
	var idle:AudioStreamPlayer3D=sound._players.engine_idle
	var top:AudioStreamPlayer3D=sound._players.engine_load
	ck(idle.playing and idle.bus==&"BMWRoadTest" and sound.diagnostic().events.get("engine_start",0)==1,"one recorded start and running idle routed to road bus")
	var min_pitch:=3.;var max_pitch:=0.;var peak:=0;var peak_rpm:=0;var gears:={};var error:=0.;var rpm_err:=0.;var moving_ticks:=0
	c.request_control(1.,0.,0.,false,0.)
	for i in 460:
		await physics_frame
		var obs:Dictionary=c.observed()
		peak=maxi(peak,dash.kph);peak_rpm=maxi(peak_rpm,dash.rpm);gears[dash.gear]=true
		if top.playing and sound._mix.engine_load> -32.:min_pitch=minf(min_pitch,top.pitch_scale);max_pitch=maxf(max_pitch,top.pitch_scale)
		if i>100 and i%30==0:
			c._refresh_bmw_cluster()
			error=maxf(error,absf(dash.kph-Vector2(c.linear_velocity.x,c.linear_velocity.z).length()*3.6))
			rpm_err=maxf(rpm_err,absf(dash.rpm-obs.engine_rpm));moving_ticks+=1
	ck(peak>50 and peak_rpm>2500 and gears.size()>=3 and moving_ticks>=8 and error<=.51 and rpm_err<=25.1,"speed from body, RPM/gear from drivetrain: peak %d km/h, %d RPM; gears %s; errors %.3f km/h/%.1f RPM"%[peak,peak_rpm,str(gears.keys()),error,rpm_err])
	ck(max_pitch-min_pitch>.075 and top.playing,"bundled engine load layer moves in pitch %.3f to %.3f"%[min_pitch,max_pitch])
	AudioServer.set_bus_volume_db(idx,-20.);var check:=float(sound._mix.engine_load)
	sound._process(.016);ck(float(sound._mix.engine_load)-check>5. and top.bus==&"BMWRoadTest","cabin engine gain compensation preserves same filtered bus")
	c.set_drive_lamps(2,true);c.request_control(0.,1.,0.,false,0.);await ticks(180)
	c._refresh_bmw_cluster()
	ck(dash.lamps==2 and dash.braking and dash.kph<peak,"actual high beam, service brake and falling road speed")
	var roll:float=c._art.rolls[0].rotation.x;c.sync_visual_wheels(.19)
	ck(is_instance_valid(dash.panel) and dash.panel.get_shader_parameter("kph")==float(dash.kph),"real shader receives screen speed even in a long frame")
	c.freeze=true;c._refresh_bmw_cluster();sound.left(c.global_position);await ticks(160)
	ck(not dash.powered and dash.rpm==0 and not top.playing and not idle.playing,"shut down after parking and fade existing loops")
	c.queue_free();ground.queue_free();await process_frame
	AudioServer.remove_bus(idx);print("BMW_DASH_RESULT ",tests-fails,"/",tests)
	quit(1 if fails else 0)
