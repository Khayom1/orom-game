extends RigidBody3D
## Original full-size 4x4. Four ray-contact suspension/tyre patches apply forces
## at their actual contact points; there is no per-frame velocity/pose driving.
## Physics: metres, seconds, kilograms. Front is local -Z; body origin ~0.65 m
## over level ground. Decorative mirrors use a reflective material, not a feed.
signal board_requested(actor: Node3D, seat_index: int)
signal exit_requested(actor: Node3D, world_position: Vector3)
signal occupancy_changed(seat_index: int, actor: Node3D)
signal radio_requested
signal wildlife_disturbed(at: Vector3, loudness: float, kind: StringName)
signal panel_sound(kind: StringName, position: Vector3)
const Door = preload("res://game/vehicle_door.gd")
const Instruments = preload("res://game/vehicle_instruments.gd")
const Shore = preload("res://game/shore.gd")
const Rural = preload("res://game/rural_layout.gd")
const SuvSuspensionContact = preload("res://game/suv_suspension_contact.gd")
const MODEL_PATH := "res://assets/vehicles/sarband_4x4.glb"
const WHEEL_RADIUS := 0.44
const SPRING_REST := 0.54
const SPRING_TRAVEL := 0.66
const SPRING_RATE := 45000.0
const SPRING_DAMPER := 4400.0
const MAX_FORWARD := 22.0
const MAX_REVERSE := 6.0
const ANCHORS := [Vector3(-1.0,0.18,-1.45),Vector3(1.0,0.18,-1.45),Vector3(-1.0,0.18,1.45),Vector3(1.0,0.18,1.45)]
const SEAT_FEET := [Vector3(-0.49,-0.31,-0.03),Vector3(0.49,-0.31,-0.03),Vector3(-0.49,-0.31,1.06),Vector3(0.49,-0.31,1.06)]
# The authored sit clip moves its pelvis ~0.46 m behind the standing root.
# Offset the visual only; actor, collision, seat, eye and exit anchors stay fixed.
const SEAT_ANIMATION_OFFSET := Vector3(0,0,-0.50)
const DOOR_PIVOTS := [Vector3(-0.988,0.47,-0.88),Vector3(0.988,0.47,-0.88),Vector3(-0.988,0.47,0.31),Vector3(0.988,0.47,0.31),Vector3(0,0.65,-0.92),Vector3(0,1.23,2.18)]
var terrain_height: Callable
var climate: RefCounted
var occupants := {}
var doors: Array[Node3D] = []
var wheels: Array[Node3D] = []
var wheel_spins: Array[float] = [0.0,0.0,0.0,0.0]
var compression: Array[float] = [0.0,0.0,0.0,0.0]
var wheel_contacts: Array[bool] = [false,false,false,false]
var contact_surfaces: Array[StringName] = [&"ground",&"ground",&"ground",&"ground"]
var throttle := 0.0
var steering_input := 0.0
var brake_input := 0.0
var steering_angle := 0.0
var engine_running := false
var lights_on := false
var wipers_on := false
var wetness := 0.0
var rain := 0.0
var speed_mps := 0.0
var engine_rpm := 750.0
var gear := 1
var network_authority := true
var audio_enabled := true
var streaming_blocked := false
var allow_unoccupied_input := false # Isolated physics QA only; shipping requires driver.
var travelled_metres := 0.0
var headlights: Array[SpotLight3D] = []
var interior_light: OmniLight3D
var steering_wheel: Node3D
var wiper_nodes: Array[Node3D] = []
var art: Node3D
var engine_sound: AudioStreamPlayer3D
var tyre_sound: AudioStreamPlayer3D
var effect_sound: AudioStreamPlayer3D
var headlights_material: StandardMaterial3D
var brake_material: StandardMaterial3D
var speed_needle: MeshInstance3D
var rpm_needle: MeshInstance3D
var instruments: Node3D
var _wiper_clock := 0.0
var _use_static_road_jounce := false
var _previous_position := Vector3.ZERO
var _effect_streams := {}
# Application pause and focus are independent. Preserve any original player
# pause rather than mistaking a lifecycle pause for stopped engine playback.
var _audio_application_paused := false
var _audio_application_focused := true
var _audio_pause_restore := {}
var _audio_shutting_down := false
var _lights_clock := 0.0
var _remote_target := Transform3D.IDENTITY
var _remote_valid := false
var _remote_velocity := Vector3.ZERO
var _remote_angular := Vector3.ZERO
var _remote_timer := 0.0
var _tyre_shear: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var _tyre_contact_previous: Array[Vector3] = [Vector3(INF,INF,INF),Vector3(INF,INF,INF),Vector3(INF,INF,INF),Vector3(INF,INF,INF)]
const CONTACT_SHEAR_STIFFNESS := 18000.0 # N/m, low-speed rubber/contact compliance.

func configure(height_function: Callable, climate_model: RefCounted = null) -> void:
	terrain_height = height_function
	climate = climate_model

func _ready() -> void:
	name = "Sarband4x4"
	# Household/wagon subclasses use this base solver but are not retuned.
	_use_static_road_jounce = get_script().resource_path == "res://game/vehicle.gd"
	add_to_group("orom_vehicle")
	collision_layer = 16
	collision_mask = 1 | 2 | 4 | 8 | 16
	mass = 2600.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,-0.08,-0.08)
	inertia = Vector3(5700,6500,1900)
	continuous_cd = true
	can_sleep = false
	linear_damp = 0.04
	angular_damp = 0.65
	var material := PhysicsMaterial.new()
	material.friction = 0.42
	material.bounce = 0.0
	physics_material_override = material
	_add_box(Vector3(0,-0.05,0),Vector3(1.88,0.25,4.58))
	_add_box(Vector3(0,0.46,-1.62),Vector3(1.83,0.48,1.34))
	_add_box(Vector3(0,1.21,0.76),Vector3(1.66,0.14,2.56))
	_add_box(Vector3(0,0.20,1.78),Vector3(1.82,0.42,0.86))
	# Thin pillars, not a solid invisible cabin cube.
	for side in [-1.0,1.0]:
		_add_box(Vector3(side*0.94,0.70,0.31),Vector3(0.10,1.03,0.10))
		_add_box(Vector3(side*0.91,0.73,2.11),Vector3(0.12,1.02,0.13))
	_load_art()
	_create_audio()
	_previous_position = global_position

func _add_box(at: Vector3, dimensions: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	shape.position = at
	add_child(shape)

func _assembly(title: String) -> Node3D:
	return art.find_child(title,true,false) as Node3D if art != null else null

func _load_art() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		push_error("Required original vehicle mesh is missing: "+MODEL_PATH)
		return
	art = (load(MODEL_PATH) as PackedScene).instantiate()
	art.name = "VehicleArt"
	add_child(art)
	var names := ["DoorFL","DoorFR","DoorRL","DoorRR","Hood","Tailgate"]
	for index in names.size():
		var assembly := _assembly(names[index])
		var door := Door.new()
		door.name = names[index]+"Hinge"
		add_child(door)
		doors.append(door)
		door.setup(self,index if index<4 else -1,&"door" if index<4 else (&"hood" if index==4 else &"tailgate"),DOOR_PIVOTS[index],assembly)
		door.hinge_changed.connect(_panel_moved)
	for title in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
		var wheel := _assembly(title)
		if wheel != null:
			wheel.reparent(self,false)
			wheels.append(wheel)
	steering_wheel = _assembly("Steering")
	for title in ["WiperL","WiperR"]:
		var wiper := _assembly(title)
		if wiper != null: wiper_nodes.append(wiper)
	_set_visibility_ranges(art)
	for door in doors: _set_visibility_ranges(door)
	for wheel in wheels: _set_visibility_ranges(wheel)
	_create_lights()
	_create_gauges()

func _set_visibility_ranges(node: Node) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_end = 105.0
		if node.name == "Cabin": node.visibility_range_end = 34.0
		if node.name in ["Cabin","Steering","WiperL","WiperR","FrontLights","RearLights"]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children(): _set_visibility_ranges(child)

func _create_lights() -> void:
	for side in [-1.0,1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(side*0.72,0.42,-2.43)
		spot.rotation.x = deg_to_rad(-5.5)
		spot.light_color = Color("fff3df")
		spot.spot_range = 26.0
		spot.spot_angle = 35.0
		spot.spot_attenuation = 0.8
		spot.light_energy = 2.7
		spot.shadow_enabled = false
		spot.visible = lights_on
		add_child(spot)
		headlights.append(spot)
	interior_light = OmniLight3D.new()
	interior_light.position = Vector3(0,1.08,0.25)
	interior_light.omni_range = 2.2
	interior_light.light_color = Color("ffdfb0")
	interior_light.light_energy = 0.6
	interior_light.visible = false
	add_child(interior_light)
	var front := _assembly("FrontLights") as MeshInstance3D
	if front != null:
		for surface in front.mesh.get_surface_count():
			var old := front.get_active_material(surface) as StandardMaterial3D
			if old != null and old.resource_name == "Clear lamp reflector":
				headlights_material = old.duplicate()
				headlights_material.emission_enabled = true
				headlights_material.emission = Color("fff3df")
				headlights_material.emission_energy_multiplier = 0.0
				front.set_surface_override_material(surface,headlights_material)
	var rear := _assembly("RearLights") as MeshInstance3D
	if rear != null:
		for surface in rear.mesh.get_surface_count():
			var old := rear.get_active_material(surface) as StandardMaterial3D
			if old != null and old.resource_name == "Red lamp":
				brake_material = old.duplicate()
				brake_material.emission_enabled = true
				brake_material.emission = Color("ff1f0d")
				brake_material.emission_energy_multiplier = 0.0
				rear.set_surface_override_material(surface,brake_material)

func _create_gauges() -> void:
	instruments=Instruments.new()
	instruments.name="CalibratedInstruments"
	add_child(instruments)
	speed_needle=instruments.speed_needle
	rpm_needle=instruments.rpm_needle

func is_seat_available(index: int, actor: Node3D = null) -> bool:
	if index<0 or index>3: return false
	if not occupants.has(index): return true
	if not is_instance_valid(occupants[index]):
		occupants.erase(index)
		return true
	return occupants[index] == actor

func seat_of(actor: Node3D) -> int:
	for index in occupants:
		if occupants[index] == actor: return int(index)
	return -1

func movement_speed() -> float:
	return linear_velocity.length() if network_authority else _remote_velocity.length()

func board(actor: Node3D, index: int) -> bool:
	if actor == null or index<0 or index>3 or not is_seat_available(index,actor): return false
	if movement_speed()>1.2: return false
	if actor.global_position.distance_to(get_seat_position(index))>3.4: return false
	var previous := seat_of(actor)
	if previous >= 0: return previous == index
	occupants[index] = actor
	if actor is PhysicsBody3D:
		add_collision_exception_with(actor)
		for door in doors: door.leaf.add_collision_exception_with(actor)
	if index == 0:
		engine_running = true
		brake_input = 1.0
	if index < doors.size(): doors[index].set_open(true,1.8)
	occupancy_changed.emit(index,actor)
	return true

## Trusted host-seat reconciliation only. User requests must call board(), which
## enforces speed/reach/occupancy. A late-joining replica is already observing a
## moving occupied car and must not replay those entry checks or teleport a body.
func assign_network_occupant(actor: Node3D, index: int) -> bool:
	if index<0 or index>3: return false
	var previous: Node3D = occupants.get(index)
	if previous == actor: return true
	if is_instance_valid(previous) and previous is PhysicsBody3D and not previous.get_meta("network_proxy",false):
		remove_collision_exception_with(previous)
		for door in doors: door.leaf.remove_collision_exception_with(previous)
	occupants.erase(index)
	if is_instance_valid(actor):
		var other := seat_of(actor)
		if other>=0 and other!=index: assign_network_occupant(null,other)
		occupants[index] = actor
		if actor is PhysicsBody3D:
			add_collision_exception_with(actor)
			for door in doors: door.leaf.add_collision_exception_with(actor)
	if index==0 and network_authority:
		engine_running = is_instance_valid(actor)
		if not engine_running: reset_controls()
	occupancy_changed.emit(index,actor)
	return true

func seat_transform(index: int) -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY,SEAT_FEET[clampi(index,0,3)])

func get_seat_position(index: int) -> Vector3:
	return global_transform * (SEAT_FEET[clampi(index,0,3)]+Vector3(0,0.52,0.12))

func steering_grip_frame() -> Transform3D:
	# The authored rim is unchanged: its centre is the Steering assembly pivot,
	# its plane is local XY, and the existing steering animation rotates local Z.
	return global_transform*Transform3D(Basis(Vector3.BACK,-steering_angle*9.0),Vector3(-0.49,0.63,-0.48))

func steering_hand_targets() -> Array[Vector3]:
	var frame:=steering_grip_frame()
	var targets:Array[Vector3]=[]
	for side:float in [1.0,-1.0]:
		var radial:=Vector3(side*.16,.075,0).normalized()
		# Place the wrist behind the palmar pad. A wrist directly on the rim
		# leaves the real palm/fingers beyond it, even when arm IK is exact.
		targets.append(frame*(radial*.14+Vector3.BACK*.07))
	return targets

func steering_hand_bases() -> Array[Basis]:
	var frame:=steering_grip_frame()
	var grips:Array[Basis]=[]
	for side:float in [1.0,-1.0]:
		var fingers:=Vector3.FORWARD
		var palm:=Vector3(side*.16,.075,0).normalized()
		# Both imported hands use +X along fingers and +Y toward the palm.
		# Carry the complete orientation with the real rotating wheel frame.
		grips.append(frame.basis*Basis(fingers,palm,fingers.cross(palm)))
	return grips

func _clear_exit(at: Vector3, actor: Node3D) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.74
	capsule.radius = 0.32
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY,at+Vector3.UP*0.9)
	query.collision_mask = 1|2|4|8|16
	query.exclude = [get_rid()]
	if actor is PhysicsBody3D: query.exclude.append(actor.get_rid())
	for door in doors: query.exclude.append(door.leaf.get_rid())
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func safe_exit_position(actor: Node3D, index: int, checkpoint_only:=false) -> Vector3:
	if movement_speed() > 1.2 and not checkpoint_only: return Vector3(INF,INF,INF)
	var seat := clampi(index,0,3)
	var side := -1.0 if seat%2==0 else 1.0
	for offset in [Vector3(side*1.82,0,SEAT_FEET[seat].z),Vector3(side*2.25,0,SEAT_FEET[seat].z+0.7),Vector3(-side*1.82,0,SEAT_FEET[seat].z),Vector3(0,0,3.3)]:
		var at: Vector3 = global_transform * offset
		var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*2.0,at-Vector3.UP*4.0,1)
		ray.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP)<0.65: continue
		at = hit.position + Vector3.UP*0.045
		if terrain_height.is_valid() and float(terrain_height.call(at.x,at.z)) < -0.25: continue
		if _clear_exit(at,actor): return at
	return Vector3(INF,INF,INF)

func request_exit(actor: Node3D) -> bool:
	var index := seat_of(actor)
	if index < 0: return false
	var at := safe_exit_position(actor,index)
	if not at.is_finite(): return false
	doors[index].set_open(true)
	exit_requested.emit(actor,at)
	return true

func leave(actor: Node3D) -> bool:
	var index := seat_of(actor)
	if index<0: return false
	if movement_speed()>1.2: return false
	occupants.erase(index)
	if index==0:
		set_drive_input(0,0,1)
		engine_running = false
	# Root restores actor at the validated exit point before enabling collisions.
	if actor is PhysicsBody3D and not actor.get_meta("network_proxy",false):
		remove_collision_exception_with(actor)
		for door in doors: door.leaf.remove_collision_exception_with(actor)
	occupancy_changed.emit(index,null)
	return true

func camera_transform(interior: bool, seat_index := 0) -> Transform3D:
	var seat := clampi(seat_index,0,3)
	if interior:
		return global_transform * Transform3D(Basis.IDENTITY,SEAT_FEET[seat]+Vector3(0,1.23,-0.07))
	var target := global_position+global_basis.y*0.55
	var desired := global_transform*Vector3(0,2.80,6.25)
	var ray := PhysicsRayQueryParameters3D.create(target,desired,1|4|16)
	ray.exclude = [get_rid()]
	for door in doors: ray.exclude.append(door.leaf.get_rid())
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): desired = hit.position+(hit.normal as Vector3)*0.22
	return Transform3D(Basis.looking_at(target-desired,Vector3.UP),desired)

func set_drive_input(accelerator: float, steer: float, brake: float) -> void:
	throttle = clampf(accelerator,-1.0,1.0) if is_finite(accelerator) else 0.0
	steering_input = clampf(steer,-1.0,1.0) if is_finite(steer) else 0.0
	brake_input = clampf(brake,0.0,1.0) if is_finite(brake) else 1.0

func set_controls(accelerator: float, steer: float, brake: float) -> void:
	set_drive_input(accelerator,steer,brake)

func reset_controls() -> void:
	set_drive_input(0,0,1)

func toggle_lights() -> void:
	lights_on = not lights_on

func toggle_wipers() -> void:
	wipers_on = not wipers_on

func set_weather(wet: float, rainfall: float) -> void:
	wetness = clampf(wet,0.0,1.0)
	rain = clampf(rainfall,0.0,1.0)
	wipers_on = rain > 0.12

func surface_grip(surface: StringName) -> float:
	var coefficient := 0.95
	match surface:
		&"sand": coefficient = 0.65
		&"gravel": coefficient = 0.83
		&"ground": coefficient = 0.78
		&"wood": coefficient = 0.82
		&"water": coefficient = 0.38
	return coefficient * lerpf(1.0,0.77,wetness)

func _contact_shear_force(index: int,contact: Vector3,velocity_at: Vector3,normal: Vector3,forward: Vector3,brake: float,dt: float) -> Vector3:
	# Small, bounded tyre shear settles the remaining force/torque mismatch on
	# uneven contacts. It is a spring force, not an anchored chassis transform.
	# Rolling contacts, missing ground and restored/teleported contacts release
	# it; the final tyre traction circle still limits every returned force.
	var tangent := velocity_at.slide(normal)
	if tangent.length()>.6 or contact.distance_to(_tyre_contact_previous[index])>.4:
		_tyre_shear[index]=Vector3.ZERO
	_tyre_contact_previous[index]=contact
	if tangent.length()>.6:return Vector3.ZERO
	var shear := (_tyre_shear[index]+tangent*dt).slide(normal)
	if brake<.02:shear-=forward*shear.dot(forward)
	_tyre_shear[index]=shear.limit_length(.04)
	return _tyre_shear[index]*CONTACT_SHEAR_STIFFNESS

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not network_authority: return
	var dt := state.step
	var basis := state.transform.basis.orthonormalized()
	var up := basis.y
	var forward := -basis.z
	speed_mps = state.linear_velocity.dot(forward)
	var have_driver := occupants.has(0) and is_instance_valid(occupants[0])
	var active := engine_running and (have_driver or allow_unoccupied_input)
	var pedal := throttle if active else 0.0
	var brake := maxf(brake_input,0.0 if active else 1.0)
	if streaming_blocked: pedal=0.0;brake=1.0
	# Opposite pedal brakes until near rest, then engages reverse. Direction cannot
	# be changed by instantly rewriting velocity or flipping the body transform.
	if absf(speed_mps)>0.75 and signf(pedal)*signf(speed_mps)<0.0:
		brake = maxf(brake,absf(pedal))
		pedal = 0.0
	var max_speed := MAX_FORWARD if pedal>=0.0 else MAX_REVERSE
	var force_total := pedal*9800.0*clampf(1.0-pow(absf(speed_mps)/max_speed,2.0),0.0,1.0)
	var max_angle := lerpf(0.51,0.22,clampf(absf(speed_mps)/20.0,0.0,1.0))
	steering_angle = move_toward(steering_angle,-steering_input*max_angle,dt*1.7)
	if absf(pedal)>0.01: sleeping=false
	for index in 4:
		var anchor: Vector3 = ANCHORS[index]
		var anchor_world := state.transform*anchor
		# People (layer 4) are not road support, even when a network proxy is
		# temporarily interpolated below a tyre. Body exceptions do not affect rays.
		var query := PhysicsRayQueryParameters3D.create(anchor_world,anchor_world-up*(SPRING_TRAVEL+WHEEL_RADIUS),1|16)
		query.exclude = [get_rid()]
		for door in doors: query.exclude.append(door.leaf.get_rid())
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		wheel_contacts[index] = not hit.is_empty() and (hit.normal as Vector3).dot(up)>0.18
		if not wheel_contacts[index]:
			compression[index] = -0.12
			_tyre_shear[index]=Vector3.ZERO
			_tyre_contact_previous[index]=Vector3(INF,INF,INF)
			continue
		var normal: Vector3 = hit.normal
		var contact: Vector3 = hit.position
		var length := clampf(anchor_world.distance_to(contact)-WHEEL_RADIUS,0.08,SPRING_TRAVEL)
		compression[index] = SPRING_REST-length
		var offset := contact-state.transform.origin
		var velocity_at := state.get_velocity_at_local_position(offset)
		var vertical_velocity := velocity_at.dot(up)
		var load := clampf(compression[index]*SPRING_RATE-vertical_velocity*SPRING_DAMPER,0.0,26000.0)
		if _use_static_road_jounce:
			var support := hit.collider as StaticBody3D
			if support != null and not (support is AnimatableBody3D) and (support.collision_layer & 1) != 0 and support.constant_linear_velocity.is_zero_approx() and support.constant_angular_velocity.is_zero_approx():
				load = SuvSuspensionContact.stationary_load(compression[index], velocity_at, up, normal, SPRING_RATE, SPRING_DAMPER, 26000.0)
		state.apply_force(up*load,anchor_world-state.transform.origin)
		var wheel_forward := (basis*(Vector3.FORWARD.rotated(Vector3.UP,steering_angle if index<2 else 0.0))).slide(normal).normalized()
		var wheel_right := wheel_forward.cross(normal).normalized()
		var long_speed := velocity_at.dot(wheel_forward)
		var side_speed := velocity_at.dot(wheel_right)
		var surface: StringName = Rural.surface(contact)
		contact_surfaces[index] = surface
		var traction_limit := load*maxf(up.dot(normal),0.0)*surface_grip(surface)
		var rolling := 120.0 if surface==&"gravel" else (250.0 if surface==&"sand" else 170.0)
		# A velocity-only tyre damper produces no holding force at rest, so a
		# parked car creeps until slip is large enough to balance the slope.
		# Include the patch's gravity/spring imbalance in the static-friction
		# demand. Brakes and the normal-load traction circle still bound it;
		# unsupported tyres apply nothing and an unbraked car can coast.
		var patch_external := state.total_gravity*(mass*.25)+up*load
		var shear := _contact_shear_force(index,contact,velocity_at,normal,wheel_forward,brake,dt)
		var longitudinal := force_total*.25-clampf(long_speed*1200.0,-rolling,rolling)
		var brake_demand := long_speed*mass*.25/maxf(dt,0.001)+patch_external.dot(wheel_forward)+longitudinal+shear.dot(wheel_forward)
		longitudinal -= clampf(brake_demand,-brake*5300.0,brake*5300.0)
		var lateral := -side_speed*mass*1.85-patch_external.dot(wheel_right)-shear.dot(wheel_right)
		var force_pair := Vector2(lateral,longitudinal).limit_length(traction_limit)
		state.apply_force(wheel_right*force_pair.x+wheel_forward*force_pair.y,offset)
		wheel_spins[index] -= long_speed/WHEEL_RADIUS*dt
	# Drag is force-based and quadratic, so high-speed coasting retains inertia.
	state.apply_central_force(-state.linear_velocity*state.linear_velocity.length()*1.2)
	# Conservative axle anti-roll transfers load without an upright lock.
	for axle in [0,2]:
		if wheel_contacts[axle] and wheel_contacts[axle+1]:
			var antiroll := (compression[axle]-compression[axle+1])*9000.0
			state.apply_force(-up*antiroll,basis*ANCHORS[axle])
			state.apply_force(up*antiroll,basis*ANCHORS[axle+1])

func _physics_process(delta: float) -> void:
	if not network_authority and _remote_valid:
		_remote_timer += delta
		# Extrapolation is bounded to 100 ms; a lost peer cannot drive forever.
		var desired := _remote_target
		desired.origin += _remote_velocity*minf(_remote_timer,0.10)
		global_transform = global_transform.interpolate_with(desired,1.0-exp(-delta*14.0))
		speed_mps = _remote_velocity.dot(-global_basis.z)
		for index in 4: wheel_spins[index] -= speed_mps/WHEEL_RADIUS*delta
	_update_visuals(delta)
	_update_audio(delta)
	if _previous_position != Vector3.ZERO:
		travelled_metres += minf(_previous_position.distance_to(global_position),5.0)
	_previous_position = global_position

func _update_visuals(delta: float) -> void:
	for index in wheels.size():
		var wheel := wheels[index]
		wheel.position = ANCHORS[index]-Vector3.UP*(SPRING_REST-compression[index])
		wheel.basis = Basis(Vector3.UP,steering_angle if index<2 else 0.0)*Basis(Vector3.RIGHT,wheel_spins[index])
	if steering_wheel != null: steering_wheel.rotation.z = -steering_angle*9.0
	_wiper_clock += delta*(4.0 if rain>0.65 else 2.3) if wipers_on else 0.0
	for wiper in wiper_nodes:
		wiper.rotation.z = sin(_wiper_clock)*0.82 if wipers_on else move_toward(wiper.rotation.z,0.0,delta*2.2)
	var desired_gear := -1 if speed_mps < -0.3 or throttle<0.0 and speed_mps<0.3 else clampi(1+int(absf(speed_mps)/5.1),1,5)
	gear = desired_gear
	var desired_rpm := 730.0 + absf(speed_mps)*220.0/(float(maxi(1,gear))*0.72)+absf(throttle)*500.0
	engine_rpm = lerpf(engine_rpm,clampf(desired_rpm,700,4800) if engine_running else 0.0,1.0-exp(-delta*4.0))
	for light in headlights: light.visible = lights_on
	if headlights_material != null: headlights_material.emission_energy_multiplier = 2.0 if lights_on else 0.04
	if brake_material != null: brake_material.emission_energy_multiplier = (2.3 if brake_input>0.06 and engine_running else (0.35 if lights_on else 0.0))
	if interior_light != null:
		interior_light.visible = doors.any(func(d: Node3D)->bool: return d.kind==&"door" and d.fraction>0.1)
	if instruments != null: instruments.set_readings(speed_mps,engine_rpm,engine_running,lights_on)

func _create_audio() -> void:
	for stream_name in ["engine","tyres","latch","open","horn"]:
		var path := "res://assets/vehicles/audio/%s.ogg"%stream_name
		if ResourceLoader.exists(path): _effect_streams[stream_name] = load(path)
	engine_sound = _audio_source(Vector3(0,0.15,-1.5),32.0)
	tyre_sound = _audio_source(Vector3(0,-0.20,0),20.0)
	effect_sound = _audio_source(Vector3.ZERO,25.0)
	if _effect_streams.has("engine"):
		engine_sound.stream = _effect_streams.engine
		engine_sound.stream.loop = true
	if _effect_streams.has("tyres"):
		tyre_sound.stream = _effect_streams.tyres
		tyre_sound.stream.loop = true

func _audio_source(at: Vector3, distance: float) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.position = at
	source.max_distance = distance
	source.unit_size = 4.5
	if AudioServer.get_bus_index("Effects")>=0: source.bus = "Effects"
	add_child(source)
	return source

func _update_audio(_delta: float) -> void:
	if engine_sound == null or _audio_shutting_down: return
	if not audio_enabled:
		for output in [engine_sound,tyre_sound,effect_sound]: _stop_audio_player(output)
		return
	if _vehicle_audio_blocked():
		# A spatial play can be pending AudioServer registration until its
		# internal physics tick. Reapply the pause without restarting it.
		_pause_vehicle_audio()
		return
	# Reconcile current eligibility and gain BEFORE releasing our temporary
	# pause. Engine-off/rolling changes cannot revive an obsolete loop.
	if engine_running and engine_sound.stream != null:
		engine_sound.pitch_scale = clampf(engine_rpm/1100.0,0.65,3.5)
		engine_sound.volume_db = -17.0+absf(throttle)*5.0
		if not engine_sound.playing and not engine_sound.has_stream_playback(): engine_sound.play()
	else: _stop_audio_player(engine_sound)
	if absf(speed_mps)>0.6 and wheel_contacts.has(true) and tyre_sound.stream != null:
		tyre_sound.pitch_scale = clampf(absf(speed_mps)/8.0,0.6,1.8)
		tyre_sound.volume_db = -30.0+clampf(absf(speed_mps),0,22)*0.6+wetness*3.0
		if not tyre_sound.playing and not tyre_sound.has_stream_playback(): tyre_sound.play()
	else: _stop_audio_player(tyre_sound)
	_restore_vehicle_audio_pause()

func _vehicle_audio_blocked() -> bool:
	return _audio_application_paused or not _audio_application_focused

func _pause_vehicle_audio() -> void:
	for output in [engine_sound,tyre_sound,effect_sound]:
		if not is_instance_valid(output) or not output.has_stream_playback(): continue
		var id: int = output.get_instance_id()
		if not _audio_pause_restore.has(id): _audio_pause_restore[id] = bool(output.stream_paused)
		output.stream_paused = true

func _restore_vehicle_audio_pause() -> void:
	if _audio_pause_restore.is_empty() or _vehicle_audio_blocked(): return
	for output in [engine_sound,tyre_sound,effect_sound]:
		if not is_instance_valid(output): continue
		var id: int = output.get_instance_id()
		if _audio_pause_restore.has(id) and output.has_stream_playback():
			output.stream_paused = bool(_audio_pause_restore[id])
	_audio_pause_restore.clear()

func _stop_audio_player(output: AudioStreamPlayer3D) -> void:
	if not is_instance_valid(output): return
	_audio_pause_restore.erase(output.get_instance_id())
	# Stopped Vorbis playbacks retire on the mixer thread. Release a native
	# pause before stopping, including during disabled/paused scene teardown.
	output.stream_paused = false
	output.stop()

func _shutdown_vehicle_audio() -> void:
	if _audio_shutting_down: return
	_audio_shutting_down = true
	for output in [engine_sound,tyre_sound,effect_sound]:
		if not is_instance_valid(output): continue
		_stop_audio_player(output)
		output.stream = null
	_audio_pause_restore.clear()
	_effect_streams.clear()

func _panel_moved(kind: StringName, opening: bool) -> void:
	panel_sound.emit(kind,global_position)
	_play_effect("open" if opening else "latch")

func _play_effect(title: String) -> void:
	if _audio_shutting_down or _vehicle_audio_blocked() or not audio_enabled or effect_sound == null or not _effect_streams.has(title): return
	effect_sound.stream = _effect_streams[title]
	effect_sound.volume_db = -16.0
	effect_sound.play()

func honk() -> void:
	_play_effect("horn")
	# Simulation is authoritative even with local sound disabled. Never derive
	# wildlife events from replicated presentation or audio buffer updates.
	if network_authority and is_inside_tree():
		wildlife_disturbed.emit(global_position, 1.0, &"horn")

func telemetry() -> Dictionary:
	return {"speed_mps":speed_mps,"speed_kph":absf(speed_mps)*3.6,"rpm":engine_rpm,"gear":gear,"engine":engine_running,"lights":lights_on,"rain":rain,"wetness":wetness,"contacts":wheel_contacts.duplicate(),"compression":compression.duplicate(),"surfaces":contact_surfaces.duplicate(),"seats":occupants.size(),"travelled_m":travelled_metres,"network_authority":network_authority}

func get_network_state() -> Dictionary:
	var b := global_basis
	var p := global_position
	return {"transform":[b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z,p.x,p.y,p.z],"linear_velocity":[linear_velocity.x,linear_velocity.y,linear_velocity.z],"angular_velocity":[angular_velocity.x,angular_velocity.y,angular_velocity.z],"speed_mps":speed_mps,"speed_kph":absf(speed_mps)*3.6,"doors":doors.map(func(d: Node3D)->float:return d.fraction),"door_targets":doors.map(func(d: Node3D)->bool:return d.is_open),"lights_on":lights_on,"wipers_on":wipers_on,"engine_running":engine_running,"steering_angle":steering_angle,"compression":compression.duplicate()}

func set_network_authority(value: bool) -> void:
	if network_authority == value: return
	network_authority = value
	freeze = not value
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	reset_controls()
	if value:
		_remote_valid = false
		linear_velocity = _remote_velocity
		angular_velocity = _remote_angular

func apply_network_state(snapshot: Dictionary, delta := 0.0) -> void:
	if network_authority: return
	var transform_values: Variant = snapshot.get("transform",[])
	if not transform_values is Array or transform_values.size()!=12: return
	for value in transform_values:
		if not (value is float or value is int) or not is_finite(float(value)): return
	var t: Array = transform_values
	var remote_basis := Basis(Vector3(t[0],t[1],t[2]),Vector3(t[3],t[4],t[5]),Vector3(t[6],t[7],t[8]))
	if absf(remote_basis.determinant())<0.5: return
	_remote_target = Transform3D(remote_basis.orthonormalized(),Vector3(t[9],t[10],t[11]))
	if not Rural.contains_position(_remote_target.origin,4.0): return
	if not _remote_valid or global_position.distance_to(_remote_target.origin)>12.0:
		global_transform = _remote_target
	_remote_valid = true
	_remote_timer = 0.0
	_remote_velocity = _safe_vector(snapshot.get("linear_velocity",[]),45.0)
	_remote_angular = _safe_vector(snapshot.get("angular_velocity",[]),10.0)
	lights_on = bool(snapshot.get("lights_on",false))
	engine_running = bool(snapshot.get("engine_running",false))
	wipers_on = bool(snapshot.get("wipers_on",false))
	steering_angle = clampf(float(snapshot.get("steering_angle",0.0)),-0.6,0.6)
	var fractions: Array = snapshot.get("doors",[])
	var targets: Array = snapshot.get("door_targets",[])
	for index in mini(doors.size(),fractions.size()):
		doors[index].fraction = clampf(float(fractions[index]),0.0,1.0)
		if index<targets.size(): doors[index].is_open = bool(targets[index])
	var remote_compression: Array = snapshot.get("compression",[])
	for index in mini(4,remote_compression.size()): compression[index] = clampf(float(remote_compression[index]),-0.12,0.46)
	if delta>0.0: _update_visuals(delta)

func _safe_vector(value: Variant, limit: float) -> Vector3:
	if not value is Array or value.size()!=3: return Vector3.ZERO
	for number in value:
		if not (number is int or number is float) or not is_finite(float(number)): return Vector3.ZERO
	return Vector3(value[0],value[1],value[2]).limit_length(limit)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: reset_controls()
	if what == NOTIFICATION_EXIT_TREE:
		_shutdown_vehicle_audio()
		return
	if _audio_shutting_down: return
	match what:
		NOTIFICATION_APPLICATION_PAUSED: _audio_application_paused = true
		NOTIFICATION_APPLICATION_RESUMED: _audio_application_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT: _audio_application_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN: _audio_application_focused = true
		_: return
	if _vehicle_audio_blocked(): _pause_vehicle_audio()
	else: _update_audio(0.0)
