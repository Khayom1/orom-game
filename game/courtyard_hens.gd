extends Node3D
## Local courtyard fauna: no shapes, damage, path/seat ownership, save or LAN
## mutations. Only this client's proximity wakes these three animated meshes.
const Art = preload("res://game/courtyard_hen_art.gd")
const PLOT := "home_02"
const NEAR := 31.0
const FAR := 39.0
const SAMPLE := .10
const CENTER := Vector2(5.35,-8.96)
const POCKET := Rect2(4.75,-10.53,1.30,3.18)
const PERCH := Vector2(5.72,-7.90)
const ROOST_Y := .415
const WAIT := .25
const SEED_POINTS := [Vector2(5.08,-9.79),Vector2(5.65,-9.10),Vector2(5.16,-8.05)]
const LOOP := [Vector2(5.12,-10.18),Vector2(5.76,-9.85),Vector2(5.72,-8.91),Vector2(5.19,-8.00),Vector2(4.92,-9.05)]
const TAJIK_NAMES := ["Сурхча","Сафедак","Хокистар"]
var _player: CharacterBody3D
var _climate: RefCounted
var _ready_ground: Callable
var flock: Array[Hen] = []
var _roost: Node3D
var _watch: Timer
var _at_rest := true
var _beat := 0.0
var simulation_steps := 0
var avoidance_steps := 0

class Hen extends RefCounted:
	var body: Node3D
	var rig: Dictionary
	var at: Vector3
	var target: Vector3
	var previous: Vector3
	var heading := 0.0
	var mode := &"browse"
	var index := 0
	var time := 0.0
	var stride := 0.0
	var moving := 0.0
	var peck := 0.0
	var air := 0.0
	var arc_start := Vector3.ZERO
	var arc_end := Vector3.ZERO
	var seek := 0

func setup(plot: Node3D, visitor: CharacterBody3D, climate_model: RefCounted, ground_ready: Callable) -> void:
	if not is_instance_valid(plot) or not is_instance_valid(visitor):
		return
	global_transform = plot.global_transform
	_player = visitor
	_climate = climate_model
	_ready_ground = ground_ready
	hide()
	set_physics_process(false)
	_watch = Timer.new()
	_watch.name = "LocalObserverCadence"
	_watch.wait_time = WAIT
	_watch.process_callback = Timer.TIMER_PROCESS_PHYSICS
	add_child(_watch)
	_watch.timeout.connect(_wake_if_near)
	_watch.start()

func _wake_if_near() -> void:
	if not is_instance_valid(_player):
		_sleep()
		return
	var observer := to_local(_player.global_position)
	var distance := Vector2(observer.x,observer.z).distance_squared_to(CENTER)
	if not _at_rest:
		if distance > FAR*FAR or absf(observer.y)>14: _sleep()
		return
	if distance > NEAR*NEAR or absf(observer.y)>12: return
	if not _ready_ground.is_valid() or not _ready_ground.call(to_global(Vector3(CENTER.x,.06,CENTER.y))):
		return
	if flock.is_empty() and not _assemble(): return
	show()
	_at_rest = false
	_beat = 0
	set_physics_process(true)

func _sleep() -> void:
	if _at_rest: return
	_at_rest = true
	hide()
	set_physics_process(false)

func _assemble() -> bool:
	var spots: Array[Vector3] = []
	for p: Vector2 in SEED_POINTS:
		var land := _floor(p)
		if not land.is_finite(): return false
		spots.append(land)
	var footing := _floor(PERCH)
	if not footing.is_finite(): return false
	_roost = Node3D.new()
	_roost.name = "LowWoodRoost"
	add_child(_roost)
	_roost.position = footing
	Art.perch(_roost)
	for index in spots.size():
		var hen := Hen.new()
		hen.index = index
		hen.seek = index
		hen.at = spots[index]
		hen.target = hen.at
		hen.previous = hen.at
		hen.time = float(index)*1.53
		hen.heading = -.24+index*.75
		hen.body = Node3D.new()
		hen.body.name = TAJIK_NAMES[index]
		hen.body.add_to_group("orom_courtyard_hen")
		add_child(hen.body)
		hen.body.position = hen.at
		hen.body.scale = Vector3.ONE*[1.0,.94,1.06][index]
		hen.rig = Art.build(hen.body,index)
		flock.append(hen)
	return true

func _floor(point: Vector2) -> Vector3:
	if not POCKET.grow(.01).has_point(point): return Vector3.INF
	var middle := to_global(Vector3(point.x,0,point.y))
	var ray := PhysicsRayQueryParameters3D.create(middle+Vector3.UP*.70,middle-Vector3.UP*.70,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or (hit.normal as Vector3).y<.83: return Vector3.INF
	var ground := to_local(hit.position)
	return Vector3(point.x,ground.y+.006,point.y)

func _clear(from: Vector3, to: Vector3) -> bool:
	if from.distance_squared_to(to)<.00001: return true
	var ray := PhysicsRayQueryParameters3D.create(to_global(from+Vector3.UP*.165),to_global(to+Vector3.UP*.165),1|16)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _perch_point(index: int) -> Vector3:
	return _roost.position + Vector3(0,ROOST_Y,float(index-1)*.355)

func _hop(h: Hen, destination: Vector3, state: StringName) -> void:
	h.arc_start = h.at
	h.arc_end = destination
	h.mode = state
	h.air = 0
	h.peck = 0

func _motion(h: Hen, viewer: Vector3, late: bool) -> void:
	h.previous = h.at
	h.time += SAMPLE
	var pos := Vector2(h.at.x,h.at.z)
	var away := pos-Vector2(viewer.x,viewer.z)
	var worried := absf(viewer.y-h.at.y)<2.2 and away.length_squared()<1.48*1.48
	if h.mode in [&"hop_up",&"hop_down"]:
		h.air = minf(1,h.air+SAMPLE/.47)
		h.at = h.arc_start.lerp(h.arc_end,h.air)+Vector3.UP*sin(PI*h.air)*.15
		if h.air>=1:
			h.mode = &"roost" if h.mode==&"hop_up" else &"browse"
			h.target = h.at
		return
	if h.mode==&"roost":
		if not late or worried:
			var floor := _floor(Vector2(5.14,h.at.z-.22))
			if floor.is_finite(): _hop(h,floor,&"hop_down")
		return
	var goal := Vector2(h.target.x,h.target.z)
	var alarm := worried
	if alarm:
		var best := -INF
		for safe: Vector2 in LOOP:
			var probe := _floor(safe)
			var score := safe.distance_to(Vector2(viewer.x,viewer.z))-.28*safe.distance_to(pos)
			if score>best and probe.is_finite() and _clear(h.at,probe):
				best = score
				goal = safe
		h.mode = &"avoid"
		avoidance_steps += 1
	elif late:
		var end := _perch_point(h.index)
		goal = Vector2(end.x-.25,end.z)
		h.mode = &"seek_roost"
		if pos.distance_to(goal)<.095:
			_hop(h,end,&"hop_up")
			return
	else:
		var period := fposmod(h.time,5.8)
		if h.mode==&"avoid" or h.mode==&"seek_roost" or pos.distance_to(goal)<.11:
			h.seek = (h.seek+2)%LOOP.size()
			var candidate: Vector2 = LOOP[h.seek]
			var floor := _floor(candidate)
			if floor.is_finite() and _clear(h.at,floor):
				h.target = floor
				goal = candidate
		h.mode = &"browse" if period<2.2 else &"forage"
		if h.mode==&"forage":
			var dip := fposmod(h.time*1.85+float(h.index)*.35,1.0)
			h.peck = smoothstep(.13,.38,dip)*(1-smoothstep(.57,.87,dip))
			return
	h.peck = 0
	var offset := goal-pos
	if offset.length_squared()<.0064: return
	var next := pos + offset.limit_length(SAMPLE*(1.16 if alarm else (.52 if late else .39)))
	for other in flock:
		if other==h or other.mode==&"roost": continue
		var anchor := Vector2(other.at.x,other.at.z)
		var span := next-anchor
		if span.length_squared()<.31*.31 and span.length_squared()>0.0001:
			next += span.normalized()*(.31-span.length())*.39
	next = next.clamp(POCKET.position+Vector2.ONE*.023,POCKET.end-Vector2.ONE*.023)
	var candidate := _floor(next)
	if not candidate.is_finite() or not _clear(h.at,candidate): return
	var motion := candidate-h.at
	if Vector2(motion.x,motion.z).length()>.008:
		h.heading = atan2(-motion.x,-motion.z)
	h.stride += Vector2(motion.x,motion.z).length()*TAU/.235
	h.at = candidate

func _pose(h: Hen, delta: float) -> void:
	var point := h.previous.lerp(h.at,clampf(_beat/SAMPLE,0,1))
	h.body.position = point
	h.body.rotation.y = lerp_angle(h.body.rotation.y,h.heading,minf(delta*9,1))
	var walking := h.mode not in [&"hop_up",&"hop_down",&"roost"] and h.previous.distance_squared_to(h.at)>.00008
	h.moving = move_toward(h.moving,1.0 if walking else 0.0,delta*8.0)
	var air := sin(h.air*PI) if h.mode in [&"hop_up",&"hop_down"] else 0.0
	var wave := h.stride + minf(_beat/SAMPLE,1.0)*h.moving*.86
	h.rig.trunk.position.y = .235+absf(sin(wave))*.010*h.moving-.028*h.peck
	h.rig.trunk.rotation.z = .041*sin(wave)*h.moving
	h.rig.head.position.y = .025-.049*h.peck
	h.rig.head.position.z = -.107 - cos(wave)*.016*h.moving
	h.rig.head.rotation.x = lerpf(h.rig.head.rotation.x,-1.31*h.peck+.18*air,minf(delta*18,1))
	for i in 2:
		var swing := sin(wave+float(i)*PI)
		h.rig.feet[i].position.y = .025*maxf(swing,0)*h.moving+.055*air
		h.rig.feet[i].position.z = .029 -.062*swing*h.moving
		h.rig.wings[i].rotation.z = air*(.61+.34*sin(27.0*h.air))*(1 if i==0 else -1)

func _physics_process(delta: float) -> void:
	_beat += delta
	if _beat>=SAMPLE:
		_beat = fmod(_beat,SAMPLE)
		if not is_instance_valid(_player):
			_sleep()
			return
		var observer := to_local(_player.global_position)
		var late := bool(_climate.conditions.get("night",false)) if _climate!=null else false
		for hen in flock: _motion(hen,observer,late)
		simulation_steps += 1
	for hen in flock: _pose(hen,delta)
