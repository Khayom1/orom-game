extends CharacterBody3D
const Rural=preload("res://game/rural_layout.gd")
## Feet-origin body. All movement goes through Godot's physics solver.
signal stepped(at: Vector3, surface: StringName, intensity: float)
signal posture_changed(sitting: bool)

const WALK_SPEED := 2.35
const RUN_SPEED := 4.70
const GRAVITY := 18.0
const JUMP_SPEED := 5.7
const JUMP_PREPARATION := 0.05
var controls: Control
var pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var avatar: Node3D
var yaw := 0.0
var pitch := -0.13
var sensitivity := 1.0
var invert_y := false
var first_person := false
var indoors := false
var sitting := false
var seated_facing := 0.0
var swimming := false
var in_water := false
var enabled := true
var coyote_time := 0.0
var jump_buffer := 0.0
var jump_preparation := 0.0
var _jump_prepare_time := -1.0
var distance_since_step := 0.0
var locomotion_speed := 0.0
var exertion := 0.0
var jump_count := 0
var idle_time := 0.0
var terrain_height: Callable
var water_height: Callable
var water_level := -INF
var terrain_ready: Callable
var last_safe_position := Vector3(0, 1, 7)
var collision_shape: CollisionShape3D
var _standing_height := 1.74

func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1 | 4 | 16
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(48.0)
	floor_stop_on_slope = true
	floor_constant_speed = true
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.29
	capsule.height = _standing_height
	collision_shape = CollisionShape3D.new()
	collision_shape.shape = capsule
	collision_shape.position.y = _standing_height * 0.5
	add_child(collision_shape)
	pivot = Node3D.new()
	pivot.position.y = 1.55
	add_child(pivot)
	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 3.5
	spring_arm.margin = 0.16
	spring_arm.collision_mask = 1 | 4 | 16
	var camera_shape := SphereShape3D.new()
	camera_shape.radius = 0.18
	spring_arm.shape = camera_shape
	pivot.add_child(spring_arm)
	spring_arm.add_excluded_object(get_rid())
	camera = Camera3D.new()
	camera.near = 0.075
	camera.far = 640.0
	camera.fov = 65.0
	spring_arm.add_child(camera)
	camera.current = true

func request_jump() -> void:
	if not enabled or swimming:
		return
	if sitting:
		stand_up()
	jump_buffer = 0.15

func toggle_camera() -> void:
	first_person = not first_person

func sit_at(at: Vector3, facing: float) -> void:
	if not is_on_floor() or swimming:
		return
	sitting = true
	velocity = Vector3.ZERO
	global_position = at
	yaw = facing
	seated_facing = facing
	jump_buffer = 0.0
	posture_changed.emit(true)

func stand_up() -> void:
	if sitting:
		sitting = false
		posture_changed.emit(false)

func water_surface_at(x: float,z: float) -> float:
	# Preserve sea-level standalone fixtures. An installed provider explicitly
	# returns -INF on dry land, so elevated valleys never inherit lake water.
	if not water_height.is_valid(): return 0.0
	var value: Variant=water_height.call(x,z)
	if not value is float and not value is int: return -INF
	return float(value) if is_finite(float(value)) else -INF

func _physics_process(delta: float) -> void:
	if not enabled:
		velocity = Vector3.ZERO
		jump_buffer = 0.0
		_jump_prepare_time = -1.0
		jump_preparation = 0.0
		return
	var movement := Vector2.ZERO
	var running := false
	if controls != null:
		movement = controls.movement()
		running = controls.running()
		var look: Vector2 = controls.consume_look()
		var multiplier: float = 0.0028 * sensitivity * 1280.0 / maxf(get_viewport().get_visible_rect().size.x, 1.0)
		yaw -= look.x * multiplier
		pitch = clampf(pitch - look.y * multiplier * (-1.0 if invert_y else 1.0), -1.18, 0.68)
	if sitting and movement.length() > 0.18:
		stand_up()
	var ground_y: float = terrain_height.call(global_position.x, global_position.z) if terrain_height.is_valid() else global_position.y
	# walk_height can describe a bridge deck above a person walking beneath it.
	# Actual feet support wins once the physics solver confirms ground contact.
	if is_on_floor(): ground_y=global_position.y
	water_level=water_surface_at(global_position.x,global_position.z)
	in_water = is_finite(water_level) and ground_y < water_level-0.08 and global_position.y < water_level+0.10
	swimming = is_finite(water_level) and ground_y < water_level-1.15 and global_position.y < water_level-0.45
	coyote_time = 0.12 if is_on_floor() else maxf(0.0, coyote_time - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)
	var direction := Basis(Vector3.UP, yaw) * Vector3(movement.x, 0.0, movement.y)
	var speed: float = controls.travel_speed(WALK_SPEED, RUN_SPEED) if controls != null else 0.0
	if in_water:
		speed = movement.length() * (1.8 if swimming else 1.45)
	if sitting:
		direction = Vector3.ZERO
	var acceleration := 14.0 if is_on_floor() else 6.0
	var target := direction.normalized() * speed
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(Vector2(target.x, target.z), acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	jump_preparation = 0.0
	if swimming:
		_jump_prepare_time = -1.0
		jump_buffer = 0.0
		velocity.y = clampf((water_level-0.72 - global_position.y) * 3.8, -1.5, 1.5)
	elif jump_buffer > 0.0 and coyote_time > 0.0:
		# A short grounded preload has real foot support. Coyote jumps remain
		# immediate: a character already off a ledge cannot crouch in mid-air.
		if _jump_prepare_time < 0.0:
			_jump_prepare_time = 0.0 if is_on_floor() else JUMP_PREPARATION
		_jump_prepare_time += delta
		jump_preparation = clampf(_jump_prepare_time / JUMP_PREPARATION, 0.0, 1.0)
		if _jump_prepare_time >= JUMP_PREPARATION:
			jump_count += 1
			velocity.y = JUMP_SPEED * (0.68 if in_water else 1.0)
			jump_buffer = 0.0
			coyote_time = 0.0
			_jump_prepare_time = -1.0
			jump_preparation = 0.0
		else:
			velocity.y = minf(velocity.y, 0.0)
	elif not is_on_floor():
		_jump_prepare_time = -1.0
		velocity.y -= GRAVITY * delta
	else:
		_jump_prepare_time = -1.0
		velocity.y = minf(velocity.y, 0.0)
	if terrain_ready.is_valid():
		var next:=global_position+Vector3(velocity.x,0,velocity.z)*maxf(delta,.20)
		if not bool(terrain_ready.call(next)):
			velocity.x=0;velocity.z=0
	var previous := global_position
	var supported_before := is_on_floor()
	var impact_velocity := velocity.y
	move_and_slide()
	var travelled := Vector2(global_position.x - previous.x, global_position.z - previous.z).length()
	locomotion_speed = travelled / maxf(delta, 0.001)
	if is_on_floor() and not in_water:
		last_safe_position = global_position
	if global_position.y < -15.0 or not Rural.contains_position(global_position,2.0):
		global_position = last_safe_position + Vector3.UP * 0.1
		velocity = Vector3.ZERO
	distance_since_step += travelled if is_on_floor() or swimming else 0.0
	var cadence_contact := distance_since_step > (1.30 if running else 0.93)
	var landing_contact := not supported_before and is_on_floor() and impact_velocity < -1.3 and not swimming
	if cadence_contact or landing_contact:
		distance_since_step = 0.0
	idle_time = idle_time + delta if locomotion_speed < 0.1 else 0.0
	exertion = move_toward(exertion, 1.0 if running and locomotion_speed > 3.0 else 0.0, delta * 0.12)
	if avatar != null and avatar.has_method("update_motion"):
		if avatar.has_method("set_swimming"): avatar.set_swimming(swimming)
		if avatar.has_method("set_jump_preparation"): avatar.set_jump_preparation(jump_preparation)
		var body_facing:=seated_facing if sitting else yaw
		if not sitting and not first_person and Vector2(velocity.x,velocity.z).length()>0.2:
			body_facing=atan2(-velocity.x,-velocity.z)
		# Switch visible arms at actual eye distance, avoiding a floating-arm zoom.
		var close_view:=camera.global_position.distance_to(pivot.global_position)<0.38
		avatar.call("update_motion", delta, velocity, sitting, in_water, is_on_floor(), body_facing, close_view, exertion)
	# Current skin/contact now precedes impact audio and surface response.
	if cadence_contact or landing_contact:
		var strength := clampf(-impact_velocity / 8.0, 0.28, 0.82) if landing_contact else (0.8 if running else 0.42)
		stepped.emit(global_position, &"water" if in_water else &"ground", strength)
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	var smooth := 1.0 - exp(-delta * 14.0)
	pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, smooth)
	pivot.rotation.x = lerpf(pivot.rotation.x, pitch, smooth)
	var head_position:=Basis(Vector3.UP,seated_facing)*Vector3(0,1.23,0.46) if sitting else Vector3(0,1.55,0)
	if swimming: head_position.y=1.32
	pivot.position=pivot.position.lerp(head_position,smooth)
	var desired_length := 0.0 if first_person else (1.84 if indoors else 3.5)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, desired_length, 1.0 - exp(-delta * 9.0))
	if first_person and spring_arm.spring_length < 0.015:
		spring_arm.spring_length = 0.0

func reset_motion() -> void:
	velocity = Vector3.ZERO
	jump_buffer = 0.0
	_jump_prepare_time = -1.0
	jump_preparation = 0.0
	if controls != null:
		controls.reset_input()
