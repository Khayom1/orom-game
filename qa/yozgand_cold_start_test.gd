extends SceneTree
## Regression: real title touches for Android cold-start freeze mitigation.
## godot --headless --path . --script res://qa/yozgand_cold_start_test.gd -- --android-safe-profile
## Headless checks control flow and render-profile configuration, not actual
## Android GPU/presentation speed. Supported externally via --main-pack too.
const START_NAMES:=["FriendButton","HostButton","LobbyStartButton"]
var game:Node
var checks:=0
var failures:=0
var safe_profile:=false

func loading_present()->bool:
	return game.menu.visible and game.menu.page=="loading" and str(game.mount_stage) not in ["","ready"]

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("COLD_START_FAIL ",what)
	else:print("COLD_START_PASS ",what)
	return ok

func frames(count:int)->void:
	for _i in count:
		await process_frame

func wait_for(condition:Callable,seconds:float)->bool:
	var stop:=Time.get_ticks_msec()+int(seconds*1000)
	while not bool(condition.call()) and Time.get_ticks_msec()<stop:
		await create_timer(.03,true,false,true).timeout
	return bool(condition.call())

func button_named(name:String)->BaseButton:
	if not is_instance_valid(game):return null
	return game.find_child(name,true,false) as BaseButton

func active_button(name:String)->bool:
	var b:=button_named(name)
	return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled

func input_at(p:Vector2,pressed:bool,index:=0)->void:
	var touch:=InputEventScreenTouch.new()
	touch.position=p
	touch.index=index
	touch.pressed=pressed
	Input.parse_input_event(touch)
	Input.flush_buffered_events()

func tap(name:String)->bool:
	var b:=button_named(name)
	if not active_button(name):return false
	var p:=b.get_global_rect().get_center()
	input_at(p,true)
	await frames(1)
	input_at(p,false)
	await frames(1)
	return true

func playing()->bool:
	return is_instance_valid(game.session) and game.session.active() and is_instance_valid(game.session.visitor) and not game.menu.visible

func title()->bool:
	return not is_instance_valid(game.session) and game.menu.visible and active_button("SoloButton")

func local_input(session:CanvasLayer)->bool:
	var player:CharacterBody3D=session.visitor
	var start:=player.global_position
	session.visit_controls.keyboard_keys[KEY_W]=true
	await create_timer(.9,true,false,true).timeout
	session.visit_controls.keyboard_keys.erase(KEY_W)
	await create_timer(.12,true,false,true).timeout
	return is_instance_valid(player) and start.distance_to(player.global_position)>.22

func check_viewport(session:CanvasLayer,side:String)->void:
	var view:SubViewport=session.viewport
	check(view!=null and view.is_inside_tree(),"world has an attached gameplay viewport: "+side)
	if view==null:return
	print("COLD_START_PROFILE ",side," scale=",view.scaling_3d_scale," msaa_enum=",view.msaa_3d," node_count=",get_node_count()," engine_fps_diagnostic=",Engine.get_frames_per_second())
	if safe_profile:
		check(view.size==root.size and is_equal_approx(view.scaling_3d_scale,1.0),"explicit Android-safe profile retains display-native 3D pixels: "+side)
		if game.quality<3:check(view.msaa_3d==Viewport.MSAA_DISABLED,"Android default/High keeps multisampling disabled: "+side)
	var at:=get_frame()
	for _i in 3:
		await physics_frame
	check(get_frame()>=at+3,"game world returns to normal engine physics ticks: "+side)

func close_world(side:String)->bool:
	if not check(await wait_for(func()->bool:return active_button("VisitMenu"),8.),"real in-world back menu available: "+side):return false
	if not check(await tap("VisitMenu") and await tap("ReturnDistrictTitle"),"actual in-world menu returns to title: "+side):return false
	if not check(await wait_for(title,9.),"title is responsive, no previous session remains: "+side):return false
	return true

func enter_host(side:String,hammer:bool)->bool:
	if not check(await tap(START_NAMES[0]) and await tap(START_NAMES[1]),"open real Friends and Host menus: "+side):return false
	if not check(game.lan.role=="host" and game.lan.phase=="lobby" and active_button(START_NAMES[2]),"LAN listener ready without a guest: "+side):return false
	var started:=Time.get_ticks_msec()
	var b:=button_named(START_NAMES[2])
	var p:=b.get_global_rect().get_center()
	input_at(p,true)
	await frames(1)
	input_at(p,false)
	if game.get("mount_stage")!=null:
		await frames(1)
		check(loading_present() and not is_instance_valid(game.session),"real loading screen responds before building district: "+side)
		await frames(1)
		check(loading_present(),"startup yields an intervening event/frame tick: "+side)
	if hammer:
		for _i in 3:
			input_at(p,true)
			input_at(p,false)
	if not check(await wait_for(playing,45.),"host start mounts a responsive district: "+side):return false
	if game.get("mount_stage")!=null:
		check(game.mount_stage=="ready" and bool(game.session.world.build_ok),"ready is only reported after world construction: "+side)
	var session:CanvasLayer=game.session
	var id:=session.get_instance_id()
	check(game.lan.role=="host" and game.lan.phase=="playing" and not game.lan.phone_ready() and not is_instance_valid(game.lan.remote_actor),"no phantom guest/voice before anyone joined: "+side)
	check(not game.proximity.capturing and not game.lan.voice._capturing,"no active microphone with unpaired start: "+side)
	await check_viewport(session,side)
	check(game.session.get_instance_id()==id and game.get_children().filter(func(n:Node):return n.name=="DistrictSession").size()==1,"rapid repeated Start never creates two local worlds: "+side)
	check(await local_input(session),"host actually walks after startup (not just mounted nodes): "+side)
	print("COLD_START_DIAGNOSTIC ",side," elapsed_including_qa_ms=",Time.get_ticks_msec()-started)
	return true

func enter_solo()->bool:
	if not check(await tap("SoloButton"),"open Solo through actual title after closing host"):return false
	if game.get("mount_stage")!=null:check(loading_present(),"Solo also presents a loading screen before world construction")
	if not check(await wait_for(playing,45.),"Solo mounts a responsive district"):return false
	var session:CanvasLayer=game.session
	check(game.lan.role=="" and game.lan.phase=="idle","Solo has no network listener")
	await check_viewport(session,"solo")
	check(await local_input(session),"Solo accepts actual gameplay movement")
	return true

func run()->void:
	safe_profile="--android-safe-profile" in OS.get_cmdline_user_args()
	root.size=Vector2i(2340,1080) if "--native-phone-size" in OS.get_cmdline_user_args() else Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	if not check(is_instance_valid(game) and is_instance_valid(game.get("lan")),"normal district title loaded"):
		quit(2)
		return
	if safe_profile:
		check(bool(game.get("mobile_startup_profile")),"desktop explicitly enabled Android startup path")
		check(int(game.menu.get_settings().quality)==1,"fresh Android settings default to balanced, not High")
	game.lan.bind_address="127.0.0.1"
	game.lan.session_port=27887
	if await enter_host("fresh host",true) and await close_world("fresh host"):
		if await enter_solo() and await close_world("solo"):
			if await enter_host("repeat host",false):
				await close_world("repeat host")
	await frames(8)
	print("YOZGAND_ANDROID_START_QA ",checks-failures,"/",checks," simulated_android_profile=",safe_profile," headless=",DisplayServer.get_name()=="headless")
	quit(0 if failures==0 else 1)
