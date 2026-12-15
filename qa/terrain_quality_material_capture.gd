extends "res://qa/terrain_quality_material_base.gd"
## TERRAIN-02: exact C4/current materials in the same frozen actual main scene.
## Reuse TERRAIN-01's unchanged settling/readback/ABBA functions and limits.
const C4Rural=preload("res://qa/terrain_quality_c4_rural.gdshader")
const C4Coast=preload("res://qa/terrain_quality_c4_coast.gdshader")
const C4_COMMIT="2f18169628f0843695582b35fd88b07c4748dd59"
const MATERIAL_SOURCE_FILES:=["qa/terrain_quality_material_base.gd","qa/terrain_quality_material_capture.gd",
    "qa/terrain_quality_c4_rural.gdshader","qa/terrain_quality_c4_coast.gdshader",
    "shaders/terrain_quality_wet.gdshaderinc"]
var effective_wetness:=0.0

func _initialize()->void:
	prefix="terrain-quality-material"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--views="):filter=arg.trim_prefix("--views=")
		if arg.begins_with("--prefix="):prefix=arg.trim_prefix("--prefix=").get_file()
		if arg.begins_with("--output-dir="):evidence_directory=arg.trim_prefix("--output-dir=")
		if arg=="--profile":profiling=true
	run.call_deferred()

func material(candidate:bool)->void:
	game.world_stream._material.shader=CandidateRural if candidate else C4Rural
	game.world_stream._backdrop_material.shader=CandidateRural if candidate else C4Rural
	game.terrain_material.shader=CandidateCoast if candidate else C4Coast
	for surface:ShaderMaterial in [game.world_stream._material,game.world_stream._backdrop_material,game.terrain_material]:
		surface.set_shader_parameter("rain_wetness",effective_wetness)

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(evidence_directory)
	check("native Mobile rendering",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
	if not checks[-1].passed:quit(1);return
	sources=hashes(SOURCE_FILES+MATERIAL_SOURCE_FILES);assets=hashes(ASSET_FILES)
	check("exact frozen C4 rural/coast references",FileAccess.get_sha256("res://qa/terrain_quality_c4_rural.gdshader")=="66f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224" and FileAccess.get_sha256("res://qa/terrain_quality_c4_coast.gdshader")=="25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635")
	check("C4 projection reference remains unchanged",FileAccess.get_sha256("res://shaders/terrain_quality_projection.gdshaderinc")=="fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.controls.hud_visible=false
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.visible=false;game.player.enabled=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=850;game.add_child(lens);lens.make_current()
	var definitions:Array[Dictionary]=[
		{"id":"shore-day","at":Vector3(0,2.1,7),"target":Vector3(0,.6,-35),"observer":eye(0,7,.05),"hour":8.5,"protected":true},
		{"id":"shore-rain","at":Vector3(0,2.1,7),"target":Vector3(0,.6,-35),"observer":eye(0,7,.05),"hour":12.5,"protected":true},
		{"id":"road-day","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":8.5},
		{"id":"road-rain","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":12.5},
		{"id":"road-drying","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":15.8},
		{"id":"road-dry-again","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":17.8},
		{"id":"road-dusk-dry","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":18.6,"wetness_override":0.0},
		{"id":"road-dusk-wet","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":18.6,"wetness_override":.88},
		{"id":"road-night-dry","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":23.0,"wetness_override":0.0},
		{"id":"road-night-wet","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":23.0,"wetness_override":.88},
		{"id":"road-natural-dusk-rain","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":43.0},
		{"id":"road-natural-night-rain","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":44.5},
		{"id":"road-natural-night-drying","at":eye(0,211),"target":eye(0,245,.7),"observer":eye(0,211,.05),"hour":47.4},
		{"id":"village-day","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":10.1},
		{"id":"village-rain","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":12.5},
		{"id":"village-fog","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":14.65},
		{"id":"village-drying","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":15.8},
		{"id":"village-dusk-wet","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":18.6,"wetness_override":.88},
		{"id":"village-night-wet","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":23.0,"wetness_override":.88},
		{"id":"village-natural-night-rain","at":eye(-250,760),"target":Vector3(-250,44,945),"observer":eye(-250,760,.05),"hour":44.5}]
	var selected:Array[Dictionary]=[]
	for definition in definitions:
		if filter.is_empty() or str(definition.id) in filter.split(","):selected.append(definition)
	check("requested view IDs exist",not selected.is_empty() and (filter.is_empty() or selected.size()==filter.split(",").size()))
	var last_observer:=Vector3(INF,INF,INF)
	for view in selected:
		lens.global_position=view.at;lens.look_at(view.target)
		if not last_observer.is_equal_approx(view.observer):
			if not await settle(view.observer,str(view.id)):break
			last_observer=view.observer
		game.climate.elapsed_seconds=(float(view.hour)-Climate.START_HOUR)*60
		game.clock_seconds=float(view.hour)*60;game._update_climate(0)
		var conditions:Dictionary=Climate.sample(float(view.hour))
		game.atmosphere.apply(conditions,lens.global_position,0,false)
		effective_wetness=float(view.get("wetness_override",conditions.wetness))
		view.climate=conditions;view.effective_terrain_wetness=effective_wetness
		view.diagnostic_moisture_only=view.has("wetness_override")
		view.rotation=lens.global_rotation;view.fov=lens.fov;view.near=lens.near;view.far=lens.far
		view.stream=game.world_stream.diagnostics();view.content=game.rural_world.diagnostics()
		view.reachable=true
		if profiling:
			await profile(str(view.id))
		else:
			material(false);view.before=await photo(str(view.id)+"-before")
			if not view.before.ready:views.append(view);break
			material(true);view.after=await photo(str(view.id)+"-after")
			check(str(view.id)+" identical geometry/draws/textures",view.before.draw_calls==view.after.draw_calls and view.before.primitives==view.after.primitives and view.before.texture_bytes==view.after.texture_bytes and view.before.buffer_bytes==view.after.buffer_bytes)
			if view.get("protected",false):check(str(view.id)+" protected original PNG exactly unchanged",view.before.sha256==view.after.sha256)
		views.append(view)
		if not checks.all(func(row):return row.passed):break
	check("all requested views actually executed",views.size()==selected.size() and not selected.is_empty())
	check("source and assets unchanged during comparison",sources==hashes(SOURCE_FILES+MATERIAL_SOURCE_FILES) and assets==hashes(ASSET_FILES))
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"measurements":samples,"source_hashes":sources,"asset_hashes":assets,"baseline_commit":C4_COMMIT,"engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[1280,720],"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"scope":"Exact frozen C4/current terrain material pairs in the same actual main scene. Natural climate rain/drying retained; explicitly flagged dusk/night moisture-only diagnostics change only terrain wetness, identically for A/B. Original 90s scene and pixel limits,24 minimum/12stable/60 maximum draws and24warmup/60 measured ABBA blocks retained. Actual native PNGs, no fabricated imagery; frozen render cost is not ordinary live simulation or physical A35 performance."}
	FileAccess.open(evidence_directory.path_join(prefix+".json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1;game.queue_free()
	for i in 14:await process_frame
	print("OROM_TERRAIN_MATERIAL_CAPTURE_OK" if passed else "OROM_TERRAIN_MATERIAL_CAPTURE_FAILED");quit(0 if passed else 1)
