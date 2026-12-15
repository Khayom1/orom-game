extends SceneTree
## Actual full main-scene cuts. Optional reference swaps only shader/horizon
## geometry in the same frozen scene; no replacement image or physics shortcut.
const Scene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Current=preload("res://shaders/rural_terrain.gdshader")
var game:Node3D
var lens:Camera3D
var reference:Shader
var reference_path:=""
var settled:=false
var transition:=false
var output_prefix:="terrain"
var reference_stream:GDScript
var reference_stream_path:=""
var reference_horizon:ArrayMesh
var checks:Array[Dictionary]=[]
var views:Array[Dictionary]=[]

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reference="):reference_path=arg.trim_prefix("--reference=")
		if arg=="--settled":settled=true
		if arg=="--transition":transition=true
		if arg.begins_with("--output-prefix="):output_prefix=arg.trim_prefix("--output-prefix=").get_file()
		if arg.begins_with("--stream-reference="):reference_stream_path=arg.trim_prefix("--stream-reference=")
	_run.call_deferred()

func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw

func save_view(title:String,shader:Shader) -> bool:
	game.world_stream._material.shader=shader
	game.world_stream._backdrop_material.shader=shader
	await frames(3)
	var photo:=root.get_texture().get_image()
	return photo!=null and not photo.is_empty() and photo.save_png("res://build/"+output_prefix+"-"+title+".png")==OK

func capture(title:String,at:Vector3,site:String,hour:float) -> void:
	game.process_mode=Node.PROCESS_MODE_INHERIT
	game.world_stream.set_process(true)
	game.player.global_position=at;game.player.reset_motion()
	game._update_rural_observers()
	lens.global_position=at+Vector3.UP*1.62;lens.rotation=Vector3(-.07,PI,0);lens.make_current()
	if settled:
		# Suppress intermediate viewport work only during staged preparation.
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
		Engine.max_fps=0
	var deadline:=Time.get_ticks_msec()+65000
	var ready:=false
	while Time.get_ticks_msec()<deadline:
		var state:Dictionary=game.world_stream.diagnostics()
		ready=game.world_stream.is_area_ready(at,8) and bool(state.backdrop_ready) and (site.is_empty() or game.rural_world.sites.has(site))
		if settled:ready=ready and state.queued_cells==0 and state.queued_unloads==0 and not state.worker_active and not state.finalizing
		if ready:break
		if settled:await process_frame
		else:await frames(1)
	if settled:
		RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		Engine.max_fps=30
	check(title+" has actual streamed ground, completed horizon and native site",ready)
	if not ready:return
	if transition:game.world_stream.set_process(false)
	await frames(18)
	game.climate.elapsed_seconds=(hour-game.Climate.START_HOUR)*60;game._update_climate(0)
	game.world_stream.update_climate({"wetness":0.0})
	game.process_mode=Node.PROCESS_MODE_DISABLED
	var horizon:MeshInstance3D=game.world_stream._backdrop.get_child(0)
	var current_mesh:Mesh=horizon.mesh
	if reference_horizon!=null:horizon.mesh=reference_horizon
	if reference!=null:check(title+" retained shader frame saves",await save_view(title+"-before",reference))
	horizon.mesh=current_mesh
	check(title+" current shader frame saves",await save_view(title+"-after",Current))
	views.append({"view":title,"eye":lens.global_position,"rotation":lens.global_rotation,"hour":hour,"arranged_inspection_cut":true,"stream":game.world_stream.diagnostics(),"decor":game.rural_world.diagnostics()})

func _run() -> void:
	if DisplayServer.get_name()=="headless":push_error("Terrain comparison requires actual rendering");quit(2);return
	if not reference_path.is_empty():
		reference=load(reference_path) as Shader
		if reference==null:push_error("Missing terrain reference shader");quit(2);return
	if not reference_stream_path.is_empty():
		reference_stream=load(reference_stream_path) as GDScript
		if reference_stream==null or reference==null:push_error("Horizon reference requires original builder and shader");quit(2);return
		var data:Dictionary=reference_stream.MeshBuilder.build({"cell":Vector2i(-1,-1),"rect":Rural.BOUNDS,"lod":3,"physics":false,"visible":true,"backdrop":true,"serial":1,"height":Rural.height})
		reference_horizon=ArrayMesh.new();reference_horizon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays)
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.adaptive=false;game.settings.quality=1;game._apply_settings()
	game.controls.hud_visible=false;game.frame_sampling_active=false
	if settled or transition:game.rural_life.delivery.enabled=false
	game.player.enabled=false;game.player.set_physics_process(false);game.player.avatar.visible=false
	lens=Camera3D.new();lens.fov=66;lens.far=850;game.add_child(lens)
	await capture("bogiston",Vector3(-250,34.05,760),"bogiston",10.1)
	await capture("orchard",Vector3(-390,29.0,705),"",16.0)
	var passed:=checks.all(func(row):return row.passed) and views.size()==2
	var report:={"passed":passed,"checks":checks,"views":views,"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"fully_settled":settled,"hold_at_loading_transition":transition,"automatic_delivery_disabled":settled or transition,"stream_source_sha256":FileAccess.get_sha256("res://game/world_stream.gd"),"shader_sha256":FileAccess.get_sha256("res://shaders/rural_terrain.gdshader"),"reference_shader_sha256":FileAccess.get_sha256(reference_path) if reference!=null else "","reference_stream_sha256":FileAccess.get_sha256(reference_stream_path) if reference_stream!=null else "","scope":"Actual1280x720 native main scene, same frozen scene for each shader/old-horizon pair; shader TIME may still move leaves. Transition mode pauses the actual streamer after near physics and HLOD arrive. Fully-settled mode suppresses intermediate viewport renders during preparation, not final geometry. No loading-time or device-performance claim."}
	var report_name:="rural-terrain" if output_prefix=="terrain" else output_prefix
	FileAccess.open("res://build/"+report_name+"-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	game.queue_free();await frames(8)
	print("OROM_RURAL_TERRAIN_RENDER_OK" if passed else "OROM_RURAL_TERRAIN_RENDER_FAILED")
	quit(0 if passed else 1)
