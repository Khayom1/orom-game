extends SceneTree
## Three disclosed setup cuts, then ordinary W/S walking through the actual
## 25/75/190m canopy-distance transitions. Every displayed frame is retained.
const Scene = preload("res://game/main.tscn")
const Rural = preload("res://game/rural_layout.gd")
const OrchardLOD = preload("res://game/orchard_lod.gd")
const Climate = preload("res://game/climate.gd")
const SELECTED_TREE := 14 # Row2/column2, near orchard centre: all three starts load within205m.
const SOURCE_FILES = ["game/main.gd", "game/player.gd", "game/world_stream.gd", "game/rural_world.gd", "game/rural_layout.gd", "game/orchard_lod.gd", "game/terrain_quality_vegetation_meshes.gd", "shaders/terrain_quality_vegetation_leaves.gdshader", "shaders/foliage.gdshader", "qa/terrain_quality_vegetation_motion.gd"]
var game: Node3D
var checks: Array[Dictionary] = []
var chapters: Array[Dictionary] = []
var pictures: Array[Dictionary] = []
var prefix := "terrain-quality-vegetation-motion"
var directory := ""
var observing := false
var previous := Vector3.ZERO
var metrics: Dictionary = {}
var overall_begin := 0

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--prefix="): prefix = argument.trim_prefix("--prefix=").get_file()
		if argument.begins_with("--output-dir="): directory = argument.trim_prefix("--output-dir=")
	run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func release_keys() -> void:
	key(KEY_W, false)
	key(KEY_S, false)

func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCE_FILES: result[path] = FileAccess.get_sha256("res://" + path)
	return result

func physics_observation() -> void:
	if not observing: return
	var at: Vector3 = game.player.global_position
	metrics.physics_ticks += 1
	metrics.travelled_m += Vector2(at.x - previous.x, at.z - previous.z).length()
	metrics.maximum_physics_step_m = maxf(metrics.maximum_physics_step_m, at.distance_to(previous))
	previous = at
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .25, at - Vector3.UP * 1.5, 1)
	ray.exclude = [game.player.get_rid()]
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		metrics.missing_support += 1
	else:
		metrics.maximum_feet_to_native_support_m = maxf(metrics.maximum_feet_to_native_support_m, absf(at.y - hit.position.y))
	if not game.player.is_on_floor(): metrics.off_floor_ticks += 1
	if bool(game.player.in_water) or bool(game.player.swimming): metrics.water_ticks += 1

func settle(at: Vector3, label: String) -> bool:
	release_keys()
	game.player.enabled = false
	game.player.set_physics_process(false)
	game.player.position = at
	game.player.reset_motion()
	game._update_rural_observers()
	RenderingServer.set_render_loop_enabled(false)
	var began := Time.get_ticks_msec()
	var stable_since := began
	var last := ""
	var ready := false
	while Time.get_ticks_msec() - began < 90000:
		await process_frame
		var terrain: Dictionary = game.world_stream.diagnostics()
		var content: Dictionary = game.rural_world.diagnostics()
		ready = game.world_stream.is_area_ready(at, 12) and terrain.backdrop_ready and not terrain.worker_active and not terrain.finalizing and terrain.queued_cells == 0 and terrain.queued_unloads == 0 and not content.decor_pending and content.sites_building.is_empty() and game.rural_world._landmark_nodes.has("orchard")
		var state := str([terrain.resident_cells, content.decor_cells, content.sites_loaded, content.landmarks])
		if not ready or last != state: stable_since = Time.get_ticks_msec()
		last = state
		if ready and Time.get_ticks_msec() - stable_since >= 1500: break
	RenderingServer.set_render_loop_enabled(true)
	check(label + " original90s readiness includes actual orchard and native ground", ready and Time.get_ticks_msec() - stable_since >= 1500, {"wall_ms": Time.get_ticks_msec() - began, "stream": game.world_stream.diagnostics()})
	return checks[-1].passed

func selected_group() -> Node3D:
	if not game.rural_world._landmark_nodes.has("orchard"): return null
	return game.rural_world._landmark_nodes.orchard.get_node("OrchardLOD")

func actual_selected_buffer(group: Node3D) -> bool:
	if group.transforms.size() != 30: return false
	var lod: int = group.membership[SELECTED_TREE]
	for level in 3:
		var slot: int = group._members[level].find(SELECTED_TREE)
		if (slot >= 0) != (level == lod): return false
		for layer in 2:
			var mm: MultiMesh = group.buckets[level * 2 + layer].multimesh
			if mm.instance_count != 30 or mm.visible_instance_count != group._members[level].size(): return false
			if slot >= 0 and mm.get_instance_transform(slot) != group.transforms[SELECTED_TREE]: return false
	return true

func canopy_distance(group: Node3D) -> float:
	var camera := root.get_camera_3d()
	var bound: AABB = group._world_bounds[SELECTED_TREE]
	return camera.global_position.distance_to(camera.global_position.clamp(bound.position, bound.end))

func run() -> void:
	overall_begin = Time.get_ticks_usec()
	root.size = Vector2i(1280, 720)
	if directory.is_empty() or not directory.is_absolute_path() or FileAccess.file_exists(directory.path_join(prefix + ".json")):
		push_error("Fresh absolute vegetation motion output is required")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(directory)
	check("actual Mobile renderer and display", DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "mobile")
	if not checks[-1].passed: quit(1); return
	var before := hashes()
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.controls.hud_visible = false
	game.frame_sampling_active = false
	game.settings.adaptive = false
	game.settings.quality = 1
	game.settings.fps = 0
	game._apply_settings()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.first_person = true
	game.player.yaw = PI
	var source_bound := AABB()
	var first := true
	for pair: Array in game.rural_world._tree_lods:
		for mesh: ArrayMesh in pair:
			source_bound = mesh.get_aabb() if first else source_bound.merge(mesh.get_aabb())
			first = false
	# The unchanged orchard's stable ID14 is row2/column2, close to its centre.
	# Starting outside190m of a front-row tree would exceed the original205m
	# landmark-loading radius. This central tree observes the same real gates.
	var trunk := Vector3(-394, Rural.height(-394, 705), 705)
	var tree_pose := Transform3D(Basis(Vector3.UP, 2.8).scaled(Vector3(.76, .78, .76)), trunk)
	var expected_bound: AABB = (tree_pose * source_bound).grow(OrchardLOD.WIND_MARGIN)
	var definitions: Array[Dictionary] = [
		{"id": "near25", "threshold": OrchardLOD.NEAR_DISTANCE, "outside_lod": 1, "inside_lod": 0},
		{"id": "mid75", "threshold": OrchardLOD.MID_DISTANCE, "outside_lod": 2, "inside_lod": 1},
		{"id": "far190", "threshold": OrchardLOD.FAR_DISTANCE, "outside_lod": 3, "inside_lod": 2}]
	physics_frame.connect(physics_observation)
	for definition in definitions:
		var z: float = expected_bound.position.z - float(definition.threshold) - OrchardLOD.EXIT_GUARD - 2
		var at := Vector3(trunk.x, Rural.height(trunk.x, z) + .025, z)
		game.player.yaw = PI
		var crown := expected_bound.get_center()
		game.player.pitch = clampf(atan2(crown.y - at.y - 1.62, crown.z - at.z), -.8, .8)
		if not await settle(at, str(definition.id)): break
		game.climate.elapsed_seconds = (8.5 - Climate.START_HOUR) * 60
		game._update_climate(0)
		game.player.enabled = true
		game.player.set_physics_process(true)
		for frame in 24: await process_frame; await RenderingServer.frame_post_draw
		var group := selected_group()
		check(str(definition.id) + " preserves actual selected tree transform and canopy bounds", group != null and (group.global_transform * group.transforms[SELECTED_TREE]).is_equal_approx(tree_pose) and group._world_bounds[SELECTED_TREE].is_equal_approx(expected_bound))
		if not checks[-1].passed: break
		var original_transforms: Array = group.transforms.duplicate()
		var start_distance := canopy_distance(group)
		check(str(definition.id) + " starts outside the unchanged LOD threshold", group.membership[SELECTED_TREE] == int(definition.outside_lod) and start_distance > float(definition.threshold) + OrchardLOD.EXIT_GUARD, {"distance": start_distance, "lod": group.membership[SELECTED_TREE]})
		if not checks[-1].passed: break
		metrics = {"physics_ticks": 0, "travelled_m": 0.0, "maximum_physics_step_m": 0.0,
			"maximum_feet_to_native_support_m": 0.0, "missing_support": 0, "off_floor_ticks": 0, "water_ticks": 0}
		previous = game.player.global_position
		var begin := Time.get_ticks_usec()
		var returning := false
		var completed := false
		var saw_inside := false
		var saw_outside_return := false
		var stable_transforms := true
		var exact_buffers := true
		var chapter_frames := 0
		observing = true
		key(KEY_W, true)
		for draw in 240:
			await process_frame
			await RenderingServer.frame_post_draw
			group = selected_group()
			if group == null: stable_transforms = false; break
			var distance := canopy_distance(group)
			var lod: int = group.membership[SELECTED_TREE]
			stable_transforms = stable_transforms and group.transforms == original_transforms
			exact_buffers = exact_buffers and actual_selected_buffer(group)
			saw_inside = saw_inside or lod == int(definition.inside_lod)
			if returning and lod == int(definition.outside_lod): saw_outside_return = true
			var path := directory.path_join(prefix + "-" + str(definition.id) + "-frame-%04d.png" % draw)
			var saved := not FileAccess.file_exists(path) and root.get_texture().get_image().save_png(path) == OK
			pictures.append({"chapter": definition.id, "draw": draw, "path": path, "saved": saved,
				"sha256": FileAccess.get_sha256(path) if saved else "", "wall_usec": Time.get_ticks_usec() - overall_begin,
				"chapter_wall_usec": Time.get_ticks_usec() - begin, "player_position": game.player.global_position,
				"camera_transform": root.get_camera_3d().global_transform, "selected_tree": SELECTED_TREE, "canopy_distance_m": distance,
				"selected_lod": lod, "returning": returning, "orchard": group.diagnostics(), "physics": metrics.duplicate(true),
				"clock_seconds": game.clock_seconds, "climate": game.climate.conditions.duplicate(true),
				"leaf_wind_strength": game.rural_world._leaf.get_shader_parameter("wind_strength")})
			chapter_frames += 1
			if not saved: break
			if not returning and distance <= float(definition.threshold) - 2:
				returning = true
				key(KEY_W, false)
				key(KEY_S, true)
			if returning and distance >= start_distance - .15: completed = true; break
			if Time.get_ticks_usec() - begin > 120000000: break
		release_keys()
		observing = false
		check(str(definition.id) + " actual W/S walk crosses both production LOD directions", completed and saw_inside and saw_outside_return and metrics.travelled_m > 8, {"completed": completed, "inside": saw_inside, "outside_return": saw_outside_return, "metrics": metrics})
		check(str(definition.id) + " actual feet retain native support within original20cm", metrics.missing_support == 0 and metrics.off_floor_ticks == 0 and metrics.water_ticks == 0 and metrics.maximum_feet_to_native_support_m < .20, metrics)
		check(str(definition.id) + " has no movement reset or jump", metrics.maximum_physics_step_m < .25, metrics.maximum_physics_step_m)
		check(str(definition.id) + " all stable trees and selected native buffers remain exact", stable_transforms and exact_buffers)
		check(str(definition.id) + " retains actual visible frames", chapter_frames > 12 and pictures.all(func(row): return row.saved), chapter_frames)
		chapters.append({"id": definition.id, "threshold_m": definition.threshold, "disclosed_setup_cut": at,
			"selected_tree": SELECTED_TREE, "initial_actual_canopy_distance_m": start_distance, "start_yaw": PI, "start_pitch": game.player.pitch,
			"only_post_start_motion": "ordinary W then S key events, unchanged production Player and physics",
			"metrics": metrics.duplicate(true), "frames": chapter_frames,
			"elapsed_wall_seconds": (Time.get_ticks_usec() - begin) / 1000000.0})
		if not checks.all(func(row): return row.passed): break
	release_keys()
	observing = false
	physics_frame.disconnect(physics_observation)
	check("all three original canopy-distance boundaries observed", chapters.size() == 3)
	check("source unchanged during real walking", before == hashes())
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "chapters": chapters, "frames": pictures,
		"source_hashes": before, "engine": Engine.get_version_info(), "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "resolution": [1280, 720], "scale": root.scaling_3d_scale,
		"fps_cap": Engine.max_fps, "physical_A35": false,
		"scope": "Actual full-main candidate walking and first-person render. Three disclosed initial placement/camera cuts; every chapter then uses ordinary W/S, live physics, weather and wind with no later body/velocity edits. Unchanged25/75/190m bounds and production LOD/hysteresis. Actual native support rays and selected instance transforms are recorded. All PNGs retain wall timestamps/readback overhead. Structural checks do not establish absence of visible popping or final art; direct footage review and source-bound frame/RAM profiling remain separate. No audio or device-FPS claim."}
	var file := FileAccess.open(directory.path_join(prefix + ".json"), FileAccess.WRITE)
	if file == null: push_error("Cannot write vegetation motion report"); quit(2); return
	file.store_string(JSON.stringify(report, "\t"))
	file.flush()
	file.close()
	game.queue_free()
	for frame in 14: await physics_frame
	print("OROM_TERRAIN_VEGETATION_MOTION_OK" if passed else "OROM_TERRAIN_VEGETATION_MOTION_FAILED")
	quit(0 if passed else 1)
