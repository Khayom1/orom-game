extends SceneTree
## Actual main-scene notification/input/boarding integration, not an Android run.
const Scene=preload("res://game/main.tscn")
const SOURCES := ["game/phone.gd","game/product_world.gd","game/main.gd","game/player.gd","game/touch_controls.gd","game/vehicle.gd","game/vehicle_door.gd","game/phone_ui.gd","game/phone_store.gd","game/phone_video.gd","game/lan_session.gd","qa/phone_lifecycle_test.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var before:Dictionary={}

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var out:Dictionary={}
	for path in SOURCES:out[path]=FileAccess.get_sha256("res://"+path)
	return out
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func notify_app(what:int)->void:root.propagate_notification(what)
func blocked()->bool:
	var phone=game.products.phone
	return game.products._paused and phone._background and not game.controls.enabled and not game.player.enabled and phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED
func stand_at_driver_door()->void:
	var car=game.products.vehicle
	var point:Vector3=car.global_transform*Vector3(-1.7,0,.1)
	point.y=game._shore_height(point.x,point.z)+.04
	game.player.global_position=point;game.player.reset_motion()
	game.player.first_person=true
	await ticks(12)
	var difference:Vector3=car.doors[0].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-difference.x,-difference.z)
	game.player.pitch=clampf(asin(difference.normalized().y),-1.18,.68)
	await ticks(15)

func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	before=hashes()
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.life.save_enabled=false
	await ticks(8)
	var product=game.products
	var phone=product.phone
	# Notifications can precede setup; no viewport, UI or game pointer exists yet.
	var early_phone=load("res://game/phone.gd").new()
	var early_product=load("res://game/product_world.gd").new()
	for event in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_RESUMED]:
		early_phone.notification(event);early_product.notification(event)
	check("pre-setup pause/focus and duplicate notifications are null-safe and remain blocked",early_phone._background and early_product._paused and early_phone._photo_generation==1)
	root.add_child(early_phone);early_phone.save_directory="user://phone-lifecycle-early-"+str(Time.get_ticks_usec())
	early_phone.setup(game.player,game.climate);early_phone.open_app("camera")
	check("phone setup preserves its earlier independent focus blocker",early_phone._background and early_phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and early_phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	early_phone.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check("the matching early focus release restores the configured preview",not early_phone._background and early_phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS)
	early_phone.put_away();early_phone.queue_free();early_product.free();await ticks(2)
	phone.store.setup("user://phone-lifecycle-native-"+str(Time.get_ticks_usec()))
	check("normal main starts with on-foot input and no active LAN microphone",game.initialized and game.player.enabled and game.controls.enabled and not product.lan.microphone_enabled)
	var orders:Array[Array]=[
		[Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_FOCUS_IN],
		[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_RESUMED]]
	for index in orders.size():
		var order:Array=orders[index]
		phone.open_app("camera");phone.set_focus(true)
		notify_app(order[0]);notify_app(order[1])
		check("order %d acquires both independent blockers and exits Phone Focus"%index,blocked() and not phone.focus_mode and not product._phone_focus_pending)
		notify_app(order[2]);notify_app(order[2])
		check("order %d partial and duplicate release cannot wake rendering or input"%index,blocked())
		var clock_before:float=phone._clock
		var at:Vector3=game.player.global_position
		key(KEY_W,true);await ticks(5);key(KEY_W,false)
		check("order %d stays inactive through real input and process ticks"%index,blocked() and phone._clock==clock_before and game.player.global_position.distance_to(at)<.002 and game.controls.keyboard_keys.is_empty())
		phone.toggle_music();phone.music_next(1);phone.music.finished.emit()
		phone.shutter();phone.start_recording()
		check("order %d finished-signal dispatch and media actions cannot start while blocked"%index,phone.music.stream==null and not phone.music.playing and not phone._photo_pending and not phone.recording and blocked())
		notify_app(order[3]);await ticks(3)
		check("order %d full release restores current preview and on-foot input only"%index,not phone._background and not product._paused and game.controls.enabled and game.player.enabled and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS and not phone.focus_mode)
		check("order %d foreground never auto-starts music or microphone"%index,not phone.music.playing and phone.music.stream==null and not product.lan.microphone_enabled)
		phone.put_away();await ticks(2)
	game._toggle_settings()
	notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);notify_app(Node.NOTIFICATION_APPLICATION_PAUSED)
	notify_app(Node.NOTIFICATION_APPLICATION_RESUMED);notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await ticks(2)
	check("foreground release preserves the existing Settings input blocker",game.settings_panel.visible and not game.player.enabled and not game.controls.enabled)
	game._toggle_settings();await ticks(2)
	check("closing Settings restores input after both OS blockers clear",game.player.enabled and game.controls.enabled)
	await stand_at_driver_door()
	game.interaction.refresh_context();game.interaction.capture_context_target()
	var offered:bool=game.interaction.target==product.vehicle.doors[0] and game.interaction.action==&"vehicle_enter"
	product.handle_action(&"vehicle_enter");await ticks(2)
	check("real nearby driver-door action starts ordinary boarding",offered and product.seat==0 and product.transition)
	notify_app(Node.NOTIFICATION_APPLICATION_PAUSED);notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var boarding_clock:float=product._boarding_clock
	notify_app(Node.NOTIFICATION_APPLICATION_RESUMED);await ticks(8)
	check("partial resume leaves the physical boarding transition frozen",product.transition and product._boarding_clock==boarding_clock and blocked())
	notify_app(Node.NOTIFICATION_APPLICATION_FOCUS_IN);await ticks(90)
	check("full foreground resumes the same reserved driver seat",product.seat==0 and not product.transition and product.vehicle.seat_of(game.player)==0 and game.controls.vehicle_mode and game.controls.driver_controls)
	product.handle_action(&"exit_vehicle");await ticks(100)
	check("ordinary supported exit still restores on-foot mode",product.seat==-1 and not product.transition and not game.player.collision_shape.disabled and game.player.enabled)
	check("all declared runtime and QA source bytes stayed unchanged",hashes()==before)
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1000
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("native audio resources retire before main teardown",game.soundscape.playbacks_retired())
	var passed:bool=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"source_hashes":before,"source_unchanged":hashes()==before,"engine":Engine.get_version_info().string,"scope":"Actual full main scene, propagated application notifications, keyboard input and physical driver-door boarding. No physical Android lifecycle or performance claim."}
	var file:=FileAccess.open("res://build/phone-lifecycle-native.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	game.queue_free();await process_frame;await process_frame
	if passed:print("OROM_PHONE_LIFECYCLE_OK: ",checks.size())
	quit(0 if passed else 1)
