extends "res://qa/terrain_quality_material_base.gd"
## Same actual main scene, placements, weather, camera and frozen simulation.
## Only the existing bank meshes and rush shader switch between d3bf/current.
const BankMeshes=preload("res://game/terrain_quality_bank_meshes.gd")
const OriginalMeshes=preload("res://qa/terrain_quality_bank_reference.gd")
const OriginalRushes=preload("res://qa/terrain_quality_bank_reference.gdshader")
const CurrentRushes=preload("res://shaders/rural_rushes.gdshader")
const BANK_SOURCE_FILES:=["game/terrain_quality_bank_meshes.gd","shaders/rural_rushes.gdshader","qa/terrain_quality_bank_capture.gd","qa/terrain_quality_bank_reference.gd","qa/terrain_quality_bank_reference.gdshader","qa/terrain_quality_material_base.gd"]
var old_rushes:ArrayMesh
var old_pebbles:ArrayMesh
var new_rushes:ArrayMesh
var new_pebbles:ArrayMesh

func _initialize()->void:
	prefix="terrain-quality-bank"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--views="):filter=arg.trim_prefix("--views=")
		if arg.begins_with("--prefix="):prefix=arg.trim_prefix("--prefix=").get_file()
		if arg.begins_with("--output-dir="):evidence_directory=arg.trim_prefix("--output-dir=")
		if arg=="--profile":profiling=true
	run.call_deferred()

func material(candidate:bool)->void:
	game.rural_banks._reed_material.shader=CurrentRushes if candidate else OriginalRushes
	for node:MultiMeshInstance3D in game.rural_banks.find_children("*","MultiMeshInstance3D",true,false):
		if node.name=="Rushes":
			node.multimesh.mesh=new_rushes if candidate else old_rushes
			node.extra_cull_margin=.24 if candidate else 0.0
		elif node.name=="Pebbles":node.multimesh.mesh=new_pebbles if candidate else old_pebbles

func placement_fingerprint()->String:
	var rows:Array=[]
	var keys:Array=game.rural_banks._active.keys();keys.sort()
	for key:int in keys:
		for kind in ["reeds","pebbles"]:
			for row:Dictionary in game.rural_banks._active[key][kind]:rows.append([key,kind,str(row.transform),str(row.color),str(row.custom)])
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(JSON.stringify(rows).to_utf8_buffer())
	return digest.finish().hex_encode()

func settle_banks(observer:Vector3,label:String)->bool:
	# Keep the inherited original 90s world bound. Bank completion has its own
	# explicit 30s bound and does not raise or weaken any original readiness gate.
	if not await settle(observer,label):return false
	game.rural_banks.set_process(false)
	var begin:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-begin<30000:
		game.rural_banks._process(.016)
		var state:Dictionary=game.rural_banks.diagnostics()
		if not state.building and state.active_reaches==mini(game.rural_banks._wanted.size(),game.rural_banks.MAX_REACHES) and state.instances>15:
			check(label+" actual bank generation completes",true,state);return true
		await process_frame
	check(label+" actual bank generation completes",false,game.rural_banks.diagnostics());return false

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(evidence_directory)
	check("native Mobile rendering",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
	if not checks[-1].passed:quit(1);return
	sources=hashes(SOURCE_FILES+BANK_SOURCE_FILES);assets=hashes(ASSET_FILES)
	check("exact original d3bf mesh and shader references",FileAccess.get_sha256("res://qa/terrain_quality_bank_reference.gd")=="a0f683325e0c4f8fc4caa63fcedf0f02644f2680178b9b380147b272021e62d3" and FileAccess.get_sha256("res://qa/terrain_quality_bank_reference.gdshader")=="6620956fbfa1256fa428a1a96c23fcc193412f247bc9fef3ab6e5cbb3f98bdf4")
	old_rushes=OriginalMeshes._make_reeds();old_pebbles=OriginalMeshes._make_pebbles()
	new_rushes=BankMeshes.reeds();new_pebbles=BankMeshes.pebbles()
	check("same original native mesh formats and vertex counts",old_rushes.surface_get_format(0)==new_rushes.surface_get_format(0) and old_pebbles.surface_get_format(0)==new_pebbles.surface_get_format(0) and old_rushes.surface_get_array_len(0)==new_rushes.surface_get_array_len(0) and old_pebbles.surface_get_array_len(0)==new_pebbles.surface_get_array_len(0))
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.controls.hud_visible=false
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.visible=false;game.player.enabled=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	lens=Camera3D.new();lens.fov=61;lens.near=.075;lens.far=850;game.add_child(lens);lens.make_current()
	var definitions:Array[Dictionary]=[
		{"id":"creek-low","at":Vector3(423.3,85.0,1475.5),"target":Vector3(421.4,84.6,1472.5),"observer":Vector3(420,84.5,1472.5),"hour":8.5},
		{"id":"creek-near","at":Vector3(425,87.5,1477),"target":Vector3(419,84.5,1470),"observer":Vector3(420,84.5,1472.5),"hour":8.5},
		{"id":"creek-far","at":eye(451,1521,2.2),"target":Vector3(420,84.7,1472.5),"observer":eye(451,1521,.05),"hour":8.5},
		{"id":"creek-rain","at":Vector3(423.3,85.0,1475.5),"target":Vector3(421.4,84.6,1472.5),"observer":Vector3(420,84.5,1472.5),"hour":12.5},
		{"id":"creek-night","at":Vector3(425,87.5,1477),"target":Vector3(419,84.5,1470),"observer":Vector3(420,84.5,1472.5),"hour":23.0},
		{"id":"mouth-low","at":Vector3(253,1.4,24),"target":Vector3(247,.5,31),"observer":Vector3(249,.8,26),"hour":8.5},
		{"id":"mouth-near","at":Vector3(255,4.0,12),"target":Vector3(245,.2,38),"observer":Vector3(249,.8,26),"hour":15.8},
		{"id":"mouth-rain","at":Vector3(255,4.0,12),"target":Vector3(245,.2,38),"observer":Vector3(249,.8,26),"hour":12.5}]
	var selected:Array[Dictionary]=[]
	for definition in definitions:
		if filter.is_empty() or str(definition.id) in filter.split(","):selected.append(definition)
	check("requested view IDs exist",not selected.is_empty() and (filter.is_empty() or selected.size()==filter.split(",").size()))
	var last_observer:=Vector3.INF
	for view in selected:
		lens.global_position=view.at;lens.look_at(view.target)
		if not last_observer.is_equal_approx(view.observer):
			game.rural_banks.set_process(true)
			if not await settle_banks(view.observer,str(view.id)):break
			last_observer=view.observer
		game.climate.elapsed_seconds=(float(view.hour)-Climate.START_HOUR)*60
		game.clock_seconds=float(view.hour)*60;game._update_climate(0)
		var conditions:Dictionary=Climate.sample(float(view.hour))
		game.atmosphere.apply(conditions,lens.global_position,0,false)
		game.rural_banks.update_climate(conditions)
		game.rural_banks._reed_material.set_shader_parameter("viewer_position",view.observer)
		view.climate=conditions;view.rotation=lens.global_rotation;view.fov=lens.fov
		view.bank_diagnostics=game.rural_banks.diagnostics();view.placement_sha256=placement_fingerprint()
		if profiling:await profile(str(view.id))
		else:
			material(false);view.before=await photo(str(view.id)+"-before")
			if not view.before.ready:views.append(view);break
			material(true);view.after=await photo(str(view.id)+"-after")
			check(str(view.id)+" identical original bank placements",view.placement_sha256==placement_fingerprint())
			# Culling may legitimately differ by the explicit .24m deformation
			# margin; record actual metrics, do not force a cheaper-content pass.
			check(str(view.id)+" unchanged texture allocation",view.before.texture_bytes==view.after.texture_bytes)
		views.append(view)
		if not checks.all(func(row):return row.passed):break
	check("all requested views actually executed",views.size()==selected.size() and not selected.is_empty())
	check("source and assets unchanged during comparison",sources==hashes(SOURCE_FILES+BANK_SOURCE_FILES) and assets==hashes(ASSET_FILES))
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"views":views,"measurements":samples,"source_hashes":sources,"asset_hashes":assets,"baseline_commit":"d3bf3bcb4d3e16728cd85087c41b1dae89dc6108","engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[1280,720],"scale":root.scaling_3d_scale,"fps_cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"physical_A35":false,"scope":"Actual main-scene bank mesh/material pairs with identical instances and inherited24/12/60 settling,90s readback and24/60 ABBA. Additional30s bank readiness is explicit. Cameras are staged diagnostics, including one elevated distant view. Frozen simulation does not establish live wind/contact continuity or phone FPS. Shared physical water edge is unchanged."}
	FileAccess.open(evidence_directory.path_join(prefix+".json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1;game.queue_free()
	for i in 14:await process_frame
	print("OROM_TERRAIN_BANK_CAPTURE_OK" if passed else "OROM_TERRAIN_BANK_CAPTURE_FAILED");quit(0 if passed else 1)
