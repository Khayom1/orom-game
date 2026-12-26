extends CharacterBody3D
const Rural=preload("res://game/rural_layout.gd")
const SwimMotion=preload("res://game/swim_motion.gd")
const SoloCargoContact=preload("res://game/yozgand/props/solo_cargo_contact.gd")
const GroundStep=preload("res://game/yozgand/ground_step.gd")
const CrouchMotion=preload("res://game/yozgand/crouch_motion.gd")
## Feet-origin body. All movement goes through Godot's physics solver.
signal stepped(at: Vector3, surface: StringName, intensity: float)
signal posture_changed(sitting: bool)

const WALK_SPEED := 2.35
const RUN_SPEED := 4.70
# Use the same gravity setting as the native rigid-body world.
# 3.25 m/s gives an approximately half-metre standing jump at 9.81 m/s².
var gravity_m_s2:float=float(ProjectSettings.get_setting("physics/3d/default_gravity",9.81))
const JUMP_SPEED := 3.25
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
var water_bed_height: Callable
var water_height: Callable
var swim_motion := SwimMotion.new()
var _previous_stroke_phase := 0.0
# Opt-in for the active Solo district only; remote, coast and ordinary water
# locomotion keep their existing controls. All response uses existing solver
# contacts. No extra rays, contact bodies, timer nodes or map-wide simulation.
var district_ground_motion := false
var _ground_step:GroundStep
var _crouch:CrouchMotion
var footing_surface_at: Callable
var footing_damp_at: Callable
var footing_kind: StringName = &"ground"
var _footing_at := Vector3.INF
var _footing_wait := 0.0
var landing_recovery := 0.0
# After automatic recovery, the solver's previous floor belongs to the old
# pose. Wait for fresh contact before arming jump grace or reporting footsteps.
var _await_recovery_floor := false
var manual_drop_active:=false
var water_level := -INF
var terrain_ready: Callable
var playable_position: Callable
var playable_floor: Callable
var last_safe_position := Vector3(0, 1, 7)
var collision_shape: CollisionShape3D
var _standing_height := 1.74
# Resolve a pinch at walking speed, never by changing collision layers or position.
var _pinch_time := 0.
var _pinch_contacts := 0
var _pinch_heading := Vector3.ZERO
var _pinch_escape := Vector3.ZERO
var _pinch_left := 0.
var _pinch_retry := 0.
var _portal_hold := 0.
var _portal_stationary := 0.
var _portal_probe_wait := 0.
var _portal_probe:PhysicsShapeQueryParameters3D
var _pinch_hit:KinematicCollision3D

func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1 | 4 | 16
	if district_ground_motion:collision_mask |= SoloCargoContact.LAYER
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
	# The first avatar tick runs before SpringArm applies its camera offset.
	# Start at the intended distance so that tick cannot expose FP-only arms.
	camera.position.z = spring_arm.spring_length
	camera.current = true

func request_jump() -> void:
	if manual_drop_active:return
	if request_crouch_stand():return
	if not enabled or swimming:
		return
	if sitting:
		stand_up()
	jump_buffer = 0.15

func request_swim_depth() -> void:
	if enabled and district_ground_motion and swimming and not sitting:
		swim_motion.toggle_dive()

func crouch_weight()->float:
	return _crouch.weight() if _crouch!=null else 0.

func crouch_active()->bool:
	return _crouch!=null and _crouch.lower()

func request_crouch_stand()->bool:
	if not crouch_active():return false
	_crouch.wants_low=false
	return true

func toggle_crouch_walk()->bool:
	if not district_ground_motion or not enabled or sitting or in_water or swimming or _await_recovery_floor:return false
	if crouch_active() and _crouch.wants_low:return request_crouch_stand()
	if not is_on_floor():return false
	if _crouch==null:_crouch=CrouchMotion.new()
	_crouch.wants_low=true
	return true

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
		_reset_pinch()
		if _crouch!=null and _crouch.lower() and collision_shape.disabled:
			_crouch.reset()
			(collision_shape.shape as CapsuleShape3D).height=_standing_height
			collision_shape.position.y=_standing_height*.5
			if avatar!=null and avatar.has_method("set_crouch_walk_pose"):avatar.set_crouch_walk_pose(0.)
		velocity = Vector3.ZERO
		if swim_motion.dive_enabled:swim_motion.reset_dive()
		if district_ground_motion:_clear_land_state()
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
	if manual_drop_active:
		movement=Vector2.ZERO
		running=false
		jump_buffer=0.
	if sitting and movement.length() > 0.18:
		stand_up()
	var ground_provider:=water_bed_height if water_bed_height.is_valid() else terrain_height
	var ground_y: float = global_position.y
	# walk_height can describe a bridge deck above a person walking beneath it.
	# Actual feet support wins once the physics solver confirms ground contact.
	if not is_on_floor() and ground_provider.is_valid():
		ground_y=ground_provider.call(global_position.x,global_position.z)
	water_level=water_surface_at(global_position.x,global_position.z)
	swim_motion.sample(water_level,ground_y,global_position.y)
	in_water = swim_motion.in_water
	swimming = swim_motion.active
	var height_now:=_standing_height
	var folded:=0.
	if _crouch!=null:
		if in_water or swimming or sitting:_crouch.wants_low=false
		var body_capsule:=collision_shape.shape as CapsuleShape3D
		_crouch.tick(self,body_capsule,_standing_height,delta)
		height_now=body_capsule.height
		folded=_crouch.weight()
		if _crouch.lower():running=false
	coyote_time = 0.12 if is_on_floor() and not _await_recovery_floor else maxf(0.0, coyote_time - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)
	var direction := Basis(Vector3.UP, yaw) * Vector3(movement.x, 0.0, movement.y)
	var speed: float = controls.travel_speed(WALK_SPEED, RUN_SPEED) if controls != null else 0.0
	if in_water:
		speed = movement.length() * (1.8 if swimming else 1.45)
		if swim_motion.dive_enabled and swim_motion.dive_weight>0.:
			speed=lerpf(speed,movement.length()*1.38,swim_motion.dive_weight)
	if folded>0. and controls!=null:
		var slow:float=controls.travel_speed(WALK_SPEED*CrouchMotion.PACE,WALK_SPEED*CrouchMotion.PACE)
		speed=lerpf(speed,slow,folded)
	if sitting:
		direction = Vector3.ZERO
	var acceleration := 14.0 if is_on_floor() else 6.0
	var target := direction.normalized() * speed
	var horizontal := Vector2(velocity.x, velocity.z)
	if district_ground_motion and not in_water and not sitting:
		horizontal = _land_horizontal(horizontal, Vector2(target.x,target.z), delta)
	else:
		horizontal = horizontal.move_toward(Vector2(target.x,target.z), acceleration * delta)
		if district_ground_motion:
			_clear_land_state()
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	swim_motion.advance(delta,horizontal.length())
	# Use the same smoothed body heading as the skin, including during a turn.
	var anticipated_facing:=seated_facing if sitting else yaw
	if not sitting and not first_person and horizontal.length()>.2:
		anticipated_facing=atan2(-velocity.x,-velocity.z)
	var physical_facing:=anticipated_facing
	if avatar!=null:
		physical_facing=lerp_angle(avatar.rotation.y,anticipated_facing+PI,1.0-exp(-minf(delta,.25)*13.0))-PI
	var capsule_pose:Transform3D=swim_motion.capsule_transform(height_now,physical_facing)
	if collision_shape.transform!=capsule_pose:
		collision_shape.transform=capsule_pose
	floor_snap_length=0.0 if swimming else .4
	jump_preparation = 0.0
	if swimming:
		_jump_prepare_time = -1.0
		jump_buffer = 0.0
		velocity.y = swim_motion.buoyant_velocity(delta,global_position.y,velocity.y)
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
		velocity.y -= gravity_m_s2 * delta
	else:
		_jump_prepare_time = -1.0
		velocity.y = minf(velocity.y, 0.0)
	if (velocity.x!=0.0 or velocity.z!=0.0) and terrain_ready.is_valid():
		var next:=global_position+Vector3(velocity.x,0,velocity.z)*maxf(delta,.20)
		if not bool(terrain_ready.call(next)):
			velocity.x=0;velocity.z=0
	var previous := global_position
	var supported_before := is_on_floor()
	var impact_velocity := velocity.y
	var step_lift := false
	if district_ground_motion and supported_before and not _await_recovery_floor and not sitting and not in_water and jump_buffer<=0. and velocity.y<=0. and movement.length_squared()>.01 and is_on_wall():
		if _ground_step==null:_ground_step=GroundStep.new()
		var step_move:=_ground_step.try_lift(self,Vector3(velocity.x,0.,velocity.z)*delta,(collision_shape.shape as CapsuleShape3D).radius)
		step_lift=step_move!=Vector3.ZERO
		if step_lift:
			velocity.x=step_move.x/delta
			velocity.z=step_move.z/delta
	var pinch_ok := district_ground_motion and supported_before and not _await_recovery_floor and not sitting and not in_water and not step_lift and jump_buffer<=0. and velocity.y<=0. and speed>.35
	if pinch_ok:
		var wish:=direction.normalized()
		var nudge := _pinch_motion(wish,delta)
		if nudge==Vector3.ZERO:nudge=_portal_motion(wish,delta)
		if nudge!=Vector3.ZERO:
			velocity.x=nudge.x
			velocity.z=nudge.z
	else:
		_reset_pinch()
	move_and_slide()
	if pinch_ok and is_on_floor():
		_sample_pinch(previous, delta)
	if step_lift:
		if not is_on_floor():apply_floor_snap()
		# Keep the first camera update at the old eye height, then ease naturally.
		pivot.position.y-=maxf(0.,global_position.y-previous.y)
	if district_ground_motion and not _await_recovery_floor and supported_before and is_on_floor() and not in_water and not sitting:
		SoloCargoContact.push_grounded(self,target,delta)
	# A small curb or ordinary jump is not a heavy landing. Briefly reduce
	# drive after a larger fall; do not lock input or synthesize camera shake.
	if district_ground_motion and not _await_recovery_floor and not supported_before and is_on_floor() and not in_water and not sitting:
		landing_recovery = .24 * smoothstep(6.2,11.,-impact_velocity)
	var travelled := Vector2(global_position.x - previous.x, global_position.z - previous.z).length()
	locomotion_speed = travelled / maxf(delta, 0.001)
	var restricted_visit := playable_position.is_valid()
	var in_bounds := bool(playable_position.call(global_position)) if restricted_visit else Rural.contains_position(global_position, 2.0)
	# An out-of-bounds ledge is never a valid recovery point in an isolated visit.
	var bottom := -15.0
	if playable_floor.is_valid():
		var floor_at := float(playable_floor.call(global_position.x, global_position.z))
		if is_finite(floor_at):
			bottom = floor_at - 14.0
	var invalid_pose := global_position.y < bottom or not in_bounds
	# Contacts may exist on collision outside the playable bounds or on a
	# retained slab beneath the playable floor. Never promote such a pose
	# to a checkpoint, in Solo, LAN, or the original free-walk world.
	if is_on_floor() and not in_water and not invalid_pose:
		last_safe_position = global_position
	if invalid_pose:
		manual_drop_active=false
		_reset_pinch()
		global_position = last_safe_position + Vector3.UP * 0.1
		reset_physics_interpolation()
		velocity = Vector3.ZERO
		# This correction is not a stride, jump or landing. Keep held input
		# and the original recovery destination; only discard transient state.
		coyote_time=0.;jump_buffer=0.;_jump_prepare_time=-1.;jump_preparation=0.
		locomotion_speed=0.;distance_since_step=0.
		_clear_land_state()
		if swim_motion.dive_enabled:swim_motion.reset_dive()
		if _crouch!=null:_crouch.wants_low=false
		_await_recovery_floor=true
		_update_camera(delta)
		return
	# The first tick after a manual relocation still has old floor history.
	# Once airborne, allow the authentic falling/landing animation and impact.
	if manual_drop_active:
		if not is_on_floor():_await_recovery_floor=false
		elif not supported_before:manual_drop_active=false
	var reacquiring := _await_recovery_floor
	if reacquiring and is_on_floor():_await_recovery_floor=false
	# Releasing a run lowers the stride threshold. A partially completed
	# stride must not become an airborne step, a seated step or a swim stroke.
	var supported_step := not reacquiring and is_on_floor() and not swimming and not sitting
	var sprint_step := running and not in_water
	if supported_step:
		distance_since_step += travelled
	else:
		distance_since_step = 0.0
	var cadence_contact := supported_step and travelled > 0.0 and distance_since_step > (1.30 if sprint_step else 0.93)
	var landing_contact := supported_step and not supported_before and impact_velocity < -1.3
	if cadence_contact or landing_contact:
		distance_since_step = 0.0
	idle_time = idle_time + delta if locomotion_speed < 0.1 else 0.0
	exertion = move_toward(exertion, 1.0 if running and locomotion_speed > 3.0 else 0.0, delta * 0.12)
	if avatar != null and avatar.has_method("update_motion"):
		if avatar.has_method("set_swimming"): avatar.set_swimming(swimming)
		if avatar.has_method("set_swim_motion"):avatar.set_swim_motion(swim_motion.weight,swim_motion.glide)
		if avatar.has_method("set_jump_preparation"): avatar.set_jump_preparation(jump_preparation)
		if avatar.has_method("set_crouch_walk_pose"):avatar.set_crouch_walk_pose(folded*(1.-swim_motion.weight) if not sitting else 0.)
		var body_facing:=seated_facing if sitting else yaw
		if not sitting and not first_person and Vector2(velocity.x,velocity.z).length()>0.2:
			body_facing=atan2(-velocity.x,-velocity.z)
		# Switch visible arms at actual eye distance, avoiding a floating-arm zoom.
		var close_view:=camera.global_position.distance_to(pivot.global_position)<0.38
		var visual_motion:=velocity
		if is_on_floor() and not in_water and not sitting and folded<.01:
			# move_and_slide may have stopped an intended stride at a wall.
			# Never spend that untravelled distance in the skin's gait.
			var actual:=get_real_velocity()-get_platform_velocity()
			visual_motion.x=actual.x
			visual_motion.z=actual.z
		avatar.call("update_motion", delta, visual_motion, sitting, in_water, is_on_floor(), body_facing, close_view, exertion)
		var post_animation_capsule:Transform3D=swim_motion.capsule_transform(height_now,avatar.rotation.y-PI)
		if collision_shape.transform!=post_animation_capsule:
			collision_shape.transform=post_animation_capsule
		if swim_motion.dive_enabled:_observe_dive_air(delta)
		_water_stroke_contact()
	# Current skin/contact now precedes impact audio and surface response.
	if cadence_contact or landing_contact:
		# Movement sampled the start of this tick. Use the actual supported
		# endpoint and SwimMotion's 8 cm wading threshold for the contact only.
		var wet := water_surface_at(global_position.x, global_position.z) > global_position.y + 0.08
		var strength := clampf(-impact_velocity / 8.0, 0.28, 0.82) if landing_contact else (0.8 if sprint_step and not wet else 0.42)
		stepped.emit(global_position, &"water" if wet else &"ground", strength)
	_update_camera(delta)

func _reset_pinch()->void:
	_pinch_time=0.;_pinch_contacts=0;_pinch_left=0.;_pinch_retry=0.;_pinch_heading=Vector3.ZERO
	_portal_hold=0.;_portal_stationary=0.;_portal_probe_wait=0.

func _sample_pinch(previous:Vector3, dt:float)->void:
	var travelled:=Vector2(global_position.x-previous.x,global_position.z-previous.z).length()
	_portal_stationary=0. if travelled>.10*dt+0.003 else _portal_stationary+dt
	if travelled>.10*dt+0.003:
		_pinch_time=0.;_pinch_contacts=0
		_pinch_left=maxf(0.,_pinch_left-travelled)
		return
	if _pinch_left>0.:
		_pinch_left=0.
	for i in get_slide_collision_count():
		var collision:=get_slide_collision(i)
		for j in collision.get_collision_count():
			if absf(collision.get_normal(j).y)>.45:continue
			var other:=collision.get_collider(j) as CollisionObject3D
			if is_instance_valid(other):
				_pinch_contacts|=other.collision_layer&(1|16)
	if not is_on_wall():
		_pinch_time=0.;_pinch_contacts=0
		return
	_pinch_time+=dt

func _pinch_motion(wish:Vector3,dt:float)->Vector3:
	if _pinch_heading!=Vector3.ZERO and _pinch_heading.dot(wish)<.75:
		_pinch_left=0.;_pinch_time=0.;_pinch_contacts=0;_portal_hold=0.;_portal_stationary=0.
	_pinch_heading=wish
	_pinch_retry=maxf(0.,_pinch_retry-dt)
	# Try only after a real stationary wall+car pinch; ordinary walls and curbs
	# remain under the player's input with no extra casts.
	if _pinch_left<=0. and _pinch_time>=.25 and _pinch_contacts==(1|16) and _pinch_retry<=0.:
		_pinch_retry=.36
		var choice:=Vector3.ZERO
		var score:=-INF
		for angle:float in [45.,-45.,75.,-75.,105.,-105.,135.,-135.,180.]:
			var heading:=wish.rotated(Vector3.UP,deg_to_rad(angle))
			var reach:=.56 if absf(angle)<=105. else .43
			if not _pinch_clear(heading*reach):continue
			var candidate:=heading.dot(wish)
			if candidate>score:
				score=candidate;choice=heading;_pinch_left=reach
		if choice==Vector3.ZERO:return Vector3.ZERO
		_pinch_escape=choice
	if _pinch_left<=0.:return Vector3.ZERO
	var advance:=minf(_pinch_left,1.15*dt)
	if not _pinch_clear(_pinch_escape*advance):
		_pinch_left=0.
		return Vector3.ZERO
	return _pinch_escape*(advance/dt)

func _portal_motion(wish:Vector3,dt:float)->Vector3:
	_portal_hold=maxf(0.,_portal_hold-dt)
	_portal_probe_wait=maxf(0.,_portal_probe_wait-dt)
	if _portal_stationary<.20 and _portal_hold<=0.:return Vector3.ZERO
	if is_on_wall():
		for i in get_slide_collision_count():
			var hit:=get_slide_collision(i)
			for j in hit.get_collision_count():
				if absf(hit.get_normal(j).y)>.50:continue
				var guided:=_portal_step(hit.get_collider(j),hit.get_collider_shape(j),wish,dt)
				if guided!=Vector3.ZERO:return guided
	# A capsule wedged at the intersection of the floor and this jamb may
	# report only floor contacts in Godot. Verify neighboring geometry once
	# a real movement stall is measured, never merely because a wall is near.
	if _portal_probe_wait>0.:return Vector3.ZERO
	_portal_probe_wait=.14
	var marked_floor:=false
	for i in get_slide_collision_count():
		var hit:=get_slide_collision(i)
		for j in hit.get_collision_count():
			var support:=hit.get_collider(j) as StaticBody3D
			if hit.get_normal(j).y>.76 and is_instance_valid(support) and is_instance_valid(support.get_parent()) and support.get_parent().has_method(&"walkable_portal_hint"):
				marked_floor=true;break
		if marked_floor:break
	if not marked_floor:
		# Terrain can supply the support at the authored slab seam. Only
		# permit the fallback inside the same streamed, registered house.
		for entry in get_tree().get_nodes_in_group(&"orom_marked_house_passages"):
			var home:=entry as Node3D
			if not is_instance_valid(home) or home.get_world_3d()!=get_world_3d():continue
			var at:=home.to_local(global_position)
			if absf(at.x)<7. and absf(at.z)<7. and at.y>=-.18 and at.y<3.34:
				marked_floor=true;break
	if not marked_floor:return Vector3.ZERO
	if _portal_probe==null:
		_portal_probe=PhysicsShapeQueryParameters3D.new()
		var sphere:=SphereShape3D.new();sphere.radius=.41
		_portal_probe.shape=sphere
		_portal_probe.collision_mask=1
	_portal_probe.transform.origin=global_position+Vector3.UP*.69+wish*.025
	for found:Dictionary in get_world_3d().direct_space_state.intersect_shape(_portal_probe,5):
		var wall:=found.collider as StaticBody3D
		if not is_instance_valid(wall) or not is_instance_valid(wall.get_parent()) or not wall.get_parent().has_method(&"walkable_portal_hint"):continue
		var shape:=wall.shape_owner_get_owner(wall.shape_find_owner(int(found.shape)))
		var guided:=_portal_step(wall,shape,wish,dt)
		if guided!=Vector3.ZERO:
			_portal_probe_wait=0.
			return guided
	return Vector3.ZERO

func _portal_step(body:Object,part:Object,wish:Vector3,dt:float)->Vector3:
	var wall:=body as StaticBody3D
	var shape:=part as Node
	if not is_instance_valid(wall) or wall is AnimatableBody3D or not is_instance_valid(shape):return Vector3.ZERO
	var home:=wall.get_parent()
	if not is_instance_valid(home) or not home.has_method(&"walkable_portal_hint"):return Vector3.ZERO
	var heading:Vector3=home.walkable_portal_hint(shape,global_position,wish)
	if heading==Vector3.ZERO:return Vector3.ZERO
	heading.y=0.
	var step:=heading.normalized()*.87*dt
	if not _pinch_clear(step,shape):
		# A parallel sweep can still touch the face when the capsule sits
		# flush against timber. First take a small step away from that
		# face; still test the full capsule and reachable supporting floor.
		var through:=wish-heading*wish.dot(heading)
		step=(heading.normalized()-through.normalized()*.55).normalized()*.87*dt
		if not _pinch_clear(step,shape):return Vector3.ZERO
	_portal_hold=.15
	return step/dt

func _pinch_clear(offset:Vector3,jamb:Node=null)->bool:
	var here:=global_transform
	if terrain_ready.is_valid() and not bool(terrain_ready.call(here.origin+offset)):return false
	if playable_position.is_valid() and not bool(playable_position.call(here.origin+offset)):return false
	# Whole capsule horizontal sweep and endpoint support. Walls, rails and
	# vehicles all keep their collision; no jump, floor hole, or roadside fall.
	if _pinch_hit==null:_pinch_hit=KinematicCollision3D.new()
	if test_move(here,offset,_pinch_hit,.002):
		if not is_instance_valid(jamb) or _pinch_hit.get_depth()>.003:return false
		for j in _pinch_hit.get_collision_count():
			var normal:=_pinch_hit.get_normal(j)
			if normal.y<.76 and _pinch_hit.get_collider_shape(j)!=jamb:return false
			if normal.dot(offset.normalized())<-.005:return false
		# Only a skin-level tangent contact may be due to coplanar support.
		# Confirm a second full sweep 2 mm above the floor and still walk
		# with the unswitched character solver from the original feet.
		var skin_start:=here
		skin_start.origin.y+=.002
		if test_move(skin_start,offset,null,.001):return false
	here.origin+=offset+Vector3.UP*.065
	return test_move(here,Vector3.DOWN*.215,_pinch_hit,.001) and _pinch_hit.get_normal().y>.77

func _observe_dive_air(delta:float) -> void:
	# Check the actual animated eyes against the bounded water at their own
	# X/Z; a prone head can already be outside as the feet pass a ramp edge.
	var under:=false
	if swim_motion.diving or swim_motion.dive_weight>.02:
		var eye:Vector3=avatar.head_position_world()+Vector3.UP*.065
		var h:=water_surface_at(eye.x,eye.z)
		under=is_finite(h) and h>eye.y+.035
	swim_motion.observe_dive_air(delta,under)

func _water_stroke_contact() -> void:
	if avatar==null or not avatar.get("swim_pose") is RefCounted:return
	var phase:float=avatar.swim_pose.phase
	var crossed:=_previous_stroke_phase<.40 and phase>=.40
	_previous_stroke_phase=phase
	if not swimming or swim_motion.weight<.5 or not crossed or swim_motion.dive_head_under:return
	var rig:Skeleton3D=avatar.skeleton
	for side in ["L","R"]:
		if side=="R" and (avatar._carrying or avatar.action_name in ["pickup","place","throw"]):continue
		var index:=rig.find_bone("Bip01 "+side+" Hand")
		if index<0:continue
		var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(index).origin
		var local_surface:=water_surface_at(hand.x,hand.z)
		if is_finite(local_surface) and absf(hand.y-local_surface)<.32:
			stepped.emit(Vector3(hand.x,local_surface,hand.z),&"water",lerpf(.13,.28,swim_motion.glide))

func _update_camera(delta: float) -> void:
	var smooth := 1.0 - exp(-delta * 14.0)
	pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, smooth)
	pivot.rotation.x = lerpf(pivot.rotation.x, pitch, smooth)
	var head_position:=Basis(Vector3.UP,seated_facing)*Vector3(0,1.23,0.46) if sitting else Vector3(0,1.55,0)
	if swim_motion.weight>.01 and avatar!=null and avatar.has_method("head_position_world"):
		# The evaluated head follows the physical hip pitch. Both the vertical
		# eye clearance and its forward offset matter in prone swimming.
		var eye:Vector3=to_local(avatar.head_position_world()+Vector3.UP*.065)
		head_position=head_position.lerp(eye,swim_motion.weight)
	var folded:=crouch_weight()
	if folded>0. and swim_motion.weight<.01 and not sitting:
		# Do not inherit foot-yaw or head bob in first person. Ease the upright
		# eye datum by the same amount as the evaluated pelvis.
		head_position.y-=.405*folded
	pivot.position=pivot.position.lerp(head_position,smooth)
	var desired_length := 0.0 if first_person else (1.84 if indoors else 3.5)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, desired_length, 1.0 - exp(-delta * 9.0))
	if first_person and spring_arm.spring_length < 0.015:
		spring_arm.spring_length = 0.0

func _clear_land_state() -> void:
	_footing_wait=0.
	_footing_at=Vector3.INF
	footing_kind=&"ground"
	landing_recovery=0.

func _land_horizontal(current:Vector2, target:Vector2, dt:float) -> Vector2:
	if not is_on_floor():
		_footing_at=Vector3.INF
		_footing_wait=0.
		footing_kind=&"ground"
		landing_recovery=0.
		# Releasing the stick in mid-flight must not apply the ground brakes.
		return current.move_toward(target, (.12 if target.is_zero_approx() else 2.4)*dt)
	_footing_wait=maxf(0.,_footing_wait-dt)
	landing_recovery=maxf(0.,landing_recovery-dt)
	if target.is_zero_approx() and current.is_zero_approx():return Vector2.ZERO
	# Ask the same authored map classifier used by footsteps, but never on
	# every frame or at rest. It classifies roads/earth/fields/indoor slabs.
	if footing_surface_at.is_valid() and _footing_wait<=0. and global_position.distance_squared_to(_footing_at)>=1.0:
		footing_kind=footing_surface_at.call(global_position)
		_footing_at=global_position
		_footing_wait=.5
	var grip:=1.0
	match footing_kind:
		&"gravel":grip=.72
		&"earth",&"damp_earth":grip=.83
		&"grass":grip=.88
		&"rug":grip=1.04
	# Film here is only a shoe-width across. The ordinary coarse material
	# cache would miss a complete crossing; this separate exact-foot query
	# rejects the rest of the district with one cached rectangle, no ray.
	if footing_damp_at.is_valid():
		var damp:=clampf(float(footing_damp_at.call(global_position)),0.,1.)
		grip*=lerpf(1.,.76,damp)
	var goal_dir:=current.normalized() if target.is_zero_approx() else target.normalized()
	var normal:=get_floor_normal()
	# Up the grade is opposite the horizontal component of its true normal.
	var grade:=clampf(-Vector2(normal.x,normal.z).dot(goal_dir)/maxf(normal.y,.3),-1.,1.)
	var pace:=clampf(1.-grade*(.43 if grade>0. else .10),.62,1.075)
	var brake:=target.is_zero_approx() or target.dot(current)<0.
	var effort:=(15.5 if brake else 14.)*grip
	if brake:effort*=clampf(1.+grade*.28,.74,1.26)
	var absorbed:=clampf(landing_recovery/.24,0.,1.)
	return current.move_toward(target*pace*(1.-.16*absorbed),effort*(1.-.38*absorbed)*dt)

## The caller must already have verified the entire native collision corridor.
## Only the recovery itself relocates the actor; the descent uses gravity,
## move_and_slide, normal landing response and the actual character skeleton.
func begin_manual_drop(landing:Vector3)->bool:
	if not enabled or manual_drop_active or not landing.is_finite():return false
	stand_up()
	reset_motion()
	coyote_time=0.
	_await_recovery_floor=true
	manual_drop_active=true
	last_safe_position=landing
	global_position=landing+Vector3.UP*10.
	reset_physics_interpolation()
	return true

func reset_motion() -> void:
	_reset_pinch()
	if _crouch!=null:_crouch.wants_low=false
	_clear_land_state()
	if swim_motion.dive_enabled:swim_motion.reset_dive()
	velocity = Vector3.ZERO
	distance_since_step = 0.0
	jump_buffer = 0.0
	_jump_prepare_time = -1.0
	jump_preparation = 0.0
	if controls != null:
		controls.reset_input()
