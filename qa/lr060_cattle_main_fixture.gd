extends SceneTree
## Real Main with the pair explicitly added only by this offline QA script.
## A clear Camera3D projection is not a rendered pixel witness.
const Main = preload("res://game/main.tscn")
const Adapter = preload("res://qa/support/lr060_cattle_main_adapter.gd")
const Activity = preload("res://game/lr060_cattle_activity.gd")
const Rural = preload("res://game/rural_layout.gd")
const DURATION_TICKS := 660
const SAMPLE_STEP_LIMIT := .058
const PAIR_STOP := 2.38
var game: Node3D
var adapter := Adapter.new()
var checks: Array[Dictionary] = []
var metrics := {}
var capture := false
var pressed := false

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> bool:
	checks.append({"label":label, "passed":ok, "detail":detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))
	return ok

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func forward(value: bool) -> void:
	if value == pressed:
		return
	pressed = value
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func stock_home_confirmed(village: Node3D) -> bool:
	if not is_instance_valid(village):
		return false
	for home: Dictionary in village.homes:
		if home.get("id") == Adapter.HOME and home.get("household") == Adapter.HOUSEHOLD:
			var person: Dictionary = game.rural_life.records.get("bog_mavluda", {})
			return person.get("family") == Adapter.HOUSEHOLD and person.get("home") == Adapter.HOME
	return false

func camera_witness(body: CharacterBody3D, rig: Node3D) -> Dictionary:
	var camera := root.get_camera_3d()
	var bounds := Adapter.world_bounds(rig)
	if camera != game.player.camera or not rig.model.is_visible_in_tree():
		return {"ok":false, "reason":"native player camera or mesh not active"}
	var viewport_rect := root.get_visible_rect()
	var rect := Rect2()
	for i in 8:
		var position := bounds.get_endpoint(i)
		if camera.is_position_behind(position):
			return {"ok":false, "reason":"part of model lies behind the camera"}
		var pixel := camera.unproject_position(position)
		rect = Rect2(pixel, Vector2.ZERO) if i == 0 else rect.expand(pixel)
	var visible := 0
	for height: float in [.54, .70]:
		var sample := bounds.get_center()
		sample.y = bounds.position.y + height * bounds.size.y
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, sample, Adapter.WORLD_BODIES)
		ray.exclude = [body.get_rid(), game.player.get_rid()]
		if camera.is_position_in_frustum(sample) and game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			visible += 1
	return {"ok":viewport_rect.grow(-4.0).encloses(rect) and rect.size.x >= 25.0 and rect.size.y >= 24.0 and visible == 2,
		"bounds_px":[rect.position.x, rect.position.y, rect.size.x, rect.size.y], "clear_torso_rays":visible,
		"view":[viewport_rect.size.x, viewport_rect.size.y]}

func triangles(rig: Node3D) -> int:
	var mesh: ArrayMesh = rig.model.mesh
	if mesh.get_surface_count() != 1 or mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return -1
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return floori(float(indices.size() if not indices.is_empty() else vertices.size()) / 3.0)

func walk_and_observe() -> void:
	var adult: CharacterBody3D = adapter.adult
	var calf: CharacterBody3D = adapter.calf
	var player: CharacterBody3D = game.player
	var a0 := adult.global_position
	var c0 := calf.global_position
	var p0 := player.global_position
	var last_a := a0
	var last_c := c0
	var last_p := p0
	var gap_at_follow := 0.0
	var final_gap := Adapter.separation(a0, c0)
	var max_step := 0.0
	var min_body_gap := INF
	var min_player_gap := INF
	var calf_grounded := 0
	var adult_grounded := 0
	var player_grounded := 0
	var player_clip := false
	var pair_clip := false
	var inside := true
	var finished := false
	var walked := false
	var settled_frames := 0
	var stopped_at := PackedVector3Array()
	forward(true)
	for tick in DURATION_TICKS:
		await physics_frame
		var a := adult.global_position
		var c := calf.global_position
		var p := player.global_position
		var a_step := Adapter.separation(a, last_a)
		var c_step := Adapter.separation(c, last_c)
		var p_step := Adapter.separation(p, last_p)
		max_step = maxf(max_step, maxf(a_step, maxf(c_step, p_step)))
		if a_step > .001 and Adapter.ground_on_route(game, adult):
			adult_grounded += 1
		if c_step > .001 and Adapter.ground_on_route(game, calf):
			calf_grounded += 1
		if p_step > .001 and player.is_on_floor() and not player.in_water:
			player_grounded += 1
		last_a = a
		last_c = c
		last_p = p
		var aa := Adapter.world_bounds(adapter.adult_rig)
		var ca := Adapter.world_bounds(adapter.calf_rig)
		var rig_gap := ca.position.z - aa.end.z
		var player_margin := p.x - .29 - maxf(aa.end.x, ca.end.x)
		min_body_gap = minf(min_body_gap, rig_gap)
		min_player_gap = minf(min_player_gap, player_margin)
		inside = inside and Adapter.matches_enclosure(adapter.adult_rig) and Adapter.matches_enclosure(adapter.calf_rig) \
			and Adapter.PLAYER_STRIP.has_point(Vector2(p.x, p.z))
		# Count actual solver contacts as well as conservative rest-envelope separation.
		for i in player.get_slide_collision_count():
			var contact: Object = player.get_slide_collision(i).get_collider()
			player_clip = player_clip or contact == adult or contact == calf
		for i in calf.get_slide_collision_count():
			pair_clip = pair_clip or calf.get_slide_collision(i).get_collider() == adult
		for i in adult.get_slide_collision_count():
			pair_clip = pair_clip or adult.get_slide_collision(i).get_collider() == calf
		if not inside or rig_gap <= .10 or player_margin <= .25 or max_step >= SAMPLE_STEP_LIMIT or player_clip or pair_clip:
			break
		if pressed and p.z <= Adapter.PLAYER_STOP_Z:
			forward(false)
			walked = true
		if walked and not pressed and Vector2(player.velocity.x, player.velocity.z).length() < .025:
			player.yaw = PI * .5 # turn ordinary player view west after walking
		final_gap = Adapter.separation(a, c)
		var cue: Dictionary = calf.route_diagnostics()
		if cue.intent == Activity.Intent.FOLLOW_DAM and cue.target == adult.reached_node:
			if gap_at_follow == 0.0:
				gap_at_follow = final_gap
		if not finished and walked and gap_at_follow > 0.0 and final_gap <= PAIR_STOP and adult.complete:
			# Collect one bounded witness; stop the probe before the artists'
			# separate authored gait, full looping herd/pen and traffic work.
			adapter.stop()
			stopped_at = PackedVector3Array([a, c])
			finished = true
		if finished:
			settled_frames += 1
			if settled_frames >= 30:
				break
	forward(false)
	adapter.stop()
	metrics = {"adult_distance_m":Adapter.separation(a0, last_a),
		"calf_distance_m":Adapter.separation(c0, last_c), "player_distance_m":Adapter.separation(p0, last_p),
		"initial_gap_m":Adapter.separation(a0, c0), "follow_gap_m":gap_at_follow,
		"end_gap_m":final_gap, "max_planar_step_m":max_step, "min_body_envelope_gap_m":min_body_gap,
		"min_player_to_visual_margin_m":min_player_gap, "adult_walking_floor_ticks":adult_grounded,
		"calf_walking_floor_ticks":calf_grounded, "player_walking_floor_ticks":player_grounded,
		"player_at":last_p, "adult_at":last_a, "calf_at":last_c}
	check("Adult physically walks to its authored dry point and calf activates the actual dam-follow intent",
		adult_grounded >= 40 and metrics.adult_distance_m > 1.07 and gap_at_follow > 3.20 and calf_grounded >= 48 and metrics.calf_distance_m > 1.10, metrics)
	check("Dam-calf pair converges without a warp, overlap, collision, or protected-lane trespass",
		finished and inside and final_gap > 2.15 and gap_at_follow - final_gap >= .83 and max_step < SAMPLE_STEP_LIMIT
			and min_body_gap > .10 and not pair_clip and not player_clip, metrics)
	check("Production Player advances through separate east lane from real W input, on floor and clear",
		walked and player_grounded >= 35 and metrics.player_distance_m > 1.90
			and min_player_gap > 2.0 and not player_clip, metrics)
	check("Offline deactivation stops both actual actors and holds exactly the witnessed positions",
		finished and settled_frames >= 30 and stopped_at.size() == 2 and adult.global_position.is_equal_approx(stopped_at[0])
			and calf.global_position.is_equal_approx(stopped_at[1]) and adult.state == &"dormant" and calf.state == &"dormant")

func run() -> void:
	root.size = Vector2i(1280, 720)
	if not check("Restricted fixture requires 60 Hz physics", Engine.physics_ticks_per_second == 60):
		await finish()
		return
	game = Main.instantiate()
	game.inspection = true
	root.add_child(game)
	game.frame_sampling_active = false
	Engine.max_fps = 0
	var start := Vector3(Adapter.PLAYER_X, Rural.walk_height(Adapter.PLAYER_X,Adapter.PLAYER_START_Z) + .12, Adapter.PLAYER_START_Z)
	game.player.enabled = false
	game.player.set_physics_process(false)
	# Exactly one disclosed Player-only start checkpoint. No existing entity,
	# terrain, saved household, inventory or network state is overwritten.
	game.player.global_position = start
	game.player.reset_motion()
	game.player.yaw = 0.0
	game.player.pitch = -.15
	game._update_rural_observers()
	var village: Node3D
	var ready := false
	for i in 750:
		await physics_frame
		village = game.rural_world.sites.get("bogiston")
		ready = is_instance_valid(village) and game.world_stream.is_area_ready(start, 24.0) \
			and game.rural_world._decor.has(Vector2i(-5, 11)) and game.rural_world._decor.has(Vector2i(-5, 12))
		if ready:
			break
	if not check("Actual Main prepares Bogiston and both stock decor cells; no cattle on the default tree",
		ready and get_nodes_in_group(Adapter.PREVIEW_GROUP).is_empty() and game.products.lan.state == "offline"):
		await finish()
		return
	if not check("The referenced Bogiston home and existing resident binding are real; these cattle IDs remain QA only",
		stock_home_confirmed(village)):
		await finish()
		return
	if not check("Actual authored full hull and mesh sweep plus separate W lane are dry, supported and free before spawning",
		adapter.preflight(game), adapter.support):
		await finish()
		return
	game.player.set_physics_process(true)
	game.player.enabled = true
	await frames(14)
	if not check("Production Player settles on genuine ground before the first W press", game.player.is_on_floor() and not game.player.in_water):
		await finish()
		return
	if not check("Exact age/identity pair binds in an offline QA-only stage", adapter.spawn(game)):
		await finish()
		return
	var a := triangles(adapter.adult_rig)
	var c := triangles(adapter.calf_rig)
	check("Exactly two distinct approved skinned morphs; two opaque surfaces and bounded near geometry",
		get_nodes_in_group(Adapter.PREVIEW_GROUP).size() == 2 and a > 0 and a <= 4500 and c > 0 and c <= 3000
			and adapter.adult_rig.skeleton.get_bone_count() == 27 and adapter.calf_rig.skeleton.get_bone_count() == 27
			and adapter.adult_rig.model.skin != null and adapter.calf_rig.model.skin != null
			and adapter.adult_rig.morph_id == "amber_dun" and adapter.calf_rig.morph_id == "slim_grey"
			and adapter.adult_rig.model.get_active_material(0).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			and adapter.calf_rig.model.get_active_material(0).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
		{"adult_triangles":a, "calf_triangles":c, "actors":[adapter.adult.animal_id, adapter.calf.animal_id]})
	await walk_and_observe()
	await frames(18)
	var aview := camera_witness(adapter.adult, adapter.adult_rig)
	var cview := camera_witness(adapter.calf, adapter.calf_rig)
	var seen := check("Both whole rest bounds fit the real player camera with clear torso rays; CPU projection only",
		aview.ok and cview.ok, {"adult":aview, "calf":cview})
	if seen and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		capture = pixels != null and not pixels.is_empty() and pixels.save_png("user://lr060-cattle-main.png") == OK
	await finish()

func finish() -> void:
	forward(false)
	adapter.stop()
	adapter.release_unstaged()
	var failed := checks.filter(func(row: Dictionary): return not row.passed).size()
	var report := {"engine":Engine.get_version_info().string, "display":DisplayServer.get_name(),
		"capture_saved":capture, "checks":checks, "metrics":metrics, "failed":failed}
	var output := FileAccess.open("user://lr060-cattle-main.json",FileAccess.WRITE)
	if output == null:
		push_error("Unable to preserve exact cattle fixture report")
		failed += 1
	else:
		output.store_string(JSON.stringify(report,"  "))
		output.close()
	if is_instance_valid(game):
		game.soundscape.shutdown()
		var deadline := Time.get_ticks_msec() + 1800
		while not game.soundscape.playbacks_retired() and Time.get_ticks_msec() < deadline:
			await process_frame
		game.queue_free()
		await frames(12)
	print("OROM_LR060_CATTLE_MAIN_" + ("OK" if failed == 0 else "REFUSED") + " checks=" + str(checks.size()) + " failed=" + str(failed))
	quit(0 if failed == 0 else 1)
