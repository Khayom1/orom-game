extends SceneTree
## Reproducible local render samples. No Galaxy A35 or thermals claim.
const Scene=preload("res://game/main.tscn")
var game: Node3D
var results: Array[Dictionary]=[]
var label:="development"

func _initialize() -> void: _run.call_deferred()

func draw_frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func sample(title: String) -> void:
	await draw_frames(18)
	var intervals: Array[float]=[]
	var calls: Array[float]=[]
	var tris: Array[float]=[]
	var started:=Time.get_ticks_usec()
	var previous:=started
	for frame in 60:
		await process_frame
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		intervals.append(float(now-previous)/1000.0);previous=now
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		tris.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var elapsed:=float(Time.get_ticks_usec()-started)/1000000.0
	intervals.sort();calls.sort();tris.sort()
	var row:={"scenario":title,"sample_frames":60,"elapsed_seconds":elapsed,"mean_fps":60.0/elapsed,"frame_p50_ms":intervals[30],"frame_p95_ms":intervals[57],"median_draw_calls":calls[30],"median_primitives":tris[30],"engine_static_mib":float(Performance.get_monitor(Performance.MEMORY_STATIC))/1048576.0,"reported_video_mib":float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))/1048576.0,"render_scale":root.scaling_3d_scale}
	if game.get("world_stream")!=null:row["world_stream"]=game.world_stream.diagnostics()
	if game.get("rural_life")!=null:row["rural_population"]=game.rural_life.diagnostics()
	results.append(row);print("OROM_PROFILE_SAMPLE ",JSON.stringify(row))
	root.get_texture().get_image().save_png("res://build/profile-"+title+".png")

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Profiling requires actual rendering");quit(2);return
	var arguments:=OS.get_cmdline_user_args()
	if not arguments.is_empty():label=arguments[0]
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.controls.hud_visible=false
	game.player.global_position=Vector3(0,game._shore_height(0,7)+0.05,7)
	game.player.yaw=0;game.player.pitch=-0.18
	game.climate.elapsed_seconds=0
	await sample("coast")
	if game.get("products")!=null:
		game.products.phone.toggle();game.products.phone.set_focus(true)
		await sample("phone-home")
		game.products.phone.open_app("camera")
		await sample("phone-camera")
		game.products.phone.put_away()
	if game.get("settlement")!=null:
		game.player.global_position=Vector3(5,game._walk_height(5,124)+0.05,124)
		game.player.yaw=PI;game.player.pitch=-0.06;game.player.first_person=true
		await sample("village-street")
		var home: Node3D=game.settlement.buildings[0]
		game.player.global_position=home.to_global(Vector3(-.8,.05,-4.4))
		var direction: Vector3=home.to_global(Vector3(1.5,1.3,.3))-(game.player.global_position+Vector3.UP*1.62)
		game.player.yaw=atan2(-direction.x,-direction.z)
		game.player.pitch=asin(direction.normalized().y)
		game.player.reset_motion()
		await sample("village-home")
	if game.get("rural_world")!=null:
		for place in [{"name":"bogiston","at":Vector3(-250,34.05,760),"site":"bogiston"},{"name":"chashmasor","at":Vector3(280,92.05,1490),"site":"chashmasor"},{"name":"orchard","at":Vector3(-390,29.0,705),"site":""}]:
			# Explicitly staged profiling locations. Hold gravity until real streamed
			# support exists; elapsed loading is reported separately from frames.
			game.player.set_physics_process(false)
			game.player.global_position=place.at;game.player.reset_motion()
			game.player.yaw=PI;game.player.pitch=-.07;game.player.first_person=true
			game._update_rural_observers()
			var start:=Time.get_ticks_msec()
			var ready:=false
			while Time.get_ticks_msec()-start<30000:
				ready=game.world_stream.is_area_ready(place.at,8) and (str(place.site).is_empty() or game.rural_world.sites.has(place.site))
				if ready:break
				await draw_frames(1)
			if not ready:push_error("Profile location lacks actual streamed support: "+str(place.name));quit(2);return
			game.player.global_position.y=game._walk_height(place.at.x,place.at.z)+.05
			game.player.set_physics_process(true)
			await sample(str(place.name))
			results[-1]["staged_load_and_sample_wall_ms"]=Time.get_ticks_msec()-start
	var result:={"label":label,"engine":Engine.get_version_info().string,"platform":OS.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"resolution":[1280,720],"quality":"balanced, adaptive disabled, 30FPS cap","samples":results,"physical_A35":false,"limitations":"Software renderer, shared host CPU, short sequential render samples. These are neither controlled hardware benchmarks nor Android battery/thermal measurements."}
	var file:=FileAccess.open("res://build/profile.json",FileAccess.WRITE);file.store_string(JSON.stringify(result,"\t"));file.close()
	print("OROM_PROFILE_OK ",label)
	game.queue_free();await process_frame;await process_frame
	quit(0)
