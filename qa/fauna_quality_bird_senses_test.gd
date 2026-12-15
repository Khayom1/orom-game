extends SceneTree
## Source-only until a fresh coordinated native slot is granted.
## Real Senses calls, registered solids and ordinary assetless Bird/Life ticks.
## Explicit helper clock inputs test its public timer boundary. Integration
## clocks advance only through ordinary production processing. No direct pose,
## flight/contact solve, audio decode or synthetic mixer evidence is used.
const Senses = preload("res://game/fauna_quality_bird_senses.gd")
const Bird = preload("res://game/bird.gd")
const Life = preload("res://game/living_world.gd")
const Sound = preload("res://game/audio_manager.gd")
const Writer = preload("res://qa/fauna_quality_json.gd")
const SOURCE_PATHS: Array[String] = ["game/fauna_quality_bird_senses.gd", "game/bird.gd",
	"game/fauna_quality_bird_contact.gd", "game/fauna_quality_bird_flight.gd",
	"game/living_world.gd", "game/audio_manager.gd", "qa/fauna_quality_json.gd",
	"qa/fauna_quality_bird_senses_test.gd", "qa/living_world_test.gd", "qa/residents_test.gd", "project.godot"]

class MovingHazard:
	extends RigidBody3D
	# A disclosed native perception-contract fixture, not a full SUV or LAN peer.
	# Its reported motion is the actual unfrozen body's velocity, never a proxy.
	var network_authority: bool = true

	func movement_speed() -> float:
		return linear_velocity.length()

var world: Node3D
var owner: Node3D
var life: Life
var sound: Sound
var calling_bird: Bird
var checks: Array[Dictionary] = []
var observations: Array[Dictionary] = []
var logical_calls: Array[Dictionary] = []
var source_before: Dictionary = {}
var output_path: String = "res://build/fauna-quality-bird-senses.json"
var call_phase: String = ""
var nature_created: bool = false
var nature_saved_mute: bool = false
var nature_saved_db: float = 0.0
var started_usec: int = 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool, detail: Variant = null) -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))


func frames(count: int) -> void:
	for _index: int in range(count):
		await physics_frame


func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCE_PATHS:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result


func fresh_senses(clock: float, bird_id: int = 0) -> Senses:
	var helper: Senses = Senses.new()
	helper.setup(owner, bird_id, clock)
	return helper


func pending(helper: Senses) -> Dictionary:
	return helper.debug_snapshot().get("pending", {})


func due(helper: Senses) -> float:
	return float(pending(helper).get("due_at", 0.0))


func calm_context() -> Dictionary:
	return {"hour": 8.2, "wind": 0.1, "rain": 0.0, "storm": false,
		"quiet": false, "fear": 0.0, "state": "rest", "contact": true, "audio_allowed": true}


func _dated_events() -> void:
	var helper: Senses = fresh_senses(10.0)
	helper.hear_event(Vector3(2.0, 0.0, 0.0), 0.4, 10.0, false, &"footstep")
	var first: Dictionary = pending(helper)
	var horn_at: Vector3 = Vector3(0.0, 0.0, 4.0)
	helper.hear_event(horn_at, 0.9, 10.01, false, &"horn")
	var strongest: Dictionary = pending(helper)
	check("stronger pending stimulus replaces the complete winning metadata", not first.is_empty()
		and strongest.get("position") == horn_at and strongest.get("kind") == &"horn"
		and strongest.get("strength") == 0.9 and strongest.get("issued_at") == 10.01
		and strongest.get("from_flock") == false, {"first": first, "strongest": strongest})
	helper.hear_event(Vector3(-0.2, 0.0, 0.0), 0.2, 10.04, true, &"flock")
	var after_weaker: Dictionary = pending(helper)
	helper.hear_event(Vector3(0.0, 0.0, -0.1), 0.9, 10.05, true, &"stone_impact")
	var after_equal: Dictionary = pending(helper)
	check("equal and weaker arrivals preserve the winner and its exact deadline", strongest == after_weaker
		and strongest == after_equal and int(helper.debug_snapshot().coalesced) == 2,
		{"before": strongest, "after_weaker": after_weaker, "after_equal": after_equal})
	var deadline: float = float(strongest.get("due_at", 0.0))
	var jitter: float = deadline - 10.01 - owner.global_position.distance_to(horn_at) * 0.025
	check("already perceived strength is unchanged and original response delay is retained",
		strongest.get("strength") == 0.9 and jitter >= 0.09 - 0.000001 and jitter <= 0.40 + 0.000001,
		{"perceived_input": 0.9, "actual_pending": strongest, "delay_without_distance_s": jitter})
	var early: Dictionary = helper.consume_due(deadline - 0.001, "rest")
	var delivered: Dictionary = helper.consume_due(deadline + 0.001, "rest")
	var repeated: Dictionary = helper.consume_due(deadline + 0.02, "rest")
	check("one winning event is delivered only after its deadline and cannot replay", early.is_empty()
		and not delivered.is_empty() and delivered.get("position") == horn_at
		and delivered.get("kind") == &"horn" and repeated.is_empty()
		and int(helper.debug_snapshot().delivered) == 1, {"early": early, "delivered": delivered, "repeat": repeated})
	helper = fresh_senses(20.0)
	helper.hear_event(Vector3.RIGHT, 0.8, 20.0, false, &"impact")
	var before_disable: Dictionary = pending(helper)
	helper.set_authority(false, 20.1)
	helper.hear_event(Vector3.LEFT, 1.0, 20.2, false, &"horn")
	check("explicit authority loss clears pending and rejects new local stimuli", not before_disable.is_empty()
		and pending(helper).is_empty() and not bool(helper.debug_snapshot().authority)
		and helper.consume_due(21.0, "rest").is_empty(), helper.debug_snapshot())
	helper.set_authority(true, 21.0)
	check("restoring authority cannot resurrect the old event or an overdue call", helper.consume_due(22.0, "rest").is_empty()
		and helper.call_variant(22.0, calm_context()) == -1 and pending(helper).is_empty(), helper.debug_snapshot())
	helper.hear_event(Vector3.FORWARD, 0.7, 22.0, false, &"player")
	var new_event: Dictionary = helper.consume_due(due(helper) + 0.001, "rest")
	check("a fresh authoritative stimulus is accepted after the boundary", new_event.get("kind") == &"player"
		and new_event.get("issued_at") == 22.0 and new_event.get("position") == Vector3.FORWARD, new_event)
	helper = fresh_senses(30.0)
	helper.hear_event(Vector3.RIGHT, 0.8, 30.0, false, &"horn")
	var before_rebase: Dictionary = pending(helper)
	var rewind: Dictionary = helper.consume_due(5.0, "rest")
	var rebased: Dictionary = helper.debug_snapshot()
	check("a backward authoritative clock discards private pending state", not before_rebase.is_empty()
		and rewind.is_empty() and int(rebased.pending_count) == 0 and float(rebased.clock) == 5.0
		and helper.consume_due(31.0, "rest").is_empty(), {"before": before_rebase, "rebased": rebased})
	helper = fresh_senses(40.0)
	helper.hear_event(Vector3.RIGHT, 0.8, 40.0, false, &"horn")
	var expired_event: Dictionary = helper.consume_due(43.01, "rest")
	helper.hear_event(Vector3.LEFT, 0.9, 39.0, false, &"impact")
	check("expired and already stale disturbances never replay", expired_event.is_empty() and pending(helper).is_empty()
		and int(helper.debug_snapshot().expired) == 1 and int(helper.debug_snapshot().rejected) > 0, helper.debug_snapshot())


func _flight_advisories() -> void:
	var helper: Senses = fresh_senses(50.0)
	helper.hear_event(Vector3(3.0, 0.0, 0.0), 0.9, 50.0, false, &"impact")
	var first_due: float = due(helper) + 0.001
	var near: Dictionary = helper.consume_due(first_due, "fly")
	check("a meaningful nearby direct hazard is delivered during flight", not near.is_empty()
		and bool(near.get("in_flight", false)) and bool(near.get("near_hazard", false))
		and bool(near.get("redirect_recommended", false)), near)
	helper.hear_event(Vector3(3.0, 0.0, 0.0), 0.9, first_due + 0.001, false, &"impact")
	var second_due: float = due(helper) + 0.001
	var cooldown: Dictionary = helper.consume_due(second_due, "fly")
	check("ordinary in-flight cooldown suppresses only redirection, not delivery", second_due < first_due + 0.75
		and not cooldown.is_empty() and bool(cooldown.get("near_hazard", false))
		and not bool(cooldown.get("redirect_recommended", true)), cooldown)
	helper = fresh_senses(60.0)
	helper.hear_event(Vector3.RIGHT * 3.0, 0.9, 60.0, false, &"impact")
	var initial: Dictionary = helper.consume_due(due(helper) + 0.001, "fly")
	var next_clock: float = float(helper.debug_snapshot().clock) + 0.001
	helper.hear_event(Vector3.RIGHT * 0.5, 0.9, next_clock, false, &"impact")
	var urgent_due: float = due(helper) + 0.001
	var urgent: Dictionary = helper.consume_due(urgent_due, "fly")
	check("a very close direct hazard can redirect within the ordinary cooldown", not initial.is_empty()
		and urgent_due < float(initial.get("redirect_after", 0.0))
		and bool(urgent.get("redirect_recommended", false)), urgent)
	helper = fresh_senses(70.0)
	helper.hear_event(Vector3.RIGHT * 0.2, 1.0, 70.0, true)
	var flock: Dictionary = helper.consume_due(due(helper) + 0.001, "fly")
	check("the legacy flock boolean survives and cannot become a direct in-flight hazard", not flock.is_empty()
		and flock.get("kind") == &"flock" and bool(flock.get("from_flock", false))
		and not bool(flock.get("near_hazard", true)) and not bool(flock.get("redirect_recommended", true)), flock)


func _call_gates() -> void:
	var cases: Array[Dictionary] = [
		{"name": "no settled contact", "change": {"contact": false}},
		{"name": "quiet", "change": {"quiet": true}},
		{"name": "approaching storm", "change": {"storm": true}},
		{"name": "night", "change": {"hour": 22.0}},
		{"name": "strong wind", "change": {"wind": 0.74}},
		{"name": "rain", "change": {"rain": 0.019}},
		{"name": "fear", "change": {"fear": 0.25}},
		{"name": "flight", "change": {"state": "fly"}},
		{"name": "perch", "change": {"state": "perch"}},
		{"name": "inactive caller permission", "change": {"audio_allowed": false}}]
	for index: int in range(cases.size()):
		var helper: Senses = fresh_senses(100.0, index)
		var context: Dictionary = calm_context()
		context.merge(cases[index].change, true)
		var attempt: float = float(helper.debug_snapshot().next_call_at)
		var blocked: int = helper.call_variant(attempt, context)
		var blocked_state: Dictionary = helper.debug_snapshot()
		var recovery: float = float(blocked_state.next_call_at)
		var allowed: int = helper.call_variant(recovery, calm_context())
		check("ordinary call is gated by " + str(cases[index].name), blocked == -1
			and int(blocked_state.selected_calls) == 0 and recovery > attempt and allowed >= 0 and allowed <= 2,
			{"blocked_context": context, "attempt_clock": attempt, "blocked": blocked_state,
			"recovery_clock": recovery, "recovered_variant": allowed})
	var helper: Senses = fresh_senses(200.0)
	var call_due: float = float(helper.debug_snapshot().next_call_at)
	paused = true
	var paused_variant: int = helper.call_variant(call_due, calm_context())
	var paused_state: Dictionary = helper.debug_snapshot()
	paused = false
	var resumed_variant: int = helper.call_variant(call_due, calm_context())
	check("actual tree pause blocks the logical call and resume preserves its eligibility", paused_variant == -1
		and int(paused_state.selected_calls) == 0 and resumed_variant >= 0 and resumed_variant <= 2,
		{"paused": paused_state, "resumed_variant": resumed_variant})
	helper = fresh_senses(220.0)
	helper.set_authority(false, 220.0)
	var disabled_due: float = float(helper.debug_snapshot().next_call_at)
	check("non-authority cannot select ordinary calls", helper.call_variant(disabled_due, calm_context()) == -1
		and int(helper.debug_snapshot().selected_calls) == 0, helper.debug_snapshot())
	helper = fresh_senses(240.0)
	var inactive_due: float = float(helper.debug_snapshot().next_call_at)
	owner.set_process(false)
	var inactive_variant: int = helper.call_variant(inactive_due, calm_context())
	owner.set_process(true)
	var active_variant: int = helper.call_variant(inactive_due, calm_context())
	check("a process-disabled replica cannot select a local call", inactive_variant == -1
		and active_variant >= 0 and active_variant <= 2, {"disabled_variant": inactive_variant, "active_variant": active_variant})
	helper = fresh_senses(260.0)
	var variants: Array[int] = []
	var no_burst: bool = true
	for _index: int in range(4):
		var ready: float = float(helper.debug_snapshot().next_call_at)
		variants.append(helper.call_variant(ready, calm_context()))
		no_burst = no_burst and helper.call_variant(ready, calm_context()) == -1
	var variation: bool = true
	for index: int in range(variants.size()):
		variation = variation and variants[index] >= 0 and variants[index] <= 2
		if index > 0:
			variation = variation and variants[index] != variants[index - 1]
	check("ordinary clip selection varies within the three recordings without an immediate call burst", variation
		and no_burst and int(helper.debug_snapshot().selected_calls) == 4, variants)


func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body


func _visibility() -> void:
	var player: CharacterBody3D = CharacterBody3D.new()
	player.position = Vector3(0.0, 0.0, -2.0)
	player.velocity = Vector3(0.2, 0.0, 0.0)
	player.collision_layer = 4
	player.collision_mask = 0
	var collider: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.2
	capsule.height = 1.4
	collider.shape = capsule
	collider.position.y = 0.7
	player.add_child(collider)
	world.add_child(player)
	var wall: StaticBody3D = box(Vector3(0.0, 0.7, -1.0), Vector3(3.0, 2.0, 0.2))
	await frames(2)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.5, -2.0), 1)
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	check("the visibility fixture contains a registered physical wall", not hit.is_empty()
		and int(hit.get("collider_id", 0)) == wall.get_instance_id(), {"wall_id": wall.get_instance_id(), "actual_hit_id": hit.get("collider_id", 0)})
	var helper: Senses = fresh_senses(300.0)
	var blocked: Dictionary = helper.perceive(300.0, 0.35, player)
	var held: Dictionary = helper.perceive(300.1, 0.35, player)
	check("a wall blocks the actual helper ray and the cadence prevents a second query", not blocked.is_empty()
		and not bool(blocked.get("visible", true)) and not bool(blocked.get("queued", true))
		and held.is_empty() and int(helper.debug_snapshot().los_queries) == 1 and pending(helper).is_empty(), blocked)
	wall.queue_free()
	await frames(2)
	var clear: Dictionary = helper.perceive(300.31, 0.35, player)
	var event: Dictionary = helper.consume_due(due(helper) + 0.001, "rest")
	check("removing the real wall lets perception queue exactly one current player event", bool(clear.get("visible", false))
		and bool(clear.get("queued", false)) and int(helper.debug_snapshot().accepted) == 1
		and event.get("kind") == &"player" and event.get("position") == player.global_position
		and clear.get("observed_velocity") == player.velocity and pending(helper).is_empty(), {"perception": clear, "event": event})
	player.global_position = Vector3(8.0, 0.0, 0.0)
	var moved: Dictionary = helper.perceive(301.0, 0.35, player)
	check("fresh local movement out of range does not reuse a cached target", not moved.is_empty()
		and int(moved.get("los_queries", -1)) == 0 and not bool(moved.get("queued", true))
		and pending(helper).is_empty() and int(helper.debug_snapshot().accepted) == 1, moved)
	player.queue_free()
	await frames(2)


func _moving_hazard(at: Vector3, motion: Vector3) -> MovingHazard:
	var body: MovingHazard = MovingHazard.new()
	body.position = at
	body.gravity_scale = 0.0
	body.can_sleep = false
	body.linear_damp = 0.0
	body.collision_layer = 16
	body.collision_mask = 1 | 16
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.20, 0.20, 0.20)
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	body.add_to_group("orom_vehicle")
	body.linear_velocity = motion
	return body


func _fair_visibility() -> void:
	# Helper clocks are explicit test inputs, as in _visibility(). All visibility
	# results are actual native rays against this registered/moved/removed solid.
	# Accepted observer rows are disclosed inputs, not an implemented LAN adapter.
	var strong: Node3D = Node3D.new()
	strong.position = Vector3(0.0, 0.0, -1.15)
	world.add_child(strong)
	var weak: Node3D = Node3D.new()
	weak.position = Vector3(1.8, 0.0, 0.15)
	world.add_child(weak)
	var local_peer: int = owner.get_multiplayer().get_unique_id()
	var remote_peer: int = local_peer + 1000
	var strong_id: String = "player:%d" % local_peer
	var weak_id: String = "player:%d" % remote_peer
	var wall: StaticBody3D = box(Vector3(0.0, 0.7, -0.55), Vector3(0.75, 1.6, 0.12))
	await frames(2)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var strong_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(owner.global_position + Vector3.UP * 0.14, strong.global_position + Vector3.UP * 0.65, 1 | 16))
	var weak_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(owner.global_position + Vector3.UP * 0.14, weak.global_position + Vector3.UP * 0.65, 1 | 16))
	check("fair perception fixture has a closer physically occluded threat and a weaker clear line",
		int(strong_hit.get("collider_id", 0)) == wall.get_instance_id() and weak_hit.is_empty()
		and strong.global_position.length() < weak.global_position.length(),
		{"strong_hit": strong_hit.get("collider_id", 0), "wall_id": wall.get_instance_id(), "weak_hit_empty": weak_hit.is_empty()})
	var helper: Senses = fresh_senses(360.0)
	var trace: Array[Dictionary] = []
	for index: int in range(2):
		trace.append(helper.perceive(360.0 + float(index) * 0.31, 0.35, strong, [],
			[{"peer_id": remote_peer, "position": weak.global_position, "velocity": Vector3.ZERO}]))
	var visible_event: Dictionary = helper.consume_due(due(helper) + 0.001, "rest")
	check("an occluded strongest candidate cannot starve the weaker visible candidate on its next eligible turn",
		trace[0].get("selected_identity") == strong_id and not bool(trace[0].get("visible", true))
		and not bool(trace[0].get("queued", true)) and trace[1].get("selected_identity") == weak_id
		and bool(trace[1].get("visible", false)) and bool(trace[1].get("queued", false))
		and float(trace[0].get("selected_strength", 0.0)) > float(trace[1].get("selected_strength", 1.0))
		and visible_event.get("position") == weak.global_position and visible_event.get("kind") == &"player"
		and int(helper.debug_snapshot().los_queries) == 2, {"samples": trace, "delivered": visible_event})
	# Three real occluder changes must each produce their claimed selected result;
	# an absent selection cannot make a negative visibility assertion pass.
	var changes: Array[Dictionary] = []
	for phase_index: int in range(3):
		if phase_index == 0:
			wall.global_position.x = 5.0
		elif phase_index == 1:
			wall.global_position.x = 0.0
		else:
			wall.queue_free()
			weak.global_position = Vector3(1.65, 0.0, 0.35)
		await frames(2)
		var samples: Array[Dictionary] = []
		var selected: Dictionary = {}
		var fresh_weak: bool = false
		var one_query: bool = true
		for index: int in range(2):
			var before: int = int(helper.debug_snapshot().los_queries)
			var sample: Dictionary = helper.perceive(362.0 + float(phase_index) * 2.0 + float(index) * 0.31, 0.35, strong, [],
				[{"peer_id": remote_peer, "position": weak.global_position, "velocity": Vector3.ZERO}])
			samples.append(sample)
			one_query = one_query and int(sample.get("los_queries", 0)) == 1 and int(helper.debug_snapshot().los_queries) - before == 1
			if sample.get("selected_identity") == strong_id:
				selected = sample
			if sample.get("selected_identity") == weak_id:
				fresh_weak = sample.get("selected_position") == weak.global_position
		var expected_visible: bool = phase_index != 1
		check("moving, replacing or removing the real occluder is re-evaluated within two eligible samples phase " + str(phase_index),
			not selected.is_empty() and bool(selected.get("visible", not expected_visible)) == expected_visible
			and fresh_weak and one_query, samples)
		changes.append({"phase": phase_index, "samples": samples})
	observations.append({"phase": "occluded_strongest_and_fresh_visible_observer", "initial": trace,
		"occluder_changes": changes, "delivered": visible_event,
		"bound": "Two currently eligible candidates, two eligible opportunities; helper clocks are disclosed test inputs, not elapsed native simulation."})
	await _fair_visibility_capacity(strong, weak)
	strong.queue_free()
	weak.queue_free()
	await frames(2)


func _fair_visibility_capacity(strong: Node3D, weak: Node3D) -> void:
	var hazards: Array[MovingHazard] = []
	for index: int in range(4):
		var side: float = -1.0 if index % 2 == 0 else 1.0
		hazards.append(_moving_hazard(Vector3(side * 2.5, 0.4, -1.1 if index < 2 else 1.1), Vector3(side * 0.30, 0.0, 0.0)))
	var wall: StaticBody3D = box(Vector3(0.0, 0.7, -0.55), Vector3(0.75, 1.6, 0.12))
	await frames(2)
	var first_peer: int = owner.get_multiplayer().get_unique_id() + 2000
	var stable_ids: Array[String] = ["player:%d" % first_peer, "player:%d" % (first_peer + 1), "player:%d" % (first_peer + 2)]
	for hazard: MovingHazard in hazards:
		stable_ids.append("vehicle:%d" % hazard.get_instance_id())
	var helper: Senses = fresh_senses(400.0)
	var first_turn: Dictionary = {}
	var trace: Array[Dictionary] = []
	var current_only: bool = true
	var bounded: bool = true
	var strong_blocked: bool = false
	var weak_visible: bool = false
	var observers_now: Array = []
	for index: int in range(8):
		# The fourth observer identity changes every sample; other identities stay
		# eligible while input ordering changes and actual rigid bodies move.
		observers_now = [{"peer_id": first_peer, "position": strong.global_position, "velocity": Vector3.ZERO},
			{"peer_id": first_peer + 1, "position": weak.global_position, "velocity": Vector3.ZERO},
			{"peer_id": first_peer + 2, "position": Vector3(-2.0, 0.0, 0.5), "velocity": Vector3.ZERO},
			{"peer_id": first_peer + 10 + index, "position": Vector3(2.0, 0.0, -0.8), "velocity": Vector3.ZERO}]
		var vehicles_now: Array = hazards.duplicate()
		if index % 2 == 1:
			observers_now.reverse()
			vehicles_now.reverse()
		var fresh: Dictionary = {}
		for row: Dictionary in observers_now:
			fresh["player:%d" % int(row.peer_id)] = {"position": row.position, "velocity": row.velocity}
		for hazard: MovingHazard in hazards:
			fresh["vehicle:%d" % hazard.get_instance_id()] = {"position": hazard.global_position, "velocity": Vector3(hazard.linear_velocity.x, 0.0, hazard.linear_velocity.z)}
		var before: int = int(helper.debug_snapshot().los_queries)
		var sample: Dictionary = helper.perceive(400.0 + float(index) * 0.31, 0.35, null, vehicles_now, observers_now)
		var selected: String = str(sample.get("selected_identity", ""))
		var queue: Array = helper.debug_snapshot().get("perception_order", [])
		var unique: Dictionary = {}
		for identity: String in queue:
			unique[identity] = true
			current_only = current_only and fresh.has(identity)
		if not first_turn.has(selected):
			first_turn[selected] = index + 1
		current_only = current_only and fresh.has(selected)
		if fresh.has(selected):
			current_only = current_only and sample.get("selected_position") == fresh[selected].position and sample.get("observed_velocity") == fresh[selected].velocity
		bounded = bounded and int(sample.get("candidate_count", 0)) == 8 and queue.size() == 8 and unique.size() == 8
		bounded = bounded and int(sample.get("los_queries", 0)) == 1 and int(helper.debug_snapshot().los_queries) - before == 1
		strong_blocked = strong_blocked or (selected == stable_ids[0] and not bool(sample.get("visible", true)))
		weak_visible = weak_visible or (selected == stable_ids[1] and bool(sample.get("visible", false)) and bool(sample.get("queued", false)))
		trace.append({"opportunity": index + 1, "physics_frame": Engine.get_physics_frames(), "fresh": fresh, "sample": sample, "identity_queue": queue})
		await frames(2)
	var all_served: bool = true
	for identity: String in stable_ids:
		all_served = all_served and first_turn.has(identity) and int(first_turn.get(identity, 99)) <= 8
	check("all continuously eligible threats receive an actual ray within eight opportunities despite ordering and identity churn",
		all_served and strong_blocked and weak_visible and current_only and bounded,
		{"first_turn": first_turn, "stable_ids": stable_ids, "current_only": current_only, "bounded": bounded, "strong_blocked": strong_blocked, "weak_visible": weak_visible})
	var duplicate: Dictionary = helper.perceive(403.0, 0.35, null, [hazards[0], hazards[0], hazards[1], hazards[1]], observers_now)
	var duplicate_queue: Array = helper.debug_snapshot().get("perception_order", [])
	check("duplicate native vehicle references consume one identity each and retired candidates leave the queue",
		int(duplicate.get("vehicle_count", 0)) == 2 and int(duplicate.get("candidate_count", 0)) == 6 and duplicate_queue.size() == 6
		and not duplicate_queue.has(stable_ids[5]) and not duplicate_queue.has(stable_ids[6]) and int(duplicate.get("los_queries", 0)) == 1, duplicate)
	hazards[0].freeze = true
	hazards[1].network_authority = false
	var excluded: Dictionary = helper.perceive(403.31, 0.35, null, hazards, observers_now)
	var excluded_queue: Array = helper.debug_snapshot().get("perception_order", [])
	check("a frozen or non-authoritative native vehicle cannot retain a queued perception identity",
		int(excluded.get("candidate_count", 0)) == 6 and excluded_queue.size() == 6
		and not excluded_queue.has(stable_ids[3]) and not excluded_queue.has(stable_ids[4]), excluded)
	helper.set_authority(false, 404.0)
	var after_loss: Dictionary = helper.debug_snapshot()
	var disabled: Dictionary = helper.perceive(404.1, 0.35, null, hazards, observers_now)
	check("authority loss clears the fair queue without issuing another ray",
		(after_loss.get("perception_order", []) as Array).is_empty() and disabled.is_empty()
		and int(helper.debug_snapshot().los_queries) == int(after_loss.los_queries), after_loss)
	helper.set_authority(true, 404.2)
	var regained: Dictionary = helper.perceive(404.2, 0.35, null, hazards, observers_now)
	var rewound: Dictionary = helper.perceive(1.0, 0.35, null, hazards, observers_now)
	check("authority regain and backward clock start a fresh strongest-first cycle",
		regained.get("selected_identity") == stable_ids[0] and rewound.get("selected_identity") == stable_ids[0]
		and int(regained.get("los_queries", 0)) == 1 and int(rewound.get("los_queries", 0)) == 1,
		{"regained": regained, "rewound": rewound})
	var empty: Dictionary = helper.perceive(1.31, 0.35, null, [], [])
	check("an empty fresh input removes every private identity and spends no ray",
		(helper.debug_snapshot().get("perception_order", []) as Array).is_empty()
		and int(empty.get("candidate_count", -1)) == 0 and int(empty.get("los_queries", -1)) == 0, empty)
	observations.append({"phase": "eight_candidate_fair_visibility", "trace": trace,
		"duplicate": duplicate, "excluded": excluded, "regained": regained, "rewound": rewound,
		"bound": "At most eight eligible perception opportunities for each continuously eligible identity within the capped fresh inputs. Explicit helper times do not establish owning-Bird elapsed response. Native hazard boxes use measured rigid-body velocity; they do not prove full SUV or LAN integration."})
	for hazard: MovingHazard in hazards:
		hazard.queue_free()
	wall.queue_free()
	await frames(2)


func _flat_height(_x: float, _z: float) -> float:
	return 0.0


func add_bird(id: int, at: Vector3, initial_state: String) -> Bird:
	var bird: Bird = Bird.new()
	bird.bird_id = id
	bird.visuals_enabled = false
	bird.ecosystem = life
	bird.position = at
	life.add_child(bird)
	life.birds.append(bird)
	# Disclosed starting condition, then only ordinary production ticks.
	bird.state = initial_state
	bird.state_duration = 600.0
	bird.goal = at
	bird.fear = 0.0
	return bird


func _ordinary_courage() -> void:
	life = Life.new()
	life.save_enabled = false
	life.automatic_weather = false
	life.time_scale = 0.0
	life.hour = 8.2
	life.wind = 0.1
	life.terrain_height = _flat_height
	world.add_child(life)
	life.player = Node3D.new()
	life.player.position = Vector3(18.0, 0.0, 8.0)
	world.add_child(life.player)
	var shy: Bird = add_bird(0, Vector3(10.0, 0.02, 8.0), "forage")
	var brave: Bird = add_bird(3, Vector3(14.0, 0.02, 8.0), "forage")
	await frames(3)
	var issued: float = life.clock_seconds
	var source: Vector3 = Vector3(12.0, 0.0, 8.0)
	shy.hear_event(source, 0.53, issued, true)
	brave.hear_event(source, 0.53, issued, true)
	var shy_pending: Dictionary = pending(shy.get("_senses") as Senses)
	var brave_pending: Dictionary = pending(brave.get("_senses") as Senses)
	var trace: Array[Dictionary] = []
	var perception_clocks: Array[float] = []
	var perception_intervals: Array[float] = []
	var early_response: bool = false
	for index: int in range(42):
		await physics_frame
		early_response = early_response or (shy.state != "forage" and life.clock_seconds < float(shy_pending.get("due_at", 0.0)))
		early_response = early_response or (brave.state != "forage" and life.clock_seconds < float(brave_pending.get("due_at", 0.0)))
		var actual_perception: Dictionary = (shy.get("_senses") as Senses).debug_snapshot().get("perception", {})
		if not actual_perception.is_empty():
			var sampled_at: float = float(actual_perception.clock)
			if perception_clocks.is_empty() or sampled_at != perception_clocks[-1]:
				if not perception_clocks.is_empty():
					perception_intervals.append(sampled_at - perception_clocks[-1])
				perception_clocks.append(sampled_at)
		trace.append({"tick": index + 1, "clock": life.clock_seconds, "physics_frame": Engine.get_physics_frames(),
			"shy_state": shy.state, "brave_state": brave.state, "shy_position": shy.global_position, "brave_position": brave.global_position})
	check("ordinary Bird processing retains the original 0.53 courage distinction at 42 physics frames",
		shy.courage == 0.16 and is_equal_approx(brave.courage, 0.73) and shy.state == "fly" and brave.state == "alert",
		{"shy_courage": shy.courage, "brave_courage": brave.courage, "shy_state": shy.state, "brave_state": brave.state})
	check("ordinary response waits for the dated event and the startled bird physically lifts", not early_response
		and not shy_pending.is_empty() and not brave_pending.is_empty() and shy.global_position.y > 0.2,
		{"issued_at": issued, "shy_pending": shy_pending, "brave_pending": brave_pending, "shy_height_m": shy.global_position.y})
	observations.append({"phase": "ordinary_assetless_courage", "trace": trace,
		"owning_bird_perception_clocks": perception_clocks, "owning_bird_perception_intervals_s": perception_intervals,
		"perception_bound_scope": "Fair selection is bounded in eligible opportunities. These actual ordinary Bird sample intervals describe this run; the 0.30-second helper minimum does not promise an unconditional wall-time deadline.",
		"shy_senses": (shy.get("_senses") as Senses).debug_snapshot(), "brave_senses": (brave.get("_senses") as Senses).debug_snapshot()})
	await _ordinary_authority_transition(shy)
	life.birds.clear()
	shy.queue_free()
	brave.queue_free()
	await frames(3)


func _ordinary_authority_transition(bird: Bird) -> void:
	# A disclosed real solid, introduced around the already flying bird, makes
	# ordinary sweep/replan processing produce a private waypoint. No private
	# landing/waypoint flag or contact/pose is manufactured by the fixture.
	var blocker: StaticBody3D = box(bird.global_position + Vector3.UP * 0.08, Vector3.ONE)
	var blocker_id: int = blocker.get_instance_id()
	var old: Dictionary = bird.quality_snapshot()
	var blocked_by_fixture: bool = false
	var observed_frames: int = 0
	for index: int in range(90):
		await physics_frame
		observed_frames = index + 1
		old = bird.quality_snapshot()
		var sweep: Dictionary = old.get("sweep", {})
		var hit: Dictionary = sweep.get("blocker", {})
		blocked_by_fixture = int(hit.get("collider_id", 0)) == blocker_id
		if bool(old.get("waypoint", false)) and blocked_by_fixture:
			break
	check("ordinary blocked flight produces the stale private waypoint used by the handoff fixture",
		bird.state == "fly" and bool(old.get("waypoint", false)) and blocked_by_fixture
		and int(old.get("metrics", {}).get("replans", 0)) > 0,
		{"blocker_id": blocker_id, "observed_physics_frames": observed_frames, "before_handoff": old})
	var old_target: Vector3 = old.get("requested_target", Vector3.ZERO)
	bird.set_simulation_authority(false)
	bird.set_process(false)
	var disabled: Dictionary = bird.quality_snapshot()
	blocker.queue_free()
	await frames(2)
	# These are the existing shared_objects bird fields. `landing` is already
	# serialized and restored into _landing_state; no new packet is invented.
	# Keep the actual root transform. Only the disclosed legacy sample changes.
	var received_pose: Transform3D = bird.global_transform
	var received_target: Vector3 = Vector3(received_pose.origin.x + 1.25, 0.02, received_pose.origin.z - 0.75)
	var received: Dictionary = {"state": "fly", "age": 0.6,
		"flight_start": received_pose.origin + Vector3(0.0, 0.0, 0.5),
		"flight_end": received_target, "flight_elapsed": 0.6,
		"flight_duration": 2.0, "flight_height": 0.35, "landing": "forage"}
	bird.state = str(received.state)
	bird.state_age = float(received.age)
	bird.flight_start = received.flight_start
	bird.flight_end = received.flight_end
	bird.flight_elapsed = float(received.flight_elapsed)
	bird.flight_duration = float(received.flight_duration)
	bird.flight_height = float(received.flight_height)
	bird.set("_landing_state", received.landing)
	bird.set_simulation_authority(true)
	bird.set_process(true)
	var rebased: Dictionary = bird.quality_snapshot()
	check("authority re-entry clears the old private waypoint and adopts the valid received landing intent",
		old_target.distance_to(received_target) > 1.0 and not bool(disabled.get("authority", true))
		and bool(rebased.get("authority", false)) and not bool(rebased.get("waypoint", true))
		and not bool(rebased.get("landing_pending", true)) and not bool(rebased.get("takeoff_settling", true))
		and not bool(rebased.get("flight_blocked", true)) and rebased.get("requested_target") == received_target
		and bird.get("_landing_state") == "forage", {"disabled": disabled, "received": received, "rebased": rebased})
	check("legacy flight re-entry rebases at the current pose without an immediate transform jump",
		bird.global_transform.is_equal_approx(received_pose) and bird.flight_start.is_equal_approx(received_pose.origin)
		and bird.flight_elapsed == 0.0 and is_finite(bird.flight_duration) and bird.flight_duration > 0.0
		and rebased.get("flight_velocity") == Vector3.ZERO,
		{"received_position": received_pose.origin, "rebased_position": bird.global_position,
		"curve_start": bird.flight_start, "curve_elapsed": bird.flight_elapsed, "curve_duration": bird.flight_duration})
	var intent_preserved: bool = true
	var finite_positions: bool = true
	var trace: Array[Dictionary] = []
	for index: int in range(18):
		await physics_frame
		var current: Dictionary = bird.quality_snapshot()
		intent_preserved = (intent_preserved and current.get("requested_target") == received_target
			and bird.get("_landing_state") == "forage" and not bool(current.get("waypoint", true)))
		finite_positions = finite_positions and bird.global_position.is_finite()
		trace.append({"tick": index + 1, "clock": life.clock_seconds, "physics_frame": Engine.get_physics_frames(),
			"position": bird.global_position, "state": bird.state, "flight_elapsed": bird.flight_elapsed,
			"requested_target": current.get("requested_target"), "waypoint": current.get("waypoint")})
	var original_distance: float = Vector2(received_pose.origin.x - received_target.x, received_pose.origin.z - received_target.z).length()
	var current_distance: float = Vector2(bird.global_position.x - received_target.x, bird.global_position.z - received_target.z).length()
	check("subsequent ordinary ticks advance the new flight without restoring the old waypoint target",
		intent_preserved and finite_positions and bird.flight_elapsed > 0.0 and current_distance < original_distance
		and not is_instance_valid(blocker), {"initial_horizontal_distance_m": original_distance,
		"current_horizontal_distance_m": current_distance, "final": bird.quality_snapshot()})
	observations.append({"phase": "single_process_authority_handoff", "old_private_intent": old,
		"disabled": disabled, "legacy_received_fields": received, "rebased": rebased, "ordinary_ticks": trace,
		"limit": "Single-process role boundary with the existing legacy bird fields; this does not exercise or accept LAN transport, packet validation or the shared role adapter."})


func _on_bird_called(at: Vector3, variant: int) -> void:
	var bus: int = AudioServer.get_bus_index("Nature")
	var quality: Dictionary = calling_bird.quality_snapshot()
	logical_calls.append({"phase": call_phase, "clock": life.clock_seconds, "position": at,
		"variant": variant, "state": calling_bird.state,
		"quality": quality,
		"soundscape_enabled": sound.enabled, "nature_muted": AudioServer.is_bus_mute(bus),
		"nature_volume_db": AudioServer.get_bus_volume_db(bus), "physics_frame": Engine.get_physics_frames()})
	# The production main connection, with inspection-style playback disabled.
	# setup() is deliberately not invoked: no streams, players or PCM claim.
	sound.event(&"bird", at, 0.48, variant)


func observe_next_call(maximum_seconds: float) -> Dictionary:
	var before: int = logical_calls.size()
	var beginning: float = life.clock_seconds
	var initial_frame: int = Engine.get_physics_frames()
	var limit: int = ceili(maximum_seconds * float(Engine.physics_ticks_per_second))
	for _index: int in range(limit):
		await physics_frame
		if logical_calls.size() > before:
			break
	return {"received": logical_calls.size() > before, "before": before, "after": logical_calls.size(),
		"initial_clock": beginning, "final_clock": life.clock_seconds, "maximum_simulation_seconds": maximum_seconds,
		"physics_frames": Engine.get_physics_frames() - initial_frame,
		"bird_state": calling_bird.state, "quality": calling_bird.quality_snapshot(),
		"last_call": logical_calls.back().duplicate(true) if logical_calls.size() > before else {},
		"senses": (calling_bird.get("_senses") as Senses).debug_snapshot()}


func disclosed_logical_support(row: Dictionary) -> bool:
	var quality: Dictionary = row.get("quality", {})
	var contact: Dictionary = quality.get("contact", {})
	return (contact.get("mode", "") == "logical" and bool(contact.get("supported", false))
		and bool(contact.get("footprint_ready", false)) and not bool(contact.get("calibrated", true))
		and not bool(contact.get("contact_valid", true)) and not bool(quality.get("food_contact", true))
		and not bool(quality.get("water_contact", true)))


func _logical_call_integration() -> void:
	var bus: int = AudioServer.get_bus_index("Nature")
	nature_created = bus < 0
	if nature_created:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Nature")
	else:
		nature_saved_mute = AudioServer.is_bus_mute(bus)
		nature_saved_db = AudioServer.get_bus_volume_db(bus)
	sound = Sound.new()
	sound.enabled = false
	world.add_child(sound)
	sound.set_process(false)
	sound.set_level("Nature", 1.0)
	calling_bird = add_bird(1, Vector3(0.0, 0.02, 4.0), "rest")
	life.bird_called.connect(_on_bird_called)
	call_phase = "inspection_style_soundscape_disabled"
	var inspection: Dictionary = await observe_next_call(20.0)
	check("ordinary settled Bird emits a logical call with inspection-style Soundscape disabled",
		bool(inspection.received) and not sound.enabled and sound.players.is_empty()
		and disclosed_logical_support(inspection.last_call) and not AudioServer.is_bus_mute(bus), inspection)
	sound.set_level("Nature", 0.0)
	call_phase = "actual_nature_bus_muted"
	var muted: Dictionary = await observe_next_call(20.0)
	check("actual Nature mute preserves ordinary logical calls and remains muted", bool(muted.received)
		and AudioServer.is_bus_mute(bus) and AudioServer.get_bus_volume_db(bus) < -79.0
		and disclosed_logical_support(muted.last_call), muted)
	var variants_valid: bool = not logical_calls.is_empty()
	var support_honest: bool = not logical_calls.is_empty()
	for row: Dictionary in logical_calls:
		variants_valid = variants_valid and int(row.variant) >= 0 and int(row.variant) <= 2
		support_honest = support_honest and disclosed_logical_support(row)
	check("assetless logical calls retain real support without claiming skin contact or consumption", support_honest, logical_calls)
	check("integrated calls use only the three ordinary recording indexes without allocating playback",
		variants_valid and sound.players.is_empty() and sound.streams.is_empty() and sound.played_effects == 0, logical_calls)


func _run() -> void:
	started_usec = Time.get_ticks_usec()
	Engine.max_fps = 60
	var run_tag: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):
			run_tag = argument.trim_prefix("--fauna-quality-run=")
	for index: int in range(run_tag.length()):
		var code: int = run_tag.unicode_at(index)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 95]):
			push_error("Bird senses QA run tag requires letters, digits, hyphen or underscore")
			quit(2)
			return
	output_path = "res://build/fauna-quality-bird-senses" + ("-" + run_tag if not run_tag.is_empty() else "") + ".json"
	if FileAccess.file_exists(output_path) or FileAccess.file_exists(output_path + ".part"):
		push_error("Bird senses QA requires a fresh report path: " + output_path)
		quit(2)
		return
	source_before = hashes()
	world = Node3D.new()
	root.add_child(world)
	owner = Node3D.new()
	world.add_child(owner)
	owner.set_process(true)
	box(Vector3(0.0, -0.5, 0.0), Vector3(70.0, 1.0, 70.0))
	_dated_events()
	_flight_advisories()
	_call_gates()
	await _visibility()
	await _fair_visibility()
	await _ordinary_courage()
	await _logical_call_integration()
	await _finish()


func _finish() -> void:
	paused = false
	# End the observed producers before restoring/removing the fixture bus.
	# A last idle tick must not send a callback to a removed Nature bus.
	life.bird_called.disconnect(_on_bird_called)
	calling_bird.set_process(false)
	life.set_process(false)
	var bus: int = AudioServer.get_bus_index("Nature")
	if bus >= 0:
		if nature_created:
			AudioServer.remove_bus(bus)
		else:
			AudioServer.set_bus_mute(bus, nature_saved_mute)
			AudioServer.set_bus_volume_db(bus, nature_saved_db)
	var world_ref: WeakRef = weakref(world)
	world.queue_free()
	await frames(6)
	check("the actual fixture world retires after queued teardown", world_ref.get_ref() == null)
	var source_after: Dictionary = hashes()
	check("all recorded production and original QA sources remain unchanged", source_before == source_after,
		{"before": source_before, "after": source_after})
	var failed: int = checks.filter(func(row: Dictionary) -> bool: return not bool(row.passed)).size()
	var passed: bool = not checks.is_empty() and failed == 0
	DirAccess.make_dir_recursive_absolute("res://build")
	var receipt: Dictionary = Writer.write_atomic(output_path, {"passed": passed, "complete": true,
		"checks": checks, "failed": failed, "observations": observations, "logical_calls": logical_calls,
		"engine": Engine.get_version_info(), "physics_ticks_per_second": Engine.physics_ticks_per_second,
		"argv": OS.get_cmdline_args(), "user_args": OS.get_cmdline_user_args(),
		"wall_seconds": float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		"source_before": source_before, "source_after": source_after, "source_unchanged": source_before == source_after,
		"scope": "Actual bounded Senses behavior, real wall visibility including occluded-strongest fairness and moved/removed occluders, capped fresh-identity progression with reordered/churning observer inputs and measured-velocity native hazard boxes, ordinary assetless Bird/LivingWorld courage response with observed perception sample clocks, a single-process legacy-field authority handoff after an actual blocked-flight waypoint, and logical bird_called events while inspection-style Soundscape is disabled and the actual Nature bus is muted. Explicit helper clocks, accepted observer rows and disclosed legacy flight fields are test inputs; integrated clocks and movement use ordinary production processing. Hazard boxes are perception-contract fixtures, not full SUV or LAN simulations. Logical support requires actual support/footprint probes but calibrated/contact_valid remain false and no consumption is accepted. No audio streams are loaded or played, no PCM/listening or imported-skin proof follows, and no shared LAN/horn/focus adapter is claimed. Original QA remains unchanged."})
	if not bool(receipt.get("ok", false)):
		push_error("Bird senses QA report write failed: " + str(receipt))
		quit(2)
		return
	print(("OROM_FAUNA_QUALITY_BIRD_SENSES_OK" if passed else "OROM_FAUNA_QUALITY_BIRD_SENSES_FAILED")
		+ " checks=" + str(checks.size()) + " failures=" + str(failed))
	quit(0 if passed else 1)
