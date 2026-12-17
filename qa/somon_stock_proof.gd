extends SceneTree
## OROM production scene benchmark. Run twice, with identical engine, window,
## device, quality and optics, from the pinned controls and candidate checkout.
## godot --path . --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 \
##   --script res://qa/chashmasor_render_budget.gd -- /absolute/output/folder
## Timing is not a mobile-phone benchmark. Baseline measures actual render
## submissions and preserves objective topology/physics QA as separate tests.
const Game = preload("res://game/main.tscn")
const ORIGIN := Vector3(280,92,1530)
var game:Node3D
var town:Node3D
var view:Camera3D
var out:String
var reports:Array[Dictionary]=[]

func _initialize()->void:
	_run.call_deferred()

func _ready_site()->bool:
	return game.initialized and game.world_stream.is_area_ready(ORIGIN,59) and bool(game.world_stream.diagnostics().backdrop_ready) and is_instance_valid(game.rural_world.town) and is_instance_valid(game.rural_world.school) and game.rural_world.school.has_node("SchoolNear") and is_instance_valid(game.rural_world.public_reception) and game.rural_world.public_reception.has_node("ReceptionNear") and is_instance_valid(game.rural_world.bazaar) and game.rural_world.bazaar.has_node("BazaarNear")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path(args[0] if args.size()>0 else "user://town-render-proof")
	if DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(out)!=OK:
		push_error("The Chashmasor render comparison needs a native viewport and a writable output folder.");quit(2);return
	root.size=Vector2i(960,540)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game=Game.instantiate()
	game.inspection=true
	root.add_child(game)
	game.settings.adaptive=false
	game.settings.quality=2
	game._apply_settings()
	Engine.max_fps=0
	game.frame_sampling_active=false
	game.climate.elapsed_seconds=(38.55-game.Climate.START_HOUR)*60
	game._update_climate(0.0)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=ORIGIN+Vector3.UP*.045
	game.player.reset_motion()
	game._update_rural_observers()
	var until:=Time.get_ticks_msec()+130000
	while Time.get_ticks_msec()<until and not _ready_site():
		await process_frame
	if not _ready_site():
		push_error("The actual Chashmasor production sites did not finish streaming.");quit(3);return
	town=game.rural_world.town
	var site:Node3D=game.rural_world.sites.chashmasor
	var home:Node3D=site.get_node("cha_home_01")
	assert(home.global_position.is_equal_approx(Vector3(251,92,1506)))
	assert(site.doors.size()==10)
	var yard:Vector3=site.homes[0].yard
	assert(yard.is_equal_approx(Vector3(260,92.02,1502.4)))
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=game.player.collision_shape.shape
	query.collision_mask=1
	var start:=Vector3(280.0,92.02,1502.4)
	query.transform=Transform3D(Basis.IDENTITY,start+game.player.collision_shape.position+Vector3.UP*.04)
	query.motion=yard-start
	var space:=game.get_world_3d().direct_space_state
	var result:=space.cast_motion(query)
	assert(result.size()==2 and result[0]>.998 and space.intersect_shape(query,1).is_empty())
	print("SOMON_STOCK_GATE ",[home.global_position,yard,result,site.doors.size()])
	print("CHASHMASOR_STREAM_READY")
	for i in 8:await process_frame
	game.climate.elapsed_seconds=(38.55-game.Climate.START_HOUR)*60
	game._update_climate(0.0)
	game.controls.hud_visible=false
	game.controls.queue_redraw()
	view=Camera3D.new()
	view.name="ChashmasorBudgetCamera"
	view.near=.075
	view.far=game.camera.far
	game.add_child(view)
	view.make_current()
	for row in [
			["home-gate",Vector3(266.0,94.05,1502.4),Vector3(251.6,93.40,1503.35),56.0],
			["home-joinery",Vector3(261.8,94.05,1506.85),Vector3(255.9,93.5,1506.85),60.0]]:
		await _measure(row[0],row[1],row[2],row[3])
	var facts:={
		"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),
		"width":root.size.x,"height":root.size.y,"scaling_3d":root.scaling_3d_scale,
		"views":reports}
	var file:=FileAccess.open(out.path_join("town-render.json"),FileAccess.WRITE)
	if not file:quit(4);return
	file.store_string(JSON.stringify(facts,"\t"))
	file.close()
	print("CHASHMASOR_BUDGET "+JSON.stringify(facts))
	quit()

func _measure(label:String,eye:Vector3,target:Vector3,fov:float)->void:
	view.position=eye
	view.look_at(target)
	view.fov=fov
	view.force_update_transform()
	var grove:=town.get_node_or_null("GroveRenderer")
	if grove:grove.update_from_cameras(0.0,true)
	town._refresh_courtyard_batch()
	print("CHASHMASOR_FRAME_READY ",label)
	for i in 2:await process_frame
	game.process_mode=Node.PROCESS_MODE_DISABLED
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	var counts:Array[int]=[]
	var calls:Array[int]=[]
	var shadows:Array[int]=[]
	var shadow_calls:Array[int]=[]
	for i in 2:
		RenderingServer.force_draw(true,0.0)
		if i>=0:
			counts.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			calls.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			shadows.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			shadow_calls.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var image:=root.get_texture().get_image()
	var saved:=image!=null and not image.is_empty() and image.save_png(out.path_join(label+".png"))==OK
	assert(saved)
	var stats:Dictionary={}
	if grove:
		stats=grove.diagnostics()
	else:
		stats={"trees":45,"lod_counts":[0,0,45],"color_resource_triangles":0,"color_batches":2}
		for id in ["OrchardLeaves","OrchardWood"]:
			var batch:MultiMeshInstance3D=town.get_node(id)
			var mm:=batch.multimesh
			for surface in mm.mesh.get_surface_count():
				stats.color_resource_triangles+=mm.mesh.surface_get_array_index_len(surface)/3*45
	counts.sort();calls.sort();shadows.sort();shadow_calls.sort()
	var sample:={"view":label,"color_draws":calls[1],"color_triangles":counts[1],"shadow_draws":shadow_calls[1],"shadow_triangles":shadows[1],"trees":stats,"color_samples":counts}
	reports.append(sample)
	print("CHASHMASOR_VIEW "+JSON.stringify(sample))
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game.process_mode=Node.PROCESS_MODE_INHERIT

