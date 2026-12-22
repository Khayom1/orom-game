extends SceneTree
## Staged native gameplay capture. Every location cut is labelled in-frame.
## Inputs use the shipped HUD/phone screen/keyboard; the movie retains Godot's
## actual mix. MovieMaker's fixed rate is an encoding choice, never an FPS result.
const Scene = preload("res://game/main.tscn")
const FPS := 20
var game: Node3D
var phone: Node3D
var title: Label
var caption: Label
var frames_written := 0
var stages: Array[Dictionary] = []
var checks: Array[Dictionary] = []
var samples: Array[Dictionary] = []
var passed := true
var herd_only := false
var quality_only := false
var quality_active := false
var quality_phase := ""
var motion_samples: Array[Dictionary] = []
var contact_events: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await process_frame
		frames_written+=1
		if quality_active:
			motion_samples.append(motion_observation())
		if frames_written%FPS==0:
			samples.append({"seconds":float(frames_written)/FPS,"vehicle_position":game.products.vehicle.global_position,"speed_mps":game.products.vehicle.movement_speed(),"seat":game.products.seat,"phone":phone.is_open,"focus":phone.focus_mode,"media":phone.store.media.size()})

func seconds(duration: float) -> void:
	await frames(roundi(duration*FPS))

func check(name: String, ok: bool, detail: Variant="") -> bool:
	checks.append({"test":name,"passed":ok,"detail":detail})
	passed=passed and ok
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))
	return ok

func stage(text: String, setup_cut:=false) -> void:
	title.text=text
	stages.append({"seconds":float(frames_written)/FPS,"title":text,"arranged_location_cut":setup_cut})

func touch(point: Vector2, pressed: bool, pointer:=71) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=pointer;event.position=point;event.pressed=pressed
	root.push_input(event,true)

func drag(point: Vector2, relative: Vector2, pointer:=71) -> void:
	var event:=InputEventScreenDrag.new()
	event.index=pointer;event.position=point;event.relative=relative
	root.push_input(event,true)

func key(code: Key, pressed: bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func look_by(angle: float) -> void:
	# Use the same desktop look input as a real second-hand camera action;
	# only the disclosed initial cut assigns the player's heading directly.
	var button:=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=true
	Input.parse_input_event(button);Input.flush_buffered_events()
	var motion:=InputEventMouseMotion.new()
	var multiplier: float=.0028*game.player.sensitivity*1280.0/root.size.x
	motion.relative=Vector2(-angle/maxf(multiplier,.0001),0)
	Input.parse_input_event(motion);Input.flush_buffered_events()
	button=InputEventMouseButton.new()
	button.button_index=MOUSE_BUTTON_RIGHT;button.pressed=false
	Input.parse_input_event(button);Input.flush_buffered_events()

func motion_observation() -> Dictionary:
	var player: CharacterBody3D=game.player
	return {"seconds":float(frames_written)/FPS,"phase":quality_phase,"position":player.global_position,"velocity":player.velocity,"grounded":player.is_on_floor(),"in_water":player.in_water,"swimming":player.swimming,"water_y":player.water_level if is_finite(player.water_level) else null,"water_depth":player.swim_motion.depth,"swim_weight":player.swim_motion.weight,"swim_glide":player.swim_motion.glide,"jump_count":player.jump_count,"jump_phase":player.avatar.jump_phase,"first_person":player.first_person,"camera_y":player.camera.global_position.y,"yaw":player.yaw}

func motion_wait(condition: Callable, limit_seconds: float) -> bool:
	# Every intermediate frame stays rendered and audible in the movie.
	# A failure stops the segment; no forced pose/state/position repairs.
	for i in roundi(limit_seconds*FPS):
		await frames(1)
		if bool(condition.call()): return true
	return false

func motion_contact(at: Vector3, surface: StringName, intensity: float) -> void:
	if quality_active:
		contact_events.append({"seconds":float(frames_written)/FPS,"phase":quality_phase,"position":at,"surface":str(surface),"intensity":intensity})

func hud(action: StringName, hold_seconds:=0.10) -> void:
	var point: Vector2=game.controls.action_centers()[action]
	touch(point,true,72)
	await seconds(hold_seconds)
	touch(point,false,72)
	await frames(2)

func screen(point: Vector2) -> void:
	var projected: Vector2=phone.focus_camera.unproject_position(phone.screen_to_global(point))
	touch(projected,true,73)
	await frames(2)
	touch(projected,false,73)
	await frames(2)

func aim_at_door() -> void:
	var vehicle: Node3D=game.products.vehicle
	var direction: Vector3=vehicle.doors[0].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,0.68)
	await frames(7)
	game.interaction.refresh_context()

func image_capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/gameplay-"+name+".png")

func overlay() -> void:
	var canvas:=CanvasLayer.new()
	canvas.layer=100
	root.add_child(canvas)
	var panel:=ColorRect.new()
	panel.position=Vector2(18,18);panel.size=Vector2(660,62)
	panel.color=Color(0.025,0.06,0.08,0.77)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(panel)
	title=Label.new()
	title.position=Vector2(33,27);title.size=Vector2(630,43)
	title.add_theme_font_size_override("font_size",23)
	title.add_theme_color_override("font_color",Color("e6f0ed"))
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(title)
	caption=Label.new()
	caption.position=Vector2(24,682);caption.size=Vector2(780,30)
	caption.text="OROM 0.5 · саҳнаи санҷишӣ · Linux · сабти 20 кадр/с"
	caption.add_theme_font_size_override("font_size",16)
	caption.add_theme_color_override("font_shadow_color",Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x",1)
	caption.add_theme_constant_override("shadow_offset_y",2)
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(caption)

func _run() -> void:
	if DisplayServer.get_name()=="headless": push_error("Movie needs actual native rendering");quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	phone=game.products.phone
	phone.store.setup("user://movie-qa-"+str(Time.get_ticks_usec()))
	game.life.save_enabled=false
	game.settings.adaptive=false
	game.settings.diagnostics=false
	# A reproducible morning lighting setup. MovieMaker advances fixed simulation
	# frames, so do not use slow software-render wall time to fast-forward weather.
	game.frame_sampling_active=false
	game.climate.elapsed_seconds=(8.5-game.Climate.START_HOUR)*60.0
	game.clock_seconds=8.5*60.0
	game._update_climate(0.0)
	game.soundscape.enabled=true
	game.products.vehicle.audio_enabled=true
	# Inspection normally suppresses audio. This disclosed product movie uses
	# the ordinary bounded pasture mixer as well as ambience and the vehicle.
	game.rural_fauna.audio.enabled=true
	game.player.global_position=Vector3(2,game._shore_height(2,8)+0.03,8)
	game.player.yaw=-0.28
	game.player.pitch=-0.10
	game.player.first_person=false
	overlay()
	herd_only=OS.get_cmdline_user_args().has("--herd-only")
	quality_only=OS.get_cmdline_user_args().has("--quality-only")
	if herd_only:
		caption.text="OROM 0.5 · мушоҳидаи муҳаррик · саҳнаи санҷишӣ"
		await observe_herd();await finish();return
	if quality_only:
		await movement_quality();await finish();return
	stage("Соҳил — қадам ва садои муҳит",true)
	await seconds(0.55)
	var initial: Vector3=game.player.global_position
	touch(Vector2(160,570),true,70)
	drag(Vector2(160,546),Vector2(0,-24),70)
	await seconds(1.10)
	touch(Vector2(820,350),true,71)
	drag(Vector2(842,346),Vector2(22,-4),71)
	await seconds(0.55)
	touch(Vector2(842,346),false,71)
	touch(Vector2(160,546),false,70)
	check("real dynamic joystick moves character",game.player.global_position.distance_to(initial)>0.35,game.player.global_position.distance_to(initial))
	await seconds(0.50)
	await image_capture("shore")
	stage("Телефон — баровардан ва экрани ламсӣ")
	await hud(&"phone")
	await seconds(0.65)
	await hud(&"camera")
	await hud(&"camera")
	await seconds(1.10)
	if not check("real HUD enters Phone Focus",phone.is_open and phone.focus_mode): await finish();return
	await image_capture("phone-home")
	await screen(Vector2(410,907))
	await seconds(0.80)
	stage("Камера — акси воқеии ҳамин ҷаҳон")
	if not check("physical screen Camera icon opens app",phone.ui.current_app=="camera"): await finish();return
	await image_capture("camera")
	await screen(Vector2(240,875))
	await seconds(0.75)
	if not check("shutter saved a real world photograph",phone.store.media.size()==1): await finish();return
	await screen(Vector2(78,875))
	await seconds(0.40)
	await screen(Vector2(90,263))
	stage("Галерея — акси гирифташуда нигоҳ дошта шуд")
	await seconds(1.65)
	check("saved photo opens in Gallery",phone.ui.current_app=="gallery" and is_instance_valid(phone.ui._media_picture))
	await image_capture("gallery")
	# Home gesture then the real Maps icon, not an overlay image or HUD minimap.
	await screen(Vector2(240,976))
	await seconds(0.30)
	await screen(Vector2(70,407))
	stage("Харита — мавқеи зинда, соҳил ва мошин")
	await seconds(1.55)
	check("Maps runs inside physical phone",phone.ui.current_app=="maps")
	await image_capture("maps")
	await hud(&"phone")
	await seconds(0.70)
	stage("Гузариши санҷишӣ ба дари мошин",true)
	var vehicle: RigidBody3D=game.products.vehicle
	var door_point: Vector3=vehicle.global_transform*Vector3(-1.85,0,0.12)
	door_point.y=game._shore_height(door_point.x,door_point.z)+0.04
	game.player.global_position=door_point
	game.player.reset_motion()
	game.player.first_person=true
	await seconds(0.30)
	await aim_at_door()
	await seconds(0.45)
	if not check("driver door is actual context target",game.interaction.target==vehicle.doors[0]): await finish();return
	stage("Нигоҳ доштан — танҳо кушодани дар")
	await hud(&"context",0.70)
	await seconds(0.65)
	if not check("long touch opens door without boarding",vehicle.doors[0].is_open and game.products.seat==-1): await finish();return
	await image_capture("door")
	await aim_at_door()
	stage("Пахши кӯтоҳ — савор шудан ба курсӣ")
	await hud(&"context",0.10)
	await seconds(1.35)
	if not check("short touch completes driver entry",game.products.seat==0 and not game.products.transition): await finish();return
	await image_capture("seated")
	stage("Ҳаракати мошин — газ ва инерсия")
	var start: Vector3=vehicle.global_position
	key(KEY_W,true)
	await seconds(1.45)
	await hud(&"camera")
	stage("Камераи салон — рул, чароғ ва сигнал")
	await hud(&"lights")
	await hud(&"horn")
	await seconds(1.10)
	check("moving interior eye remains fixed in cabin",game.products.car_camera.global_position.distance_to(vehicle.camera_transform(true,0).origin)<0.035)
	var rig:Skeleton3D=game.player.avatar.arms_skeleton
	var wheel_contacts:Array[Vector3]=vehicle.steering_hand_targets()
	var hand_errors:Array[float]=[]
	var hands_ok:bool=game.player.avatar._first_person and game.player.avatar.arms.visible
	for i in 2:
		var joint:int=rig.find_bone("Bip01 "+["R","L"][i]+" Hand")
		var at:Vector3=rig.global_transform*rig.get_bone_global_pose(joint).origin
		var error:float=at.distance_to(wheel_contacts[i])
		hand_errors.append(error)
		hands_ok=hands_ok and error<.035 and not game.products.car_camera.is_position_behind(at)
	check("actual first-person driver wrists reach visible wheel",hands_ok,hand_errors)
	await image_capture("driving-cabin")
	key(KEY_W,false)
	check("actual drive input moves force-based car",vehicle.global_position.distance_to(start)>2.0 and vehicle.movement_speed()>1.0,{"distance_m":vehicle.global_position.distance_to(start),"speed_mps":vehicle.movement_speed()})
	stage("Тормоз — истодан пеш аз фаромадан")
	key(KEY_SPACE,true)
	await seconds(1.55)
	for i in 20:
		if vehicle.movement_speed()<0.35: break
		await frames(1)
	key(KEY_SPACE,false)
	if not check("actual brake stops vehicle for exit",vehicle.movement_speed()<1.2,vehicle.movement_speed()): await finish();return
	await hud(&"camera")
	await seconds(0.35)
	await hud(&"exit_vehicle")
	await seconds(1.40)
	check("safe exit restores on-foot controls",game.products.seat==-1 and game.player.enabled and not game.player.collision_shape.disabled)
	stage("OROM 0.5 — бозӣ офлайн идома дорад")
	game.player.first_person=false
	await seconds(1.40)
	await image_capture("exit")
	if not await movement_quality():await finish();return
	stage("Гузариши санҷишӣ ба деҳаи Сарбанд",true)
	game.player.global_position=Vector3(5,game._walk_height(5,122)+.05,122)
	game.player.reset_motion();game.player.yaw=PI;game.player.pitch=-.04
	game.player.first_person=false
	await seconds(.6)
	stage("Деҳа — хонаҳо, сокинон ва мошинҳои оилавӣ")
	var village_start:Vector3=game.player.global_position
	touch(Vector2(160,570),true,70)
	drag(Vector2(160,528),Vector2(0,-42),70)
	await seconds(2.1)
	touch(Vector2(160,528),false,70)
	await seconds(.5)
	check("actual player walks through expanded village",game.player.global_position.z>village_start.z+2.0 and game.player.is_on_floor())
	check("village keeps six household residents, three original cars and a distinct rural pickup",game.village.humans.size()==6 and game.products.fleet.size()==4 and game.products.fleet[3].get_meta("vehicle_id")=="bogiston_pickup")
	await image_capture("village")
	stage("Телефон — харитаи зиндаи деҳа")
	await hud(&"phone");await seconds(.7)
	await hud(&"camera");await hud(&"camera");await seconds(.9)
	await screen(Vector2(240,976));await seconds(.2)
	await screen(Vector2(70,407))
	await seconds(.8)
	check("village map uses real homes and live car positions",phone.map_points().any(func(point):return str(point.id)=="home_03") and phone.map_points().any(func(point):return str(point.id)=="vehicle:family_03_car"))
	await image_capture("village-maps")
	await hud(&"phone");await seconds(.6)
	stage("Гузариши санҷишӣ ба деҳаи Боғистон",true)
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(-250,34.05,755)
	game.player.reset_motion();game.player.yaw=PI;game.player.pitch=-.04
	game.player.first_person=false
	game._update_rural_observers()
	var ready:=false
	var until:=Time.get_ticks_msec()+35000
	while Time.get_ticks_msec()<until:
		ready=game.world_stream.is_area_ready(game.player.position,8) and game.rural_world.sites.has("bogiston")
		if ready:break
		await frames(1)
	if not check("rural cut waits for real streamed terrain and all physical buildings",ready):await finish();return
	game.player.set_physics_process(true)
	await seconds(.5)
	stage("Боғистон — сокинон, нонвойхона ва мошини боркаш")
	var rural_start:Vector3=game.player.global_position
	touch(Vector2(160,570),true,70);drag(Vector2(160,528),Vector2(0,-42),70)
	await seconds(2.2);touch(Vector2(160,528),false,70)
	await seconds(.5)
	check("player actually walks on the loaded rural village road",game.player.position.z>rural_start.z+2.0 and game.player.is_on_floor())
	check("distant village records have become six single physical people",game.rural_life.near_sites.has("bogiston") and game.rural_life.near_sites.bogiston.humans.size()==6)
	await image_capture("bogiston")
	stage("Харитаи тамоми водӣ — се деҳа ва роҳҳои воқеӣ")
	await hud(&"phone");await seconds(.7)
	await hud(&"camera");await hud(&"camera");await seconds(.9)
	await screen(Vector2(240,976));await seconds(.2)
	await screen(Vector2(70,407));await seconds(.8)
	check("rural phone map exposes both new villages and the working pickup",phone.map_points().any(func(point):return str(point.id)=="bogiston") and phone.map_points().any(func(point):return str(point.id)=="chashmasor") and phone.map_points().any(func(point):return str(point.id)=="vehicle:bogiston_pickup"))
	await image_capture("rural-maps")
	await hud(&"phone");await seconds(.6)
	await observe_herd()
	await finish()

func movement_quality() -> bool:
	stage("Гузариши санҷишӣ ба лаби об — ҳаракати воқеӣ",true)
	game.controls.reset_input()
	key(KEY_W,false);key(KEY_SPACE,false);key(KEY_SHIFT,false)
	# One declared starting placement. All following jump/water travel uses
	# shipped controls, CharacterBody collision and buoyancy; no body rewrites.
	game.player.global_position=Vector3(0,game._shore_height(0,3)+.025,3)
	game.player.reset_motion();game.player.yaw=0;game.player.pitch=-.12
	game.player.first_person=false;game.player.camera.make_current()
	game.player.stepped.connect(motion_contact)
	quality_active=true;quality_phase="shore"
	var supported:=await motion_wait(func():return game.player.is_on_floor(),1.5)
	if not check("quality cut starts on real dry supported shore",supported and not game.player.in_water and game.products.seat==-1,motion_observation()):return false
	var swim_entries_before: int=game.player.swim_motion.entries
	var swim_exits_before: int=game.player.swim_motion.exits
	await seconds(.30)
	stage("Паридан — такяи пой, парвоз ва фуруд")
	quality_phase="jump"
	var jump_start: Vector3=game.player.global_position
	var jump_before: int=game.player.jump_count
	await hud(&"jump",.08)
	await seconds(.20)
	check("movie shows a genuinely airborne jump frame",not game.player.is_on_floor() and game.player.position.y>jump_start.y+.55,motion_observation())
	await image_capture("jump-airborne")
	await seconds(.85)
	var peak: float=jump_start.y
	for row:Dictionary in motion_samples:
		if str(row.phase)=="jump":peak=maxf(peak,row.position.y)
	if not check("real HUD jump leaves ground and lands once",game.player.jump_count==jump_before+1 and peak-jump_start.y>.55 and game.player.is_on_floor(),{"rise_m":peak-jump_start.y,"jump_count":game.player.jump_count-jump_before,"final":motion_observation()}):return false
	await image_capture("jump-landed")
	stage("Об — аз қадамзанӣ то шиноварӣ")
	quality_phase="wading";key(KEY_W,true)
	var reached:=await motion_wait(func():return game.player.in_water and game.player.global_position.y<-.35,6.0)
	if not check("continuous real forward input reaches supported wading",reached and not game.player.swimming and game.player.is_on_floor(),motion_observation()):return false
	await image_capture("wading")
	quality_phase="entry"
	reached=await motion_wait(func():return game.player.swimming,7.0)
	if not check("real depth automatically starts buoyant swimming",reached,motion_observation()):return false
	stage("Шиноварӣ — ҳаракати дасту пой ва лаппиши об")
	quality_phase="stroke"
	reached=await motion_wait(func():return game.player.global_position.z< -10.5,7.0)
	if not check("movie swimmer reaches deep water without floor walking",reached and game.player.swimming and not game.player.is_on_floor() and game.player.swim_motion.glide>.8,motion_observation()):return false
	check("deep-water movie HUD omits unavailable jump and phone",not game.controls.action_centers().has(&"jump") and not game.controls.action_centers().has(&"phone") and game.controls.action_centers().has(&"camera"))
	await image_capture("swimming")
	stage("Гардиш ва истироҳат дар об")
	quality_phase="turn"
	var turn_start: Vector3=game.player.global_position
	look_by(PI*.5)
	await seconds(.75)
	check("real look input turns the moving swimmer",game.player.swimming and game.player.global_position.x<turn_start.x-.5,{"start":turn_start,"end":game.player.global_position})
	key(KEY_W,false);quality_phase="treading"
	reached=await motion_wait(func():return Vector2(game.player.velocity.x,game.player.velocity.z).length()<.03 and game.player.swim_motion.glide<.10,2.0)
	if not check("input release treads water without floor contact",reached and game.player.swimming and not game.player.is_on_floor(),motion_observation()):return false
	await seconds(.45);await image_capture("treading")
	stage("Намуди шахси аввал — сатҳи воқеии об")
	quality_phase="first-person-water"
	await hud(&"camera");await seconds(.45)
	if not check("actual camera HUD selects a clear first-person water eye",game.player.first_person and game.player.camera.is_current() and game.player.camera.global_position.y>game.player.water_level+.02,motion_observation()):return false
	await image_capture("water-first-person")
	look_by(PI*.5);key(KEY_W,true)
	await seconds(.80)
	await hud(&"camera");await seconds(.25)
	stage("Бозгашт — оби тунук ва қадами соҳил")
	quality_phase="return"
	reached=await motion_wait(func():return not game.player.swimming and game.player.in_water,10.0)
	if not check("actual return input restores wading automatically",reached and not game.player.first_person,motion_observation()):return false
	await image_capture("water-return")
	reached=await motion_wait(func():return not game.player.in_water and game.player.is_on_floor(),6.0)
	key(KEY_W,false)
	if not check("continuous water route returns to dry supported shore",reached and game.player.swim_motion.entries==swim_entries_before+1 and game.player.swim_motion.exits==swim_exits_before+1,motion_observation()):return false
	quality_phase="landed";await seconds(.55)
	check("physical shore return restores usable jump and phone HUD",game.controls.action_centers().has(&"jump") and game.controls.action_centers().has(&"phone"))
	await image_capture("shore-return")
	check("actual movement emits dry contacts and water-stroke contacts",contact_events.any(func(row):return row.surface!="water") and contact_events.filter(func(row):return row.surface=="water").size()>=2,{"events":contact_events.size(),"water_events":contact_events.filter(func(row):return row.surface=="water").size(),"scope":"Real player events feed the shipped mixer. Audible quality is judged from the captured engine mix separately."})
	quality_active=false
	game.player.stepped.disconnect(motion_contact)
	return passed

func observe_herd() -> void:
	stage("Гузариши санҷишӣ ба чарогоҳи боло",true)
	game.controls.reset_input();game.player.set_physics_process(false)
	game.player.global_position=Vector3(360,game._walk_height(360,1375)+.06,1375)
	game.player.reset_motion();game._update_rural_observers()
	var fauna:Node3D=game.rural_fauna
	var ready:=false;var until:=Time.get_ticks_msec()+35000
	while Time.get_ticks_msec()<until:
		ready=game.world_stream.is_area_ready(game.player.position,8) and fauna.bodies.size()==4
		if ready:break
		await frames(1)
	if not check("herd cut waits for actual terrain and four living bodies",ready):return
	game.player.last_safe_position=game.player.global_position;game.player.set_physics_process(true)
	var first:Node3D=fauna.bodies.pasture_01
	var camera:=Camera3D.new();camera.near=.08;camera.fov=62;game.add_child(camera)
	camera.global_position=first.global_position+Vector3(3.8,1.8,-4.5)
	camera.look_at(first.global_position+Vector3.UP*.65);camera.make_current()
	stage("Чарогоҳ — чор буз ва паноҳгоҳи борон")
	var before:float=fauna.clock
	await seconds(3.0)
	check("assembled herd keeps four real skins and active simulation during observation",fauna.bodies.size()==4 and fauna.clock-before>2.5 and fauna.bodies.values().all(func(body):return body.skeleton!=null and body.skeleton.get_bone_count()==15),fauna.diagnostics())
	var projected:Vector2=camera.unproject_position(first.global_position+Vector3.UP*.65)
	check("actual observed goat is inside the captured frame",not camera.is_position_behind(first.global_position) and Rect2(Vector2.ZERO,Vector2(root.size)).has_point(projected),projected)
	await image_capture("herd")
	camera.queue_free();game.player.camera.make_current()

func finish() -> void:
	key(KEY_W,false);key(KEY_SPACE,false);key(KEY_SHIFT,false)
	game.controls.reset_input()
	# AudioServer retires stopped Vorbis playbacks on its mixing thread.
	# The still-only herd path starts ambient loops too. Observe the existing
	# shutdown contract before freeing its weak-reference owner; one idle
	# frame is not a guarantee that native playback resources have retired.
	var audio:Node=game.soundscape
	var retire_started:=Time.get_ticks_msec()
	var retiring_count:int=audio.shutdown()
	var fauna_retiring:int=game.rural_fauna.shutdown_audio()
	while (not audio.playbacks_retired() or not game.rural_fauna.audio_retired()) and Time.get_ticks_msec()-retire_started<1000:
		# Keep any closing frames in the real movie/report frame accounting.
		await frames(1)
	check("native ambient playbacks retire before engine shutdown",audio.playbacks_retired(),{"playbacks":retiring_count,"elapsed_ms":Time.get_ticks_msec()-retire_started})
	check("native pasture playbacks retire before engine shutdown",game.rural_fauna.audio_retired(),{"playbacks":fauna_retiring,"elapsed_ms":Time.get_ticks_msec()-retire_started})
	var report:={"passed":passed,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"scope":"Staged actual Godot gameplay with captured engine mix; Linux software renderer, no physical Android or real-time FPS claim","encoded_fps":FPS,"frames":frames_written,"seconds":float(frames_written)/FPS,"lighting":"repeatable morning; simulation and input active, weather wall-clock paused for MovieMaker","audio":"Godot MovieMaker master mix; not externally spliced sounds","checks":checks,"stages":stages,"samples":samples,"motion_samples":motion_samples,"contact_events":contact_events}
	if FileAccess.file_exists("res://assets/build_info.json"):
		report["build_info"]=JSON.parse_string(FileAccess.get_file_as_string("res://assets/build_info.json"))
	DirAccess.make_dir_recursive_absolute("res://build")
	if herd_only:
		report.scope="Actual assembled herd observation after disclosed player/camera cut; no animal pose/state override; still rendering, no audio/video claim"
		report.erase("audio");report.erase("encoded_fps")
	if quality_only:
		report.scope="Focused native jump/wade/swim/turn/tread/first-person/return route after one labelled placement; all intermediate frames rendered with actual engine mix. This is not the complete product movie or performance measurement."
	FileAccess.open("res://build/gameplay-herd.json" if herd_only else ("res://build/gameplay-quality.json" if quality_only else "res://build/gameplay.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	game.queue_free()
	await process_frame
	if passed: print("OROM_PRODUCT_HERD_CAPTURE_OK" if herd_only else ("OROM_PRODUCT_QUALITY_CAPTURE_OK" if quality_only else "OROM_PRODUCT_CAPTURE_OK: real touch, photograph, gallery, map, panels, force drive, exit, jump, water route, herd and native audio"))
	quit(0 if passed else 1)
