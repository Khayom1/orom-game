extends CharacterBody3D
## Isolated authored-graph cattle mover, not registered in any live scene.
## The caller owns animal IDs, graph/anchor placement, time and save/network
## state. This actor never creates another animal or writes a game record.
const Activity = preload("res://game/lr060_cattle_activity.gd")
const MAX_NODES := 24
const MAX_EDGES := 48
const MAX_CORRIDOR_METRES := 14.0
const MAX_CORRIDOR_GRADE := .57
const DECISION_INTERVAL := .20
const PARK_RADIUS := .27
const PAIR_SEPARATION := 1.18
const BLOCK_AFTER := .56
const RETRY_AFTER := .80

var animal_id := ""
var household_id := ""
var life_stage := ""
var expected_dam_id := ""
var authorized := false
var state: StringName = &"dormant"
var intent := Activity.Intent.DORMANT
var collision_body: CollisionShape3D
var reached_node := -1
var target_node := -1
var complete := false
var route_builds := 0
var blocked_events := 0

var _configured := false
var _nodes := PackedVector3Array()
var _edge_signature: Array[Vector2i] = []
var _neighbors: Array[PackedInt32Array] = []
var _stations := PackedInt32Array()
var _path := PackedInt32Array()
var _cursor := 0
var _planned_goal := -1
var _dam_ref: WeakRef
var _dam_gap := INF
var _dam_node := -1
var _hour := INF
var _weather_shelter := false
var _think := 0.0
var _blocked_time := 0.0
var _retry := 0.0


func configure_profile(id: String, owner: String, stage: String, dam_id: String,
		nodes: PackedVector3Array, edges: Array[Vector2i], stations: PackedInt32Array,
		start_node: int) -> bool:
	if _configured or is_inside_tree() or id.is_empty() or owner.is_empty() or id.length() > 80 or owner.length() > 80:
		return false
	if stage not in ["adult", "calf"] or dam_id.length() > 80 or (stage == "calf" and (dam_id.is_empty() or dam_id == id)) or (stage == "adult" and not dam_id.is_empty()):
		return false
	if nodes.size() < 2 or nodes.size() > MAX_NODES or edges.is_empty() or edges.size() > MAX_EDGES or stations.size() != 4:
		return false
	if start_node < 0 or start_node >= nodes.size():
		return false
	for spot in nodes:
		if not spot.is_finite() or spot.length_squared() > 1600000000.0:
			return false
	for slot in stations:
		if slot < 0 or slot >= nodes.size():
			return false
	var unique_edges := {}
	var neighbors: Array[PackedInt32Array] = []
	for _i in nodes.size():
		neighbors.append(PackedInt32Array())
	for edge in edges:
		if edge.x < 0 or edge.y < 0 or edge.x >= nodes.size() or edge.y >= nodes.size() or edge.x == edge.y:
			return false
		var offset := nodes[edge.x] - nodes[edge.y]
		var run := Vector2(offset.x,offset.z).length()
		if run < .40 or run > MAX_CORRIDOR_METRES or absf(offset.y) > run * MAX_CORRIDOR_GRADE:
			return false
		var key := Vector2i(mini(edge.x,edge.y), maxi(edge.x,edge.y))
		if unique_edges.has(key):
			return false
		unique_edges[key] = true
		var a := neighbors[edge.x]
		var b := neighbors[edge.y]
		a.append(edge.y)
		b.append(edge.x)
		neighbors[edge.x] = a
		neighbors[edge.y] = b
	animal_id = id
	household_id = owner
	life_stage = stage
	expected_dam_id = dam_id
	_nodes = nodes.duplicate()
	_edge_signature.assign(edges)
	_neighbors = neighbors
	_stations = stations.duplicate() # Ordered forage, water, quiet rest, shelter.
	reached_node = start_node
	_configured = true
	return true


func _ready() -> void:
	if not _configured:
		set_physics_process(false)
		return
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 16
	floor_snap_length = .23
	floor_max_angle = deg_to_rad(32)
	floor_stop_on_slope = true
	# Long axis follows heading, without a separate visual mesh or solver.
	# Dimensions are conservative gameplay hulls, not a breed measurement.
	var is_calf := life_stage == "calf"
	var capsule := CapsuleShape3D.new()
	capsule.radius = .29 if is_calf else .43
	capsule.height = 1.04 if is_calf else 1.55
	collision_body = CollisionShape3D.new()
	collision_body.shape = capsule
	collision_body.rotation.x = PI * .5
	collision_body.position.y = capsule.radius
	add_child(collision_body)
	if _flat_distance(global_position, _nodes[reached_node]) > PARK_RADIUS or absf(global_position.y - _nodes[reached_node].y) > .50:
		reached_node = -1
		state = &"invalid_spawn"


func bind_dam(actor: CharacterBody3D) -> bool:
	if not _configured or life_stage != "calf":
		return false
	if actor == null:
		_dam_ref = null
		_think = 0.0
		return true
	if actor == self or actor.get_script() != get_script():
		return false
	if actor.life_stage != "adult" or actor.animal_id != expected_dam_id or actor.household_id != household_id:
		return false
	if actor._nodes != _nodes or actor._edge_signature != _edge_signature:
		return false # A position from another graph is not a legal route goal.
	_dam_ref = weakref(actor)
	_think = 0.0
	return true


func set_local_authority(value: bool) -> void:
	authorized = value
	_think = 0.0
	if not authorized:
		velocity = Vector3.ZERO
		state = &"dormant"


func set_clock_context(hour: float, shelter_request := false) -> bool:
	if not is_finite(hour) or hour < 0.0 or hour >= 24.0:
		_hour = INF
		_think = 0.0
		return false
	if not is_finite(_hour) or _weather_shelter != shelter_request:
		_think = 0.0
	_hour = hour
	_weather_shelter = shelter_request
	return true


func _think_next() -> void:
	var dam: CharacterBody3D = _dam_ref.get_ref() as CharacterBody3D if _dam_ref != null else null
	var dam_ok: bool = is_instance_valid(dam) and dam.is_inside_tree() and dam.authorized and dam.reached_node >= 0 and dam.animal_id == expected_dam_id and dam.household_id == household_id
	_dam_gap = _flat_distance(global_position, dam.global_position) if dam_ok else INF
	_dam_node = int(dam.reached_node) if dam_ok else -1
	intent = Activity.decide(_hour, _weather_shelter, life_stage == "calf", dam_ok, _dam_gap, intent)
	target_node = -1
	if intent == Activity.Intent.FOLLOW_DAM:
		target_node = _dam_node
	elif intent >= Activity.Intent.FORAGE:
		target_node = _stations[intent - Activity.Intent.FORAGE]
	if target_node < 0 or target_node == _planned_goal:
		return
	var next_path := _find_path(reached_node, target_node)
	# A retarget cannot cut across a pen. Continue the same authorized edge
	# or reverse along that edge to its last reached node before branching.
	var mid_edge := _cursor < _path.size() and _flat_distance(global_position,_nodes[reached_node]) > PARK_RADIUS
	var must_return := mid_edge and (next_path.size() < 2 or next_path[1] != _path[_cursor])
	_path = next_path
	_planned_goal = target_node
	_cursor = 0 if must_return else 1
	route_builds += 1


func _find_path(start: int, goal: int) -> PackedInt32Array:
	if start < 0 or goal < 0:
		return PackedInt32Array()
	var predecessor := PackedInt32Array()
	predecessor.resize(_nodes.size())
	predecessor.fill(-1)
	predecessor[start] = start
	var queue := PackedInt32Array([start])
	var head := 0
	while head < queue.size() and predecessor[goal] < 0:
		var node := queue[head]
		head += 1
		for next in _neighbors[node]:
			if predecessor[next] < 0:
				predecessor[next] = node
				queue.append(next)
	if predecessor[goal] < 0:
		return PackedInt32Array()
	var trail := PackedInt32Array([goal])
	var cursor := goal
	while cursor != start:
		cursor = predecessor[cursor]
		trail.append(cursor)
	trail.reverse()
	return trail


func _physics_process(delta: float) -> void:
	if not authorized or reached_node < 0:
		velocity = Vector3.ZERO
		state = &"invalid_spawn" if reached_node < 0 else &"dormant"
		return
	_think -= delta
	if _think <= 0.0:
		_think = DECISION_INTERVAL
		_think_next()
	complete = false
	_retry = maxf(0.0, _retry - delta)
	var remaining: Vector3 = Vector3.ZERO
	if target_node < 0:
		state = &"waiting_dam" if intent == Activity.Intent.WAIT_DAM else &"dormant"
	elif _retry > .0:
		state = &"blocked"
	elif life_stage == "calf" and target_node == _dam_node and _dam_gap < PAIR_SEPARATION:
		state = &"near_dam"
	elif _cursor < _path.size():
		var next := _path[_cursor]
		var goal := _nodes[next]
		if _flat_distance(global_position, goal) <= PARK_RADIUS and absf(global_position.y - goal.y) < .38 and is_on_floor():
			reached_node = next
			_cursor += 1
			if target_node != _planned_goal:
				_planned_goal = -1
				_path.clear()
				_cursor = 0
				_think = 0.0
		else:
			remaining = goal - global_position
			remaining.y = 0.0
		state = &"walking" if not remaining.is_zero_approx() else &"waiting_route"
	elif target_node == reached_node and is_on_floor() and _flat_distance(global_position, _nodes[target_node]) <= PARK_RADIUS + .09:
		complete = true
		match intent:
			Activity.Intent.FOLLOW_DAM: state = &"near_dam"
			Activity.Intent.FORAGE: state = &"foraging"
			Activity.Intent.WATER: state = &"watering"
			Activity.Intent.REST: state = &"resting"
			Activity.Intent.SHELTER: state = &"sheltered"
	else:
		state = &"waiting_route"
	var requested := Vector3.ZERO
	if is_on_floor() and remaining.length_squared() > .0025:
		var direction := remaining.normalized()
		var heading := atan2(-direction.x,-direction.z)
		rotation.y = rotate_toward(rotation.y, heading, 1.95 * delta)
		var aligned := smoothstep(.70, .98, (-global_basis.z).dot(direction))
		var speed := minf(Activity.travel_speed(intent, life_stage == "calf", _dam_gap), remaining.length() * 2.5)
		requested = direction * speed * aligned
	var old_planar := Vector3(velocity.x, 0.0, velocity.z)
	var planar := old_planar.move_toward(requested, (3.2 if requested.is_zero_approx() else 1.75) * delta)
	var previous_position := global_position
	velocity = Vector3(planar.x, -.45 if is_on_floor() else maxf(velocity.y - 15.5 * delta, -24.0), planar.z)
	move_and_slide()
	if requested.length_squared() > .05 and is_on_floor() and _flat_distance(global_position, previous_position) < .0015:
		_blocked_time += delta
		if _blocked_time >= BLOCK_AFTER:
			_retry = RETRY_AFTER
			_blocked_time = 0.0
			blocked_events += 1
			state = &"blocked"
	else:
		_blocked_time = 0.0


func route_diagnostics() -> Dictionary:
	return {"intent": intent, "state": state, "reached": reached_node, "target": target_node,
		"complete": complete, "plans": route_builds, "blocked_events": blocked_events,
		"path": _path.duplicate(), "dam_gap": _dam_gap}


static func _flat_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()
