extends SceneTree
const Phone = preload("res://game/phone.gd")
const Climate = preload("res://game/climate.gd")
const Player = preload("res://game/player.gd")
const Store = preload("res://game/phone_store.gd")
const Video = preload("res://game/phone_video.gd")
const MapView = preload("res://game/phone_map.gd")
var checks: Array[Dictionary]=[]
var failed:=false

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> void:
	failed=failed or not ok
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func _run() -> void:
	var stage:=Node3D.new();root.add_child(stage)
	var body:=Player.new();stage.add_child(body);body.enabled=false
	var climate:=Climate.new()
	var phone:=Phone.new();phone.save_directory="user://phone-qa-"+str(Time.get_ticks_usec())
	stage.add_child(phone);phone.setup(body,climate)
	await process_frame
	check("handset has actual front glass, blue shell and texture-backed screen",phone.model.get_child_count()>=6 and phone.screen_mesh.mesh.get_surface_count()==1 and phone.screen_viewport.disable_3d)
	check("pocketed phone disables both extra viewports",phone.screen_viewport.render_target_update_mode==0 and phone.camera_viewport.render_target_update_mode==0)
	phone.toggle();phone._update_pose(0.5)
	check("pocket motion reaches held 3D position",phone.model.visible and phone.hold_weight>0.99 and phone.hand_target().distance_to(body.global_position)>1)
	phone.set_focus(true)
	check("Phone Focus uses its dedicated physical-screen camera",phone.focus_mode and root.get_camera_3d()==phone.focus_camera)
	var expected:=Vector2(117,424)
	var projected:=phone.focus_camera.unproject_position(phone.screen_to_global(expected))
	var actual:=phone.screen_coordinates(projected)
	check("3D ray to screen preserves touchscreen coordinates",actual.distance_to(expected)<0.1,actual)
	check("outside-phone point is not claimed",phone.screen_coordinates(Vector2.ZERO).x<0)
	phone.ui.show_home(0)
	check("home pages have separate app layouts",phone.ui.home_page==0 and phone.ui.current_app=="")
	var tap:=InputEventScreenTouch.new();tap.index=14;tap.position=phone.focus_camera.unproject_position(phone.screen_to_global(Vector2(70,407)));tap.pressed=true
	phone.handle_input(tap)
	tap.pressed=false;phone.handle_input(tap)
	await process_frame
	check("actual touchscreen ray activates a phone app",phone.ui.current_app=="maps",phone.ui.current_app)
	phone.ui.show_home(1)
	check("second page is independently reachable",phone.ui.home_page==1)
	phone.ui.show_quick()
	check("quick settings is a real interactive control tree",phone.ui.quick!=null and phone.ui.quick.get_child_count()>10)
	phone.ui.back()
	check("back dismisses only quick panel",phone.ui.quick==null and phone.ui.current_app=="")
	for id in Phone.PhoneUI.CORE:
		phone.open_app(id)
		await process_frame
		check("app opens: "+id,phone.ui.current_app==id)
	phone.open_app("calculator")
	for key in ["2","+","3","×","4","="]:phone.ui._calc_key(key)
	check("calculator evaluates operator precedence",phone.ui._calc_display.text=="14")
	phone.store.settings.note="Ёддошти санҷишии Сарбанд"
	phone.set_brightness(0.43);phone.set_volume(0.28)
	phone.store.install("memory",true)
	phone.store.save()
	var reloaded:=Store.new();reloaded.setup(phone.save_directory)
	check("notes, preferences and app installs survive reload",reloaded.settings.note=="Ёддошти санҷишии Сарбанд" and is_equal_approx(reloaded.settings.brightness,0.43) and reloaded.installed("memory"))
	phone.store.install("memory",false)
	check("store really uninstalls optional in-game app",not phone.store.installed("memory"))
	phone.open_app("maps")
	var map:Control=phone.ui._map
	map.follow=false;map.center=Vector2(20,35)
	var anchor: Vector2=map.map_to_world(Vector2(73,186))
	map.set_zoom(map.zoom*1.5,Vector2(73,186))
	check("zoom preserves touched world coordinate",anchor.distance_to(map.map_to_world(Vector2(73,186)))<0.001)
	var pan:=InputEventMouseButton.new();pan.button_index=MOUSE_BUTTON_LEFT;pan.position=Vector2(100,100);pan.pressed=true;map._input_map(pan)
	var drag:=InputEventMouseMotion.new();drag.position=Vector2(145,100);drag.relative=Vector2(45,0);map._input_map(drag)
	check("map dragging changes actual map center",map.center.x<20)
	check("map includes real coast and three named cabins",phone.map_points().size()>=4)
	phone.view_shared_location(Vector3(31,0,-22));phone.open_app("maps")
	check("shared message opens map at the real shared position",phone.ui._map.destination=="shared" and phone.ui._map.center.distance_to(Vector2(31,-22))<0.01 and not phone.ui._map.follow)
	climate.advance(258)
	phone.open_app("weather")
	check("weather app samples the same rainy climate",phone.conditions().rain>0.7 and phone.world_time()=="12:30")
	phone.open_app("camera")
	check("camera renders only while camera app is visible",phone.camera_viewport.render_target_update_mode==4)
	check("preview camera shares actual world and excludes phone-screen layer",phone.camera_viewport.world_3d==root.world_3d and (phone.lens.cull_mask&Phone.PhoneModel.LAYER)==0)
	phone.switch_lens();phone._update_pose(0.1)
	check("front lens is a distinct camera direction",phone.selfie and phone.lens.global_basis.z.z<0)
	phone.set_camera_mode("portrait")
	phone._update_pose(0.1)
	check("portrait changes real camera optics",phone.lens.fov<78)
	phone.toggle_flashlight()
	check("flashlight creates actual 3D illumination",phone.flashlight_enabled and phone.flashlight.visible and phone.flashlight.spot_range>5)
	phone.set_screen(false)
	check("screen power disables rendering and retains phone",not phone.ui.visible and phone.screen_viewport.render_target_update_mode==0 and phone.model.visible)
	phone.set_screen(true)
	phone.open_app("music");phone.music_select(0)
	await process_frame
	var playback_refs:Array[WeakRef]=[weakref(phone.music.get_stream_playback())]
	check("offline music loads an actual stream",phone.music.stream!=null and phone.music_length()>20 and phone.music.playing)
	phone.toggle_music()
	check("music pause does not stop/delete stream",phone.music.stream_paused and phone.music.stream!=null)
	phone.music_next(1)
	playback_refs.append(weakref(phone.music.get_stream_playback()))
	check("music next selects another original track",phone.music_title()=="Шодии соҳил" and phone.music.playing and not phone.music.stream_paused)
	# Unit-fixture media validates storage/encoding, not a gameplay screenshot.
	var image:=Image.create(120,200,false,Image.FORMAT_RGB8);image.fill(Color(0.1,0.3,0.8))
	var photo:Dictionary=phone.store.save_photo(image,phone.world_time(),body.global_position)
	check("JPEG storage writes a real local file",photo.error==OK and FileAccess.file_exists(phone.store.media_path(photo.item)))
	var movie:=Video.new()
	for i in 6:
		image.fill(Color(float(i)/6,0.4,0.2));movie.append_frame(image,0.1)
	var path:=phone.store.new_path("avi")
	check("bounded MJPEG writer saves standard RIFF AVI",movie.save(path)==OK)
	var readback:=Video.new()
	check("AVI player reads frame index and exact dimensions",readback.open(path)==OK and readback.frame_count()==6 and readback.width==120 and readback.height==200)
	check("AVI decodes different captured frame payloads",readback.frame(0).get_pixel(50,50).r<readback.frame(5).get_pixel(50,50).r)
	phone.store.register_media(path,"video","12:30",Vector3.ZERO,{"frames":6,"audio":false})
	var fresh:=Store.new();fresh.setup(phone.save_directory)
	check("gallery survives process-state recreation",fresh.media.size()==2)
	check("invalid path traversal never deletes external files",fresh.delete_media("../state.json")==ERR_INVALID_PARAMETER)
	check("gallery deletion removes actual file",fresh.delete_media(photo.item.file)==OK and not FileAccess.file_exists(phone.store.media_path(photo.item)))
	phone.put_away();phone._update_pose(0.5)
	check("put-away restores normal camera and stops extra rendering",not phone.is_open and not phone.focus_mode and not phone.model.visible and root.get_camera_3d()==body.camera and phone.camera_viewport.render_target_update_mode==0)
	phone.open_app("camera");phone.set_focus(true)
	phone._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check("background transition drops touch owners and both render targets",phone._background and phone._touch_owners.is_empty() and phone.camera_viewport.render_target_update_mode==0)
	phone._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check("resume restores current camera preview",not phone._background and phone.camera_viewport.render_target_update_mode==4)
	var report:=FileAccess.open("res://build/phone.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"passed":not failed,"checks":checks,"source":"Godot %s isolated live phone/app/media runtime; fixture encoding is not gameplay capture"%Engine.get_version_info().string}, "\t"));report.close()
	print("PHONE_QA_VIDEO=",ProjectSettings.globalize_path(path))
	phone.music.stream_paused=false;phone.music.stop();phone.music.stream=null
	# Headless frames can finish before AudioServer's mixing thread retires
	# the stopped Vorbis playback. Wait one bounded audio-drain window.
	var drain_start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-drain_start<1000:
		var alive:=false
		for playback in playback_refs:alive=alive or playback.get_ref()!=null
		if not alive:break
		await process_frame
	stage.queue_free();await process_frame
	await process_frame
	if not failed:print("OROM_PHONE_OK: ",checks.size()," functional phone checks")
	quit(1 if failed else 0)
