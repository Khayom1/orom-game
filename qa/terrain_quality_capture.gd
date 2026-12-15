extends SceneTree
## Fresh source16/candidate pairs in the actual product, with identical frozen
## geometry, climate and camera. No fixed FPS, fabricated images or device claim.
const Scene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
const BaselineRural=preload("res://qa/terrain_quality_rural_source16.gdshader")
const BaselineCoast=preload("res://qa/terrain_quality_coast_source16.gdshader")
const CandidateRural=preload("res://shaders/rural_terrain.gdshader")
const CandidateCoast=preload("res://shaders/terrain.gdshader")
const C3Rural=preload("res://qa/terrain_quality_rural_c3.gdshader")
const MIN_DRAWS:=24
const STABLE_DRAWS:=12
const MAX_DRAWS:=60
const SOURCE_FILES:=["game/main.gd","game/world_stream.gd","game/rural_layout.gd","game/shore.gd","game/atmosphere.gd","game/rural_world.gd","game/rural_banks.gd","game/climate.gd","shaders/terrain.gdshader","shaders/rural_terrain.gdshader","shaders/terrain_quality_projection.gdshaderinc","shaders/terrain_quality_transition.gdshaderinc","qa/terrain_quality_capture.gd","qa/terrain_quality_rural_source16.gdshader","qa/terrain_quality_coast_source16.gdshader"]
const ASSET_FILES:=["assets/visual/ground_diff.jpg","assets/visual/ground_normal.jpg","assets/visual/ground_rough.jpg","assets/surfaces/cloud_field.png","assets/surfaces/coast_sand_02.jpg","assets/surfaces/dry_river_pebbles.jpg","assets/surfaces/dry_river_pebbles_normal.jpg","assets/surfaces/sand_01.jpg","assets/surfaces/sand_01_normal.jpg","assets/surfaces/distant_ridges.png","assets/visual/asset_manifest.json","assets/rural/manifest.json","assets/wildlife/source_manifest.json","assets/wildlife/sparrow.glb"]
var game:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
var views:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var sources:Dictionary={}
var assets:Dictionary={}
var filter:=""
var baseline_only:=false
var profiling:=false
var compare_fog:=false
var reference_c3:=false
var prefix:="terrain-quality"
var started:=0

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--views="):filter=arg.trim_prefix("--views=")
		if arg.begins_with("--prefix="):prefix=arg.trim_prefix("--prefix=").get_file()
		if arg=="--baseline-only":baseline_only=true
		if arg=="--profile":profiling=true
		if arg=="--fog-comparison":compare_fog=true
		if arg=="--reference-c3":reference_c3=true
	run.call_deferred()

func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func hashes(paths:Array)->Dictionary:
	var result:Dictionary={}
	for path in paths:
		if FileAccess.file_exists("res://"+path):result[path]=FileAccess.get_sha256("res://"+path)
	return result

func frames(count:int)->void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw

func stats()->Dictionary:
	return {"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)}

func material(candidate:bool)->void:
	game.world_stream._material.shader=CandidateRural if candidate else (C3Rural if reference_c3 else BaselineRural)
	game.world_stream._backdrop_material.shader=CandidateRural if candidate else (C3Rural if reference_c3 else BaselineRural)
	game.terrain_material.shader=CandidateCoast if candidate or reference_c3 else BaselineCoast

func keep_collisions(node:Node)->void:
	# Retain static support only. Dynamic bodies use the product's normal
	# disable behaviour while the staged picture freezes gameplay.
	if node is StaticBody3D:node.disable_mode=CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	for child in node.get_children():keep_collisions(child)

func settle(at:Vector3,label:String)->bool:
	game.process_mode=Node.PROCESS_MODE_INHERIT;Engine.time_scale=1
	game.player.set_physics_process(false);game.player.global_position=at
	game.player.reset_motion();game._update_rural_observers()
	RenderingServer.set_render_loop_enabled(false)
	var begin:=Time.get_ticks_msec();var stable_since:=begin;var last_counts:=""
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		var terrain:Dictionary=game.world_stream.diagnostics()
		var content:Dictionary=game.rural_world.diagnostics()
		var banks:Dictionary=game.rural_banks.diagnostics()
		var ready:bool=game.world_stream.is_area_ready(at,8) and terrain.backdrop_ready and not terrain.worker_active and not terrain.finalizing and terrain.queued_cells==0 and terrain.queued_unloads==0 and not content.decor_pending and content.sites_building.is_empty()
		var counts:=str([terrain.resident_cells,content.decor_cells,content.sites_loaded,content.landmarks])
		if not ready or counts!=last_counts:stable_since=Time.get_ticks_msec()
		last_counts=counts
		if ready and Time.get_ticks_msec()-stable_since>=1500:
			keep_collisions(game);game.process_mode=Node.PROCESS_MODE_DISABLED
			await physics_frame;await process_frame
			Engine.time_scale=0
			RenderingServer.set_render_loop_enabled(true)
			check(label+" actual world settles",true,{"wall_ms":Time.get_ticks_msec()-begin,"stream":terrain,"content":content,"banks":banks})
			return true
	RenderingServer.set_render_loop_enabled(true)
	check(label+" actual world settles",false,game.world_stream.diagnostics());return false

func photo(label:String)->Dictionary:
	var begin:=Time.get_ticks_msec();var previous:=PackedByteArray();var stable:=0
	var observations:Array[Dictionary]=[];var picture:Image
	for draw in MAX_DRAWS:
		await frames(1);picture=root.get_texture().get_image()
		var pixels:=picture.get_data();var same:bool=not previous.is_empty() and pixels==previous
		stable=stable+1 if same else 0
		var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(pixels)
		observations.append({"draw":draw+1,"sha256_pixels":digest.finish().hex_encode(),"stable_streak":stable,"elapsed_ms":Time.get_ticks_msec()-begin})
		previous=pixels
		if draw+1>=MIN_DRAWS and stable>=STABLE_DRAWS:break
		if Time.get_ticks_msec()-begin>=90000:break
	var ready:bool=observations.size()>=MIN_DRAWS and stable>=STABLE_DRAWS and Time.get_ticks_msec()-begin<=90000
	check(label+" stable actual pixels",ready,{"draws":observations.size(),"stable":stable})
	var path:="res://build/"+prefix+"-"+label+".png"
	var saved:=picture.save_png(path)==OK;check(label+" original render saves",saved)
	var row:=stats();row.merge({"path":path,"sha256":FileAccess.get_sha256(path),"ready":ready,"settling":observations,"minimum_draws":MIN_DRAWS,"required_stable_draws":STABLE_DRAWS,"maximum_draws":MAX_DRAWS,"render_scale":root.scaling_3d_scale})
	return row

func profile(label:String)->void:
	for pass_index in 4:
		var candidate:bool=pass_index in [1,2];material(candidate);await frames(24)
		var intervals:Array[float]=[];var calls:Array[float]=[];var primitives:Array[float]=[]
		var begin:=Time.get_ticks_usec();var previous:=begin
		for frame in 60:
			await frames(1);var now:=Time.get_ticks_usec()
			intervals.append((now-previous)/1000.0);previous=now
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var elapsed:=(Time.get_ticks_usec()-begin)/1000000.0
		var sorted:=intervals.duplicate();sorted.sort()
		var row:=stats();row.merge({"view":label,"pass":pass_index,"candidate":candidate,"frames":60,"warmup_draws":24,"elapsed_seconds":elapsed,"mean_fps":60.0/elapsed,"frame_p50_ms":sorted[30],"frame_p95_ms":sorted[57],"raw_frame_intervals_ms":intervals,"raw_draw_calls":calls,"raw_primitives":primitives,"stream":game.world_stream.diagnostics(),"render_scale":root.scaling_3d_scale,"fog_enabled":game.world_environment.environment.fog_enabled,"fog_density":game.world_environment.environment.fog_density})
		samples.append(row);print("OROM_TERRAIN_QUALITY_SAMPLE ",JSON.stringify(row))

func eye(x:float,z:float,up:=1.62)->Vector3:return Vector3(x,Rural.height(x,z)+up,z)

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute("res://build")
	check("native Mobile rendering",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
	if not checks[-1].passed:quit(1);return
	sources=hashes(SOURCE_FILES+["qa/terrain_quality_rural_c3.gdshader"]);assets=hashes(ASSET_FILES)
	check("exact source16 shader references",FileAccess.get_sha256("res://qa/terrain_quality_rural_source16.gdshader")=="3c1045e7c4c5150b5b2a3be9579d478408760569dabcf0b0b5e247f8f76588ed" and FileAccess.get_sha256("res://qa/terrain_quality_coast_source16.gdshader")=="b2ecad36deaa24c1925037f71e65d0fccf43f367b0b98e5472d34827b84598d3")
	if reference_c3:
		check("exact frozen C3 material reference",FileAccess.get_sha256("res://qa/terrain_quality_rural_c3.gdshader")=="0916d9d7de4f8e242e0ef3b4a0547d7a5297f3ba613e1fd33919e3fe9f6fd2d1" and FileAccess.get_sha256("res://shaders/terrain.gdshader")=="25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635" and FileAccess.get_sha256("res://shaders/terrain_quality_projection.gdshaderinc")=="fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.controls.hud_visible=false
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.visible=false;game.player.enabled=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=850;game.add_child(lens);lens.make_current()
	var definitions:Array[Dictionary]=[
		{"id":"shore","at":Vector3(0,2.1,7),"target":Vector3(0,.6,-35),"observer":eye(0,7,.05),"hour":8.5,"reachable":true},
		{"id":"seam","at":eye(111,64),"target":eye(150,80),"observer":eye(111,64,.05),"hour":8.5,"reachable":true},
		{"id":"north-road","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":8.5,"reachable":true},
		{"id":"slope","at":eye(64,38,3),"target":eye(111,64,0),"observer":eye(64,38,.05),"hour":8.5,"reachable":true,"camera_elevation_m":3},
		{"id":"village","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":10.1,"reachable":true},
		{"id":"village-fog","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":14.65,"reachable":true},
		{"id":"bridge","at":eye(-35,295),"target":Vector3(-23,9.8,326),"observer":eye(-35,295,.05),"hour":15.8,"reachable":true},
		{"id":"seam-wet","at":eye(111,64),"target":eye(150,80),"observer":eye(111,64,.05),"hour":12.5,"reachable":true},
		{"id":"seam-night","at":eye(111,64),"target":eye(150,80),"observer":eye(111,64,.05),"hour":23.0,"reachable":true},
		{"id":"exterior-diagnostic","at":Vector3(0,1.1,-180),"target":Vector3(0,5.6,0),"observer":eye(0,7,.05),"hour":8.5,"reachable":false,"outside_south_bound_m":156}]
	for view in definitions:
		if not filter.is_empty() and not str(view.id) in filter.split(","):continue
		lens.global_position=view.at;lens.look_at(view.target)
		if not await settle(view.observer,str(view.id)):break
		game.climate.elapsed_seconds=(float(view.hour)-Climate.START_HOUR)*60
		game.clock_seconds=float(view.hour)*60;game._update_climate(0)
		game.atmosphere.apply(Climate.sample(float(view.hour)),lens.global_position,0,false)
		view.climate=Climate.sample(float(view.hour));view.rotation=lens.global_rotation
		view.fov=lens.fov;view.near=lens.near;view.far=lens.far
		view.stream=game.world_stream.diagnostics();view.content=game.rural_world.diagnostics()
		if profiling:
			if compare_fog:
				var fog_before:bool=game.world_environment.environment.fog_enabled
				check("fog comparison starts with actual weather fog",fog_before and float(view.climate.fog)>.1)
				view.fog_cases=[]
				for fog_on in [true,false]:
					game.world_environment.environment.fog_enabled=fog_on
					var label:=str(view.id)+("-on" if fog_on else "-disabled-diagnostic")
					material(false);var before:Dictionary=await photo(label+"-before")
					material(true);var after:Dictionary=await photo(label+"-after")
					check(label+" retains geometry and draws",before.draw_calls==after.draw_calls and before.primitives==after.primitives)
					view.fog_cases.append({"label":label,"fog_enabled":fog_on,"fog_density":game.world_environment.environment.fog_density,"before":before,"after":after})
					await profile(label)
				check("fog toggle retains the identical frozen geometry",view.fog_cases[0].before.draw_calls==view.fog_cases[1].before.draw_calls and view.fog_cases[0].before.primitives==view.fog_cases[1].before.primitives)
				game.world_environment.environment.fog_enabled=fog_before
			else:
				await profile(str(view.id))
		else:
			material(false);view.before=await photo(str(view.id)+"-before")
			if not view.before.ready:views.append(view);break
			if not baseline_only:
				material(true);view.after=await photo(str(view.id)+"-after")
				check(str(view.id)+" retains geometry and draws",view.before.draw_calls==view.after.draw_calls and view.before.primitives==view.after.primitives)
				if reference_c3:check(str(view.id)+" C4 pixels exactly match C3",view.before.sha256==view.after.sha256)
		views.append(view)
		if not checks.all(func(row):return row.passed):break
	check("requested views executed",not views.is_empty())
	check("source and assets unchanged during comparison",sources==hashes(SOURCE_FILES+["qa/terrain_quality_rural_c3.gdshader"]) and assets==hashes(ASSET_FILES))
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"measurements":samples,"source_hashes":sources,"asset_hashes":assets,"baseline_commit":"1cefb799ad4b6519b02ead0aded31d546c5cdf31","engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[1280,720],"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"scope":"Actual frozen full main scene, current geometry unchanged, exact source16/candidate terrain shader pairs. Balanced scale .85, adaptive off, no fixed-fps; optional ABBA actual post_draw wall intervals. Inspection disables saves/ambient audio; automatic delivery, player physics, simulation and shader TIME paused for matched pictures/render cost. Not a live CPU/AI benchmark, historical source16 environment, audio assessment or physical A35 acceptance."}
	report.fog_comparison={"enabled":compare_fog,"scope":"When enabled, the same frozen village/camera/light/weather first retains actual natural fog, then disables Environment.fog_enabled only for a diagnostic. No product setting changes; both states independently compare exact source16/candidate ABBA. Images/readback occur outside timed intervals. Actual live CPU/GPU split or phone acceptance is not measured."}
	if reference_c3:
		report.baseline_commit="b3e62ff03c7e51c29eb7bdfca021cda10c83f276"
		report.scope="Exact frozen C3/candidate shader comparison, same frozen full-product scene; paired original PNG bytes must match. All original readiness/draw/clock bounds retained. No physical-device claim."
	FileAccess.open("res://build/"+prefix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1;game.queue_free()
	for i in 14:await process_frame
	print("OROM_TERRAIN_QUALITY_CAPTURE_OK" if passed else "OROM_TERRAIN_QUALITY_CAPTURE_FAILED");quit(0 if passed else 1)
