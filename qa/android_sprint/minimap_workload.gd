extends SceneTree
## External-only QA, mounted over a release-shaped pack, never shipped.
## Real Solo simulation. Fixed/camera placements are explicitly fixture-only.
const DAY:=preload("res://game/yozgand/market_day.gd")
var map:Control
var session:CanvasLayer
var director:Node3D
var geometry_redraws:=0
var marker_redraws:=0
var errs:=0
func _initialize()->void: run.call_deferred()
func check(ok:bool,why:String)->void:
	if not ok: errs+=1;printerr("MAP_WORKLOAD_FAIL ",why)
func physics_ticks(n:int)->void:
	for _j in n:await physics_frame
func draw_frame()->void:
	await process_frame
	RenderingServer.force_draw(false)
	await process_frame
func run()->void:
	if DisplayServer.get_name()=="headless":printerr("MAP_WORKLOAD_FAIL please use a real renderer");quit(2);return
	var png:=OS.get_environment("OROM_MAP_PNG")
	if not png.is_empty() and not png.is_absolute_path():printerr("MAP_WORKLOAD_FAIL absolute QA image path required");quit(2);return
	RenderingServer.set_render_loop_enabled(false)
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	var game=current_scene
	if game==null or not game.mobile_startup_profile:printerr("MAP_WORKLOAD_FAIL no mobile profile");quit(2);return
	game.find_child("SoloButton",true,false).pressed.emit()
	for i in 1600:
		await physics_frame;session=game.session
		if is_instance_valid(session) and not game._loading and session.active() and session.fleet.parking_ready:break
	if not is_instance_valid(session) or game._loading or not session.fleet.parking_ready:printerr("MAP_WORKLOAD_FAIL Solo didn't mount");quit(2);return
	check(session.fleet.cars.size()==4 and session.fleet.failures.is_empty(),"actual four playable cars")
	var town:Node3D=session.world.panj
	var actor:CharacterBody3D=session.visitor
	director=session.world.get_node("DistrictMarketLife")
	var taxi:Node=session.world.get_node("PanjMarketTaxi")
	director.clock.elapsed=514.-DAY.START
	var spot:=town.to_global(Vector3(5.0,.12,-52.))
	place(spot)
	for i in 900:
		await physics_frame
		if town.built and director.workers.size()>=2 and is_instance_valid(taxi.body):break
	# Allow deferred assignment and skinned character mounting to complete.
	await physics_ticks(28)
	var staff_count:int=director.workers.size()
	check(town.built and staff_count>=2 and is_instance_valid(taxi.body),"real nearby workers and civilian taxi mounted")
	check(session.viewport.size==root.size and is_equal_approx(session.viewport.scaling_3d_scale,1.),"native-size render target unchanged")
	map=session.district_map
	check(map.is_visible_in_tree() and not map.is_large_open(),"ordinary gameplay HUD")
	map.draw.connect(func():geometry_redraws+=1)
	var marker:=map.get_node_or_null("MinimapHeading")
	if is_instance_valid(marker):marker.draw.connect(func():marker_redraws+=1)
	var from:=actor.global_position
	var frames:=12
	# Static origin isolates the heading path; workers, taxi, fleet continue.
	actor.set_physics_process(false)
	print("MAP_WORKLOAD_READY chart ",map.lines.size()," workers ",staff_count," taxi ",is_instance_valid(taxi.body))
	# The static chart test only measures CanvasItem invalidations. Take one
	# unmodified real 3D draw. Reuse that last world texture during the CPU
	# invalidation fixture, with normal workers/vehicle simulation still live.
	session.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await draw_frame()
	session.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for _j in 2:await draw_frame()
	geometry_redraws=0;marker_redraws=0
	for n in frames:
		actor.yaw=float(n)*TAU/frames
		map._process(.06)
		await draw_frame()
	var static_draws:=geometry_redraws
	var icon_draws:=marker_redraws
	check(actor.global_position==from,"heading fixture did not relocate the player")
	check((static_draws<=1 and icon_draws>=frames-1) if is_instance_valid(marker) else static_draws>=frames-1,"heading is redrawn while only static chart can be retained")
	if png:
		var image:=root.get_texture().get_image()
		var bounds:Rect2=map.get_global_transform_with_canvas()*Rect2(map.mini_center()-Vector2.ONE*map.mini_radius(),Vector2.ONE*map.mini_radius()*2.)
		var screen_rect:Rect2=root.get_final_transform()*bounds
		check(image!=null and image.get_region(Rect2i(screen_rect)).save_png(png)==OK,"save actual HUD minimap pixels")
	geometry_redraws=0;marker_redraws=0
	for n in 12:
		actor.global_position=from+Vector3(n*.49,0,0)
		map._process(.06);await draw_frame()
	check(geometry_redraws>=11,"north-up map follows translated player")
	var culling_matches:=true
	for n in 24:
		var a:=Vector2(-102.+n*3.,32.)
		var area:=Rect2(a,Vector2.ONE*180.)
		var wanted:Array[int]=[];var seen_ids:Array[int]=[]
		for i in map.lines.size():
			if area.intersects(map.lines[i].box,true):wanted.append(i)
		for i:int in map._map_line_ids(area):
			if area.intersects(map.lines[i].box,true):seen_ids.append(i)
		culling_matches=culling_matches and seen_ids==wanted
	check(culling_matches,"cached candidates still produce exact ordered lines")
	actor.global_position=from;actor.set_physics_process(true)
	var native:SubViewport=session.viewport
	print("MAP_WORKLOAD ",JSON.stringify({"heading_samples":frames,"chart_redraws":static_draws,"heading_item_redraws":icon_draws,"travel_redraws":geometry_redraws,"lines":map.lines.size(),"live_workers":staff_count,"taxi":is_instance_valid(taxi.body),"playable_cars":session.fleet.cars.size(),"renderer":RenderingServer.get_video_adapter_name(),"resolution":str(native.size),"scale":native.scaling_3d_scale,"errors":errs,"physical_device":false,"fps_claim":false}))
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if errs else 0)
func place(p:Vector3)->void:
	var actor:CharacterBody3D=session.visitor
	p.y=session.world.visit_floor_at(p.x,p.z)+.16
	actor.reset_motion();actor.global_position=p;actor.last_safe_position=p
	session.world.set_visit_focus(p)
