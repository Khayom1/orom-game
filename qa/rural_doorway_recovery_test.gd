extends SceneTree
## Main scene, ordinary far schedule, streamed Settlement and physical walking.
## The observer is staged. No test assignment of the walker's pose, route,
## velocity, goal, collision masks, arrival or the sliding door state.
const Scene = preload("res://game/main.tscn")
const WALKER := "bog_said"
const SITE := "bogiston"
var results: Array[Dictionary] = []
var game: Node3D
var life: Node3D
var door: Node3D
var start: Vector3
var snapshot: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, data: Variant = "") -> bool:
	results.append({"test":label, "passed":ok, "detail":data})
	print(("PASS " if ok else "FAIL ") + label + " " + str(data))
	return ok

func frames(count: int) -> void:
	for tick in count:
		await physics_frame

func _run() -> void:
	root.size = Vector2i(1280,720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.set_process(false)
	game.frame_sampling_active = false
	game.player.enabled = false
	game.player.set_physics_process(false)
	Engine.max_fps = 0
	life = game.rural_life
	life.set_process(false)
	# Advance the real unloaded simulation in its own half-second steps.
	life.apply_conditions({"hour":7.35, "day":0, "rain":0.0, "wind":0.2, "fog":0.0})
	for tick in 60:
		life._process(life.STEP)
	var record: Dictionary = life.records[WALKER]
	if not check("unloaded gardener starts at an occupied family seat", record.seated and record.arrived and life.near_sites.is_empty() and life.humans.is_empty(), [record.activity, record.goal]):
		await finish()
		return
	# Keep his housemate resting so she cannot reopen the door from behind him.
	life.records.bog_zebo.fatigue = 0.98
	life.apply_conditions({"hour":9.2, "day":0, "rain":0.0, "wind":0.2, "fog":0.0})
	var home: Dictionary = life.anchors[SITE].homes[record.home]
	var frame: Transform3D = home.frame
	var threshold := frame * Vector3(-3.6,0,-5.36)
	var past_plane := 0.0
	for tick in 50:
		life._process(life.STEP)
		past_plane = -5.36 - (frame.affine_inverse() * record.position).z
		if record.activity == "garden" and past_plane > 0.0:
			break
	start = record.position
	snapshot = life.save_state()
	record = snapshot.records[WALKER]
	if not check("natural far step ends just past the threshold and points out", past_plane > 0.0 and past_plane < 0.33 and not record.route.is_empty() and threshold.distance_to(record.route[0]) > threshold.distance_to(start) and record.reservation == "" and life._validate_saved(snapshot), {"past_m":past_plane, "feet":str(start), "goal":record.goal, "next":str(record.route.front()) if not record.route.is_empty() else ""}):
		await finish()
		return
	game.player.position = start + Vector3(-6,0.12,7)
	game._update_rural_observers()
	var near := await stream_in()
	if not check("Main loads the district and near navigation", is_instance_valid(near)):
		await finish()
		return
	for part in game.rural_world.sites[SITE].doors:
		if threshold.distance_to(part.global_position) < 0.04:
			door = part
			break
	if not check("streamed pose matches a real rotated house entrance", is_instance_valid(door) and absf(door.global_basis.z.x) > 0.99 and life.resident_by_id(WALKER).position.distance_to(start) < 0.001):
		await finish()
		return
	life.set_process(true)
	var person: CharacterBody3D = life.resident_by_id(WALKER)
	var stayed_put := true
	for tick in 135:
		if person.is_physics_processing():
			break
		stayed_put = stayed_put and person.position.distance_to(start) < 0.001
		await physics_frame
	check("only an actual passage starts movement", stayed_put and person.is_physics_processing() and door.is_open and door.slides == 1 and not near.startup_pending.has(WALKER), {"pending":near.startup_pending.keys(), "door_slides":door.slides, "fraction":door.fraction})
	var last := start
	var peak := 0.0
	var active_ticks := 0
	var grounded_ticks := 0
	for tick in 480:
		await physics_frame
		peak = maxf(peak, person.position.distance_to(last))
		last = person.position
		if person.is_physics_processing():
			active_ticks += 1
			if person.is_on_floor():
				grounded_ticks += 1
		if person.arrived and person.daily_activity == "garden":
			break
	var distance := start.distance_to(person.position)
	var goal: Vector3 = life.anchors[SITE].goals[record.goal].at
	check("gardener walks to original plot with floor contact", person.arrived and person.goal_id == record.goal and person.daily_activity == "garden" and person.global_position.distance_to(goal) < 0.48 and distance > 3.0 and active_ticks > 60 and grounded_ticks >= active_ticks-4 and peak < 0.08, {"walk_ticks":active_ticks, "grounded_ticks":grounded_ticks, "peak_step_m":peak, "displacement_m":distance, "goal_error_m":person.position.distance_to(goal)})
	check("resident is visible and collisions retain normal layers", person.avatar != null and person.avatar.visible and person.collision_layer == 4 and person.collision_mask == (1|2|4|16))
	check("door re-closes, no forced latch", not door.is_open and door.fraction == 0.0 and door.slides == 1, door.slides)
	check("matched movement still saves", life._validate_saved(life.save_state()) and person.household_id == record.family and person.assigned_bed == record.bed)
	if person.arrived and not door.is_open:
		await verify_blocker()
	game.player.position = Vector3(0,6.5,155)
	game._update_rural_observers()
	life._update_near_sites()
	await frames(3)
	check("leaving returns to far simulation without active bodies", life.near_sites.is_empty() and life.humans.is_empty() and life.records[WALKER].mode == "logical")
	await finish()

func stream_in() -> Node3D:
	for tick in 1400:
		if tick % 12 == 0:
			game._update_rural_observers()
			life._update_near_sites()
		await physics_frame
		if life.near_sites.has(SITE) and life.near_sites[SITE].nav_ready:
			return life.near_sites[SITE]
	return null

func verify_blocker() -> void:
	life.set_process(false)
	if not check("restore the exact same threshold save", life.restore_state(snapshot)):
		return
	# Negative control: an unrelated layer-16 moving panel occupies the same
	# capsule. It must neither count as a house door nor permit relocation.
	var blocker := AnimatableBody3D.new()
	blocker.collision_layer = 16
	blocker.collision_mask = 0
	blocker.position = start + Vector3.UP * 0.85
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	blocker.add_child(shape)
	game.add_child(blocker)
	var near := await stream_in()
	if not check("restored terrain and navigation ready", is_instance_valid(near)):
		return
	var person: CharacterBody3D = life.resident_by_id(WALKER)
	await frames(48)
	var guard: Variant = near.get("_doorway")
	var before: int = guard.probes if guard != null else 0
	await frames(60)
	var retries: int = guard.probes - before if guard != null else -1
	check("second blocker stays solid; no extra opening or relocation", door.slides == 1 and not person.is_physics_processing() and near.startup_pending.has(WALKER) and person.position.distance_to(start) < 0.001 and not person.avatar.visible and not door.is_open, {"pending":near.startup_pending.keys(), "slides":door.slides})
	check("blocked retries cost at most ten probes per 60 physics frames", retries > 0 and retries <= 10, retries)
	blocker.queue_free()
	life.set_process(true)
	for tick in 80:
		await physics_frame
		if person.is_physics_processing():
			break
	check("removing obstruction resumes the same walker via a fresh opening", person.is_physics_processing() and person.goal_id == snapshot.records[WALKER].goal and door.slides == 2 and door.is_open)
	await frames(36)
	before = guard.probes if guard != null else 0
	await frames(60)
	check("no idle recovery probes or pending activation processing", guard != null and guard.probes == before and near.startup_pending.is_empty() and not near.is_physics_processing(), near.startup_pending.keys())

func finish() -> void:
	var passed := results.filter(func(row):return row.passed).size()
	var report := {"passed":passed,"total":results.size(),"checks":results}
	var output := FileAccess.open("res://build/rural-doorway.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"  ")+"\n")
	output.close()
	print("OROM_RURAL_DOORWAY ",passed,"/",results.size())
	game.queue_free()
	for tick in 14:
		OS.delay_msec(15)
		await process_frame
	quit(0 if passed == results.size() else 1)
