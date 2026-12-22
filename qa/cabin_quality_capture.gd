extends SceneTree
## Actual main-scene context entry, driven speed and daylight/night instruments.
## One disclosed player approach and time-of-day staging; no car/needle posing,
## no hidden steering/hand meshes, no audio/performance certification.
const Scene=preload("res://game/main.tscn")
const Proof=preload("res://qa/cabin_quality_test.gd")
var game:Node3D
var car:RigidBody3D
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var sources:Dictionary={}

func _initialize()->void:run.call_deferred()
func ticks(count:int)->void:
	for i in count:await physics_frame
	await process_frame
func check(label:String,ok:bool,detail:Variant=null)->bool:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in Proof.SOURCES+["game/main.gd","game/product_world.gd","game/character_visual.gd","game/atmosphere.gd","qa/cabin_quality_capture.gd"]:
		result[path]=FileAccess.get_sha256("res://"+path)
	return result
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func hour(value:float)->void:
	game.climate.elapsed_seconds=(value-game.Climate.START_HOUR)*60.0
	game._update_climate(0.0)
func luminance(color:Color)->float:return color.r*.2126+color.g*.7152+color.b*.0722
func patch_pixels(image:Image,point:Vector2,radius:int)->Dictionary:
	var values:Array[float]=[];var warm:=0
	var inside:=Rect2(Vector2.ZERO,Vector2(image.get_size())).has_point(point)
	if inside:
		for y in range(maxi(0,int(point.y)-radius),mini(image.get_height(),int(point.y)+radius+1)):
			for x in range(maxi(0,int(point.x)-radius),mini(image.get_width(),int(point.x)+radius+1)):
				var color:=image.get_pixel(x,y);values.append(luminance(color))
				if color.r>color.g*1.08 and color.r>color.b*1.15 and luminance(color)>.15:warm+=1
	values.sort()
	return {"pixel":point,"inside":inside,"samples":values.size(),"median":values[values.size()/2] if not values.is_empty() else 0.0,"maximum":values[-1] if not values.is_empty() else 0.0,"warm_skin_pixels":warm}
func driver_skin_state(camera:Camera3D)->Dictionary:
	var avatar=game.player.avatar
	var rig:Skeleton3D=avatar.arms_skeleton
	var state:={"ready":false,"first_person":avatar._first_person,"drive_weight":avatar._drive_weight,"wrists":[],"skin_pixels":[]}
	if rig==null or avatar.arms==null:return state
	state.visible=avatar.arms.is_visible_in_tree()
	var targets:Array[Vector3]=car.steering_hand_targets()
	var contacts:=true
	for i in 2:
		var side:String=["R","L"][i]
		var hand_id:int=rig.find_bone("Bip01 "+side+" Hand")
		var elbow_id:int=rig.find_bone("Bip01 "+side+" Forearm")
		if hand_id<0 or elbow_id<0:return state
		var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(hand_id).origin
		var elbow:Vector3=rig.global_transform*rig.get_bone_global_pose(elbow_id).origin
		var error:float=hand.distance_to(targets[i])
		contacts=contacts and error<.035 and not camera.is_position_behind(hand)
		state.wrists.append({"side":side,"error_m":error,"camera_local":camera.to_local(hand)})
		state.skin_pixels.append(camera.unproject_position(hand.lerp(elbow,.22)))
	state.ready=contacts and state.first_person and state.visible and state.drive_weight>.99
	return state
func capture(label:String,vehicle:RigidBody3D)->void:
	RenderingServer.set_render_loop_enabled(true)
	var image:Image;var current:Camera3D;var skin:Dictionary={};var skin_samples:Array=[]
	var drawn:=0
	for i in (12 if label=="day-idle" else 3):
		await process_frame;await RenderingServer.frame_post_draw;drawn+=1
		image=root.get_texture().get_image();current=root.get_camera_3d()
		if label=="day-idle" and current!=null and image!=null:
			skin=driver_skin_state(current);skin_samples=[]
			for point in skin.skin_pixels:skin_samples.append(patch_pixels(image,point,4))
			if drawn>=3 and skin.ready and skin_samples.size()==2 and skin_samples.all(func(p:Dictionary)->bool:return p.inside and p.warm_skin_pixels>=12):break
	if label!="pickup-day" and current!=null:
		skin=driver_skin_state(current)
		check("actual first-person driver skin reaches unchanged wheel "+label,skin.ready,skin)
	if label=="day-idle":
		check("cold cabin capture contains both visible forearms after actual draw readiness",skin_samples.size()==2 and skin_samples.all(func(p:Dictionary)->bool:return p.inside and p.warm_skin_pixels>=12),{"drawn_frames":drawn,"samples":skin_samples})
	var path:="res://build/cabin-quality-"+label+".png"
	var saved:=image!=null and not image.is_empty() and image.save_png(path)==OK
	var record:={"view":label,"file":path.get_file(),"saved":saved,"sha256":FileAccess.get_sha256(path) if saved else "","camera":str(current.global_transform) if current!=null else "missing","camera_fov":current.fov if current!=null else 0.0,"vehicle":str(vehicle.global_transform),"telemetry":vehicle.telemetry(),"instruments":vehicle.instruments.diagnostics(),"driver_skin":skin,"drawn_frames":drawn,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"texture_memory_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)}
	if label=="night-lamps-on" and current!=null and image!=null:
		var angle:=deg_to_rad(-35.0)
		var mark:=Vector3(-.39+cos(angle)*.03375,.62+sin(angle)*.03375,-.4705)
		var blank:=Vector3(-.39,.578,-.4705)
		var mark_pixels:=patch_pixels(image,current.unproject_position(vehicle.global_transform*mark),5)
		var blank_pixels:=patch_pixels(image,current.unproject_position(vehicle.global_transform*blank),2)
		record.night_contrast={"mark":mark_pixels,"background":blank_pixels}
		check("real illuminated numeral remains distinct from dark face background",mark_pixels.inside and blank_pixels.inside and blank_pixels.median<.20 and mark_pixels.maximum>blank_pixels.median*1.8+.02,record.night_contrast)
	samples.append(record)
	check("actual main-scene pixels saved "+label,saved and current!=null,{"size":image.get_size() if image!=null else Vector2i.ZERO,"instrument_state":record.instruments})
	RenderingServer.set_render_loop_enabled(false)

func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":
		push_error("Cabin visual acceptance requires actual Mobile renderer");quit(2);return
	sources=hashes();DirAccess.make_dir_recursive_absolute("res://build")
	root.size=Vector2i(1280,720);RenderingServer.set_render_loop_enabled(false)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.settings.adaptive=false;game.settings.quality=1;game.settings.fps=0;game._apply_settings()
	game.controls.hud_visible=false;car=game.products.fleet[0]
	hour(9.0);await ticks(180)
	var point:Vector3=car.global_transform*Vector3(-1.7,0,.1)
	point.y=game._shore_height(point.x,point.z)+.04
	game.player.global_position=point;game.player.reset_motion();game.player.first_person=true
	await ticks(12)
	var direction:Vector3=car.doors[0].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await ticks(15);game.interaction.refresh_context()
	if not check("real nearby door selects ordinary driver context",game.interaction.target==car.doors[0] and game.interaction.action==&"vehicle_enter"):
		await finish();return
	game.interaction.capture_context_target();game.products.handle_action(&"vehicle_enter")
	await ticks(90)
	if not check("actual context entry completes existing seat animation and engine start",game.products.seat==0 and not game.products.transition and car.engine_running):
		await finish();return
	if not game.products.interior:game.products.handle_action(&"camera")
	await ticks(15);await capture("day-idle",car)
	var origin:Vector3=car.global_position
	key(KEY_W,true);await ticks(110)
	check("real native accelerator input drives the same physical SUV",car.global_position.distance_to(origin)>2 and car.movement_speed()>1.2 and not car.freeze,car.telemetry())
	await capture("day-driving",car);key(KEY_W,false)
	check("current display corresponds to actual speed while captured",absf(car.instruments.speed_kph-absf(car.speed_mps)*3.6)<.001)
	key(KEY_SPACE,true);await ticks(180);key(KEY_SPACE,false)
	check("unchanged brake stops before night inspection",car.movement_speed()<.10,car.telemetry())
	# The wheel is deliberately turned through real steering input, preserving
	# its spokes/controls and both hands. This exposes a dial overlay that would
	# otherwise incorrectly draw in front of steering hardware at the same Z.
	key(KEY_SPACE,true);key(KEY_D,true);await ticks(60)
	check("ordinary steering moves real wheel while vehicle stays braked",absf(car.steering_angle)>.2 and car.movement_speed()<.10,{"steering_angle":car.steering_angle,"wheel_rotation":car.steering_wheel.rotation.z})
	await capture("day-steering-turned",car)
	key(KEY_D,false);await ticks(60);key(KEY_SPACE,false)
	hour(22.0);await ticks(120)
	car.lights_on=false;await ticks(3);await capture("night-lamps-off",car)
	game.products.handle_action(&"lights");await ticks(12);await capture("night-lamps-on",car)
	check("ordinary headlamp control illuminates calibrated cluster",car.lights_on and car.instruments.diagnostics().illumination==.32)
	# The inherited pickup is inspected from its actual authored eye in place;
	# this is a parked geometry/alignment view, not a second driving claim.
	hour(9.0);await ticks(120)
	var pickup:RigidBody3D=game.products.fleet[3]
	var observer:=Camera3D.new();observer.near=.025;observer.fov=78;game.add_child(observer)
	game.products.set_physics_process(false)
	observer.global_transform=pickup.camera_transform(true,0)
	observer.global_basis=observer.global_basis*Basis(Vector3.RIGHT,-.18)
	observer.make_current();await capture("pickup-day",pickup)
	check("inherited pickup uses same coherent calibrated face plane",pickup.instruments.position==Vector3.ZERO and pickup.instruments.speed_needle.position.distance_to(Vector3(-.59,.62,-.4690))<.00001)
	await finish()

func finish()->void:
	key(KEY_W,false);key(KEY_D,false);key(KEY_SPACE,false)
	game.controls.reset_input()
	# Follow the existing main-scene teardown contract; this is resource
	# lifetime validation, not a claim about audible cabin quality.
	var audio:Node=game.soundscape
	var started:=Time.get_ticks_msec()
	var retiring:int=audio.shutdown()
	while not audio.playbacks_retired() and Time.get_ticks_msec()-started<1000:
		await create_timer(.02).timeout
	check("existing ambient playback resources retire before scene teardown",audio.playbacks_retired(),{"playbacks":retiring,"elapsed_ms":Time.get_ticks_msec()-started})
	check("capture source and original model bytes stayed unchanged",sources==hashes())
	var ok:=checks.all(func(row:Dictionary)->bool:return row.passed)
	var result:={"passed":ok,"checks":checks,"views":samples,"sources":sources,"source_stable":sources==hashes(),"renderer":RenderingServer.get_current_rendering_method(),"display_server":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"scope":"Actual original main scene/context/driver controls; disclosed staged player approach and day/night clock; pickup is parked eye alignment. No GPU FPS, physicalAndroid or acoustic claim."}
	FileAccess.open("res://build/cabin-quality-render.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	game.queue_free();RenderingServer.set_render_loop_enabled(true)
	await process_frame;await process_frame;await process_frame
	print("OROM_CABIN_RENDER_"+("OK" if ok else "FAILED"))
	quit(0 if ok else 1)
