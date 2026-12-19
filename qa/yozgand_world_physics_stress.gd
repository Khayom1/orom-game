extends SceneTree
## Stock Solo session; no synthetic scenery and no weapon/tool actions.
## Setup jumps the actor to authored places between samples; the walk uses
## ordinary input. Never run this against a player's saved game.
const IDLE_TICKS := 180
const WALK_TICKS := 54
const LAPS := 3
var failures := 0
var checks := 0
var game: Node
var world: Node3D
var actor: CharacterBody3D
var stems: Node3D
var signs: Node3D
var idle_watch := false
var idle_created := 0
var idle_removed := 0
var high_stems := 0
var high_signs := 0
var contact_checks := 0
var native_contacts := 0
var sample_us: Array[int] = []
var solver_counts: Array[int] = []
var high_active := 0
var high_pairs := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
	return ok

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func observe_frames(n: int) -> void:
	var previous := Time.get_ticks_usec()
	for i in n:
		await physics_frame
		var now := Time.get_ticks_usec()
		sample_us.append(now - previous)
		previous = now
		high_active = maxi(high_active, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS))
		high_pairs = maxi(high_pairs, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS))
		solver_counts.append(roundi(1e6 * Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)))

func monitored(n: Node) -> bool:
	if not idle_watch or not n is StaticBody3D: return false
	return n.get_parent() == stems or (is_instance_valid(signs) and signs.is_ancestor_of(n))

func on_add(n: Node) -> void:
	if monitored(n): idle_created += 1

func on_remove(n: Node) -> void:
	if monitored(n): idle_removed += 1

func place(p: Vector3) -> void:
	actor.reset_motion()
	actor.global_position = p
	actor.last_safe_position = p
	world.set_visit_focus(p)

func snapshot() -> Array[int]:
	# Identity, NOT just counts: replacing a body or a cached collision
	# primitive by an equivalent new instance must fail the stationary gate.
	var ids: Array[int] = []
	for dict in [stems.active, stems.sizes, signs._contact_bodies, signs._contact_shapes]:
		for obj in dict.values():
			ids.append(obj.get_instance_id())
	ids.sort()
	return ids

func sample_bounds() -> bool:
	high_stems = maxi(high_stems, stems.active.size())
	high_signs = maxi(high_signs, signs._contact_bodies.size())
	var good: bool = stems.active.size() <= 9 and stems.get_child_count() == stems.active.size() and signs._contact_bodies.size() <= 2
	for tile: Vector2i in stems.active:
		var dist: Vector2i = (tile - stems.last_cell).abs()
		good = good and maxi(dist.x, dist.y) <= 1
	return good

func mounted() -> bool:
	return is_instance_valid(game.session) and game.mount_stage == "ready" and not game._loading and game.session.fleet.parking_ready

func mount_solo() -> bool:
	root.size = Vector2i(1280, 720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK: return false
	await ticks(6)
	game = current_scene
	if not is_instance_valid(game): return false
	var button := game.find_child("SoloButton", true, false) as Button
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled: return false
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 2
		e.pressed = down
		e.position = root.get_final_transform() * button.get_global_rect().get_center()
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(2)
	for i in 2200:
		if mounted(): break
		await physics_frame
	if not mounted() or not game.session.lan_role.is_empty(): return false
	world = game.session.world
	actor = game.session.visitor
	stems = world.get_node_or_null("NearbyWoodyStems")
	signs = world.get("solo_route_signs") as Node3D
	return is_instance_valid(stems) and is_instance_valid(signs)

func key(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_S
	e.keycode = KEY_S
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func check_sign(row: Dictionary) -> bool:
	var sign_mesh: MeshInstance3D = row.node
	var panel_y := 2.18 if row.spec.style == "blue" else 1.97
	var a := sign_mesh.to_global(Vector3(0, panel_y, 0.7))
	var b := sign_mesh.to_global(Vector3(0, panel_y, -0.7))
	var query := PhysicsRayQueryParameters3D.create(a, b, 1, [actor.get_rid()])
	var hit: Dictionary = actor.get_world_3d().direct_space_state.intersect_ray(query)
	var body := hit.get("collider") as StaticBody3D
	return is_instance_valid(body) and body.get_parent() == sign_mesh

func inspect_idle() -> void:
	await ticks(100)
	# A dense authored tile is required: identity across empty sets is not proof.
	var largest := -1
	var best := Vector2i.ZERO
	for tile: Vector2i in stems.cells:
		if stems.cells[tile].size() > largest:
			best = tile
			largest = stems.cells[tile].size()
	var mid := (Vector2(best) + Vector2(0.5, 0.5)) * float(stems.TILE)
	place(Vector3(mid.x, world.visit_floor_at(mid.x, mid.y) + 0.12, mid.y))
	await ticks(60)
	check(not stems.active.is_empty(), "stationary fixture contains real streamed timber")
	var start := snapshot()
	var generation: int = stems.transitions
	idle_watch = true
	await observe_frames(IDLE_TICKS)
	idle_watch = false
	check(snapshot() == start and stems.transitions == generation and idle_created == 0 and idle_removed == 0,
		"stationary: same streamed bodies and cached shape instances; zero materializations/frees in %d ticks" % IDLE_TICKS)

func walk_street() -> void:
	var at := Vector2(-203.295, 389.95)
	place(Vector3(at.x, world.visit_floor_at(at.x, at.y) + 0.3, at.y))
	await ticks(40)
	actor.yaw = 0.0
	var start := actor.global_position
	key(true)
	await observe_frames(WALK_TICKS)
	key(false)
	await ticks(36)
	var displacement := Vector2(actor.global_position.x - start.x, actor.global_position.z - start.z).length()
	check(displacement > 1.0 and displacement < 10.0 and actor.is_on_floor() and actor.get_floor_normal().y > 0.55,
		"normal movement moves the grounded visitor along authored paving (%.2f m)" % displacement)

func traverse() -> void:
	var all_bounded := true
	var total_signs: int = signs.placements.size()
	if not check(total_signs == 9, "nine real route sign locations across the district"): return
	var first_cache := Vector2i.ZERO
	var revisits_stable := true
	var origin := world.call("arrival_marker") as Vector3
	var unload_count := 0
	var last_weak: WeakRef
	for lap in LAPS:
		for i in total_signs:
			var idx := i if lap % 2 == 0 else total_signs - 1 - i
			var row: Dictionary = signs.placements[idx]
			var sign_mesh: Node3D = row.node
			var p := sign_mesh.to_global(Vector3(0.0, 0.12, 2.0))
			place(p)
			await observe_frames(5)
			contact_checks += 1
			if check_sign(row): native_contacts += 1
			all_bounded = sample_bounds() and all_bounded
			var current := signs._contact_bodies.get(sign_mesh) as StaticBody3D
			if is_instance_valid(current): last_weak = weakref(current)
		# Use a real district street instead of sending focus outside the map.
		place(origin)
		await observe_frames(8)
		all_bounded = sample_bounds() and all_bounded
		if last_weak and last_weak.get_ref() == null: unload_count += 1
		var cache := Vector2i(stems.sizes.size(), signs._contact_shapes.size())
		if lap == 0: first_cache = cache
		elif cache != first_cache: revisits_stable = false
	check(native_contacts == LAPS * total_signs, "native steel panel collision after streaming on each pass")
	check(all_bounded and high_stems > 0 and high_signs > 0, "live collider counts bounded over outward/return trips")
	check(unload_count == LAPS, "leaving the far sign actually frees its native node on every pass")
	check(revisits_stable, "repeated trips do not grow the primitive cache")

func percentile(values: Array[int], p: float) -> int:
	if values.is_empty(): return -1
	var ordered := values.duplicate()
	ordered.sort()
	return ordered[ceili(p * ordered.size()) - 1]

func run() -> void:
	if FileAccess.file_exists("user://district-start.cfg"):
		printerr("Use a fresh isolated user profile.")
		quit(2)
		return
	if not check(await mount_solo(), "stock title touch opens playable Solo world with scenery contacts"):
		quit(1)
		return
	node_added.connect(on_add)
	node_removed.connect(on_remove)
	await inspect_idle()
	await walk_street()
	await traverse()
	var old_index: WeakRef = weakref(stems)
	var old_signs: WeakRef = weakref(signs)
	game.return_to_menu()
	await ticks(12)
	check(old_index.get_ref() == null and old_signs.get_ref() == null, "menu teardown releases both streamed systems")
	print("WORLD_STRESS_METRICS ", JSON.stringify({
		"platform": OS.get_name(), "display": DisplayServer.get_name(), "physics_hz": Engine.physics_ticks_per_second,
		"timing_scope": "headless/fixed-step values are diagnostic only, not device FPS or a Galaxy A35 result",
		"streamed_nodes_added_while_idle": idle_created, "streamed_nodes_removed_while_idle": idle_removed,
		"native_sign_contacts": native_contacts, "native_sign_queries": contact_checks,
		"peak_timber_compounds": high_stems, "peak_sign_compounds": high_signs,
		"peak_physics_active_objects": high_active, "peak_physics_collision_pairs": high_pairs,
		"observed_ticks": sample_us.size(), "wall_tick_delta_p95_us": percentile(sample_us, 0.95),
		"engine_physics_monitor_p95_us": percentile(solver_counts, 0.95)
	}))
	print("WORLD_STRESS ", checks - failures, "/", checks)
	if is_instance_valid(game): game.queue_free()
	await ticks(3)
	quit(0 if failures == 0 else 1)
