extends "res://game/vehicle.gd"
## Household-owned 4x4s share their articulated donor rig and lending rules.
const PassWagon = preload("res://game/pass_wagon.gd")
var _pass_wagon := false
var vehicle_id := ""
var car_id := ""
var owner_id := ""
var home_id := ""
var guest_access := false
var paint_color := Color(0.7,0.78,0.8)
var _observer := Vector3.ZERO
var _idle_seconds := 0.0
var _hibernating := false
var _far_tick := 0.0
var _paint_material: StandardMaterial3D
var _shadow_nodes: Array[GeometryInstance3D] = []
var _shadow_modes: Array[int] = []
var _near_shadows := true

func configure_owned(data: Dictionary, height_function: Callable, climate_model: RefCounted = null) -> void:
	configure(height_function,climate_model)
	vehicle_id = str(data.id)
	car_id = vehicle_id
	owner_id = str(data.owner)
	home_id = str(data.home)
	paint_color = data.get("color",paint_color)
	set_meta("vehicle_id",vehicle_id)
	set_meta("car_id",car_id)
	set_meta("owner_id",owner_id)
	set_meta("home_id",home_id)
	set_meta("guest_access",guest_access)

func _ready() -> void:
	super._ready()
	name = vehicle_id
	add_to_group("orom_owned_vehicle")
	# Stable local identity: no new network or save slot, no caller-supplied
	# masses, no conversion of either stock Sarband or the Dehqon pickup.
	_pass_wagon = vehicle_id=="family_03_car" and home_id=="home_03" and owner_id=="bahrom"
	if _pass_wagon: PassWagon.new().install(self)
	_repaint(self)
	for visual in find_children("*","MeshInstance3D",true,false):
		_shadow_nodes.append(visual)
		_shadow_modes.append(visual.cast_shadow)
	reset_controls()

func _repaint(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var mat := node.get_active_material(surface) as StandardMaterial3D
			if mat != null and mat.resource_name == "Pearl mineral paint":
				if _paint_material == null:
					_paint_material = mat.duplicate()
					_paint_material.albedo_color = paint_color
				node.set_surface_override_material(surface,_paint_material)
	for child in node.get_children(): _repaint(child)

func ownership_info() -> Dictionary:
	return {"vehicle_id":vehicle_id,"car_id":car_id,"owner_id":owner_id,"home_id":home_id,"guest_access":guest_access,"autonomous_driving":false}

func set_guest_access(value: bool) -> void:
	guest_access = value
	set_meta("guest_access",value)

func set_guest_lending(value: bool) -> void:
	set_guest_access(value)

func can_guest_board(actor: Node3D) -> bool:
	if actor == null: return false
	if guest_access: return true
	if not home_id.is_empty() and str(actor.get_meta("home_id","")) == home_id: return true
	for property in actor.get_property_list():
		if property.name == "actor_id": return not owner_id.is_empty() and str(actor.get("actor_id")) == owner_id
	return false

func board(actor: Node3D, index: int) -> bool:
	if not can_guest_board(actor): return false
	_wake()
	return super.board(actor,index)

func set_observer(at: Vector3) -> void:
	_observer = at
	var distance := at.distance_squared_to(global_position)
	if distance < 82.0*82.0: _wake()
	# A distant SUV keeps its silhouette and material detail, but need not
	# submit each panel/material to several directional shadow cascades.
	var near := distance < 38.0*38.0
	if near != _near_shadows:
		_near_shadows = near
		for i in _shadow_nodes.size():
			_shadow_nodes[i].cast_shadow = _shadow_modes[i] if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_network_authority(value: bool) -> void:
	if network_authority == value: return
	_hibernating = false
	_idle_seconds = 0.0
	_far_tick = 0.0
	super.set_network_authority(value)

func _wake() -> void:
	if not _hibernating: return
	_hibernating = false
	_idle_seconds = 0.0
	if network_authority:
		freeze = false
		sleeping = false

func _physics_process(delta: float) -> void:
	# Only a distant, unoccupied and fully settled car may suspend its four rays.
	# Its static collision remains in the world; approaching or boarding wakes it.
	if network_authority:
		var far := global_position.distance_squared_to(_observer)>96.0*96.0
		var parked := occupants.is_empty() and not engine_running and linear_velocity.length()<0.04 and angular_velocity.length()<0.04
		var closed := doors.all(func(door):return door.fraction<0.001)
		if far and parked and closed and wheel_contacts.all(func(contact):return contact):
			_idle_seconds += delta
			if _idle_seconds>2.0:
				_hibernating = true
				freeze = true
		else:
			_idle_seconds = 0.0
			_wake()
	if _hibernating:
		_far_tick += delta
		if _far_tick<0.25: return
		delta = _far_tick
		_far_tick = 0.0
	super._physics_process(delta)

func surface_grip(surface: StringName) -> float:
	var grip := super.surface_grip(surface)
	if not _pass_wagon: return grip
	# Block tyres: better loose aggregate bite at a small paved-road cost.
	if surface==&"gravel" or surface==&"sand": return grip*1.055
	if surface==&"water" or surface==&"wood": return grip
	return grip*0.97

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not _pass_wagon or not network_authority:
		super._integrate_forces(state)
		return
	# A short low range for hill starts, progressively trading tractive
	# effort for stability. Preserve the driver's raw command (including
	# full opposite-pedal braking) and leave the contact solver in charge.
	var speed := state.linear_velocity.dot(-state.transform.basis.z)
	var pedal := throttle
	var steer := steering_input
	if speed*pedal>=0.0:
		var road_range := smoothstep(2.0,7.0,absf(speed))
		var torque_ratio := lerpf(1.0,0.84,road_range)
		if pedal>0.0: torque_ratio *= 1.0-smoothstep(15.0,18.0,speed)
		throttle *= torque_ratio
	steering_input *= lerpf(0.97,0.83,smoothstep(3.0,14.0,absf(speed)))
	super._integrate_forces(state)
	steering_input = steer
	throttle = pedal

func _update_audio(delta: float) -> void:
	super._update_audio(delta)
	if _pass_wagon and audio_enabled and engine_running and engine_sound!=null and not _vehicle_audio_blocked() and not _audio_shutting_down:
		# The shared engine loop is recalibrated at the current RPM. Do not
		# multiply the old pitch: paused and remote frames must not compound it.
		engine_sound.pitch_scale = clampf(engine_rpm/1230.0,0.62,3.2)
