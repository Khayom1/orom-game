extends SceneTree
## LEAD-PERF-01. External observer only; no shipping source modifications.
## Static ABBA isolates Environment depth fog. Motion uses ordinary game input.
const Scene = preload("res://game/main.tscn")
const Layout = preload("res://game/rural_layout.gd")
const Climate = preload("res://game/climate.gd")
var game: Node3D
var car: RigidBody3D
var args: Dictionary = {}
var blocks: Array[Dictionary] = []
var checks: Array[Dictionary] = []
var viewport_rows: Array[Dictionary] = []
var stream_rows: Array[Dictionary] = []
var phase := "setup"
var output := ""
var motion := false
var driving := false
var path: Array[Vector3] = []
var segment := 0
var gas := false
var braking := false
var physics_ticks := 0
var supported_ticks := 0
var motion_distance := 0.0
var maximum_step := 0.0
var last_position := Vector3.ZERO
var query_last_usec := 0
var active_query_index := -1
var initial_weather: Dictionary = {}
var measurement_started_usec := 0
var preparation: Dictionary = {}
var ordinary_before_sample: Dictionary = {}
var ordinary_before_teardown: Dictionary = {}
var ordinary_after_teardown: Dictionary = {}
var audio_retirement: Dictionary = {}
var pipeline_observations: Array[Dictionary] = []

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mq-") and "=" in arg:
			var parts := arg.trim_prefix("--mq-").split("=",true,1)
			args[parts[0]]=parts[1]
	_run.call_deferred()

func require(label: String, value: bool, detail: Variant = null) -> bool:
	checks.append({"test":label,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))
	return value

func point(v: Vector3) -> Array: return [v.x,v.y,v.z]

func draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func _physics_observe() -> void:
	if not motion:return
	var actor: Node3D = car if driving else game.player
	var step: float=actor.global_position.distance_to(last_position)
	last_position=actor.global_position;motion_distance+=step;maximum_step=maxf(maximum_step,step)
	physics_ticks+=1
	if driving:
		if car.wheel_contacts.all(func(v):return v):supported_ticks+=1
		_drive_input()
	elif game.player.is_on_floor():supported_ticks+=1

func _drive_input() -> void:
	var p:=Vector2(car.position.x,car.position.z)
	while segment<path.size()-2:
		var a:=Vector2(path[segment].x,path[segment].z)
		var b:=Vector2(path[segment+1].x,path[segment+1].z)
		if (p-a).dot(b-a)>(b-a).length_squared():segment+=1
		else:break
	var a:=Vector2(path[segment].x,path[segment].z)
	var b:=Vector2(path[segment+1].x,path[segment+1].z)
	var t:=clampf((p-a).dot(b-a)/maxf((b-a).length_squared(),.01),0,1)
	var wanted:=a.distance_to(b)*t+clampf(3.2+car.movement_speed()*.65,3.2,7)
	var target:Vector3=path.back()
	for i in range(segment,path.size()-1):
		var length:=path[i].distance_to(path[i+1])
		if wanted<=length:target=path[i].lerp(path[i+1],wanted/length);break
		wanted-=length
	var local:Vector3=car.global_basis.inverse()*(target-car.position)
	var curvature:=2*local.x/maxf(local.x*local.x+local.z*local.z,1)
	var steering:=clampf(atan(2.97*curvature)/lerpf(.52,.26,clampf(car.movement_speed()/16,0,1)),-1,1)
	var desired:=minf(5.0,sqrt(1.25/maxf(absf(curvature),.025)))
	if car.streaming_blocked:desired=0
	var accelerate:bool=car.speed_mps<desired-.12 and desired>.1
	var brake:bool=car.speed_mps>desired+.25 or desired<.1
	if accelerate!=gas:gas=accelerate;key(KEY_W,gas)
	if brake!=braking:braking=brake;key(KEY_SPACE,braking)
	var drag:=InputEventScreenDrag.new();drag.index=81
	drag.position=Vector2(140+steering*96,570);drag.relative=Vector2.ZERO
	root.push_input(drag,true)

func stream_observation() -> Dictionary:
	var begin:=Time.get_ticks_usec()
	var row:Dictionary={"at_usec":begin,"phase":phase,"stream":game.world_stream.diagnostics(),"world":game.rural_world.diagnostics(),"population":game.rural_life.diagnostics(),"player":point(game.player.global_position),"query_cost_us":0}
	row.query_cost_us=Time.get_ticks_usec()-begin
	return row

func counters() -> Dictionary:
	var begin:=Time.get_ticks_usec()
	var values:Dictionary={
		"process_monitor_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000,
		"physics_monitor_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
		"navigation_monitor_ms":Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS)*1000,
		"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objects_drawn":Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"static_memory_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),
		"video_memory_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"texture_memory_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		"buffer_memory_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
		"physics_active_objects":Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"physics_collision_pairs":Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		"render_setup_cpu_ms":RenderingServer.get_frame_setup_time_cpu(),
		"viewports":[],"stream_observation":active_query_index,"physics_ticks":physics_ticks,
		"player":point(game.player.global_position),"motion_distance_m":motion_distance,
		"climate_hour":game.climate.conditions.hour,"fog_density":game.world_environment.environment.fog_density,
		"render_scale":root.scaling_3d_scale,"sampling_cost_us":0}
	for item in viewport_rows:
		var viewport:Viewport=item.node
		var active:bool=viewport==root or viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED
		var rid:=viewport.get_viewport_rid()
		var row:Dictionary={"id":item.id,"active":active,"cpu_ms":null,"gpu_ms":null,"cpu_raw_ms":0.0,"gpu_raw_ms":0.0,"passes":{}}
		if active:
			row.cpu_raw_ms=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			row.gpu_raw_ms=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(row.cpu_raw_ms) and row.cpu_raw_ms>0:row.cpu_ms=row.cpu_raw_ms
			if is_finite(row.gpu_raw_ms) and row.gpu_raw_ms>0:row.gpu_ms=row.gpu_raw_ms
			for pair in [["visible",RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE],["shadow",RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW],["canvas",RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]]:
				row.passes[pair[0]]={"draw_calls":RenderingServer.viewport_get_render_info(rid,pair[1],RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":RenderingServer.viewport_get_render_info(rid,pair[1],RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),"objects":RenderingServer.viewport_get_render_info(rid,pair[1],RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)}
		row.timing_status="available" if row.cpu_ms!=null and row.gpu_ms!=null else ("inactive_viewport" if not active else "nonpositive_or_unavailable_query")
		values.viewports.append(row)
	values.sampling_cost_us=Time.get_ticks_usec()-begin
	return values

func pipeline_observation() -> Dictionary:
	# Actual native counts only, inside the already-timed preparation loop.
	# These getters may wait for a renderer mutex; retain their full query cost.
	var started:int=Time.get_ticks_usec()
	var row:Dictionary={"at_usec":started,"frame":Engine.get_frames_drawn(),
		"canvas":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS),
		"mesh":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
		"surface":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
		"draw":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
		"specialization":Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)}
	row.finished_usec=Time.get_ticks_usec();row.query_cost_us=row.finished_usec-started
	pipeline_observations.append(row)
	return row

func system_snapshot() -> Dictionary:
	return {"at_usec":Time.get_ticks_usec(),"inspection":game.inspection,"world_save_enabled":game.world_save.enabled,"soundscape_enabled":game.soundscape.enabled,"time_scale":Engine.time_scale,"physics_ticks_per_second":Engine.physics_ticks_per_second}

func report() -> Dictionary:
	return {"schema":"orom-mobile-quality-profile-v2","passed":checks.all(func(c):return c.passed),"complete":phase=="done","case":args,"checks":checks,"blocks":blocks,"stream_observations":stream_rows,"preparation":preparation,"system_snapshots":{"before_sample":ordinary_before_sample,"before_teardown":ordinary_before_teardown,"after_teardown":ordinary_after_teardown},"audio_retirement":audio_retirement,"pipeline_compilation_observations":pipeline_observations,
		"engine":Engine.get_version_info(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name(),"debug_build":OS.is_debug_build(),"resolution":[root.size.x,root.size.y],"window_size":[DisplayServer.window_get_size().x,DisplayServer.window_get_size().y],"visible_rect":[root.get_visible_rect().size.x,root.get_visible_rect().size.y],"scaled_3d_size_estimate":[floori(root.size.x*root.scaling_3d_scale),floori(root.size.y*root.scaling_3d_scale)],"scaled_3d_size_note":"floor(window dimension × viewport scale); allocation alignment may differ; source viewport values are preserved","settings":game.settings.duplicate(),"max_fps":Engine.max_fps,"physics_ticks_per_second":Engine.physics_ticks_per_second,"time_scale":Engine.time_scale,"vsync_mode":DisplayServer.window_get_vsync_mode(),"audio_driver":AudioServer.get_driver_name(),"inspection":game.inspection,"world_save_enabled":game.world_save.enabled,"soundscape_enabled":game.soundscape.enabled,"user_data_dir":OS.get_user_data_dir(),"initial_weather":initial_weather,
		"scope":{"pipeline_compilations":"Actual Performance counts at existing >=2s preparation milestones only, never compilation duration. Native getters can wait for a renderer mutex; query cost stays in readiness wall time and is recorded. Some Performance monitors may lag up to1s. Cache writes/counts alone do not establish stall causality.","static":"All scene processing frozen after physical/stream readiness. ABBA changes Environment.fog_enabled only. Sky/water mist, sun, exposure, geometry and camera remain authored and identical. This isolates depth fog rendering, not whole-weather or shipping CPU cost.","motion":"Ordinary scene, fresh user data, actual keyboard/multitouch controls, one disclosed initial placement. Audio, AI, physics, stream and persistence remain active. Balanced30, fixed0.85 scale; adaptive deliberately disabled for comparability. Authored weather continues to advance.","timing":"Monotonic frame_post_draw intervals, not presentation timing. Performance monitors may be delayed up to1s; they are sampled values, not independently instrumented script sections. Viewport GPU/CPU queries are measured native values only; nonpositive/unavailable is null. GPU query on software Vulkan is software-renderer timing, never phone hardware. Observer overhead is retained in wall intervals and separately recorded."}}

func save_report() -> void:
	var file:=FileAccess.open(output,FileAccess.WRITE)
	if file==null:push_error("Cannot save mobile quality report");quit(8);return
	file.store_string(JSON.stringify(report(),"\t"));file.close()

func sample(label:String, fog_enabled:bool, seconds:float) -> void:
	phase=label
	game.world_environment.environment.fog_enabled=fog_enabled
	for i in 24:await draw()
	stream_rows.append(stream_observation());active_query_index=stream_rows.size()-1
	query_last_usec=Time.get_ticks_usec()
	var first_frame:=Engine.get_frames_drawn()
	var last_frame:=first_frame
	var started:=Time.get_ticks_usec();var previous:=started
	var rows:Array[Dictionary]=[]
	var requested:=int(args.get("frames","60"))
	while rows.size()<requested or float(Time.get_ticks_usec()-started)/1000000.0<seconds:
		await draw()
		var now:=Time.get_ticks_usec();var frame:=Engine.get_frames_drawn()
		var row:=counters()
		row.at_usec=now;row.interval_ms=float(now-previous)/1000.0;row.frame=frame;row.frame_delta=frame-last_frame
		rows.append(row);previous=now;last_frame=frame
		if motion and now-query_last_usec>=500000:
			stream_rows.append(stream_observation());active_query_index=stream_rows.size()-1;query_last_usec=Time.get_ticks_usec()
		if now-started>120000000:require("sample completes within120wall seconds",false,label);break
	var ended:=Time.get_ticks_usec()
	var image:=root.get_texture().get_image()
	var image_path:=output.get_basename()+"-"+label+".png"
	var saved:=image.save_png(image_path)==OK
	var elapsed_intervals:=0.0
	for row in rows:elapsed_intervals+=row.interval_ms
	var summary:Dictionary={"label":label,"fog_enabled":fog_enabled,"fog_density":game.world_environment.environment.fog_density,"started_usec":started,"last_draw_usec":previous,"post_sampling_usec":ended,"first_frame":first_frame,"last_frame":last_frame,"warmup_draws":24,"raw":rows,"observed_fps":float(rows.size())*1000.0/maxf(elapsed_intervals,.0001),"image":{"path":image_path,"saved":saved},"camera_position":point(root.get_camera_3d().global_position),"camera_basis":str(root.get_camera_3d().global_basis),"camera_far":root.get_camera_3d().far,"sun_shadows":game.sun.shadow_enabled,"shadow_distance":game.sun.directional_shadow_max_distance}
	blocks.append(summary)
	require("actual complete render intervals "+label,rows.size()>=requested and rows.all(func(row):return row.frame_delta==1 and row.interval_ms>0))
	require("actual screenshot "+label,saved)
	save_report();print("OROM_MOBILE_QUALITY_BLOCK "+label+" "+str(summary.observed_fps))

func wait_ready(at:Vector3, stable_required:int) -> bool:
	var until:=Time.get_ticks_msec()+90000
	var stable:=0
	var started:=Time.get_ticks_usec()
	var turns:=0
	var next_log:=started+2000000
	while Time.get_ticks_msec()<until:
		# Whole queue must finish before a steady-state comparison. Rendering
		# every staging step made the first two software-host probes exceed90s;
		# preserve those failures and retain exactly the same readiness predicate.
		await process_frame
		turns+=1
		var s:Dictionary=game.world_stream.diagnostics()
		var w:Dictionary=game.rural_world.diagnostics()
		var ready:bool=game.world_stream.is_area_ready(at,12) and bool(s.backdrop_ready) and int(s.queued_cells)==0 and not bool(s.worker_active) and not bool(s.finalizing) and not bool(w.decor_pending) and w.sites_building.is_empty()
		if Time.get_ticks_usec()>=next_log:
			var compiled:Dictionary=pipeline_observation()
			print("OROM_MOBILE_QUALITY_PREP ",JSON.stringify({"pipeline_compilations":compiled,"turns":turns,"elapsed_ms":float(Time.get_ticks_usec()-started)/1000,"rendered_frames":Engine.get_frames_drawn(),"queued":s.queued_cells,"resident":s.resident_cells,"process_monitor_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000,"physics_monitor_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000}))
			next_log=Time.get_ticks_usec()+2000000
		# A native getter can wait for the renderer. Its observation overhead must
		# not turn a result after the original90s deadline into readiness success.
		if Time.get_ticks_msec()>=until:break
		stable=stable+1 if ready else 0
		if stable>=stable_required:
			preparation={"render_loop_disabled":not RenderingServer.render_loop_enabled,"simulation_paused":paused,"uncapped_builders_only":Engine.max_fps==0,"wall_ms":float(Time.get_ticks_usec()-started)/1000,"process_turns":turns,"stable_turns":stable,"stream":s,"world":w}
			return true
	stream_rows.append(stream_observation());return false

func finish() -> void:
	motion=false;key(KEY_W,false);key(KEY_SPACE,false)
	if is_instance_valid(car):car.set_controls(0,0,1)
	ordinary_before_teardown=system_snapshot()
	var audio:Node=game.soundscape
	audio_retirement={"started_usec":Time.get_ticks_usec()}
	var retired:int=audio.shutdown()
	var until:=Time.get_ticks_msec()+3000
	while not audio.playbacks_retired() and Time.get_ticks_msec()<until:
		OS.delay_msec(10);await process_frame
	var retired_ok:bool=audio.playbacks_retired()
	audio_retirement.merge({"requested_native_playbacks":retired,"retired":retired_ok,"finished_usec":Time.get_ticks_usec()})
	ordinary_after_teardown=system_snapshot()
	require("ambient native playback retirement",retired_ok,retired)
	phase="done";save_report()
	var okay:bool=checks.all(func(c):return c.passed)
	game.queue_free()
	for i in 8:await process_frame
	print("OROM_MOBILE_QUALITY_"+("OK" if okay else "FAIL"));quit(0 if okay else 1)

func _run() -> void:
	output=str(args.get("output","res://build/mobile-quality.json"))
	if DisplayServer.get_name()=="headless":push_error("Actual renderer required");quit(2);return
	root.size=Vector2i(int(args.get("width","1280")),int(args.get("height","720")))
	RenderingServer.render_loop_enabled=false
	game=Scene.instantiate();root.add_child(game)
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	initial_weather=Climate.sample(14.4 if args.get("weather","fog")=="fog" else 9.0)
	game.climate.elapsed_seconds=((14.4 if args.get("weather","fog")=="fog" else 9.0)-Climate.START_HOUR)*60
	game._update_climate(0)
	var mode:=str(args.get("mode","static"));driving=mode=="drive"
	var at:=Vector3(0,0,8)
	if args.get("place","open")=="village":at=Vector3(4,6.5,114)
	if driving:
		path.assign(Layout.ROADS[0].points.slice(1,7));at=path[0]+Vector3(3,.06,0)
	at.y=game._walk_height(at.x,at.z)+.06
	game.player.enabled=false;game.player.set_physics_process(false);game.player.position=at
	game.player.yaw=PI if args.get("place","open")=="village" or driving else 0.0
	game.player.pitch=-.10;game.player.first_person=true;game.player.reset_motion()
	game._update_rural_observers()
	game._update_climate(0)
	viewport_rows=[{"id":"root","node":root},{"id":"phone_screen","node":game.products.phone.screen_viewport},{"id":"phone_camera","node":game.products.phone.camera_viewport}]
	for row in viewport_rows:RenderingServer.viewport_set_measure_render_time(row.node.get_viewport_rid(),true)
	# Preconditioning is not a startup or shipping-CPU measurement. Keep the
	# real builders and all their content, but pause unrelated actors/physics.
	paused=true;Engine.max_fps=0
	game.world_stream.process_mode=Node.PROCESS_MODE_ALWAYS
	game.rural_world.process_mode=Node.PROCESS_MODE_ALWAYS
	if not require("fully settled actual terrain/decor before sample",await wait_ready(at,6)):
		paused=false;Engine.max_fps=30;RenderingServer.render_loop_enabled=true
		await finish();return
	game.world_stream.process_mode=Node.PROCESS_MODE_INHERIT
	game.rural_world.process_mode=Node.PROCESS_MODE_INHERIT
	paused=false;Engine.max_fps=30
	RenderingServer.render_loop_enabled=true
	game.player.set_physics_process(true);game.player.enabled=true
	for i in 30:await physics_frame
	ordinary_before_sample=system_snapshot()
	require("ordinary source16 systems active",not game.inspection and game.world_save.enabled and game.soundscape.enabled and Engine.time_scale==1.0,ordinary_before_sample)
	require("phone renderers remain disabled while pocketed",game.products.phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and game.products.phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	if mode=="static":
		game.frame_sampling_active=false;game.climate.elapsed_seconds=(14.4-Climate.START_HOUR)*60 if args.get("weather","fog")=="fog" else (9.0-Climate.START_HOUR)*60
		game._update_climate(0)
		for node in game.find_children("*","",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED
		game.process_mode=Node.PROCESS_MODE_DISABLED
		for index in 4:
			await sample("%02d-%s"%[index,"fog-on" if index in [1,2] else "fog-off"],index in [1,2],0)
	else:
		if driving:
			car=game.products.fleet[0];car.freeze=true;car.global_position=path[0]+Vector3.UP*.70;car.rotation=Vector3(0,PI,0);car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO;car.freeze=false;car.set_meta("stream_frozen",false)
			for i in 150:await physics_frame
			var door_at:Vector3=car.global_transform*Vector3(-1.7,0,.1);door_at.y=game._walk_height(door_at.x,door_at.z)+.045
			game.player.position=door_at;game.player.reset_motion()
			for i in 4:await physics_frame
			require("real driver door accepts staged initial actor",car.doors[0].use(game.player,&"vehicle_enter"))
			for i in 100:await physics_frame
			if not require("actual driver entry finished",game.products.seat==0 and game.controls.driver_controls and not game.products.transition):await finish();return
			var touch:=InputEventScreenTouch.new();touch.index=81;touch.position=Vector2(140,570);touch.pressed=true;root.push_input(touch,true)
		last_position=car.global_position if driving else game.player.global_position
		motion=true;physics_frame.connect(_physics_observe)
		if not driving:key(KEY_W,true)
		await sample(mode+"-"+str(args.get("weather","fog")),true,float(args.get("seconds","20")))
		motion=false;key(KEY_W,false);key(KEY_SPACE,false)
		require("movement is real physics displacement",motion_distance>10 and physics_ticks>100,{"distance_m":motion_distance,"physics_ticks":physics_ticks,"maximum_step_m":maximum_step,"supported_ratio":float(supported_ticks)/maxi(1,physics_ticks)})
		require("no post-setup physical position jump",maximum_step<.3)
	await finish()
