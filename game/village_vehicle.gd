extends "res://game/vehicle.gd"
## Household-owned, explicitly lent SUV. Ownership is not autonomous driving.
## PackedScene meshes/textures remain shared; only paint/light materials vary.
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
