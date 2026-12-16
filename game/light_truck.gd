extends "res://game/rural_pickup.gd"
## Корвон crew-cab light truck. Reuse the pickup's validated cargo protocol,
## loan checks and audio registration, not its geometry, axles or load model.
const TruckArt = preload("res://game/light_truck_art.gd")
const TARE_KG := 2150.0
const TARE_CENTRE := Vector3(0,.03,-.22)
const TARE_INERTIA := Vector3(5230,5590,1370)
const AXLES := [
	Vector3(-.784,.18,-1.325),Vector3(.784,.18,-1.325),
	Vector3(-.726,.18,1.445),Vector3(.726,.18,1.445)]
const TIRE := .370
const REST := .539
const TRAVEL := .647
const LOAD_BASES := [
	Vector3(-.40,.284,.612),Vector3(.40,.284,.612),
	Vector3(-.40,.284,1.316),Vector3(.40,.284,1.316),
	Vector3(-.40,.284,2.020),Vector3(.40,.284,2.020)]
const CRATE_SIZE := Vector3(.655,.457,.591)
var _demand := 0.0
var _exclusions: Array[RID] = []

func configure_owned(data: Dictionary, height_function: Callable, climate_model: RefCounted = null) -> void:
	super.configure_owned(data,height_function,climate_model)
	if not data.has("color"): paint_color = Color("365779")
	set_meta("vehicle_kind","light_truck")
	set_meta("variant_name","Корвон")
	set_meta("map_name","Боркаш · Корвон")

func _ready() -> void:
	name = vehicle_id if not vehicle_id.is_empty() else "Korvon"
	for group in ["orom_vehicle","orom_owned_vehicle","orom_cargo_vehicle"]: add_to_group(group)
	set_meta("vehicle_kind","light_truck")
	collision_layer = 16
	collision_mask = 1|2|4|8|16
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	continuous_cd = true
	can_sleep = false
	linear_damp = .047
	angular_damp = .75
	var material := PhysicsMaterial.new()
	material.friction = .44
	material.bounce = 0
	physics_material_override = material
	_add_box(Vector3(0,-.046,-.026),Vector3(1.436,.241,5.076))
	_add_box(Vector3(0,.176,-2.389),Vector3(1.815,.904,.343))
	_add_box(Vector3(0,-.143,-2.569),Vector3(1.9,.266,.194))
	_add_box(Vector3(0,1.55,-1.19),Vector3(1.871,.18,2.414))
	_add_box(Vector3(0,.867,-.04),Vector3(1.763,1.273,.103))
	_add_box(Vector3(0,1.053,-2.423),Vector3(1.722,.795,.106))
	_add_box(Vector3(0,.189,1.313),Vector3(1.917,.169,2.335))
	_add_box(Vector3(0,.815,.163),Vector3(1.883,1.26,.095))
	for s in [-1,1]:
		_add_box(Vector3(s*.912,.794,-1.225),Vector3(.069,1.443,.079))
		_add_box(Vector3(s*.932,.49,1.331),Vector3(.078,.431,2.298))
	_load_art()
	_create_audio()
	_exclusions.append(get_rid())
	for panel in doors: _exclusions.append(panel.leaf.get_rid())
	for visual in find_children("*","MeshInstance3D",true,false):
		_shadow_nodes.append(visual)
		_shadow_modes.append(visual.cast_shadow)
	_apply_cargo(_cargo)
	_previous_position = global_position
	reset_controls()

func _load_art() -> void:
	var builder := TruckArt.new()
	art = builder.build(self,paint_color)
	for i in 6:
		var title: String = TruckArt.TITLES[i]
		var kind := &"door" if i<4 else (&"hood" if i==4 else &"tailgate")
		var panel := PickupDoor.new()
		panel.name = title+"Mechanism"
		add_child(panel)
		doors.append(panel)
		panel.setup(self,i if i<4 else -1,kind,TruckArt.PIVOTS[i],_assembly(title))
		if i<4:
			var length := 1.094 if i<2 else 1.053
			panel.panel_size = Vector3(.074,1.25,length)
			panel.panel_center = Vector3(0,.154,length*.5)
			panel.handle_local = Vector3(.088*panel.side,-.069,.862)
		elif i==4:
			panel.panel_size = Vector3(1.068,.561,.075)
			panel.panel_center = Vector3(0,-.29,0)
			panel.handle_local = Vector3(0,-.325,-.074)
		else:
			panel.panel_size = Vector3(1.899,.424,.075)
			panel.panel_center = Vector3(0,.21,0)
			panel.handle_local = Vector3(0,.355,.084)
		panel.collider.shape.size = panel.panel_size
		panel.collider.position = panel.panel_center
		panel.hinge_changed.connect(_panel_moved)
	steering_wheel = _assembly("Steering")
	for title in ["WiperL","WiperR"]: wiper_nodes.append(_assembly(title))
	_create_lights()
	for lamp in headlights: lamp.position = Vector3(signf(lamp.position.x)*.694,.349,-2.655)
	interior_light.position = Vector3(0,1.355,-1.241)
	_create_gauges()
	instruments.position = TruckArt.SHIFT
	_cargo_mesh = builder.crate_mesh()
	_cargo_view = MultiMeshInstance3D.new()
	_cargo_view.name = "SecuredCargo"
	_cargo_view.visibility_range_end = 56
	_cargo_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cargo_view)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _cargo_mesh
	batch.instance_count = LOAD_BASES.size()
	batch.visible_instance_count = 0
	_cargo_view.multimesh = batch

func ownership_info() -> Dictionary:
	var info := super.ownership_info()
	info.vehicle_kind = "light_truck"
	return info

func telemetry() -> Dictionary:
	var data := super.telemetry()
	data.vehicle_kind = "light_truck"
	data.wheelbase_m = 2.77
	return data

func seat_transform(index: int) -> Transform3D:
	return super.seat_transform(index).translated_local(TruckArt.SHIFT)

func get_seat_position(index: int) -> Vector3:
	return super.get_seat_position(index)+global_basis*TruckArt.SHIFT

func steering_grip_frame() -> Transform3D:
	var grip := super.steering_grip_frame()
	grip.origin = global_transform*TruckArt.RIM
	return grip

func camera_transform(interior: bool, seat_index := 0) -> Transform3D:
	if interior: return super.camera_transform(true,seat_index).translated_local(TruckArt.SHIFT)
	var target := global_transform*Vector3(0,.657,-.421)
	var desired := global_transform*Vector3(0,3.09,6.91)
	var ray := PhysicsRayQueryParameters3D.create(target,desired,1|4|16)
	ray.exclude = _exclusions
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): desired = hit.position+hit.normal*.221
	return Transform3D(Basis.looking_at(target-desired,Vector3.UP),desired)

func safe_exit_position(actor: Node3D, index: int, checkpoint_only:=false) -> Vector3:
	if movement_speed()>1.2 and not checkpoint_only: return Vector3.INF
	var side := -1.0 if index%2==0 else 1.0
	var z := seat_transform(index).origin
	for offset in [Vector3(side*1.325,0,0),Vector3(side*1.72,0,.335),Vector3(-side*2.316,0,0)]:
		var at: Vector3 = z+global_basis*offset
		var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP*4,1)
		ray.exclude = _exclusions
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP)<.65: continue
		at = hit.position+Vector3.UP*.045
		if terrain_height.is_valid() and float(terrain_height.call(at.x,at.z))<-.25: continue
		if _clear_exit(at,actor): return at
	return Vector3.INF

func set_cargo_manifest(items: Array, actor: Node3D=null) -> bool:
	# Loading is an action; restore_cargo_manifest is the separate trusted
	# state path. Never let an absent actor stand in for cargo access.
	return is_instance_valid(actor) and super.set_cargo_manifest(items,actor)

func _moments(offset: Vector3, kg: float) -> Vector3:
	return (Vector3.ONE*offset.length_squared()-offset*offset)*kg

func _apply_cargo(items: Array) -> void:
	_wake()
	_cargo.assign(items.duplicate(true))
	cargo_mass_kg = 0
	var weighted := TARE_CENTRE*TARE_KG
	for row in _cargo:
		var kg := float(row.mass_kg)
		cargo_mass_kg += kg
		weighted += (LOAD_BASES[row.slot]+Vector3.UP*.22)*kg
	mass = TARE_KG+cargo_mass_kg
	center_of_mass = weighted/mass
	# Principal-axis approximation: body and each secured box about their
	# shared centre, including the box's own moments. No loose-load claim.
	var moments := TARE_INERTIA+_moments(TARE_CENTRE-center_of_mass,TARE_KG)
	for row in _cargo:
		var offset: Vector3 = LOAD_BASES[row.slot]+Vector3.UP*.22-center_of_mass
		moments += _moments(offset,float(row.mass_kg))+_moments(CRATE_SIZE,float(row.mass_kg)/12)
	inertia = moments
	if _cargo_view!=null:
		var batch := _cargo_view.multimesh
		# Bound the instance pool; moving a box reuses one collider, never
		# leaves an old shape behind on the previous slot.
		while _cargo_colliders.size()<_cargo.size():
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = CRATE_SIZE
			collision.shape = shape
			collision.disabled = true
			add_child(collision)
			_cargo_colliders.append(collision)
		for i in _cargo_colliders.size():
			if i<_cargo.size():
				var at: Vector3 = LOAD_BASES[_cargo[i].slot]
				batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
				_cargo_colliders[i].position = at+Vector3.UP*.22
			_cargo_colliders[i].set_deferred("disabled",i>=_cargo.size())
		batch.visible_instance_count = _cargo.size()
		_cargo_view.visible = not _cargo.is_empty()
	cargo_changed.emit(cargo_manifest(),cargo_mass_kg)

func reset_controls() -> void:
	_demand = 0.0
	super.reset_controls()

func _update_visuals(delta: float) -> void:
	if not network_authority and _remote_valid:
		for i in 4: wheel_spins[i] -= speed_mps*delta*(1.0/TIRE-1.0/PICKUP_RADIUS)
	super._update_visuals(delta)
	for i in 4: wheels[i].position = AXLES[i]-Vector3.UP*(REST-compression[i])

func _update_audio(delta: float) -> void:
	super._update_audio(delta)
	if not audio_enabled or not engine_running or engine_sound==null or _vehicle_audio_blocked() or _audio_shutting_down: return
	var load_ratio := cargo_mass_kg/MAX_CARGO_MASS
	engine_sound.pitch_scale = clampf(engine_rpm/1280.0-.085*load_ratio*absf(_demand),.596,2.94)
	engine_sound.volume_db = -17.5+absf(_demand)*(4.0+1.5*load_ratio)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not network_authority: return
	var dt := state.step
	var frame := state.transform.basis.orthonormalized()
	var up := frame.y
	speed_mps = state.linear_velocity.dot(-frame.z)
	var driving := (occupants.has(0) and is_instance_valid(occupants[0])) or allow_unoccupied_input
	var enabled := engine_running and driving and not streaming_blocked
	for panel in doors:
		if panel.is_open or panel.fraction>.002: enabled = false
	var pedal := throttle if enabled else 0.0
	var brake := brake_input if enabled else 1.0
	if absf(speed_mps)>.75 and speed_mps*pedal<0: brake = maxf(brake,absf(pedal))
	if brake>.02 or absf(pedal)<.005: _demand = 0
	else:
		if _demand*pedal<0: _demand = 0
		_demand = move_toward(_demand,pedal,dt*2.13)
	var limit := 14.80 if _demand>=0 else 3.85
	var fraction := clampf(absf(speed_mps)/limit,0,1)
	var drive := _demand*6930.0*(1-fraction*fraction)
	var steer_limit := lerpf(.548,.21,smoothstep(1.4,14.0,absf(speed_mps)))
	steering_angle = move_toward(steering_angle,-steering_input*steer_limit,dt*1.39)
	# Empty vs loaded longitudinal balance follows the actual cargo slots.
	var rear_share := clampf((center_of_mass.z-AXLES[0].z)/2.77,.24,.76)
	for i in 4:
		var anchor: Vector3 = state.transform*AXLES[i]
		var query := PhysicsRayQueryParameters3D.create(anchor,anchor-up*(TRAVEL+TIRE),1|16)
		query.exclude = _exclusions
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		wheel_contacts[i] = not hit.is_empty() and (hit.normal as Vector3).dot(up)>.18
		if not wheel_contacts[i]:
			compression[i] = -.108
			_tyre_shear[i] = Vector3.ZERO
			_tyre_contact_previous[i] = Vector3.INF
			continue
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var offset := contact-state.transform.origin
		var velocity_at := state.get_velocity_at_local_position(offset)
		compression[i] = REST-clampf(anchor.distance_to(contact)-TIRE,.08,TRAVEL)
		# Two rear tyres share one contact patch per side. A progressive
		# helper spring engages under compression instead of scaling gravity.
		var rear := i>=2
		var spring := compression[i]*(56000.0 if rear else 49000.0)
		if rear: spring += maxf(compression[i]-.106,0)*18400.0
		var support := clampf(spring-velocity_at.dot(up)*(4910.0 if rear else 4550.0),0,28000)
		state.apply_force(up*support,anchor-state.transform.origin)
		var ahead := (frame*Vector3.FORWARD.rotated(Vector3.UP,0.0 if rear else steering_angle)).slide(normal).normalized()
		var side := ahead.cross(normal).normalized()
		var rolling_speed := velocity_at.dot(ahead)
		var surface: StringName = WorldLayout.surface(contact)
		contact_surfaces[i] = surface
		var rolling := 241.0 if surface==&"sand" else (128.0 if surface==&"gravel" else 156.0)
		var share := (rear_share if rear else 1.0-rear_share)*.5
		var effective_mass := mass*share
		var external := state.total_gravity*effective_mass+up*support
		var shear := _contact_shear_force(i,contact,velocity_at,normal,ahead,brake,dt)
		var longitudinal := drive*(.292 if rear else .208)-clampf(rolling_speed*1180,-rolling,rolling)
		var requested := rolling_speed*effective_mass/maxf(dt,.001)+external.dot(ahead)+longitudinal+shear.dot(ahead)
		var authority := brake*(4480.0 if rear else 5670.0)
		longitudinal -= clampf(requested,-authority,authority)
		var lateral := -velocity_at.dot(side)*effective_mass*7.29-external.dot(side)-shear.dot(side)
		var traction := support*maxf(up.dot(normal),0)*surface_grip(surface)
		var impulses := Vector2(lateral,longitudinal).limit_length(traction)
		state.apply_force(side*impulses.x+ahead*impulses.y,offset)
		wheel_spins[i] -= rolling_speed*dt/TIRE
	state.apply_central_force(-state.linear_velocity*state.linear_velocity.length()*1.28)
	for axle in [0,2]:
		if not wheel_contacts[axle] or not wheel_contacts[axle+1]: continue
		var anti_roll: float = (compression[axle]-compression[axle+1])*(6840.0 if axle==0 else 8200.0)
		state.apply_force(-up*anti_roll,frame*AXLES[axle])
		state.apply_force(up*anti_roll,frame*AXLES[axle+1])
