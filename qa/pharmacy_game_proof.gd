extends "res://qa/bazaar_game_proof.gd"
## Narrow native visual/checkpoint replay from the existing south street.
## Opens the stock Player entry points on foot; no changed world lighting or replacement scenery.

func _run() -> void:
	start=Time.get_ticks_msec()
	native=DisplayServer.get_name()!="headless"
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	out=args[0]
	root.size=Vector2i(1280,720)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(),RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	check("actual OROM main scene ready",game.initialized)
	if not game.initialized:
		quit(2)
		return
	game.settings.adaptive=false
	game.settings.quality=2
	game._apply_settings()
	Engine.max_fps=0
	clock(HOUR)
	hud(false)
	var start_place := Vector3(280,92,1483)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=start_place+Vector3.UP*.045
	game.player.reset_motion()
	game.player.yaw=0.0
	game.player.pitch=-.025
	game._update_rural_observers()
	var until := Time.get_ticks_msec()+80000
	var ready := false
	while Time.get_ticks_msec()<until:
		var state:Dictionary=game.world_stream.diagnostics()
		if game.world_stream.is_area_ready(start_place,31.) and bool(state.backdrop_ready) and game.rural_world.sites.has("chashmasor") and is_instance_valid(game.rural_world.get("shop")) and is_instance_valid(game.rural_world.get("pharmacy")):
			ready=true
			break
		await process_frame
	check("actual southern route and live storefronts",ready)
	if not ready:await finish();return
	town=game.rural_world.sites.chashmasor
	site=game.rural_world.hospital
	court_body=site.get_node_or_null("HospitalForecourt/ForecourtFurniture") as StaticBody3D
	bazaar=game.rural_world.get("bazaar")
	shop=feature("shop")
	pharmacy=feature("pharmacy")
	game.player.enabled=true
	game.player.set_physics_process(true)
	await frames(32)
	var c: Vector3 = pharmacy.position
	var near_site: Node3D = game.rural_world.pharmacy
	check("pharmacy close LOD by old access",await wait_close(near_site,"Pharmacy"))
	audit_model(near_site,"Pharmacy")
	if not await walk(pharmacy.approach_turn,"pharmacy branch from south junction"):await finish();return
	clock(HOUR)
	hud(false)
	await view("pharmacy-outside", c+Vector3(0,1.92,-3))
	if not await walk(pharmacy.entrance,"pharmacy unchanged entry map pin"):await finish();return
	if not await walk(Vector3(c.x,c.y,1489.21),"pharmacy flush accessible threshold"):await finish();return
	await view("pharmacy-inside",c+Vector3(0,1.38,1.95))
	if not await walk(c,"pharmacy interior middle aisle"):await finish();return
	await view("pharmacy-counter",c+Vector3(.43,1.59,2.01))
	await view("pharmacy-waiting",c+Vector3(2.45,1.08,-2.25))
	var at:Vector3=game.player.global_position
	check("stock player remains on physical pharmacy floor beneath roof",
		game.player.indoors and game.player.is_on_floor() and not game.player.in_water and support_name(at)=="PharmacyCollision" and absf(at.y-game.rural_world.ground_height(at.x,at.z))<.015,{"feet":at,"support":support_name(at)})
	if not await walk(pharmacy.approach_turn,"pharmacy pedestrian exit"):await finish();return
	check("outdoor on stock path",not game.player.indoors and game.player.is_on_floor(),game.player.global_position)
	if not await walk(pharmacy.road_link,"pharmacy return to southern junction"):await finish();return
	check("round trip without jumps, water, contacts or air",
		contact_ticks==0 and off_floor_ticks==0 and game.player.jump_count==0 and exposed_ticks==0,
		{"distance_m":walked_m,"contacts":contact_ticks,"off_floor":off_floor_ticks})
	await finish()
