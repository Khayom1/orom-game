extends SceneTree
## Actual OROM world rendered into the 3D handset and camera. Run with a display,
## never as a headless screenshot substitute. Outputs are tagged Linux rendering.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var phone: Node3D
var report:={ "source":"Actual OROM scene through Godot %s Linux renderer"%Engine.get_version_info().string, "physical_A35":false, "checks":[]}

func _initialize() -> void:
	_run.call_deferred()

func pause_frames(count: int) -> void:
	for i in count:await process_frame
	await RenderingServer.frame_post_draw

func capture(name: String) -> void:
	await pause_frames(5)
	root.get_texture().get_image().save_png("res://build/phone-"+name+".png")
	phone.screen_viewport.get_texture().get_image().save_png("res://build/phone-screen-"+name+".png")

func check(title: String, value: bool) -> void:
	report.checks.append({"test":title,"passed":value})
	print(("PASS " if value else "FAIL ")+title)

func tap(point: Vector2) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=36;event.position=phone.focus_camera.unproject_position(phone.screen_to_global(point));event.pressed=true
	root.push_input(event,true)
	await process_frame
	event.pressed=false;root.push_input(event,true)
	await pause_frames(3)

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Phone capture needs real rendering");quit(2);return
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.smoke_test=true;game.life.save_enabled=false
	phone=game.products.phone
	phone.store.setup("user://phone-render-"+str(Time.get_ticks_usec()))
	game.player.global_position=Vector3(2,game._shore_height(2,8)+0.03,8)
	game.player.yaw=0.0;game.player.pitch=-0.08
	await pause_frames(5)
	game.player.first_person=false
	game.products.handle_action(&"phone")
	game.products.handle_action(&"camera")
	check("open phone camera action enters First Person",phone.is_open and game.player.first_person and not phone.focus_mode)
	game.products.handle_action(&"camera")
	await pause_frames(18)
	check("second camera action focuses actual handset and blocks walking",phone.focus_mode and root.get_camera_3d()==phone.focus_camera and not game.player.enabled)
	await capture("home")
	phone.ui.show_home(1);await capture("page-two")
	phone.ui.show_quick();await capture("quick")
	phone.ui.back();phone.ui.show_home(0)
	await tap(Vector2(70,407))
	check("real root touchscreen dispatch opens Maps on the 3D screen",phone.ui.current_app=="maps")
	await capture("map")
	phone.ui.show_home(0);await tap(Vector2(410,907))
	check("dock Camera responds to real touchscreen dispatch",phone.ui.current_app=="camera")
	await pause_frames(6)
	var before:int=phone.store.media.size()
	await tap(Vector2(240,875))
	await pause_frames(5)
	check("photo taken from actual world camera",phone.store.media.size()==before+1)
	await capture("camera")
	phone.set_camera_mode("video");phone.ui.open_app("camera")
	phone.start_recording()
	var time:=Time.get_ticks_msec()
	while phone.recording and Time.get_ticks_msec()-time<2600:
		phone.aim_camera(Vector2(1.2,0))
		await process_frame
	phone.stop_recording()
	await pause_frames(3)
	check("live world video records multiple frames",phone.store.media.size()==before+2 and phone.store.media[0].get("frames",0)>3)
	var rear_handset:Transform3D=phone.model.global_transform
	phone.switch_lens();phone.set_camera_mode("photo");phone.open_app("camera")
	var selfie_contact_clear:=true
	var maximum_handset_shift:=0.0
	for i in 8:
		await process_frame
		selfie_contact_clear=selfie_contact_clear and game.player.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform)
		maximum_handset_shift=maxf(maximum_handset_shift,rear_handset.origin.distance_to(phone.model.global_position))
	check("front lens retains actual finger clearance and reachable grip after video aiming",selfie_contact_clear and maximum_handset_shift<0.003)
	report.selfie_contact={"clear":selfie_contact_clear,"maximum_handset_shift_m":maximum_handset_shift}
	phone.shutter();await pause_frames(5)
	await capture("selfie")
	await tap(Vector2(78,875))
	check("camera Gallery button responds to real touchscreen dispatch",phone.ui.current_app=="gallery")
	await capture("gallery")
	if phone.store.media.size()>1:
		var video:Dictionary={}
		for item in phone.store.media:
			if item.type=="video":video=item;break
		if not video.is_empty():
			phone.ui._show_media(video);phone.gallery_toggle(video);await pause_frames(10)
			await capture("playback")
			check("gallery plays the saved actual video",phone.gallery_texture()!=null)
			report.video=phone.store.media_path(video)
	phone.open_app("weather");await capture("weather")
	phone.open_app("music");await capture("music")
	phone.put_away();await pause_frames(8)
	check("pocket closes Phone Focus and restores player camera and input",not phone.focus_mode and not phone.is_open and root.get_camera_3d()==game.player.camera and game.player.enabled)
	report.diagnostics=phone.diagnostics()
	report.media=phone.store.media
	report.media_directory=ProjectSettings.globalize_path(phone.store.root+"/media")
	var photos:=0
	for item in phone.store.media:
		var destination:="res://build/phone-camera-video.avi" if item.type=="video" else ("res://build/phone-camera-selfie.jpg" if photos==0 else "res://build/phone-camera-rear.jpg")
		DirAccess.copy_absolute(phone.store.media_path(item),destination)
		if item.type=="photo":photos+=1
	var file:=FileAccess.open("res://build/phone-render.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"\t"));file.close()
	phone.music.stop();phone.music.stream=null
	game.queue_free();await process_frame;await process_frame
	var ok:=true
	for item in report.checks:ok=ok and item.passed
	if ok:print("OROM_PHONE_RENDER_OK")
	quit(0 if ok else 1)
