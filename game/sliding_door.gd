extends Node3D
## The frame stays in the navigation mesh. Only the moving leaf is layer 16.
const Model = preload("res://game/model.gd")
signal moved(at: Vector3, opening: bool)
var leaf: AnimatableBody3D
var width := 1.64
var side := 1.0
var fraction := 0.0
var is_open := false
var auto_close := 0.0
var slides := 0

func setup(span: float, slide_side: float, trim: Color) -> void:
	width = span
	side = slide_side
	add_to_group("orom_mechanism")
	leaf = AnimatableBody3D.new()
	leaf.collision_layer = 16
	leaf.collision_mask = 0
	leaf.sync_to_physics = false
	add_child(leaf)
	Model.collider(leaf,Vector3(0,1.10,0),Vector3(width,2.2,0.10))
	var art := Model.new()
	art.box(Vector3(0,1.1,0),Vector3(width,2.18,0.075),trim,"cedar")
	for direction in [-1,1]:
		var face: float = 0.049 * direction
		for edge in [-1,1]:
			art.box(Vector3((width/2.0-0.061)*edge,1.10,face),Vector3(0.097,2.18,0.028),Color("4c3526"))
		for h in [0.09,0.71,1.92,2.13]:
			art.box(Vector3(0,h,face),Vector3(width,0.077,0.03),Color("573e29"))
		var x := -side*(width*0.5 - 0.18)
		art.rod(Vector3(x,0.90,face*2.2),Vector3(x,1.19,face*2.2),0.023,Color("cf995c"),"metal")
		for h in [0.91,1.18]:
			art.box(Vector3(x,h,face*1.34),Vector3(0.052,0.052,0.105),Color("282827"),"metal")
		for i in range(-2,3):
			art.box(Vector3(i*0.13,1.63,face*1.22),Vector3(0.075,0.26,0.021),Color("22443f"))
	art.finish(leaf,"Лавҳаи дар",48.0)
	set_physics_process(false)

func _leaf_travel() -> float:
	return side * width * smoothstep(0.0,1.0,fraction)

func interaction_point() -> Vector3:
	# Keep the hand target on the leaf through its eased travel and rotation.
	return to_global(Vector3(_leaf_travel() - side * width * 0.35, 1.13, 0))

func action_for(_player: CharacterBody3D) -> StringName:
	return &"door_close" if is_open else &"door_open"

func use(player: CharacterBody3D, action: StringName) -> bool:
	if action != action_for(player) or not player.is_on_floor(): return false
	if is_open and _passage_busy(): return false
	if player.avatar != null and player.avatar.has_method("set_interaction_target"):
		player.avatar.set_interaction_target(interaction_point())
		player.avatar.play_action("door")
	_set_open(not is_open, 8.0)
	return true

func request_passage() -> void:
	_set_open(true, 2.1)

func _set_open(opened: bool, delay: float) -> void:
	auto_close = maxf(auto_close,delay) if opened else 0.0
	if is_open == opened: return
	is_open = opened
	if opened: slides += 1
	moved.emit(global_position + Vector3.UP, opened)
	set_physics_process(true)

func _passage_busy() -> bool:
	var probe := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width+0.24,2.16,0.65)
	probe.shape = shape
	probe.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 1.1)
	probe.collision_mask = 2 | 4 | 8
	return not get_world_3d().direct_space_state.intersect_shape(probe,1).is_empty()

func _physics_process(delta: float) -> void:
	if is_open:
		auto_close -= delta
		if auto_close <= 0.0:
			if _passage_busy(): auto_close = 0.5
			else: _set_open(false,0.0)
	elif fraction > 0.0 and _passage_busy():
		_set_open(true,1.2)
	fraction = move_toward(fraction, 1.0 if is_open else 0.0, delta * 1.65)
	leaf.position.x = _leaf_travel()
	if not is_open and fraction == 0.0: set_physics_process(false)
