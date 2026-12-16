extends "res://game/village_vehicle.gd"
## «Роҳбалад» route minibus. Uses the production four-patch contact solver
## and its 2.90 m wheelbase; distinct body, weight, inertia, control and entry.
const Coach = preload("res://game/minibus_art.gd")
const SERVICE_MASS := 3180.0
const FORWARD_GOVERNOR := 16.5
const REVERSE_GOVERNOR := 4.0
var _drive_demand := 0.0
var interlocked := false

# Rear passenger doors pull out before sliding rearward along the guide.
# The real collider follows the same transform on host and spectators.
class SlidingDoor extends "res://game/vehicle_door.gd":
	func _travel(progress: float) -> Vector3:
		return Vector3(side*.166*smoothstep(0.0,.22,progress),0,1.041*smoothstep(.16,1.0,progress))

	func _blocked(next_fraction: float) -> bool:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = collider.shape
		query.transform = global_transform * Transform3D(Basis.IDENTITY,_travel(next_fraction)) * collider.transform
		query.collision_mask = 1|2|4|8|16
		var excluded: Array[RID] = [vehicle.get_rid()]
		for door in vehicle.doors: excluded.append(door.leaf.get_rid())
		query.exclude = excluded
		return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

	func _physics_process(delta: float) -> void:
		if vehicle == null: return
		if vehicle.network_authority:
			if auto_close>=0:
				auto_close-=delta
				if auto_close<0: set_open(false)
			var next := move_toward(fraction,1.0 if is_open else 0.0,minf(delta*1.04,.025))
			obstructed = not is_equal_approx(fraction,next) and _blocked(next)
			if not obstructed: fraction = next
		leaf.position = _travel(fraction)

func configure_owned(data: Dictionary, height_function: Callable, climate_model: RefCounted = null) -> void:
	super.configure_owned(data,height_function,climate_model)
	if not data.has("color"): paint_color = Color("e4e7e3")
	set_meta("vehicle_kind","minibus")
	set_meta("variant_name","Роҳбалад")
	set_meta("map_name","Микроавтобус · Роҳбалад")

func _ready() -> void:
	name = vehicle_id if not vehicle_id.is_empty() else "Rohbalad"
	add_to_group("orom_vehicle")
	add_to_group("orom_owned_vehicle")
	set_meta("vehicle_kind","minibus")
	collision_layer = 16
	collision_mask = 1|2|4|8|16
	mass = SERVICE_MASS
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,.076,.108)
	inertia = Vector3(8200,8890,2530)
	continuous_cd = true
	can_sleep = false
	linear_damp = .052
	angular_damp = .78
	var mat := PhysicsMaterial.new()
	mat.friction = .42
	mat.bounce = 0
	physics_material_override = mat
	_add_box(Vector3(0,-.064,.126),Vector3(1.89,.281,5.167))
	_add_box(Vector3(0,.36,-1.681),Vector3(1.942,.478,1.46))
	_add_box(Vector3(0,1.655,.856),Vector3(1.975,.24,3.695))
	_add_box(Vector3(0,.97,-1.127),Vector3(1.826,.667,.112))
	for side in [-1,1]:
		_add_box(Vector3(.976*side,.719,1.948),Vector3(.121,1.65,1.395))
		for z in [-.971,.142]:
			_add_box(Vector3(.976*side,.734,z),Vector3(.095,1.58,.066))
	_load_art()
	_create_audio()
	for visual in find_children("*","MeshInstance3D",true,false):
		_shadow_nodes.append(visual)
		_shadow_modes.append(visual.cast_shadow)
	_previous_position = global_position
	reset_controls()

func _load_art() -> void:
	art = Coach.new().build(self,paint_color)
	for i in 6:
		var title: String = Coach.TITLES[i]
		var kind := &"door" if i<4 else (&"hood" if i==4 else &"tailgate")
		var panel: Node3D = SlidingDoor.new() if i in [2,3] else Door.new()
		panel.name = title+"Mechanism"
		add_child(panel)
		doors.append(panel)
		panel.setup(self,i if i<4 else -1,kind,Coach.PIVOTS[i],_assembly(title))
		if i<4:
			panel.panel_size = Vector3(.079,1.691,1.004)
			panel.panel_center = Vector3(0,.063,.508)
			panel.handle_local = Vector3(.083*panel.side,-.018,.826 if i<2 else .164)
		elif i==4:
			panel.panel_size = Vector3(1.77,.083,1.078)
			panel.panel_center = Vector3(0,-.055,-.537)
			panel.handle_local = Vector3(0,-.077,-1.031)
		else:
			panel.panel_size = Vector3(1.796,1.62,.082)
			panel.panel_center = Vector3(0,-.835,0)
			panel.handle_local = Vector3(0,-1.235,.067)
		panel.collider.shape.size = panel.panel_size
		panel.collider.position = panel.panel_center
		panel.hinge_changed.connect(_panel_moved)
	steering_wheel = _assembly("Steering")
	for title in ["WiperL","WiperR"]: wiper_nodes.append(_assembly(title))
	_create_lights()
	for light in headlights: light.position.z = -2.515
	interior_light.position = Vector3(0,1.422,.783)
	_create_gauges()
	instruments.position = Coach.SHIFT

func seat_transform(index: int) -> Transform3D:
	return super.seat_transform(index).translated_local(Coach.SHIFT)

func get_seat_position(index: int) -> Vector3:
	return super.get_seat_position(index)+global_basis*Coach.SHIFT

func steering_grip_frame() -> Transform3D:
	var grip := super.steering_grip_frame()
	grip.origin = global_transform*Coach.RIM
	return grip

func camera_transform(interior: bool, seat_index := 0) -> Transform3D:
	if interior: return super.camera_transform(true,seat_index).translated_local(Coach.SHIFT)
	# Raise the chase eye along with the roof; retain real obstacle checks.
	var target := global_position+global_basis.y*.91
	var desired := global_transform*Vector3(0,3.33,7.15)
	var ray := PhysicsRayQueryParameters3D.create(target,desired,1|4|16)
	var excluded: Array[RID] = [get_rid()]
	for panel in doors: excluded.append(panel.leaf.get_rid())
	ray.exclude = excluded
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): desired = hit.position+hit.normal*.24
	return Transform3D(Basis.looking_at(target-desired,Vector3.UP),desired)

func reset_controls() -> void:
	_drive_demand = 0.0
	super.reset_controls()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not network_authority: return
	var pedal := throttle
	var steer := steering_input
	var brake := brake_input
	var speed := state.linear_velocity.dot(-state.transform.basis.z)
	# Do not launch with a passenger door open. An obstructed slider
	# remains interlocked until clearance; never force a close through a body.
	interlocked = false
	for door in doors:
		if door.is_open or door.fraction>.002:
			interlocked = true
			break
	if interlocked or not engine_running or streaming_blocked:
		_drive_demand = 0
		throttle = 0
		brake_input = 1
	elif speed*pedal<0 and absf(speed)>.75:
		# The common solver uses full opposite pedal for braking.
		_drive_demand = 0
	elif absf(pedal)<.005 or brake>.02:
		_drive_demand = 0
		throttle = 0
	else:
		if _drive_demand*pedal<0: _drive_demand = 0
		_drive_demand = move_toward(_drive_demand,pedal,state.step*1.46)
		var limit := FORWARD_GOVERNOR if pedal>0 else REVERSE_GOVERNOR
		throttle = _drive_demand*.862*(1.0-smoothstep(limit*.82,limit,absf(speed)))
	steering_input *= lerpf(.89,.62,smoothstep(2.0,13.0,absf(speed)))
	super._integrate_forces(state)
	throttle = pedal
	steering_input = steer
	brake_input = brake

func _update_audio(delta: float) -> void:
	super._update_audio(delta)
	if engine_sound == null or not engine_running or not audio_enabled or _audio_shutting_down or _vehicle_audio_blocked(): return
	# Lower, load-responsive voicing of the existing licensed source, not
	# another playback or a claim to a field recording of a particular engine.
	engine_sound.pitch_scale = clampf(engine_rpm/1380.0,.57,2.72)
	engine_sound.volume_db = -17.7+5.4*absf(_drive_demand)
