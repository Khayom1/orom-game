extends SceneTree
## Native, bidirectional walk across the village DEM boundary. This is not teleport-station support alone.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game: Node3D = load("res://game/main.tscn").instantiate()
	game.inspection = true
	root.add_child(game)
	await process_frame
	game._toggle_settings()
	if not game.settings_panel.visible: quit(2); return
	game.yozgand_visit.start_button.pressed.emit()
	for i in 600:
		if game.yozgand_visit.active(): break
		await process_frame
	if not game.yozgand_visit.active(): quit(3); return
	var v: CanvasLayer = game.yozgand_visit
	var w: Node3D = v.world
	var p: CharacterBody3D = v.visitor
	var c: Node3D = w.get_node_or_null("YozgandToPanjRealRoad")
	if c==null or w.get("build_ok")!=true: quit(4); return
	var bounds_fail := 0
	for i in 70:
		var spot:Vector3 = c.point_at(1350.0 + i * 0.5)
		if not w.valid_visit_position(spot): bounds_fail += 1
	var results: Array = []
	var failed := bounds_fail != 0
	for pass_idx in 2:
		var s1:float = 1352.0 if pass_idx == 0 else 1378.0
		var s2:float = 1378.0 if pass_idx == 0 else 1352.0
		var start:Vector3 = c.point_at(s1)
		var end:Vector3 = c.point_at(s2)
		w.set_visit_focus(start)
		p.global_position = start + Vector3.UP * 0.18
		p.last_safe_position = p.global_position; p.velocity = Vector3.ZERO
		p.controls.move_vector = Vector2.ZERO
		for j in 15: await physics_frame
		var grounded := 0
		var ticks := 0
		var dx:float = 0.0
		var dz:float = 0.0
		var max_offcentre := 0.0
		for k in 950:
			var at:Vector3 = p.global_position
			dx = end.x-at.x; dz = end.z-at.z
			if Vector2(dx,dz).length() <= 0.55: break
			p.yaw = atan2(-dx,-dz)
			p.controls.move_vector = Vector2.UP
			await physics_frame
			grounded += int(p.is_on_floor())
			ticks += 1
			var nearest:Vector3 = c.nearest(Vector2(p.global_position.x,p.global_position.z))
			max_offcentre = maxf(max_offcentre,nearest.z)
		p.controls.move_vector = Vector2.ZERO
		var remaining := Vector2(end.x-p.global_position.x,end.z-p.global_position.z).length()
		results.append({"pass":pass_idx+1,"s0":s1,"s1":s2,"ticks":ticks,"grounded_ticks":grounded,"remaining_m":remaining,"end_z":p.global_position.z,"max_lateral_m":max_offcentre})
		if remaining > 0.6 or grounded < ticks*0.95 or ticks < 100 or max_offcentre > 1.3: failed=true
	print("YOZGAND_ROUTE_BOUNDARY_WALK ",JSON.stringify({"stock":"OROM Settings visit; stock player/collision/dynamic controls","engine":Engine.get_version_info().string,"policy_samples":70,"policy_rejects":bounds_fail,"walks":results,"passed":not failed}))
	v.close_visit()
	await process_frame
	quit(1 if failed else 0)
