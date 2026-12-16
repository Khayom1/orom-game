extends RefCounted
## Private, bounded decisions only. The owning bird applies movement/state and
## routes a selected ordinary recording through the existing bird_call signal.
const MAX_OBSERVERS: int = 4
const MAX_VEHICLES: int = 4
const PERCEPTION_INTERVAL: float = 0.30
const STIMULUS_MAX_AGE: float = 3.0
const VEHICLE_LOOKAHEAD: float = 0.55
const MAX_VEHICLE_RANGE: float = 14.0
const REDIRECT_INTERVAL: float = 0.75

var _owner: WeakRef
var _authority: bool = true
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _clock: float = 0.0
var _pending: Dictionary = {}
var _last_delivery: Dictionary = {}
var _last_perception: Dictionary = {}
var _perception_order: Array[String] = []
var _next_perception_at: float = 0.0
var _next_call_at: float = 0.0
var _redirect_after: float = 0.0
var _last_variant: int = -1
var _accepted: int = 0
var _coalesced: int = 0
var _rejected: int = 0
var _expired: int = 0
var _delivered: int = 0
var _perception_samples: int = 0
var _los_queries: int = 0
var _selected_calls: int = 0
var _blocked_calls: int = 0


func setup(owner: Node3D, bird_id: int, clock: float) -> void:
	_owner = weakref(owner) if is_instance_valid(owner) else null
	_rng.seed = 197331 + bird_id * 733
	_authority = true
	_reset_private(maxf(clock, 0.0) if is_finite(clock) else 0.0)


func set_authority(enabled: bool, clock: float) -> void:
	# Clear even on a repeated explicit boundary: reconnecting must not replay
	# a previous session's private event or an overdue call.
	_authority = enabled
	_reset_private(maxf(clock, 0.0) if is_finite(clock) else 0.0)


func _reset_private(clock: float) -> void:
	_clock = clock
	_pending.clear()
	_last_delivery.clear()
	_last_perception.clear()
	_perception_order.clear()
	_next_perception_at = clock
	_next_call_at = clock + _rng.randf_range(3.0, 12.0)
	_redirect_after = clock
	_last_variant = -1


func _active_owner() -> Node3D:
	if not _authority or _owner == null:
		return null
	var bird: Node3D = _owner.get_ref() as Node3D
	if not is_instance_valid(bird) or not bird.is_inside_tree() or bird.is_queued_for_deletion():
		return null
	if not bird.is_processing() or bird.get_tree().paused:
		return null
	return bird


func _expire_pending() -> void:
	if not _pending.is_empty() and _clock > float(_pending.expires_at):
		_expired += 1
		_pending.clear()


func _advance_clock(clock: float) -> bool:
	if not is_finite(clock) or clock < 0.0:
		return false
	if clock < _clock - 0.0001:
		_reset_private(clock)
	else:
		_clock = maxf(_clock, clock)
	_expire_pending()
	return true


func hear_event(at: Vector3, strength: float, clock: float,
		from_flock: bool = false, kind: StringName = &"generic") -> void:
	var bird: Node3D = _active_owner()
	if bird == null or not at.is_finite() or not is_finite(strength) or strength < 0.05 or not is_finite(clock) or clock < 0.0:
		_rejected += 1
		return
	if clock < _clock - STIMULUS_MAX_AGE:
		_rejected += 1
		return
	_clock = maxf(_clock, clock)
	_expire_pending()
	var perceived: float = clampf(strength, 0.0, 1.0)
	# Dispatcher strength is ALREADY perceived. No second distance attenuation.
	# An equal/weaker later footstep cannot relabel or postpone a pending horn.
	if not _pending.is_empty() and perceived <= float(_pending.strength):
		_coalesced += 1
		return
	var distance: float = bird.global_position.distance_to(at)
	if not is_finite(distance):
		_rejected += 1
		return
	var selected_kind: StringName = &"flock" if from_flock and kind == &"generic" else kind
	_pending = {"position": at, "strength": perceived, "kind": selected_kind,
		"from_flock": from_flock, "issued_at": clock,
		"due_at": clock + _rng.randf_range(0.09, 0.40) + distance * 0.025,
		"expires_at": clock + STIMULUS_MAX_AGE}
	_accepted += 1


func consume_due(clock: float, state: String) -> Dictionary:
	var bird: Node3D = _active_owner()
	if bird == null or not _advance_clock(clock) or _pending.is_empty() or clock < float(_pending.due_at):
		return {}
	var event: Dictionary = _pending.duplicate(true)
	_pending.clear()
	var at: Vector3 = event.position
	var distance: float = bird.global_position.distance_to(at)
	var kind: StringName = event.kind
	var direct_kind: bool = kind in [&"generic", &"player", &"vehicle", &"horn", &"stone", &"stone_throw", &"stone_impact", &"throw", &"impact", &"collision", &"threat"]
	var near_range: float = 6.0 if kind in [&"vehicle", &"collision"] else 4.0
	var near_hazard: bool = (not bool(event.from_flock) and direct_kind
		and float(event.strength) >= 0.35 and is_finite(distance) and distance <= near_range)
	var in_flight: bool = state == "fly"
	# Deliver every due event during flight. The owning movement controller still
	# applies its original courage thresholds and validates a new flight path.
	# A very close direct hazard can override the ordinary redirection cooldown.
	var redirect: bool = in_flight and near_hazard and (clock >= _redirect_after or distance <= 1.25)
	if redirect:
		_redirect_after = clock + REDIRECT_INTERVAL
	event.merge({"distance_m": distance, "near_hazard": near_hazard, "in_flight": in_flight,
		"redirect_recommended": redirect, "redirect_after": _redirect_after})
	_last_delivery = event.duplicate(true)
	_delivered += 1
	return event


func _player_candidate(at: Vector3, velocity: Vector3, bird_at: Vector3,
		courage: float, target: Node3D = null) -> Dictionary:
	if not at.is_finite() or not velocity.is_finite():
		return {}
	var distance: float = bird_at.distance_to(at)
	var radius: float = 1.9 + (1.0 - clampf(courage, 0.0, 1.0)) * 1.35
	if not is_finite(distance) or distance >= radius:
		return {}
	# Preserve the original local-player distance/courage response exactly.
	return {"position": at, "strength": clampf(1.0 - distance / (radius + 1.0), 0.0, 1.0),
		"kind": &"player", "eye": at + Vector3.UP * 0.65, "target": target,
		"distance_m": distance, "observed_velocity": velocity}


func _vehicle_candidate(vehicle: RigidBody3D, bird_at: Vector3) -> Dictionary:
	if not is_instance_valid(vehicle) or not vehicle.is_inside_tree() or vehicle.is_queued_for_deletion():
		return {}
	if not vehicle.is_in_group("orom_vehicle") or not vehicle.has_method("movement_speed"):
		return {}
	# Both current SUV and derived pickup expose this actual authority field.
	# Their movement_speed() otherwise returns a presentation-only remote value.
	if vehicle.freeze or not bool(vehicle.get("network_authority")):
		return {}
	var at: Vector3 = vehicle.global_position
	var distance: float = bird_at.distance_to(at)
	if not at.is_finite() or not is_finite(distance) or distance > MAX_VEHICLE_RANGE:
		return {}
	var measured: Variant = vehicle.call("movement_speed")
	if typeof(measured) not in [TYPE_FLOAT, TYPE_INT]:
		return {}
	var speed: float = float(measured)
	var velocity: Vector3 = vehicle.linear_velocity
	velocity.y = 0.0
	var speed_squared: float = velocity.length_squared()
	if not is_finite(speed) or not velocity.is_finite() or not is_finite(speed_squared) or speed <= 0.20 or speed_squared <= 0.04:
		return {}
	var radius: float = clampf(3.0 + minf(speed, 22.0) * 0.55, 3.0, MAX_VEHICLE_RANGE)
	if distance > radius:
		return {}
	var relative: Vector3 = at - bird_at
	var closest_time: float = clampf(-relative.dot(velocity) / speed_squared, 0.0, VEHICLE_LOOKAHEAD)
	var projected_distance: float = (relative + velocity * closest_time).length()
	var perceived: float = clampf(1.0 - projected_distance / (radius + 1.0), 0.0, 1.0)
	return {"position": at, "strength": perceived, "kind": &"vehicle",
		"eye": at + Vector3.UP * 0.30, "target": vehicle, "distance_m": distance,
		"observed_velocity": velocity, "movement_speed_mps": speed,
		"closest_time_s": closest_time, "projected_distance_m": projected_distance}


func _candidate_precedes(left: Dictionary, right: Dictionary) -> bool:
	if float(left.strength) != float(right.strength):
		return float(left.strength) > float(right.strength)
	return str(left.identity) < str(right.identity)


func _select_candidate(candidates: Array[Dictionary]) -> Dictionary:
	# Only identities survive a sample. Geometry, velocity, strength and target
	# always come from this call's validated, capped observer/vehicle inputs.
	var current: Dictionary = {}
	for candidate: Dictionary in candidates:
		current[str(candidate.identity)] = candidate
	for index: int in range(_perception_order.size() - 1, -1, -1):
		if not current.has(_perception_order[index]):
			_perception_order.remove_at(index)
	candidates.sort_custom(_candidate_precedes)
	for candidate: Dictionary in candidates:
		var identity: String = str(candidate.identity)
		if not _perception_order.has(identity):
			_perception_order.append(identity)
	if _perception_order.is_empty():
		return {}
	var selected: String = _perception_order.pop_front()
	_perception_order.append(selected)
	# A continuously eligible identity gets a turn within at most eight eligible
	# samples. New/reordered candidates cannot jump ahead of waiting identities;
	# visibility and cooldown expiry never restart this finite progression.
	return current[selected]


func perceive(clock: float, courage: float, local_player: Node3D,
		vehicles: Array = [], accepted_observers: Array = []) -> Dictionary:
	var bird: Node3D = _active_owner()
	if bird == null or not is_finite(courage) or not _advance_clock(clock) or clock < _next_perception_at:
		return {}
	_next_perception_at = clock + PERCEPTION_INTERVAL
	_perception_samples += 1
	var bird_at: Vector3 = bird.global_position
	if not bird_at.is_finite():
		return {}
	var candidates: Array[Dictionary] = []
	var observer_count: int = 0
	var local_present: bool = false
	var accepted_remote_count: int = 0
	var vehicle_count: int = 0
	var local_id: int = bird.get_multiplayer().get_unique_id()
	var seen: Dictionary = {}
	seen[local_id] = true
	if is_instance_valid(local_player) and local_player.is_inside_tree() and not local_player.is_queued_for_deletion():
		var local_velocity: Vector3 = (local_player as CharacterBody3D).velocity if local_player is CharacterBody3D else Vector3.ZERO
		var local_position: Vector3 = local_player.global_position
		if local_position.is_finite() and local_velocity.is_finite():
			var candidate: Dictionary = _player_candidate(local_position, local_velocity, bird_at, courage, local_player)
			if not candidate.is_empty():
				candidate["identity"] = "player:%d" % local_id
				candidates.append(candidate)
			observer_count = 1
			local_present = true
	# Rows must come freshly from the accepted host adapter. This helper never
	# reads RPC input, LAN dictionaries, remote avatar transforms or cached rows.
	for index: int in range(mini(MAX_OBSERVERS, accepted_observers.size())):
		if observer_count >= MAX_OBSERVERS:
			break
		var value: Variant = accepted_observers[index]
		if not value is Dictionary:
			continue
		var row: Dictionary = value
		var peer: Variant = row.get("peer_id", 0)
		var position_value: Variant = row.get("position")
		var velocity_value: Variant = row.get("velocity")
		if typeof(peer) != TYPE_INT or int(peer) <= 0 or seen.has(int(peer)) or not position_value is Vector3 or not velocity_value is Vector3:
			continue
		var at: Vector3 = position_value
		var velocity: Vector3 = velocity_value
		if not at.is_finite() or not velocity.is_finite():
			continue
		seen[int(peer)] = true
		observer_count += 1
		accepted_remote_count += 1
		var candidate: Dictionary = _player_candidate(at, velocity, bird_at, courage)
		if not candidate.is_empty():
			candidate["identity"] = "player:%d" % int(peer)
			candidates.append(candidate)
	var seen_vehicles: Dictionary = {}
	for index: int in range(mini(MAX_VEHICLES, vehicles.size())):
		# Streamed cars can leave a bird's cached observer list before refresh.
		if not is_instance_valid(vehicles[index]):
			continue
		var vehicle: RigidBody3D = vehicles[index] as RigidBody3D
		if not is_instance_valid(vehicle):
			continue
		var vehicle_id: int = vehicle.get_instance_id()
		if seen_vehicles.has(vehicle_id):
			continue
		seen_vehicles[vehicle_id] = true
		vehicle_count += 1
		var candidate: Dictionary = _vehicle_candidate(vehicle, bird_at)
		if not candidate.is_empty():
			candidate["identity"] = "vehicle:%d" % vehicle_id
			candidates.append(candidate)
	var best: Dictionary = _select_candidate(candidates)
	var observer_source: String = "fresh_local_only" if local_present else "none"
	if accepted_remote_count > 0:
		observer_source = "accepted_provider_and_fresh_local" if local_present else "accepted_provider_only"
	_last_perception = {"clock": clock, "observer_count": observer_count,
		"accepted_remote_count": accepted_remote_count, "local_present": local_present, "vehicle_count": vehicle_count,
		"accepted_observer_input_capped": accepted_observers.size() > MAX_OBSERVERS,
		"vehicle_input_capped": vehicles.size() > MAX_VEHICLES,
		"observer_source": observer_source,
		"candidate_count": candidates.size(), "selection_bound_samples": MAX_OBSERVERS + MAX_VEHICLES,
		"los_queries": 0, "visible": false, "queued": false}
	if best.is_empty():
		return _last_perception.duplicate(true)
	var target: Node3D = best.target as Node3D
	var eye: Vector3 = best.eye
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(bird_at + Vector3.UP * 0.14, eye, 1 | 16)
	if bird is CollisionObject3D:
		query.exclude = [(bird as CollisionObject3D).get_rid()]
	var hit: Dictionary = bird.get_world_3d().direct_space_state.intersect_ray(query)
	_los_queries += 1
	_last_perception.los_queries = 1
	var visible: bool = hit.is_empty()
	if not visible and is_instance_valid(target):
		var collider: Node = hit.get("collider") as Node
		visible = is_instance_valid(collider) and (collider == target or target.is_ancestor_of(collider))
	_last_perception.visible = visible
	_last_perception["selected_identity"] = best.identity
	_last_perception["selected_position"] = best.position
	_last_perception["selected_kind"] = best.kind
	_last_perception["selected_strength"] = best.strength
	_last_perception["observed_velocity"] = best.observed_velocity
	if visible:
		var accepted_before: int = _accepted
		hear_event(best.position, float(best.strength), clock, false, best.kind)
		_last_perception.queued = _accepted > accepted_before
	return _last_perception.duplicate(true)


func call_variant(clock: float, context: Dictionary) -> int:
	if _active_owner() == null or not _advance_clock(clock) or clock < _next_call_at:
		return -1
	var hour: float = float(context.get("hour", NAN))
	var wind: float = float(context.get("wind", NAN))
	var rain: float = float(context.get("rain", NAN))
	var fear: float = float(context.get("fear", NAN))
	var state: String = str(context.get("state", ""))
	# audio_allowed is foreground/pause/authority permission for a logical call.
	# Do not derive it from Soundscape.enabled or Nature mute: existing inspection
	# gates observe bird_called even when physical playback is disabled.
	var allowed: bool = (is_finite(hour) and is_finite(wind) and is_finite(rain) and is_finite(fear)
		and bool(context.get("audio_allowed", true)) and bool(context.get("contact", false)))
	allowed = allowed and (not bool(context.get("quiet", false)) and not bool(context.get("storm", false)))
	allowed = allowed and (hour >= 5.5 and hour < 19.6 and wind <= 0.73 and rain <= 0.018 and fear < 0.25)
	allowed = allowed and state in ["forage", "rest", "drink"]
	if not allowed:
		_next_call_at = clock + _rng.randf_range(1.0, 2.5)
		_blocked_calls += 1
		return -1
	var interval: float = _rng.randf_range(6.0, 16.0) * (0.65 if hour < 9.0 else 1.0)
	interval *= 1.0 + clampf(wind, 0.0, 0.73) * 0.45 + clampf(rain, 0.0, 0.018) * 12.0
	_next_call_at = clock + interval
	var variant: int = _rng.randi_range(0, 2) if _last_variant < 0 else (_last_variant + _rng.randi_range(1, 2)) % 3
	_last_variant = variant
	_selected_calls += 1
	return variant


func debug_snapshot() -> Dictionary:
	return {"authority": _authority, "clock": _clock, "pending_count": 0 if _pending.is_empty() else 1,
		"pending": _pending.duplicate(true), "last_delivery": _last_delivery.duplicate(true),
		"perception": _last_perception.duplicate(true), "accepted": _accepted, "coalesced": _coalesced,
		"rejected": _rejected, "expired": _expired, "delivered": _delivered,
		"perception_samples": _perception_samples, "los_queries": _los_queries,
		"perception_order": _perception_order.duplicate(),
		"selected_calls": _selected_calls, "blocked_calls": _blocked_calls,
		"next_call_at": _next_call_at, "last_variant": _last_variant}
