extends "res://qa/terrain_quality_material_base.gd"
## Original white-hill camera/light/sky, now a frozen C4/current comparison.
## The input moisture sweep is diagnostic; real climate is covered separately.
const Stream=preload("res://game/world_stream.gd")
const Shore=preload("res://game/shore.gd")
const C4Rural=preload("res://qa/terrain_quality_c4_rural.gdshader")
const WITNESS_SOURCES:=["qa/terrain_quality_material_base.gd","qa/terrain_quality_wet_witness.gd","qa/world_stream_capture.gd",
    "qa/terrain_quality_c4_rural.gdshader","shaders/terrain_quality_wet.gdshaderinc"]
var witness_world:Node3D
var witness_stream:Node3D
var witness_material:ShaderMaterial
var witness_wetness:=0.0

func _initialize()->void:
	prefix="terrain-quality-wet-witness"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--prefix="):prefix=arg.trim_prefix("--prefix=").get_file()
		if arg.begins_with("--output-dir="):evidence_directory=arg.trim_prefix("--output-dir=")
	run.call_deferred()

func material(candidate:bool)->void:
	witness_material.shader=CandidateRural if candidate else C4Rural
	witness_stream._backdrop_material.shader=CandidateRural if candidate else C4Rural
	witness_stream.update_climate({"wetness":witness_wetness})
	witness_material.set_shader_parameter("rain_wetness",witness_wetness)

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(960,540)
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(evidence_directory)
	check("native Mobile white-hill witness",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
	if not checks[-1].passed:quit(1);return
	sources=hashes(SOURCE_FILES+WITNESS_SOURCES);assets=hashes(ASSET_FILES)
	check("exact C4 wet-ground baseline",FileAccess.get_sha256("res://qa/terrain_quality_c4_rural.gdshader")=="66f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224" and FileAccess.get_sha256("res://shaders/terrain_quality_projection.gdshaderinc")=="fdcd2a8fd42392b3debd55866a46c6c88df09dd9f233efecea6777ff85dfeec9")
	witness_world=Node3D.new();root.add_child(witness_world)
	var environment:=WorldEnvironment.new();var settings:=Environment.new()
	settings.background_mode=Environment.BG_SKY
	var sky:=Sky.new();var sky_material:=ProceduralSkyMaterial.new()
	sky_material.sky_top_color=Color("4d8bb8");sky_material.sky_horizon_color=Color("bdccce")
	sky_material.ground_horizon_color=Color("bdccce");sky_material.ground_bottom_color=Color("747e6c")
	sky.sky_material=sky_material;settings.sky=sky
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;settings.ambient_light_color=Color("b2c4d1");settings.ambient_light_energy=.5
	settings.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.environment=settings;witness_world.add_child(environment)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-34,-38,0);sun.light_energy=1.35;witness_world.add_child(sun)
	witness_material=Stream.create_material();Shore.build_land(witness_world,witness_material)
	witness_stream=Stream.new();witness_world.add_child(witness_stream);witness_stream.configure(witness_material)
	witness_stream.set_observers([Vector3(-45,11,345)])
	lens=Camera3D.new();lens.far=3200;lens.fov=63;witness_world.add_child(lens);lens.make_current()
	lens.position=Vector3(-18,Rural.height(-18,303)+1.8,303)
	lens.look_at(Vector3(-40,Rural.height(-40,340)+.7,340))
	RenderingServer.set_render_loop_enabled(false)
	var deadline:=Time.get_ticks_msec()+75000
	var settled:=false
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var state:Dictionary=witness_stream.diagnostics()
		settled=state.backdrop_ready and state.physics_cells>=9 and state.queued_cells==0 and state.queued_unloads==0 and not state.worker_active and not state.finalizing
		if settled:break
	RenderingServer.set_render_loop_enabled(true)
	check("original75s readiness and completed stable geometry",settled,witness_stream.diagnostics())
	witness_stream.set_process(false);Engine.time_scale=0
	var states:Array[Dictionary]=[{"id":"dry","wetness":0.0},{"id":"wet","wetness":.88},{"id":"drying-mid","wetness":.44},{"id":"drying-late","wetness":.16},{"id":"dry-again","wetness":0.0}]
	if settled:
		for state in states:
			witness_wetness=float(state.wetness)
			var row:=state.duplicate()
			material(false);row.before=await photo(str(state.id)+"-before")
			if not row.before.ready:views.append(row);break
			material(true);row.after=await photo(str(state.id)+"-after")
			check(str(state.id)+" retains exact geometry/draw/texture budget",row.before.draw_calls==row.after.draw_calls and row.before.primitives==row.after.primitives and row.before.texture_bytes==row.after.texture_bytes and row.before.buffer_bytes==row.after.buffer_bytes)
			views.append(row)
			if not checks.all(func(value):return value.passed):break
	check("all five actual moisture states executed",views.size()==5)
	if views.size()==5:
		check("drying returns to exact original C4 dry pixels",views[0].before.sha256==views[4].before.sha256)
		check("drying returns to exact candidate dry pixels",views[0].after.sha256==views[4].after.sha256)
	check("source and assets unchanged",sources==hashes(SOURCE_FILES+WITNESS_SOURCES) and assets==hashes(ASSET_FILES))
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"source_hashes":sources,"asset_hashes":assets,"baseline_commit":"2f18169628f0843695582b35fd88b07c4748dd59","engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[960,540],"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"camera":{"position":lens.position,"rotation":lens.rotation,"fov":lens.fov,"far":lens.far},"lighting":{"sun_rotation_degrees":sun.rotation_degrees,"sun_energy":sun.light_energy,"ambient_color":settings.ambient_light_color,"ambient_energy":settings.ambient_light_energy,"tone_mapper":settings.tonemap_mode},"stream":witness_stream.diagnostics(),"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"scope":"Actual native C4/current shaders under the original world_stream_capture white-hill witness camera,procedural sky and1.35 directional light. Same completely settled geometry and unchanged source, no fabricated frames or edited images. Five controlled remaining-moisture inputs are diagnostic, not a real weather timeline or physical-device benchmark. Original75s readiness and inherited90s/24minimum/12stable/60maximum pixel-readback bounds retained."}
	FileAccess.open(evidence_directory.path_join(prefix+".json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1;witness_world.queue_free()
	for i in 14:await process_frame
	print("OROM_TERRAIN_WET_WITNESS_OK" if passed else "OROM_TERRAIN_WET_WITNESS_FAILED");quit(0 if passed else 1)
