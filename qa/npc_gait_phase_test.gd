extends SceneTree
## Reproducible native comparison: same script, same world, fresh user storage.
## Reported contact is an evaluated toe-joint marker, not a rendered shoe mesh.
const Actor = preload("res://game/npc.gd")
const DT := 1.0 / 60
const STEADY_TICKS := 500
const SIDE := 2
const CASES := [
	["shore", "stroll", 0.76, 1.0, 0.0],
	["walk", "walk", 1.17, 1.0, 0.0],
	["shelter", "walk", 1.63, 1.0, 0.0],
	["flee", "run", 3.45, 1.0, 0.0],
	["walk", "walk", 1.17, 0.74, 0.0],
	["walk", "walk", 1.17, 1.0, 30.0],
]

class Lane extends Node3D:
	var player: Node3D
	var lodges: Node3D
	var humans: Array[CharacterBody3D] = []
	var rain := 0.0
	var wind := 0.0

	func ground(_x: float, _z: float) -> float:
		return 15.0

	func _final_step_clear(_start: Vector3, _goal: Vector3) -> bool:
		return true

var world: Node3D
var lane: Lane
var results: Dictionary = {}
var failures := 0
var parity: HashingContext
var is_baseline := false


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func floor_at() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = Vector3(0, 14.5, 0)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	collider.shape = box
	body.add_child(collider)
	world.add_child(body)


func record(arr: Array) -> void:
	parity.update(JSON.stringify(arr).to_utf8_buffer())


func crop(value: float) -> int:
	return roundi(value * 100000.0)


func signature(actor: CharacterBody3D, interval: int) -> void:
	record([interval, crop(actor.position.x), crop(actor.position.y), crop(actor.position.z),
		crop(actor.velocity.x), crop(actor.velocity.y), crop(actor.velocity.z), crop(actor.facing),
		crop(actor.collision_shape.transform.origin.y), actor.collision_layer, actor.collision_mask,
		actor.route.size(), actor.is_on_floor(), actor.seated, crop(actor.swim_motion.weight)])


func new_actor(model: int, index: int, state: String) -> CharacterBody3D:
	var actor := Actor.new()
	actor.ecosystem = lane
	actor.model_index = model
	actor.actor_id = "gait-fixture-%d-%d" % [model, index]
	actor.position = Vector3(float(index) * 1.6 - 4.0, 15.02, 16)
	actor.water_height = func(_x: float, _z: float) -> float: return -INF
	actor.water_bed_height = lane.ground
	lane.add_child(actor)
	lane.humans.append(actor)
	actor._decision_timer = 1000.0
	actor.state = state
	actor.state_duration = 1000.0
	var goal := Vector3(actor.position.x, 15.0, -38)
	actor.destination = goal
	actor.route.assign([goal])
	return actor


func marker(rig: Skeleton3D, bone: int) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(bone).origin


func mid_contact(clip: String, alternate: bool, side: int, phase: float) -> bool:
	# Normalized mid-support intervals independently identified from source
	# toe heights and backward trajectories, omitting heel strike/roll-off.
	if clip == "walk":
		return (phase > .40 and phase < .65 if side == 0 else phase > .08 and phase < .24) if alternate else (phase > .07 and phase < .23 if side == 0 else phase > .43 and phase < .66)
	if clip == "stroll":
		return (phase > .45 and phase < .73 if side == 0 else phase > .08 and phase < .32) if alternate else (phase > .08 and phase < .27 if side == 0 else phase > .48 and phase < .72)
	return phase > .44 and phase < .51 if side == 0 else phase > .91 and phase < .96


func clear_actors() -> void:
	for actor in lane.humans:
		actor.queue_free()
	lane.humans.clear()
	await process_frame


func steady(case: Array) -> void:
	var state: String = case[0]
	var clip: String = case[1]
	var speed: float = case[2]
	var scale: float = case[3]
	var far: float = case[4]
	var rows: Array[Dictionary] = []
	var vectors: Array[Array] = []
	var toe_ids: Array[Vector2i] = []
	for i in range(6):
		var actor := new_actor(i + 1, i, state)
		actor.avatar.body.scale = Vector3.ONE * scale
		var rig: Skeleton3D = actor.avatar.skeleton
		toe_ids.append(Vector2i(rig.find_bone("Bip01 L Toe0"), rig.find_bone("Bip01 R Toe0")))
		vectors.append([Vector3.ZERO, Vector3.ZERO, -1.0, 0])
		rows.append({"model": i + 1, "samples": 0, "forward": 0.0, "signed_z": 0.0, "horizontal": 0.0, "contacts": 0, "valid": true, "rate": 0.0, "observed_hz": 0.0})
	for tick in STEADY_TICKS:
		await physics_frame
		lane.player.position = Vector3(0, 16, lane.humans[2].position.z + far)
		for i in range(6):
			var actor := lane.humans[i]
			if tick % 6 == 0:
				signature(actor, tick)
			if tick < 100:
				continue
			var av: Node3D = actor.avatar
			var anim: AnimationPlayer = av.animator
			var row: Dictionary = rows[i]
			var rig: Skeleton3D = av.skeleton
			var z: float = actor.velocity.z
			row.contacts += 1
			row.valid = row.valid and actor.is_on_floor() and av.active_clip == clip and absf(z + speed) < 0.002 and actor.route.size() == 1
			var t := anim.current_animation_position
			var previous: float = vectors[i][2]
			if is_equal_approx(t, previous):
				continue # Distance-based animation LOD did not evaluate this tick.
			var elapsed := (tick - int(vectors[i][3])) * DT
			var length := anim.current_animation_length
			var now: Array[Vector3] = [marker(rig, toe_ids[i].x), marker(rig, toe_ids[i].y)]
			if previous >= 0.0 and length > .2:
				row.observed_hz += 1.0
				row.rate += anim.speed_scale
				for s in SIDE:
					var mid := fposmod((t - fposmod(t - previous, length) * 0.5) / length, 1.0)
					if not mid_contact(clip, i % 2 == 0, s, mid):
						continue
					var last: Vector3 = vectors[i][s]
					if maxf(now[s].y, last.y) > actor.position.y + 0.12:
						continue
					var drift := (now[s] - last) / elapsed
					row.samples += 1
					row.forward += absf(drift.z)
					row.signed_z += drift.z
					row.horizontal += Vector2(drift.x, drift.z).length()
			vectors[i] = [now[0], now[1], t, tick]
	var label := "%s-%.2f-%.0f" % [state, scale, far]
	for row in rows:
		var samples := maxi(row.samples, 1)
		for key in ["forward", "signed_z", "horizontal"]:
			row[key] /= samples
		row.rate /= maxf(row.observed_hz, 1.0)
		row.observed_hz /= (STEADY_TICKS - 100) * DT
	check(label + " identical intended route speed and grounded capsule", rows.all(func(row): return row.valid and row.contacts == STEADY_TICKS - 100))
	check(label + " both rigs evaluate finite mid-support samples", rows.all(func(row): return row.samples >= (11 if far > 0 else 35) and is_finite(row.forward)), rows.map(func(row): return row.samples))
	results[label] = rows
	await clear_actors()


func seat() -> void:
	var actor := new_actor(1, 2, "rest")
	actor.has_seat = true
	actor.seat_position = Vector3(actor.position.x, 15.0, actor.position.z - .44)
	actor.destination = actor.seat_position
	actor.route.assign([actor.seat_position])
	var near_rates: Array[float] = []
	var seat_tick := -1
	var clips := {}
	for tick in 330:
		await physics_frame
		lane.player.position = Vector3(0, 16, actor.position.z + .4)
		signature(actor, tick)
		var speed: float = absf(actor.velocity.z)
		if speed > .12 and speed < .36 and actor.avatar.active_clip == "stroll" and not actor.seated:
			near_rates.append(actor.avatar.animator.speed_scale)
		if seat_tick < 0 and actor.seated:
			seat_tick = tick
		clips[actor.avatar.active_clip] = true
	var mode_expected: bool = not near_rates.is_empty() and (near_rates.min() >= .54 if is_baseline else near_rates.min() < .18)
	check("sub-36cm/s authentic final approach obtains a pace from the real NPC", near_rates.size() >= 7 and mode_expected, near_rates)
	check("same stationary seat target, actual chair transition and final idle", seat_tick in range(20, 75) and clips.has("sit_down_chair") and actor.avatar.active_clip == "sit_chair_idle" and actor.position.distance_to(actor.seat_position) < .012, seat_tick)
	results.seat = {"first_seated_tick": seat_tick, "slow_approach_rates": near_rates}
	await clear_actors()


func unaffected() -> void:
	# Use identical observed physical state through the same API calls as a
	# replica and as a normal player; they don't opt into local NPC calibration.
	var actor := new_actor(4, 2, "walk")
	actor.set_physics_process(false)
	for _tick in range(30):
		await physics_frame
		actor.avatar.update_motion(DT, Vector3(0, 0, -.3), false, false, true, 0.0, false)
	check("default/replica path preserves original 0.55x slow stroll", actor.avatar.active_clip == "stroll" and is_equal_approx(actor.avatar.animator.speed_scale, .55))
	actor.water_height = func(_x: float, _z: float) -> float: return 15.42
	actor.set_physics_process(true)
	for tick in 120:
		await physics_frame
		lane.player.position = Vector3(0, 16, actor.position.z)
		signature(actor, tick)
	check("shallow water retains its existing capped wading gait", actor.in_water and not actor.swimming and is_equal_approx(actor.avatar.animator.speed_scale, 1.1 / 1.4), actor.avatar.animator.speed_scale)
	await clear_actors()


func run() -> void:
	is_baseline = "--baseline" in OS.get_cmdline_user_args()
	parity = HashingContext.new()
	parity.start(HashingContext.HASH_SHA256)
	world = Node3D.new()
	root.add_child(world)
	floor_at()
	lane = Lane.new()
	lane.player = Node3D.new()
	lane.add_child(lane.player)
	world.add_child(lane)
	for a_case in CASES:
		await steady(a_case)
	await seat()
	await unaffected()
	results.physics_trace_sha256 = parity.finish().hex_encode()
	results.mode = "baseline" if is_baseline else "candidate"
	results.failures = failures
	print("OROM_NPC_GAIT_RESULT " + JSON.stringify(results))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
