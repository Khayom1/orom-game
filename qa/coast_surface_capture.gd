extends SceneTree
## Same actual assembled scene/camera/lighting for the exact published shader
## and the candidate. This is an uncapped frozen-scene render comparison, not
## a gameplay benchmark or Galaxy A35 performance result.
const Scene=preload("res://game/main.tscn")
const Shore=preload("res://game/shore.gd")
const Before=preload("res://qa/fixtures/terrain_2939.gdshader")
const After=preload("res://shaders/terrain.gdshader")
const BASELINE_SHA="ca6828e6e6edeb641b54ac2bfecee72f724f0f0faf17190ae65460009c602bab"
var game:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
var results:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var source_before:Dictionary={}

func _initialize() -> void:_run.call_deferred()

func check(title:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw

func sources() -> Dictionary:
	var result:Dictionary={}
	for path:String in ["qa/coast_surface_capture.gd","qa/fixtures/terrain_2939.gdshader","shaders/terrain.gdshader","shaders/shore.gdshaderinc","game/shore.gd","game/atmosphere.gd","assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg","assets/visual/ground_rough.jpg","assets/surfaces/dry_river_pebbles.jpg","assets/surfaces/dry_river_pebbles_normal.jpg"]:
		result[path]=FileAccess.get_sha256("res://"+path)
	return result

func lighting() -> Dictionary:
	var env:Environment=game.world_environment.environment
	return {"sun_basis":str(game.sun.global_basis),"sun_energy":game.sun.light_energy,"sun_color":str(game.sun.light_color),"ambient_energy":env.ambient_light_energy,"ambient_color":str(env.ambient_light_color),"exposure":env.tonemap_exposure,"white":env.tonemap_white,"mapper":env.tonemap_mode,"clock":game.clock_seconds}

func sample(title:String) -> Image:
	await frames(10)
	var intervals:Array[float]=[]
	var calls:Array[float]=[]
	var primitives:Array[float]=[]
	var started:=Time.get_ticks_usec()
	var previous:=started
	for i in 60:
		await process_frame;await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		intervals.append(float(now-previous)/1000.0);previous=now
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var elapsed:=float(Time.get_ticks_usec()-started)/1000000.0
	var ordered:=intervals.duplicate();ordered.sort();calls.sort();primitives.sort()
	var info:={"scenario":title,"frames":60,"elapsed_seconds":elapsed,"observed_render_fps":60.0/elapsed,"frame_p50_ms":ordered[29],"frame_p95_ms":ordered[56],"intervals_ms":intervals,"median_draw_calls":calls[29],"median_primitives":primitives[29],"engine_static_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,"reported_video_mib":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0,"reported_texture_mib":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.0,"reported_buffer_mib":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)/1048576.0,"render_scale":root.scaling_3d_scale}
	samples.append(info);print("OROM_COAST_SURFACE_SAMPLE ",JSON.stringify(info))
	var photo:=root.get_texture().get_image()
	check(title+" saves a real native frame",photo!=null and not photo.is_empty() and photo.save_png("res://build/coast-surface-"+title+".png")==OK)
	return photo

func is_shore(node:Node) -> bool:
	while node!=null:
		if bool(node.get_meta("orom_shore_terrain",false)):return true
		node=node.get_parent()
	return false

func retain_static_collision(node:Node) -> int:
	# SceneTree process disabling normally REMOVES CollisionObject3D objects.
	# Preserve the actual static terrain in the space for independent pixel
	# classification while gameplay/animation are frozen for paired rendering.
	var count:=0
	if node is StaticBody3D:
		node.disable_mode=CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		count=1
	for child in node.get_children():count+=retain_static_collision(child)
	return count

func compare_pixels(a:Image,b:Image) -> Dictionary:
	var world:=game.get_world_3d().direct_space_state
	var protected_count:=0
	var protected_delta:=0.0
	var hill_count:=0
	var hill_delta:=0.0
	var hill_before:=Vector3.ZERO
	var hill_after:=Vector3.ZERO
	for y in range(8,712,16):
		for x in range(8,1272,16):
			var pixel:=Vector2(x,y)
			var start:=lens.project_ray_origin(pixel)
			var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(start,start+lens.project_ray_normal(pixel)*360,1))
			if hit.is_empty() or not is_shore(hit.collider):continue
			var at:Vector3=hit.position
			var ca:=a.get_pixel(x,y);var cb:=b.get_pixel(x,y)
			var difference:=maxf(absf(ca.r-cb.r),maxf(absf(ca.g-cb.g),absf(ca.b-cb.b)))*255
			if at.y<4.4 or minf(Shore.track_distance(at.x,at.z),Shore.Village.road_distance(at.x,at.z))<1.9:
				protected_count+=1;protected_delta=maxf(protected_delta,difference)
			elif at.y>9.6:
				hill_count+=1;hill_delta+=difference
				hill_before+=Vector3(ca.r,ca.g,ca.b)*255;hill_after+=Vector3(cb.r,cb.g,cb.b)*255
	if hill_count>0:hill_before/=hill_count;hill_after/=hill_count;hill_delta/=hill_count
	return {"protected_samples":protected_count,"protected_max_channel_delta_255":protected_delta,"upper_bank_samples":hill_count,"upper_bank_mean_channel_delta_255":hill_delta,"upper_bank_mean_rgb_before":str(hill_before),"upper_bank_mean_rgb_after":str(hill_after),"scope":"Ray-classified terrain grid; a projected pixel may include overlying foliage. Inspection judges image quality separately."}

func capture_pair(title:String,eye:Vector3,target:Vector3) -> void:
	lens.global_position=eye;lens.look_at(target);lens.make_current()
	# Warm BOTH actual pipelines before either timed sample.
	game.terrain_material.shader=After;await frames(12)
	game.terrain_material.shader=Before;await frames(12)
	var state:=lighting()
	var old:=await sample(title+"-before")
	game.terrain_material.shader=After
	var current:=await sample(title+"-after")
	var stats:=compare_pixels(old,current)
	check(title+" keeps identical lighting and camera",state==lighting() and lens.global_position==eye)
	check(title+" has real sampled upper banks and a visible material difference",stats.upper_bank_samples>20 and stats.upper_bank_mean_channel_delta_255>1.0,stats)
	check(title+" preserves low coast and road pixels",stats.protected_samples>10 and stats.protected_max_channel_delta_255<=1.01,stats)
	var a:Dictionary=samples[-2];var b:Dictionary=samples[-1]
	check(title+" retains geometry and draw-call budget",a.median_draw_calls==b.median_draw_calls and a.median_primitives==b.median_primitives,{"before_calls":a.median_draw_calls,"after_calls":b.median_draw_calls,"before_primitives":a.median_primitives,"after_primitives":b.median_primitives})
	results.append({"name":title,"eye":str(eye),"target":str(target),"light":state,"pixels":stats})

func night_pair() -> void:
	game.climate.elapsed_seconds=(22.6-game.Climate.START_HOUR)*60.0;game.clock_seconds=22.6*60
	game._update_climate(0.0)
	lens.global_position=Vector3(64,Shore.height(64,38)+3,38)
	lens.look_at(Vector3(111,Shore.height(111,64),64))
	var state:=lighting()
	for entry in [["before",Before],["after",After]]:
		game.terrain_material.shader=entry[1]
		await frames(12)
		var photo:=root.get_texture().get_image()
		check("night "+str(entry[0])+" saves a real native frame",photo!=null and not photo.is_empty() and photo.save_png("res://build/coast-surface-night-"+str(entry[0])+".png")==OK)
	check("night pair retains the actual environment settings",state==lighting())
	results.append({"name":"night","eye":str(lens.global_position),"light":state,"visual_only":true})

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Surface inspection needs actual rendering");quit(2);return
	if OS.get_cmdline_args().has("--fixed-fps"):push_error("Fixed simulation/encoding rate is not a render benchmark");quit(2);return
	if RenderingServer.get_current_rendering_method()!="mobile":push_error("Mobile renderer required; fallback is rejected");quit(2);return
	source_before=sources()
	check("reference is the exact published2939 terrain shader",source_before["qa/fixtures/terrain_2939.gdshader"]==BASELINE_SHA)
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.set_process(false);game.frame_sampling_active=false;game.controls.hud_visible=false
	game.player.enabled=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	lens=Camera3D.new();lens.fov=54;lens.far=640;game.add_child(lens)
	lens.global_position=Vector3(64,Shore.height(64,38)+3,38);lens.look_at(Vector3(111,Shore.height(111,64),64));lens.make_current()
	RenderingServer.set_render_loop_enabled(false)
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		var state:Dictionary=game.world_stream.diagnostics()
		if bool(state.backdrop_ready) and not bool(state.worker_active) and not bool(state.finalizing) and int(state.queued_cells)==0:break
		await process_frame
	RenderingServer.set_render_loop_enabled(true)
	game.climate.elapsed_seconds=(8.3-game.Climate.START_HOUR)*60.0;game.clock_seconds=8.3*60
	game._update_climate(0.0)
	var kept_static:=retain_static_collision(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	await physics_frame;await process_frame
	var witness:=game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(64,80,38),Vector3(64,-10,38),1))
	check("frozen scene keeps actual static terrain collision for pixel classification",kept_static>100 and not witness.is_empty() and is_shore(witness.get("collider")),{"static_bodies":kept_static,"ground_hit":str(witness.get("position","none"))})
	# Pause simulated/shader time, never the wall clock used for frame samples.
	Engine.time_scale=0.0
	await capture_pair("rim",Vector3(64,Shore.height(64,38)+3,38),Vector3(111,Shore.height(111,64),64))
	await capture_pair("coast",Vector3(26,7.4,3),Vector3(68,10.5,52))
	await night_pair()
	var after:=sources()
	check("rendered surface, geometry and source textures remain unchanged during comparison",source_before==after)
	var ok:=checks.all(func(row):return row.passed)
	var report:={"passed":ok,"checks":checks,"views":results,"samples":samples,"source_before":source_before,"source_after":after,"baseline_commit":"2939ff8c54bdc96bb9b9c80dbf74109ea9698d88","engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"resolution":[1280,720],"quality":"balanced,0.85render scale,adaptive disabled,uncapped,noVSync","physical_A35":false,"scope":"Actual full main scene with one frozen arrangement, staged inspection cameras, identical clock/lighting/meshes.60wall-clock render intervals per shader/view; active gameplay/AI is paused to isolate the material cost. Shared-host software Vulkan, short sequential samples; no phone FPS/thermals/battery claim. Before shader is byte-identical to published2939. Pixel checks protect low coast/road; artistic acceptance requires independent image review."}
	FileAccess.open("res://build/coast-surface-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1.0;game.queue_free()
	for i in 14:await physics_frame
	print("OROM_COAST_SURFACE_RENDER_OK" if ok else "OROM_COAST_SURFACE_RENDER_FAILED")
	quit(0 if ok else 1)
