extends SceneTree
## Actual main-scene pocket/draw input and active phone services. No FPS claim.
const Scene=preload("res://game/main.tscn")
const Store=preload("res://game/phone_store.gd")
const HandSkin=preload("res://qa/hand_skin.gd")
const SOURCES := ["game/phone.gd","game/product_world.gd","game/character_visual.gd","game/player.gd","game/phone_ui.gd","game/main.gd","qa/hand_skin.gd","qa/phone_idle_test.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var source_hashes:Dictionary={}

func _initialize()->void:run.call_deferred()
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func press(code:Key)->void:key(code,true);key(code,false)
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var values:Dictionary={}
	for path in SOURCES:values[path]=FileAccess.get_sha256("res://"+path)
	return values
func watch_playback(source:AudioStreamPlayer)->WeakRef:
	# Native playback temporaries must not survive in the suspended test frame.
	return weakref(source.get_stream_playback())
func playback_retired(reference:WeakRef)->bool:
	return reference.get_ref()==null
func playback_identity(source:AudioStreamPlayer)->int:
	return source.get_stream_playback().get_instance_id() if source.has_stream_playback() else 0
func all_playbacks_retired(references:Array[WeakRef])->bool:
	return references.all(func(reference):return playback_retired(reference))

func run()->void:
	source_hashes=hashes()
	DirAccess.make_dir_recursive_absolute("res://build")
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	Engine.max_fps=60
	var phone:Node3D=game.products.phone
	var avatar:Node3D=game.player.avatar
	phone.store.setup("user://phone-idle-qa-"+str(Time.get_ticks_usec()))
	await ticks(40)
	check("offline cold pocket retains no extra rendering or implicit music/call",not phone.is_open and not phone.model.visible and phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and not phone.music.playing and game.products.lan.state=="offline" and not game.products.lan.microphone_enabled)
	var pocket:Transform3D=phone.model.global_transform
	var lens:Transform3D=phone.lens.global_transform
	var last_target:Vector3=avatar._phone_target
	var start:Vector3=game.player.position
	key(KEY_D,true);await ticks(45);key(KEY_D,false);await ticks(8)
	check("real walking leaves concealed handset and disabled lens transforms untouched",game.player.position.distance_to(start)>.7 and phone.model.global_transform==pocket and phone.lens.global_transform==lens,{"walk_m":game.player.position.distance_to(start)})
	check("settled ticks do not reassign zero-weight wrist targets",avatar._phone_target==last_target and avatar._phone_desired==0.0 and avatar._phone_weight==0.0 and not phone.sync_held_pose(1.0/60.0,game.player.yaw))
	press(KEY_P);await ticks(36)
	check("explicit draw wakes at the player's current reachable position",phone.is_open and phone.hold_weight>.999 and phone.model.visible and phone.model.global_position.distance_to(pocket.origin)>.7 and avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	var skin:Dictionary=HandSkin.phone_contacts(avatar,phone.model.global_transform,HandSkin.points(avatar,"R"))
	check("wake preserves the actual weighted-skin contact and clear touch rectangle",skin.screen_intrusions==0 and skin.deep_case_intrusions==0 and skin.near_case_vertices>0 and skin.digits.size()==5,skin)
	game.player.first_person=false;press(KEY_C);press(KEY_C);await ticks(10)
	check("ordinary camera input reaches real Phone Focus after wake",phone.focus_mode and root.get_camera_3d()==phone.focus_camera and not game.player.enabled and avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform))
	press(KEY_P);await ticks(5)
	check("pocket request keeps the release gesture active before settling",not phone.is_open and phone.grip_weight>0 and avatar._phone_desired>0)
	await ticks(35)
	check("last release tick clears wrist IK and restores input before becoming dormant",phone.grip_weight==0.0 and phone.hold_weight==0.0 and avatar._phone_desired==0.0 and avatar._phone_weight==0.0 and not phone.model.visible and not phone.focus_mode and game.player.enabled and not phone.sync_held_pose(1.0/60.0,game.player.yaw))
	press(KEY_P);await ticks(4);press(KEY_P);await ticks(35)
	check("reversing an early draw does not leave a stale grip or visible phone",not phone.is_open and not phone.model.visible and phone.grip_weight==0.0 and avatar._phone_weight==0.0)
	press(KEY_P);phone.toggle_flashlight();press(KEY_P);await ticks(3)
	check("open-and-close before a pose tick still retires its light and zero grip",not phone.is_open and not phone.model.visible and not phone.flashlight.visible and avatar._phone_desired==0.0 and avatar._phone_weight==0.0)
	phone.toggle_flashlight()
	phone.open_app("clock");await ticks(35)
	var started:=false
	for node in phone.ui.content.find_children("*","Button",true,false):
		if node.text=="Оғоз":node.pressed.emit();started=true;break
	phone.put_away();await ticks(35)
	var stopwatch:float=phone.ui._stopwatch
	var active_clock:float=phone._clock
	phone.store.settings.note="Санҷиши сабти телефон дар ҷайб"
	phone.queue_save();phone.music_select(0)
	var playbacks:Array[WeakRef]=[watch_playback(phone.music)]
	var original_playback:=playback_identity(phone.music)
	await ticks(50)
	var fresh:=Store.new();fresh.setup(phone.store.root)
	check("active stopwatch and deferred storage continue while the pose is dormant",started and phone.ui._stopwatch>stopwatch+.65 and phone._clock>active_clock+.65 and phone._save_delay<0 and fresh.settings.note==phone.store.settings.note,{"stopwatch_elapsed":phone.ui._stopwatch-stopwatch,"active_clock_elapsed":phone._clock-active_clock})
	check("an explicitly started original song remains active in the pocket",phone.music.playing and not phone.music.stream_paused and phone.music.stream.resource_path==phone.music_tracks[0].file and phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	phone.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var paused_clock:float=phone._clock
	var paused_position:float=phone.music_position()
	await ticks(4)
	check("background lifecycle still pauses services and music",phone._background and phone._clock==paused_clock and phone.music.stream_paused)
	phone.notification(Node.NOTIFICATION_APPLICATION_RESUMED);phone.toggle_music();await ticks(4)
	check("foreground services resume with explicit music play and no render wake",not phone._background and phone._clock>paused_clock and phone.music.playing and not phone.music.stream_paused and not phone.model.visible and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and not game.products.lan.microphone_enabled)
	check("explicit music resume preserves the existing native playback and song position",playback_identity(phone.music)==original_playback and phone.music_position()>=paused_position-.002,{"same_playback":playback_identity(phone.music)==original_playback,"paused_position":paused_position,"resumed_position":phone.music_position()})
	playbacks.append(watch_playback(phone.music))
	phone.music.stream_paused=false;phone.music.stop();phone.music.stream=null
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1000
	while Time.get_ticks_msec()<deadline:
		if all_playbacks_retired(playbacks) and game.soundscape.playbacks_retired():break
		await process_frame
	check("explicitly used audio retires without outstanding native playback",all_playbacks_retired(playbacks) and game.soundscape.playbacks_retired())
	var unchanged:=hashes()==source_hashes
	check("runtime sources remain unchanged throughout the observation",unchanged)
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/phone-idle.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":source_hashes,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"scope":"Actual main-scene input, imported weighted-skin contact and phone services. Proves no hidden-pose transform updates; does not measure an FPS or CPU-time improvement. Vehicle, deep-water, finite-stone and mixer paths retain their separate product/swim/held/audio gates."},"\t"))
	game.queue_free();await process_frame;await process_frame
	print("OROM_PHONE_IDLE_OK" if passed else "OROM_PHONE_IDLE_FAILED")
	quit(0 if passed else 1)
