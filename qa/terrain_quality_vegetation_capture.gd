extends "res://qa/terrain_quality_material_base.gd"
## Actual full-main before/after rural prototypes. The original Nature source,
## separate original grass/leaf materials and original OrchardLOD selector are used.
## Both prototype sets reside here for ABBA; these samples do not prove process RAM.
const PreviousVegetation = preload("res://game/nature.gd")
const OriginalOrchardLOD = preload("res://game/orchard_lod.gd")
const PREVIOUS_NATURE_SHA = "88f45ca7402181f6a7d3f253bc257e73e32915edb7ed9a5f2f695038d5ea457c"
const VEGETATION_SOURCES = ["game/terrain_quality_vegetation_meshes.gd", "shaders/terrain_quality_vegetation_leaves.gdshader", "game/nature.gd", "game/orchard_lod.gd", "shaders/foliage.gdshader", "qa/terrain_quality_vegetation_capture.gd", "qa/terrain_quality_material_base.gd"]
var original_lods: Array = []
var current_lods: Array = []
var original_clump: ArrayMesh
var current_clump: ArrayMesh
var original_leaf: ShaderMaterial
var original_grass: ShaderMaterial
var current_leaf: ShaderMaterial
var current_grass: ShaderMaterial
var switches: Array[Dictionary] = []
var current_variant := true

func _initialize() -> void:
	prefix = "terrain-quality-vegetation"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--views="): filter = argument.trim_prefix("--views=")
		if argument.begins_with("--prefix="): prefix = argument.trim_prefix("--prefix=").get_file()
		if argument.begins_with("--output-dir="): evidence_directory = argument.trim_prefix("--output-dir=")
		if argument == "--profile": profiling = true
	run.call_deferred()

func configure_reference() -> void:
	var generator := PreviousVegetation.new()
	generator._create_materials()
	generator.tree_leaf_width = 2.3
	generator.tree_leaf_length = 1.55
	for detail in [2, 1, 0]:
		generator.tree_detail = detail
		original_lods.append(generator._tree_mesh(41508))
	original_clump = generator._grass_mesh()
	# Exact2653 rural setup uses separate materials: only leaf root/tip colours
	# are overridden; grass keeps Nature colours and grass-mode contact.
	original_leaf = generator._leaf_material
	original_grass = generator._grass_material
	original_leaf.set_shader_parameter("root_color", Color(.12, .24, .09))
	original_leaf.set_shader_parameter("tip_color", Color(.32, .43, .17))
	generator.free()
	current_lods = game.rural_world._tree_lods
	current_clump = game.rural_world._grass_mesh
	current_leaf = game.rural_world._leaf
	current_grass = game.rural_world._grass

func digest(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

func placement_fingerprint() -> String:
	var rows: Array = []
	var world: Node3D = game.rural_world
	var keys: Array = world._decor.keys()
	keys.sort()
	for key: Vector2i in keys:
		var node: Node3D = world._decor[key]
		rows.append([key, node.global_transform])
		for child: Node in node.get_children():
			if child is MultiMeshInstance3D:
				var mm: MultiMesh = child.multimesh
				rows.append([str(child.name), mm.instance_count, mm.visible_instance_count,
					mm.buffer, child.visibility_range_begin, child.visibility_range_end,
					child.visibility_range_end_margin, child.cast_shadow])
			elif child is StaticBody3D:
				for shape: CollisionShape3D in child.get_children():
					rows.append([shape.global_transform, shape.shape.size, child.collision_layer])
	if world._landmark_nodes.has("orchard"):
		var orchard: Node3D = world._landmark_nodes.orchard
		var group: Node3D = orchard.get_node("OrchardLOD")
		rows.append([orchard.global_transform, group.transforms])
		for child: Node in orchard.get_children():
			if child is StaticBody3D:
				for shape: CollisionShape3D in child.get_children():
					rows.append([shape.global_transform, shape.shape.size, child.collision_layer])
	return digest(rows)

func scene_counts(node: Node) -> Dictionary:
	var result := {"nodes": 1, "multimeshes": 1 if node is MultiMeshInstance3D else 0,
		"collision_shapes": 1 if node is CollisionShape3D else 0}
	for child: Node in node.get_children():
		var nested := scene_counts(child)
		for key: String in result: result[key] += nested[key]
	return result

func replace_batches(node: Node3D, lods: Array, leaves: ShaderMaterial, grass: ShaderMaterial, clump: ArrayMesh) -> void:
	for child: Node in node.get_children():
		if not child is MultiMeshInstance3D: continue
		var title := str(child.name)
		if title == "Groundcover":
			child.multimesh.mesh = clump
			child.material_override = grass
		elif title.begins_with("TreeLOD"):
			var pieces := title.trim_prefix("TreeLOD").split("_")
			var lod := int(pieces[0])
			var layer := int(pieces[1])
			child.multimesh.mesh = lods[lod][layer]
			child.material_override = game.rural_world._bark if layer == 0 else leaves
		elif title.begins_with("TreeShadow"):
			var layer := int(title.trim_prefix("TreeShadow"))
			child.multimesh.mesh = lods[2][layer]
			child.material_override = game.rural_world._bark if layer == 0 else leaves

func material(candidate: bool) -> void:
	var world: Node3D = game.rural_world
	var before := placement_fingerprint()
	var counts_before := scene_counts(world)
	var lods: Array = current_lods if candidate else original_lods
	var leaves: ShaderMaterial = current_leaf if candidate else original_leaf
	var grass: ShaderMaterial = current_grass if candidate else original_grass
	var clump: ArrayMesh = current_clump if candidate else original_clump
	world._tree_lods = lods
	world._tree_meshes = lods[0]
	world._leaf = leaves
	world._grass = grass
	world._grass_mesh = clump
	for node: Node3D in world._decor.values():
		replace_batches(node, lods, leaves, grass, clump)
	if world._landmark_nodes.has("orchard"):
		var orchard: Node3D = world._landmark_nodes.orchard
		var previous: Node3D = orchard.get_node("OrchardLOD")
		var transforms: Array[Transform3D] = []
		transforms.assign(previous.transforms)
		var pose: Transform3D = previous.transform
		# Run the unchanged production configure path for each real prototype.
		# Keeping candidate bounds for control would silently alter original LOD.
		orchard.remove_child(previous)
		previous.free()
		var group := OriginalOrchardLOD.new()
		group.name = "OrchardLOD"
		group.transform = pose
		orchard.add_child(group)
		group.configure(lods, world._bark, leaves, transforms, world._render_cameras)
		replace_batches(orchard, lods, leaves, grass, clump)
	var after := placement_fingerprint()
	var counts_after := scene_counts(world)
	check("prototype switch retains actual placements, collider shapes and batch capacities", before == after, {"before": before, "after": after})
	check("prototype switch retains original scene node, multimesh and collider counts", counts_before == counts_after, {"before": counts_before, "after": counts_after})
	current_variant = candidate
	switches.append({"candidate": candidate, "placement_sha256": after, "counts": counts_after, "orchard": orchard_state()})

func orchard_state() -> Dictionary:
	if not game.rural_world._landmark_nodes.has("orchard"): return {}
	var group: Node3D = game.rural_world._landmark_nodes.orchard.get_node("OrchardLOD")
	return group.diagnostics()

func update_material_weather(conditions: Dictionary) -> void:
	for surface_material: ShaderMaterial in [original_leaf, original_grass, current_leaf, current_grass]:
		surface_material.set_shader_parameter("wind_strength", float(conditions.get("wind", .2)) * 1.7)
	for surface_material: ShaderMaterial in [original_grass, current_grass]:
		surface_material.set_shader_parameter("player_position", game.player.global_position)

func run() -> void:
	started = Time.get_ticks_msec()
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(evidence_directory)
	check("actual Mobile renderer", DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "mobile", RenderingServer.get_video_adapter_name())
	check("byte-locked original rural Nature reference", FileAccess.get_sha256("res://game/nature.gd") == PREVIOUS_NATURE_SHA)
	if not checks.all(func(row): return row.passed): quit(1); return
	sources = hashes(SOURCE_FILES + VEGETATION_SOURCES)
	assets = hashes(ASSET_FILES)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.frame_sampling_active = false
	game.controls.hud_visible = false
	game.settings.quality = 1
	game.settings.adaptive = false
	game.settings.fps = 0
	game._apply_settings()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.player.visible = false
	game.player.enabled = false
	game.player.set_physics_process(false)
	game.rural_life.delivery.enabled = false
	lens = Camera3D.new()
	lens.fov = 61
	lens.near = .075
	lens.far = 850
	game.add_child(lens)
	lens.make_current()
	configure_reference()
	var definitions: Array[Dictionary] = [
		{"id": "orchard-close", "at": eye(-392.1, 707.2, 1.7), "target": eye(-394, 705, 2.05), "observer": eye(-392.1, 707.2, .05), "hour": 8.5},
		{"id": "orchard-root", "at": eye(-392.2, 706.6, .65), "target": eye(-394, 705, .45), "observer": eye(-392.1, 707.2, .05), "hour": 8.5},
		{"id": "orchard-near", "at": eye(-390, 680), "target": eye(-390, 705, 2.1), "observer": eye(-390, 680, .05), "hour": 8.5},
		{"id": "orchard-mid", "at": eye(-390, 625), "target": eye(-390, 705, 2.1), "observer": eye(-390, 625, .05), "hour": 8.5},
		{"id": "orchard-far", "at": eye(-390, 550), "target": eye(-390, 705, 2.1), "observer": eye(-390, 550, .05), "hour": 8.5},
		{"id": "orchard-rain", "at": eye(-390, 680), "target": eye(-390, 705, 2.1), "observer": eye(-390, 680, .05), "hour": 12.5},
		{"id": "orchard-dusk", "at": eye(-390, 680), "target": eye(-390, 705, 2.1), "observer": eye(-390, 680, .05), "hour": 15.8},
		{"id": "orchard-night", "at": eye(-390, 680), "target": eye(-390, 705, 2.1), "observer": eye(-390, 680, .05), "hour": 23.0}]
	var selected: Array[Dictionary] = []
	for definition in definitions:
		if filter.is_empty() or str(definition.id) in filter.split(","): selected.append(definition)
	check("requested view IDs exist", not selected.is_empty() and (filter.is_empty() or selected.size() == filter.split(",").size()))
	var last_observer := Vector3.INF
	for view in selected:
		lens.global_position = view.at
		lens.look_at(view.target)
		if not last_observer.is_equal_approx(view.observer):
			if not await settle(view.observer, str(view.id)): break
			last_observer = view.observer
		check(str(view.id) + " contains the actual named30-tree orchard", game.rural_world._landmark_nodes.has("orchard") and int(orchard_state().get("trees", 0)) == 30)
		if not checks[-1].passed: break
		game.climate.elapsed_seconds = (float(view.hour) - Climate.START_HOUR) * 60
		game.clock_seconds = float(view.hour) * 60
		game._update_climate(0)
		var conditions: Dictionary = Climate.sample(float(view.hour))
		game.atmosphere.apply(conditions, lens.global_position, 0, false)
		update_material_weather(conditions)
		view.climate = conditions
		view.rotation = lens.global_rotation
		view.fov = lens.fov
		view.observer_setup_cut = true
		view.native_placement_sha256 = placement_fingerprint()
		if profiling:
			await profile(str(view.id))
		else:
			material(false)
			view.before_orchard = orchard_state()
			view.before = await photo(str(view.id) + "-before")
			if not view.before.ready: views.append(view); break
			material(true)
			view.after_orchard = orchard_state()
			view.after = await photo(str(view.id) + "-after")
			check(str(view.id) + " unchanged texture allocation", view.before.texture_bytes == view.after.texture_bytes)
			# Geometry and canopy bounds intentionally differ. Actual resulting
			# memberships/draws/primitives are recorded, not forced equal.
		check(str(view.id) + " retains all authored placement and contact inputs", view.native_placement_sha256 == placement_fingerprint())
		views.append(view)
		if not checks.all(func(row): return row.passed): break
	check("all requested views actually executed", views.size() == selected.size() and not selected.is_empty())
	check("source and raw assets unchanged", sources == hashes(SOURCE_FILES + VEGETATION_SOURCES) and assets == hashes(ASSET_FILES))
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "views": views, "measurements": samples,
		"prototype_switches": switches, "source_hashes": sources, "asset_hashes": assets,
		"baseline_commit": "2653af23ab81d90a36624dc390f40d8f81cebccc", "engine": Engine.get_version_info(),
		"adapter": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"resolution": [1280, 720], "scale": root.scaling_3d_scale, "fps_cap": Engine.max_fps,
		"vsync": DisplayServer.window_get_vsync_mode(), "elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"both_prototype_sets_resident": true, "whole_process_ram_comparison": false, "physical_A35": false,
		"scope": "Frozen actual full main scene. Original/current rural tree+grass prototypes, original separate leaf/grass control materials, actual unchanged OrchardLOD configure path and original placements/colliders. Same original24/12/60 pixel convergence,90s readiness/readback and24/60 ABBA intervals. All images and raw intervals retained. Both reference sets stay resident; this is not standalone process RAM, moving wind/LOD/contact acceptance, sound or phone FPS. New source remains unaccepted until native execution and direct original-image review."}
	var path := evidence_directory.path_join(prefix + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: push_error("Cannot write vegetation evidence: " + path); quit(2); return
	file.store_string(JSON.stringify(report, "\t"))
	file.flush()
	file.close()
	Engine.time_scale = 1
	game.queue_free()
	for frame in 14: await process_frame
	print("OROM_TERRAIN_VEGETATION_CAPTURE_OK" if passed else "OROM_TERRAIN_VEGETATION_CAPTURE_FAILED")
	quit(0 if passed else 1)
