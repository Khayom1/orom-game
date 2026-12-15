extends Node3D
## A door has one input intent: tap requests a seat; hold only moves its hinge.
## The HUD owns the hold timer and must consume the corresponding release.
signal hinge_changed(kind: StringName, open: bool)
var vehicle: RigidBody3D
var seat_index := -1
var kind: StringName = &"door"
var side := 1.0
var fraction := 0.0
var is_open := false
var obstructed := false
var auto_close := -1.0
var leaf: AnimatableBody3D
var collider: CollisionShape3D
var hinge_angle := 1.16
var axis := Vector3.UP
var handle_local := Vector3(0.025,0.0,0.84)
var panel_size := Vector3(0.095,1.12,1.11)
var panel_center := Vector3(0.015,0.04,0.55)

func setup(owner_vehicle: RigidBody3D, seat: int, assembly: StringName, pivot: Vector3, art: Node3D = null) -> void:
	vehicle = owner_vehicle
	seat_index = seat
	kind = assembly
	position = pivot
	side = -1.0 if pivot.x < 0.0 else 1.0
	if kind == &"hood":
		axis = Vector3.RIGHT
		hinge_angle = 1.05
		handle_local = Vector3(0,-0.14,-1.35)
		panel_size = Vector3(1.80,0.09,1.38)
		panel_center = Vector3(0,-0.09,-0.68)
	elif kind == &"tailgate":
		axis = Vector3.RIGHT
		hinge_angle = -1.44
		handle_local = Vector3(0,-0.78,0.14)
		panel_size = Vector3(1.82,1.06,0.08)
		panel_center = Vector3(0,-0.53,0.10)
	else:
		hinge_angle *= side
		handle_local.x *= side
	leaf = AnimatableBody3D.new()
	leaf.name = "MovingPanel"
	leaf.collision_layer = 16
	leaf.collision_mask = 2 | 4 | 8
	leaf.sync_to_physics = false
	add_child(leaf)
	collider = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = panel_size
	collider.shape = box
	collider.position = panel_center
	leaf.add_child(collider)
	leaf.add_collision_exception_with(vehicle)
	vehicle.add_collision_exception_with(leaf)
	if art != null:
		art.reparent(leaf, false)
		art.transform = Transform3D.IDENTITY
	add_to_group("orom_mechanism")
	set_physics_process(true)

func interaction_point() -> Vector3:
	return leaf.global_transform * handle_local

func action_for(actor: CharacterBody3D) -> StringName:
	if vehicle == null or vehicle.movement_speed() > 1.2:
		return &""
	if kind == &"door":
		if not vehicle.is_seat_available(seat_index, actor): return &""
		return &"vehicle_enter"
	return &"door_close" if is_open else &"door_open"

func use(actor: CharacterBody3D, action: StringName) -> bool:
	if action != action_for(actor) or action.is_empty(): return false
	if actor.global_position.distance_to(interaction_point()) > 3.1: return false
	if kind == &"door":
		set_open(true)
		vehicle.board_requested.emit(actor,seat_index)
		return true
	return hold_use(actor)

func hold_use(actor: CharacterBody3D) -> bool:
	if vehicle.movement_speed() > 1.2 or actor.global_position.distance_to(interaction_point()) > 3.1: return false
	if actor.get("avatar") != null and actor.avatar.has_method("set_interaction_target"):
		actor.avatar.set_interaction_target(interaction_point())
		actor.avatar.play_action("door")
	set_open(not is_open)
	return true

func set_open(value: bool, close_after := -1.0) -> void:
	auto_close = close_after
	if is_open == value: return
	is_open = value
	hinge_changed.emit(kind,is_open)

func _blocked(next_fraction: float) -> bool:
	if vehicle == null or not is_inside_tree(): return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.transform = global_transform * Transform3D(Basis(axis,hinge_angle*smoothstep(0.0,1.0,next_fraction)), Vector3.ZERO) * collider.transform
	query.collision_mask = 1 | 2 | 4 | 8 | 16
	query.exclude = [vehicle.get_rid(), leaf.get_rid()]
	# Other parts of this assembly are separate collision bodies, never obstacles
	# to their own hinge. Actor/ground/wall collisions still stop the panel.
	for door in vehicle.doors:
		if door.leaf != null: query.exclude.append(door.leaf.get_rid())
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _physics_process(delta: float) -> void:
	if vehicle == null: return
	if not vehicle.network_authority:
		leaf.basis = Basis(axis,hinge_angle*smoothstep(0.0,1.0,fraction))
		return
	if auto_close >= 0.0:
		auto_close -= delta
		if auto_close < 0.0: set_open(false)
	var target := 1.0 if is_open else 0.0
	var next := move_toward(fraction,target,delta*1.35)
	obstructed = absf(next-fraction)>0.0001 and _blocked(next)
	if not obstructed: fraction = next
	leaf.basis = Basis(axis,hinge_angle*smoothstep(0.0,1.0,fraction))
