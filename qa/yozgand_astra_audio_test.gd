extends SceneTree
## Native district and native physics/audio event checks. Fixtures are not
## installed in the village and do not create synthetic damage or collisions.
const S=preload("res://game/yozgand/district_vehicle_sound.gd")
const Car=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Registry=preload("res://game/yozgand/district_fleet_roster.json")
var checks:=0
var errors:=0
func _initialize()->void:run.call_deferred()
func require(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("ASTRA_AUDIO_FAIL ",why)
func ticks(n:int)->void:
	for i in n:await physics_frame
func box(where:Node,at:Vector3,size:Vector3,title:String)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.name=title
	body.position=at
	var hull:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size;hull.shape=shape
	body.add_child(hull)
	where.add_child(body)
	return body
func hit_material(kind:StringName,title:String,n:float)->void:
	var vp:=SubViewport.new()
	vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var room:=Node3D.new();vp.add_child(room)
	box(room,Vector3(0,-.18,0),Vector3(50,.36,50),"EarthFloor")
	var wall_z:=-4.1 if n>2. else -2.36
	var wall:=box(room,Vector3(0,1.2,wall_z),Vector3(15,2.4,.23),title)
	require(S.material_of(wall,0)==kind,"shape-to-material "+str(kind))
	var car:=Car.new()
	require(car.init_stage(Registry.data.vehicles[0],Visual.new(),Condition.new()),"authored Astra physical fixture")
	car.position=Vector3(0,car.get_spawn_origin_height_m()+.02,0)
	car.collision_layer=16;car.collision_mask=1|16;car.road_query_mask=1
	room.add_child(car)
	var sound:=S.new();car.add_child(sound);sound.setup(car,func(_p:Vector3)->StringName:return &"paving")
	car.set_process(false)
	car.request_control(0.,0.,0.,false,0.)
	await ticks(5)
	car.linear_velocity=Vector3(0.,0.,-n)
	var touched:=false
	for i in (100 if n>2. else 180):
		await ticks(1)
		touched=touched or int(car.get_telemetry().get("hull_contacts",0))>0
	var report:=sound.diagnostic()
	if n>2.:
		require(touched and report.events.get("impact_"+str(kind),0)==1 and report.hits.get("material")==kind, "one real "+str(kind)+" impact, not repeated scraping: "+str(report.hits)+" events "+str(report.events))
	else:
		require(touched and report.hits.is_empty(),"low-speed touch never produces a hard impact; end: "+str(car.global_position))
	sound.set_enabled(false)
	vp.queue_free()
	await process_frame
	await process_frame

func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	await process_frame
	await process_frame
	await ticks(52)
	if current_scene==null:quit(2);return
	var s:CanvasLayer=current_scene.session
	var fleet:Node3D=s.fleet
	if fleet==null or fleet.cars.size()!=2 or fleet.car_sound==null:quit(3);return
	var source:Node3D=fleet.car_sound
	require(int(source.diagnostic().asset_voices)==15,"complete actual vehicle bank")
	require(source.diagnostic().events.is_empty(),"parked unoccupied engine and tires stay quiet")
	require(not source.is_processing(),"parked vehicle does no per-frame sound mixing")
	var wood:=s.world.get_node("CivicDestinations/bus/Solids/C13") as CollisionShape3D
	var metal:=s.world.get_node("CivicDestinations/power/Static/Hull9") as CollisionShape3D
	require(S.material_of(wood)==&"wood" and S.material_of(metal)==&"metal","existing playable cedar bench and power mesh fence are properly tagged")
	var car:RigidBody3D=fleet.cars[0];var p:CharacterBody3D=s.visitor
	var parked:=car.global_position
	p.global_position=fleet.door_position(car,1)+Vector3.UP*.045
	p.last_safe_position=p.global_position
	await ticks(6)
	s.visit_controls.action_requested.emit(&"district_vehicle_enter")
	await ticks(8)
	require(fleet.aboard and not fleet.is_driver(),"passenger is not driver")
	s.visit_controls.action_requested.emit(&"horn")
	await ticks(6)
	require(source.diagnostic().events.get("door_close",0)==1 and not source.diagnostic().events.has("horn") and not source.diagnostic().events.has("engine_start") and car.global_position.is_equal_approx(parked),"door cue is real; stationary passenger cannot start or sound horn")
	s.visit_controls.action_requested.emit(&"exit_vehicle")
	await ticks(6)
	require(not fleet.aboard and source.diagnostic().events.get("door_open",0)==1,"exit cue synced to actual successful exit")
	p.global_position=fleet.door_position(car,0)+Vector3.UP*.045;p.last_safe_position=p.global_position
	await ticks(7)
	s.visit_controls.action_requested.emit(&"district_vehicle_enter")
	await ticks(15)
	s.visit_controls.action_requested.emit(&"horn")
	s.visit_controls.action_requested.emit(&"horn")
	require(fleet.is_driver() and source.diagnostic().events.get("horn",0)==1,"driver horn, no duplicate repeat")
	s.visit_controls.keyboard_keys[KEY_W]=true
	var max_speed:=0.
	var moving_mix:=false
	for _i in 148:
		await ticks(1)
		max_speed=maxf(max_speed,car.linear_velocity.length())
		var mix:Dictionary=source.diagnostic().mix
		if maxf(float(mix.get("tire_gravel",-65.)),float(mix.get("tire_asphalt",-65.)))>-53.:
			moving_mix=true
	s.visit_controls.keyboard_keys.erase(KEY_W)
	var e:Dictionary=source.diagnostic().events
	require(max_speed>.65 and moving_mix and e.get("engine_start",0)==1,"real accelerating vehicle supplies engine/grounded tire mix")
	var mute:=s.options_rows.get_node("DistrictAudio") as Button
	mute.button_pressed=false
	require(not source.is_audible(),"same district mute includes the Astra")
	var before_horn:int=e.get("horn",0)
	await ticks(42)
	s.visit_controls.action_requested.emit(&"horn")
	require(source.diagnostic().events.get("horn",0)==before_horn,"muted horn emits no sound")
	current_scene.queue_free()
	await process_frame
	await process_frame
	await hit_material(&"metal","SteelFence",5.1)
	await hit_material(&"wood","TimberBeam",5.1)
	await hit_material(&"masonry","BrickWall",5.1)
	await hit_material(&"earth","EarthBank",5.1)
	await hit_material(&"metal","SteelFence",.30)
	print("YOZGAND_ASTRA_AUDIO ",checks-errors,"/",checks)
	quit(1 if errors else 0)
