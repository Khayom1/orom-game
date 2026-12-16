extends Node3D
## Two non-blocking domestic swimmers in the sheltered, rock-free bay at
## the foot of the beach. The host steers. Cosmetic poses are reconstructed
## locally; saves and the seven sparrows' identity/index space do not change.
const Art = preload("res://game/duck_art.gd")
const Shore = preload("res://game/shore.gd")
const WAKE_RADIUS := 56.0
const STEP := 0.10
var game: Node3D
var swimmers: Array[Node3D] = []
var necks: Array[MeshInstance3D] = []
var _active := true
var _replica := false
var _sampled := false
var _accumulator := 0.0
var _phase := 0.0
var _positions := [Vector2(-2.95,-1.95),Vector2(3.15,-2.16)]
var _velocities := [Vector2(-.35,0),Vector2(-.30,0)]
var _targets := PackedVector4Array()
var _dipped := [false,false]

func setup(world: Node3D) -> void:
	game = world
	name = "ShoreDucks"
	for i in 2:
		var swimmer := Node3D.new()
		add_child(swimmer)
		swimmer.name = "Pied" if i == 1 else "Ivory"
		swimmer.add_to_group("orom_lake_duck")
		swimmers.append(swimmer)
		necks.append(Art.build(swimmer,i == 1))
		var p: Vector2 = _positions[i]
		_targets.append(Vector4(p.x,p.y,-PI*.5,0))
		swimmer.position = Vector3(p.x,0,p.y)
		swimmer.rotation.y = -PI*.5
	_present(0.0)

func role_changed(replica: bool) -> void:
	_replica = replica
	_sampled = false
	_accumulator = 0.0
	visible = not replica and _active
	# If we return offline, continue from the last accepted pair.
	for i in swimmers.size():
		var v := _targets[i]
		_positions[i] = Vector2(v.x,v.y)
		_velocities[i] = Vector2(sin(v.z),cos(v.z))*.24

func capture_state() -> PackedVector4Array:
	return _targets.duplicate()

func receive_state(rows: Variant) -> void:
	# Optional extension of the existing host snapshot. An older host sends
	# nothing; do not let guests invent extra wildlife or control steering.
	if not _replica or not rows is PackedVector4Array or rows.size() != 2:
		return
	for i in 2:
		var row: Vector4 = rows[i]
		if not row.is_finite() or absf(row.z) > PI+.001 or row.w < 0 or row.w > 1:
			return
		var offshore := Vector2(row.x,row.y)
		if _inside_bay(i,offshore) != offshore:
			return
	_targets = rows.duplicate()
	if not _sampled:
		for i in 2:
			var row := _targets[i]
			swimmers[i].position = Vector3(row.x,0,row.y)
			swimmers[i].rotation.y = row.z
		_sampled = true

func _inside_bay(i: int, p: Vector2) -> Vector2:
	# Disjoint foraging lanes eliminate overlap at the inlet. The nearest
	# legal centre stays lakeward of the shallowest bank in this strip.
	var side := -1.0 if i == 0 else 1.0
	return Vector2(side*clampf(side*p.x,1.12,6.4),clampf(p.y,-8.8,-1.72))

func _steer(i: int, dt: float, observers: Array) -> void:
	var p: Vector2 = _positions[i]
	var velocity: Vector2 = _velocities[i]
	var side := -1.0 if i == 0 else 1.0
	var t := _phase*(.215 if i == 0 else .184) + i*.38
	var rough := float(game.life.rain) > .08 or float(game.life.wind) > .73
	var offset := Vector2(-2.03*sin(t),.86*cos(t))
	var target := Vector2(3.15*side,-2.91)+offset
	var speed := .55 if not rough else .34
	var alarm := Vector2.ZERO
	for observer: Vector3 in observers:
		var away := p-Vector2(observer.x,observer.z)
		if away.length_squared() < 4.2*4.2:
			alarm += away.normalized()*(4.2-away.length()) + Vector2(0,-.5)
	var cycle := fposmod(_phase+6.0*i,15.0)
	var dip := 0.0
	if not alarm.is_zero_approx():
		target = _inside_bay(i,p+alarm*1.5)
		# At the offshore edge, turn along the bank rather than pinning.
		if p.distance_squared_to(target) < .36:
			target = Vector2(5.8*side if absf(p.x)<3.5 else 1.4*side,-7.7)
		speed = 1.68
	elif not rough:
		dip = smoothstep(4.0,4.65,cycle)*(1.0-smoothstep(5.2,5.8,cycle))
		speed *= 1.0-.92*dip
	velocity = velocity.move_toward(((target-p)*1.8).limit_length(speed),dt*2.1)
	var next := _inside_bay(i,p+velocity*dt)
	velocity = (next-p)/dt
	_velocities[i] = velocity
	_positions[i] = next
	var yaw := atan2(velocity.x,velocity.y) if velocity.length_squared() > .002 else _targets[i].z
	_targets[i] = Vector4(next.x,next.y,yaw,dip)

func _physics_process(delta: float) -> void:
	_accumulator += delta
	if _accumulator >= STEP:
		var dt := minf(_accumulator,.15)
		_accumulator = 0.0
		var manager: Node = game.rural_fauna
		var eye: Vector3 = game.player.global_position
		visible = Vector2(eye.x,eye.z).length_squared() < WAKE_RADIUS*WAKE_RADIUS and (not _replica or _sampled)
		_active = visible or (not _replica and manager.observer_distance(Vector3.ZERO)<WAKE_RADIUS)
		if _active and not _replica:
			_phase = fposmod(_phase+dt,2000.0*PI)
			for i in 2:
				_steer(i,dt,manager.observers)
	if visible:
		_present(delta)

func _present(dt: float) -> void:
	var t := float(game.clock_seconds)
	var wind := float(game.life.wind)+.3
	var a := 1.0-exp(-18.0*dt)
	for i in 2:
		var v := _targets[i]
		var duck := swimmers[i]
		var p := Vector2(duck.position.x,duck.position.z).lerp(Vector2(v.x,v.y),a)
		var h := surface(p,t,wind)
		duck.position = Vector3(p.x,h,p.y)
		var yaw := lerp_angle(duck.rotation.y,v.z,1.0-exp(-5.5*dt))
		var rock := sin(t*2.4+i)*.045
		duck.rotation = Vector3(lerpf(duck.rotation.x,v.w*.34+rock,a),yaw,rock*.75)
		necks[i].rotation = Vector3(lerpf(necks[i].rotation.x,v.w*1.1+.07*sin(5.4*t+i),a),
			.24*sin(t*1.6+i)*(1.0-v.w),0)
		if v.w>.92 and not _dipped[i] and game.player.global_position.distance_squared_to(duck.global_position)<144:
			game.soundscape.event(&"ripple",duck.global_position,.17)
		_dipped[i] = v.w>.92

# Match lake_motion.gdshaderinc and shore.gdshaderinc without GPU readback.
static func surface(p: Vector2, t: float, wind: float) -> float:
	var a := p.dot(Vector2(.21,-.17))+t*.12
	var b := p.dot(Vector2(-.13,.23))-t*.09
	var swell := sin(p.dot(Vector2(1.6,1))+t*.75+sin(a)*.75)*.019
	swell += sin(p.dot(Vector2(-.8,2.4))+t*.97+sin(b)*.85)*.011
	var d := p.y-Shore.waterline(p.x)
	var crest := t*1.49-d*1.92+.60*sin(p.x*.73+t*.25)
	var runup := sin(crest)+.31*sin(crest*2-.75)
	var wave := sin(t*.44-d*.83+p.x*.28)
	return swell*wind + (runup*.062+wave*.029)*(.67+wind*.65)*smoothstep(-5.0,-.42,d)
