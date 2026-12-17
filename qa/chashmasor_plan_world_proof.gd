extends "res://qa/bazaar_game_proof.gd"
## Actual production world, real phone and one walk through the market
## centerline to the west-side residential gate. No new 3D assets are loaded.
const Plan = preload("res://game/chashmasor_plan_map.gd")

func _run() -> void:
	start=Time.get_ticks_msec()
	var args:=OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path(args[0] if not args.is_empty() else "user://town-plan-proof")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		quit(2)
		return
	native=DisplayServer.get_name()!="headless"
	root.size=Vector2i(1280,720)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	check("actual OROM Main initialized",game.initialized)
	game.settings.adaptive=false
	game.settings.quality=2
	game._apply_settings()
	Engine.max_fps=0
	clock(HOUR)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=ORIGIN+Vector3.UP*.045
	game.player.reset_motion()
	game.player.yaw=0.0
	game.player.pitch=-.025
	game._update_rural_observers()
	var deadline:=Time.get_ticks_msec()+165000
	while Time.get_ticks_msec()<deadline and not _loaded_town():
		await process_frame
	check("actual town, terrain, horizon and civic lots streamed",_loaded_town())
	if not _loaded_town(): await _complete();return
	town=game.rural_world.sites.chashmasor
	school=game.rural_world.school
	office=game.rural_world.public_reception
	site=game.rural_world.hospital
	market=feature("bazaar")
	shop=feature("shop")
	pharmacy=feature("pharmacy")
	bazaar=game.rural_world.get("bazaar")
	court_body=site.get_node_or_null("HospitalForecourt/ForecourtFurniture") as StaticBody3D
	game.player.enabled=true
	game.player.set_physics_process(true)
	await frames(16)
	household_checks()
	map_clearance()
	var plan:=Plan.new()
	var map:=PhoneMap.new()
	var starts:Dictionary={"central square":ORIGIN,"market":market.position,"school":SCHOOL.entrance,
		"reception":OFFICE.entrance,"pharmacy":pharmacy.entrance,"hospital":SITE.entrance}
	for home in town.homes: starts[home.id]=home.yard
	var space:=game.get_world_3d().direct_space_state
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=game.player.collision_shape.shape
	query.collision_mask=1
	var blocked: Array=[]
	var legs:=0
	var old_points:=Layout.points()
	for name in starts:
		map.player_position=starts[name]
		for point in old_points:
			if not map.is_town_plot(point.id): continue
			var route:=map.planned_gate_route(point)
			var gate:=plan.plot_node(plan.plot_id(point.id),"gate")
			if route.size()<2 or route[-1].distance_to(gate)>.03:
				blocked.append({"start":name,"target":point.id,"invalid":route});continue
			for i in range(1,route.size()):
				var a:Vector3=route[i-1]
				var b:Vector3=route[i]
				a.y=92.265
				b.y=92.265
				query.transform=Transform3D(Basis.IDENTITY,a+game.player.collision_shape.position)
				query.motion=b-a
				var fraction:=space.cast_motion(query)
				legs+=1
				if fraction.size()!=2 or fraction[0]<.998 or not space.intersect_shape(query,1).is_empty():
					blocked.append({"start":name,"target":point.id,"from":a,"to":b,"fraction":fraction})
					break
	map.free()
	check("residential and tea-house map paths stop at their true gate without crossing fixed bodies",blocked.is_empty(),{"routes":36,"segments":legs,"blocked":blocked})
	if native:
		var live: Control=await phone_open()
		var phone: Node=game.products.phone
		await phone_tap(phone,live,Vector2(239,610),"","stock phone toggles town plan")
		check("north-up scene plan from stock handset",live.plan_mode)
		await shot("chashmasor-plan","Real game phone. North-up Chashmasor plan, reserved sites are not buildings.",true)
		var reserved:Dictionary=plan.parcels()[0]
		await phone_tap(phone,live,live.world_to_map(reserved.bounds.get_center()),"","finding the reserved lot leaves navigation unchanged")
		check("stock UI identifies empty plot",live.plan_selection.get("id")==reserved.id)
		await shot("chashmasor-reserved","Reserved lot selected on the production phone. No route and no phantom building.",true)
		await phone_tap(phone,live,Vector2(239,610),"","stock phone leaves town plan")
		phone.put_away()
		await frames(12)
	var route_map:=PhoneMap.new()
	route_map.player_position=game.player.global_position
	var selected_home:=Layout.points().filter(func(p):return p.id=="cha_home_01").front() as Dictionary
	var walk_to_gate:=route_map.planned_gate_route(selected_home)
	route_map.free()
	for i in range(1,walk_to_gate.size()):
		if not await walk(walk_to_gate[i],"walk new map gate leg "+str(i)):
			await _complete()
			return
	check("stock walking ends at the Somon and Nigina gate, without jump or wall contact",game.player.global_position.distance_to(plan.plot_node("cha_home_01","gate"))<.09 and game.player.jump_count==0 and contact_ticks==0 and off_floor_ticks==0)
	await _complete()

func _loaded_town() -> bool:
	return game.world_stream.is_area_ready(ORIGIN,53.0) and bool(game.world_stream.diagnostics().backdrop_ready) 		and game.rural_world.sites.has("chashmasor") and is_instance_valid(game.rural_world.hospital) 		and is_instance_valid(game.rural_world.school) and is_instance_valid(game.rural_world.public_reception) 		and is_instance_valid(game.rural_world.get("bazaar")) and is_instance_valid(game.rural_world.get("pharmacy")) 		and is_instance_valid(game.rural_world.get("shop"))

func _complete() -> void:
	var passed:=checks.all(func(row):return row.passed)
	var digests:Dictionary={}
	for path in ["game/rural_layout.gd","game/chashmasor_plan_map.gd","game/phone_map.gd","game/phone_ui.gd"]:
		digests[path]=FileAccess.get_sha256("res://"+path)
	var report:=FileAccess.open(out.path_join("town-plan-game.json"),FileAccess.WRITE)
	if report:
		report.store_string(JSON.stringify({"checks":checks,"passed":passed,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"views":views,"route":route,"sha256":digests,"scope":"Stock Main, no changed 3D assets; native view only when a real graphics backend is present."},"  "))
		report.close()
	game.queue_free()
	await process_frame
	print("OROM_TOWN_PLAN_WORLD ",checks.filter(func(row):return row.passed).size(),"/",checks.size())
	quit(0 if passed and report!=null else 1)
