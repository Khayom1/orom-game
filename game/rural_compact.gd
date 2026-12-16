extends "res://game/village_vehicle.gd"
## Four-seat family cars. Same ownership/door/seat wire contract; no authority
## over placement or saves. Set kind before adding this body to the scene tree.
const Body = preload("res://game/rural_compact_body.gd")
const FrontDrive = preload("res://game/compact_traction_split.gd")
const PALETTE := [Color("eeeae1"),Color("aaaeb0"),Color("71787e"),Color("273c56"),Color("252a30"),Color("c6b698")]
const REST := .446
const DROOP := .108
const SEATS := [Vector3(-.39,-.368,-.054),Vector3(.39,-.368,-.054),
	Vector3(-.39,-.368,.77),Vector3(.39,-.368,.77)]
var kind := ""
var _small := false
var _radius := .315
var _front := -2.12
var _rear := 2.17
var _roof := .998
var _span := .966
var _axles: Array[Vector3] = []
var _pivots: Array[Vector3] = []
var _cast := PhysicsRayQueryParameters3D.new()
# Allocated once per compact; the original per-wheel path remains in use
# outside the narrow drive window, including parked/streamed entries.
var _contact_ahead := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _contact_side := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _contact_offset := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _contact_tire := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _compact_bias := 0.0

func configure_owned(data: Dictionary, height_function: Callable, climate_model: RefCounted = null) -> void:
	super.configure_owned(data,height_function,climate_model)
	kind = str(data.get("kind",""))
	_small = kind=="hatchback"
	set_meta("vehicle_kind",kind)
	set_meta("map_name","«Лола» · хетчбек" if _small else "«Сафо» · седан")
	# Restrict the shared mesh cache to a finite factory palette. Never use
	# identifiers, network-provided colours or saved bytes as cache keys.
	var requested: Color = data.get("color",PALETTE[1 if _small else 0])
	paint_color = PALETTE[1 if _small else 0]
	var best := INF
	for swatch: Color in PALETTE:
		var diff := Vector3(swatch.r-requested.r,swatch.g-requested.g,swatch.b-requested.b).length_squared()
		if diff<best:
			paint_color = swatch
			best = diff
	if _small:
		_radius = .302
		_front = -1.968
		_rear = 1.862
		_roof = 1.03
		_span = 1.219
	var wheelbase := 2.524 if _small else 2.642
	for i in 4:
		var side := -1.0 if i%2==0 else 1.0
		_axles.append(Vector3(side*.749,.143,(-.5 if i<2 else .5)*wheelbase))
		_pivots.append(Vector3(side*.838,.35,-.86 if i<2 else .151))
	_pivots.append(Vector3(0,.298,-.899))
	_pivots.append(Vector3(0,_roof,_span) if _small else Vector3(0,.372,1.535))

func _ready() -> void:
	if kind not in ["hatchback","sedan"] or _axles.size()!=4 or vehicle_id.is_empty():
		push_error("RuralCompact requires configure_owned with stable id and sedan/hatchback kind")
		queue_free()
		return
	name = vehicle_id
	add_to_group("orom_vehicle")
	add_to_group("orom_owned_vehicle")
	collision_layer = 16
	collision_mask = 1|2|4|8|16
	mass = 1085.0 if _small else 1285.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,-.026,-.152) if _small else Vector3(0,-.037,-.107)
	inertia = Vector3(1450,1680,440) if _small else Vector3(1925,2230,506)
	continuous_cd = true
	can_sleep = false
	linear_damp = .035
	angular_damp = .62
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = .43
	physics_material_override.bounce = .01
	_add_box(Vector3(0,-.143,(_front+_rear)*.5),Vector3(1.638,.266,_rear-_front+.132))
	_add_box(Vector3(0,.101,(_front-.899)*.5),Vector3(1.647,.272,-_front-.899))
	_add_box(Vector3(0,.119,(_rear+1.109)*.5),Vector3(1.65,.319,_rear-1.109))
	_add_box(Vector3(0,_roof,(_span-.29)*.5),Vector3(1.42,.066,_span+.29))
	for side: float in [-1.,1.]:
		_add_box(Vector3(side*.766,.594,.132),Vector3(.067,.81,.073))
		_add_box(Vector3(side*.748,.65,-.59),Vector3(.065,.904,.073))
		(get_child(-1) as CollisionShape3D).rotation.x = .739
	art = Node3D.new()
	art.name = "CompactArt"
	add_child(art)
	Body.new().build(art,_small,paint_color,_axles,_radius,_pivots,_front,_rear,_roof,_span)
	var exclude: Array[RID] = [get_rid()]
	for i in 6:
		var label: String = ["DoorFL","DoorFR","DoorRL","DoorRR","Hood","Tailgate"][i]
		var door := Door.new()
		door.name = label+"Hinge"
		add_child(door)
		doors.append(door)
		door.setup(self,i if i<4 else -1,&"door" if i<4 else (&"hood" if i==4 else &"tailgate"),
			_pivots[i],_assembly(label))
		_fit_panel(door,i)
		door.hinge_changed.connect(_panel_moved)
		exclude.append(door.leaf.get_rid())
	_cast.exclude = exclude
	_cast.collision_mask = 1|16
	for label in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
		var wheel := _assembly(label)
		wheel.reparent(self,false)
		wheels.append(wheel)
	steering_wheel = _assembly("Steering")
	wiper_nodes.append(_assembly("WiperL"))
	wiper_nodes.append(_assembly("WiperR"))
	_set_visibility_ranges(self)
	_create_lights()
	for i in 2: headlights[i].position = Vector3(-.59 if i==0 else .59,.224,_front-.119)
	interior_light.position = Vector3(0,_roof-.085,.252)
	_create_gauges()
	instruments.position = Vector3(.10,-.043,-.119)
	_create_audio()
	for visual in find_children("*","MeshInstance3D",true,false):
		_shadow_nodes.append(visual)
		_shadow_modes.append(visual.cast_shadow)
	_previous_position = global_position
	reset_controls()

func _fit_panel(door: Node3D,i: int) -> void:
	if i<4:
		var length := .971 if i<2 else .924
		door.handle_local = Vector3(door.side*.019,-.152,length-.145)
		door.panel_size = Vector3(.07,1.029,length)
		door.panel_center = Vector3(-door.side*.035,.01,length*.5)
	elif i==4:
		var length := -_front-.899
		door.handle_local = Vector3(0,.011,-length+.066)
		door.panel_size = Vector3(1.555,.078,length)
		door.panel_center = Vector3(0,-.006,-length*.5)
	elif _small:
		var dz := _rear-.04-_span
		var dy := _roof-.307
		door.handle_local = Vector3(0,-dy,dz)
		door.panel_size = Vector3(1.44,Vector2(dz,dy).length(),.093)
		door.panel_center = Vector3(0,-dy*.5,dz*.5)
		door.collider.rotation.x = -atan2(dz,dy)
	else:
		var length := _rear-1.535
		door.handle_local = Vector3(0,-.04,length)
		door.panel_size = Vector3(1.535,.127,length)
		door.panel_center = Vector3(0,-.021,length*.5)
		door.hinge_angle = -1.15
	door.collider.shape.size = door.panel_size
	door.collider.position = door.panel_center

func seat_transform(index: int) -> Transform3D:
	return global_transform*Transform3D(Basis.IDENTITY,SEATS[clampi(index,0,3)])

func get_seat_position(index: int) -> Vector3:
	return seat_transform(index)*Vector3(0,.52,.12)

func steering_grip_frame() -> Transform3D:
	return global_transform*Transform3D(Basis(Vector3.BACK,-steering_angle*9.0),Vector3(-.39,.59,-.467))

func camera_transform(interior: bool, seat_index := 0) -> Transform3D:
	if interior: return seat_transform(seat_index)*Transform3D(Basis.IDENTITY,Vector3(0,1.23,-.07))
	return super.camera_transform(false,seat_index)

func _update_visuals(delta: float) -> void:
	if not network_authority and _remote_valid:
		for i in 4: wheel_spins[i] -= speed_mps*delta*(1.0/_radius-1.0/WHEEL_RADIUS)
	super._update_visuals(delta)
	for i in wheels.size(): wheels[i].position = _axles[i]-Vector3.UP*(REST-compression[i])

func _update_audio(delta: float) -> void:
	super._update_audio(delta)
	if not audio_enabled or not engine_running or not engine_sound or _vehicle_audio_blocked() or _audio_shutting_down: return
	engine_sound.pitch_scale = clampf(engine_rpm/(917.0 if _small else 1035.0),.69,3.42)
	engine_sound.volume_db = (-20.0 if _small else -18.5)+absf(throttle)*4.6

func surface_grip(surface: StringName) -> float:
	var loose := surface in [&"sand",&"gravel",&"ground"]
	return super.surface_grip(surface)*((.948 if _small else .91) if loose else (.988 if _small else 1.025))

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not network_authority:
		_compact_bias = 0.0
		return
	var dt := state.step
	var basis_world := state.transform.basis.orthonormalized()
	var up := basis_world.y
	speed_mps = state.linear_velocity.dot(-basis_world.z)
	var running := engine_running and not streaming_blocked and is_instance_valid(occupants.get(0))
	var pedal := throttle if running else 0.0
	var brake := brake_input if running else 1.0
	if speed_mps*signf(pedal)<-.6:
		brake = maxf(brake,absf(pedal))
		pedal = 0.0
	# Front-drive with a short initial ratio, then a broad road-speed taper.
	var limit := (20.0 if _small else 23.0) if pedal>=0.0 else 5.0
	var force := (3030.0 if _small else 4120.0)*pedal
	force *= (1.0-.13*smoothstep(4.,6.,absf(speed_mps)))*clampf(1.0-pow(speed_mps/limit,2),0,1)
	var lock := lerpf(.558 if _small else .502,.237,smoothstep(2.,15.,absf(speed_mps)))
	steering_angle = move_toward(steering_angle,-steering_input*lock,dt*(1.84 if _small else 1.57))
	var yaw := state.angular_velocity.dot(up)
	var sample_front := FrontDrive.forward_window(force,speed_mps,steering_angle,yaw,brake,wetness)
	var ground_front := 0
	for i in 4:
		var arm := basis_world*_axles[i]
		_cast.from = state.transform.origin+arm
		_cast.to = _cast.from-up*(REST+DROOP+_radius)
		var hit := state.get_space_state().intersect_ray(_cast)
		wheel_contacts[i] = not hit.is_empty() and (hit.normal as Vector3).dot(up)>.34
		if not wheel_contacts[i]:
			compression[i] = -DROOP
			_tyre_shear[i] = Vector3.ZERO
			_tyre_contact_previous[i] = Vector3.INF
			continue
		var patch: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var offset := patch-state.transform.origin
		var velocity := state.get_velocity_at_local_position(offset)
		compression[i] = clampf(REST+_radius-patch.distance_to(_cast.from),-DROOP,.335)
		var rate := (27100.0 if _small else 33100.0) if i<2 else (23450.0 if _small else 28500.0)
		var damping := (2460.0 if _small else 2920.0)*(1.0 if velocity.dot(up)<0.0 else 1.18)
		var normal_load := clampf(rate*compression[i]+maxf(compression[i]-.192,0.0)*49000.0-velocity.dot(up)*damping,0,15500)
		state.apply_force(up*normal_load,arm)
		var forward := (basis_world*Vector3.FORWARD.rotated(Vector3.UP,steering_angle if i<2 else 0.0)).slide(normal).normalized()
		var right := forward.cross(normal).normalized()
		var surface := Rural.surface(patch)
		contact_surfaces[i] = surface
		var speed := velocity.dot(forward)
		var external := state.total_gravity*mass*.25+up*normal_load
		var shear := _contact_shear_force(i,patch,velocity,normal,forward,brake,dt)
		var resistance := 115.0 if surface==&"sand" else (65.0 if surface==&"gravel" else 46.0)
		var rolling := clampf(speed*645.0,-resistance,resistance)
		var lateral := -velocity.dot(right)*mass*(1.84 if _small else 1.69)-(external+shear).dot(right)
		# A loaded outside tyre gains less than proportional cornering force.
		var traction := surface_grip(surface)*lerpf(1.03,.90,smoothstep(mass*2.1,mass*5.9,normal_load))
		var normal_scale := maxf(0.0,up.dot(normal))
		var tire_limit := normal_load*normal_scale*traction
		wheel_spins[i] -= speed*dt/_radius
		if sample_front and i<2:
			# No brakes in this window. Read the current two patches first;
			# never carry a previous surface/load snapshot into allocation.
			_contact_ahead[i] = forward
			_contact_side[i] = right
			_contact_offset[i] = offset
			_contact_tire[i] = Vector3(lateral,rolling,tire_limit)
			ground_front |= 1 << i
			if normal_scale >= 0.92 and tire_limit > 200.0:
				ground_front |= 1 << (i+2)
			continue
		var longitudinal := (force*.5 if i<2 else 0.0)-rolling
		var demand := speed*mass*.25/maxf(.001,dt)+(external+shear).dot(forward)+longitudinal
		var brake_limit := (2730.0 if _small else 3390.0)*brake*(1.18 if i<2 else .82)
		longitudinal -= clampf(demand,-brake_limit,brake_limit)
		var tyre := Vector2(lateral,longitudinal).limit_length(tire_limit)
		state.apply_force(right*tyre.x+forward*tyre.y,offset)
	_compact_bias = 0.0 if not sample_front else _send_compact_front_demand(state,ground_front,force,yaw,dt)
	state.apply_central_force(-state.linear_velocity*state.linear_velocity.length()*(.49 if _small else .44))
	for l in [0,2]:
		if wheel_contacts[l] and wheel_contacts[l+1]:
			var bar: float = (compression[l]-compression[l+1])*(3950.0 if _small else 4850.0)
			state.apply_force(up*bar,basis_world*_axles[l])
			state.apply_force(-up*bar,basis_world*_axles[l+1])

## Both force vectors still pass through the original per-patch circle.
func _send_compact_front_demand(state: PhysicsDirectBodyState3D, mask: int, force: float, yaw: float, dt: float) -> float:
	var bias := 0.0
	if mask == 15 and FrontDrive.loose_pair(contact_surfaces[0],contact_surfaces[1]):
		var left := _contact_tire[0]
		var right := _contact_tire[1]
		var available := Vector2(FrontDrive.headroom(left.x,left.y,left.z),FrontDrive.headroom(right.x,right.y,right.z))
		bias = _compact_target_bias(force,available,yaw,dt)
	for i in 2:
		if (mask & (1 << i)) == 0:
			continue
		var tire := _contact_tire[i]
		var requested := force*0.5+(bias if i == 0 else -bias)
		var grip := Vector2(tire.x,requested-tire.y).limit_length(tire.z)
		state.apply_force(_contact_side[i]*grip.x+_contact_ahead[i]*grip.y,_contact_offset[i])
	return bias

func _compact_target_bias(force: float, available: Vector2, yaw: float, dt: float) -> float:
	return FrontDrive.bounded_bias(force,available,_compact_bias,speed_mps,steering_angle,yaw,dt)
