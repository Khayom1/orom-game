extends SceneTree
## One disclosed start cut, then real keyboard/production Player in the live
## full product. Original PNG timestamps encode actual capture wall time.
const Scene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
var game:Node3D
var checks:Array[Dictionary]=[]
var pictures:Array[Dictionary]=[]
var observing:=false
var previous:=Vector3.ZERO
var travelled:=0.0
var maximum_step:=0.0
var maximum_support_error:=0.0
var unsupported:=0
var seam_frames:=[0,0]
var returning:=false

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func key(pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=KEY_W;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func monitor()->void:
	if not observing:return
	var at:Vector3=game.player.position
	maximum_step=maxf(maximum_step,at.distance_to(previous))
	travelled+=Vector2(at.x-previous.x,at.z-previous.z).length();previous=at
	maximum_support_error=maxf(maximum_support_error,absf(at.y-Rural.walk_height(at.x,at.z)))
	if at.z>214 and at.z<218:
		seam_frames[1 if returning else 0]+=1
		if not game.player.is_on_floor():unsupported+=1

func run()->void:
	root.size=Vector2i(1280,720)
	check("actual Mobile renderer",DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="mobile")
	if not checks[-1].passed:quit(1);return
	DirAccess.make_dir_recursive_absolute("res://build/terrain-quality-motion")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.controls.hud_visible=false;game.frame_sampling_active=false
	game.settings.adaptive=false;game.settings.quality=1;game.settings.fps=0;game._apply_settings()
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.position=Vector3(0,Rural.walk_height(0,211)+.025,211);game.player.reset_motion()
	game.player.first_person=true;game.player.yaw=PI;game.player.pitch=-.13
	game._update_rural_observers();RenderingServer.set_render_loop_enabled(false)
	var began:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<45000:
		await process_frame
		var state:Dictionary=game.world_stream.diagnostics()
		if state.backdrop_ready and not state.worker_active and not state.finalizing and state.queued_cells==0 and game.world_stream.is_area_ready(Vector3(0,7.2,220),12):break
	RenderingServer.set_render_loop_enabled(true)
	check("actual seam colliders loaded",game.world_stream.is_area_ready(Vector3(0,7.2,220),12))
	game.climate.elapsed_seconds=(8.5-game.Climate.START_HOUR)*60;game._update_climate(0)
	game.player.enabled=true;game.player.set_physics_process(true)
	for i in 24:await process_frame;await RenderingServer.frame_post_draw
	previous=game.player.position;observing=true;physics_frame.connect(monitor)
	var begin:=Time.get_ticks_usec();key(true)
	for draw in 240:
		await process_frame;await RenderingServer.frame_post_draw
		var at:Vector3=game.player.position
		var path:="res://build/terrain-quality-motion/frame-%04d.png"%draw
		var saved:=root.get_texture().get_image().save_png(path)==OK
		pictures.append({"path":path,"sha256":FileAccess.get_sha256(path),"wall_usec":Time.get_ticks_usec()-begin,"position":at,"returning":returning,"saved":saved,"stream":game.world_stream.diagnostics()})
		if not returning and at.z>=224:
			returning=true;game.player.yaw=0
		if returning and at.z<=208:break
		if Time.get_ticks_usec()-begin>120000000:break
	key(false);observing=false;physics_frame.disconnect(monitor)
	check("real visible keyboard walk crosses outward and back",returning and game.player.position.z<=208 and travelled>28,{"travelled_m":travelled,"end":game.player.position,"seam_physics_observations":seam_frames})
	check("physics support retained through both rendered crossings",unsupported==0 and seam_frames[0]>20 and seam_frames[1]>20 and maximum_support_error<.20,{"unsupported":unsupported,"max_support_error_m":maximum_support_error})
	check("no physical jump/reset during live traversal",maximum_step<.25,maximum_step)
	check("actual motion frames saved",pictures.size()>12 and pictures.all(func(row):return row.saved),pictures.size())
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"frames":pictures,"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[1280,720],"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"source_hashes":{},"scope":"Real full-product keyboard walking, one initial placement and two test-selected headings; no later position edits. First-person product camera. Simulation, streaming and climate active, adaptive disabled. Inspection save/ambient audio disabled and Dummy audio. Actual PNG wall timestamps for silent documentary video, including readback/PNG overhead; not an FPS benchmark or audio/A35 acceptance."}
	for path in ["game/world_stream.gd","game/player.gd","game/main.gd","game/rural_layout.gd","shaders/rural_terrain.gdshader","shaders/terrain.gdshader","shaders/terrain_quality_projection.gdshaderinc","qa/terrain_quality_motion.gd"]:report.source_hashes[path]=FileAccess.get_sha256("res://"+path)
	FileAccess.open("res://build/terrain-quality-motion.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	game.queue_free()
	for i in 14:await physics_frame
	print("OROM_TERRAIN_QUALITY_MOTION_OK" if passed else "OROM_TERRAIN_QUALITY_MOTION_FAILED");quit(0 if passed else 1)
