extends Node3D
## One local mechanism, two split leaves. The open sweep stays inside a 4 m
## stall width; the 1.8 m net passage has no centre post or above-floor sill.
const Model=preload("res://game/model.gd")
const PASSAGE:=1.8
const HALF_LEAF:=.90
const SLIDE:=.94
const HEIGHT:=1.55
const SPEED:=2.85
const WHO:=2|4|8
const TONE:=Color("876346")
var leaves:Array[AnimatableBody3D]=[]
var fraction:=0.0
var is_open:=false
var reversals:=0
var _authority:Callable

func configure(authority:Callable)->void:
	assert(leaves.is_empty() and is_inside_tree() and authority.is_valid())
	_authority=authority
	for side in [-1,1]:
		var leaf:=AnimatableBody3D.new()
		leaf.collision_layer=16
		leaf.collision_mask=0
		leaf.sync_to_physics=false
		leaf.position.x=float(side)*HALF_LEAF*.5
		add_child(leaf)
		Model.collider(leaf,Vector3(0,HEIGHT*.5,0),Vector3(HALF_LEAF+.004,HEIGHT,.115))
		var art:=Model.new()
		for y in [.20,.70,1.24,1.51]:
			art.box(Vector3(0,y,0),Vector3(HALF_LEAF,.097,.105),TONE,"cedar")
		for x in [-.38,.38]:
			art.box(Vector3(x,HEIGHT*.5,0),Vector3(.11,HEIGHT,.115),Color("5e4532"),"cedar")
		art.beam(Vector3(-.33,.24,.03),Vector3(.33,1.41,.03),.055,.035,TONE,"cedar")
		art.finish(leaf,"Лавҳаи дарвозаи чорво",72)
		leaves.append(leaf)
	add_to_group("orom_mechanism")
	set_physics_process(false)

func interaction_point()->Vector3:
	return to_global(Vector3(0,1.12,0))

func _allowed(actor:CharacterBody3D)->bool:
	return is_instance_valid(actor) and actor.is_on_floor() and _authority.is_valid() and bool(_authority.call(actor)) and \
		(actor.global_position+Vector3.UP*1.12).distance_squared_to(interaction_point())<=2.18*2.18

func action_for(actor:CharacterBody3D)->StringName:
	if not _allowed(actor):return &""
	return &"door_close" if is_open else &"door_open"

func use(actor:CharacterBody3D,kind:StringName)->bool:
	if kind==&"" or action_for(actor)!=kind:return false
	if is_open and occupied():return false
	is_open=not is_open
	set_physics_process(true)
	return true

func occupied()->bool:
	# Cover both whole swept halves, not just the handle or centre line.
	# Terrain and the door's own collision layer aren't part of this mask.
	var shape:=BoxShape3D.new()
	shape.size=Vector3(3.84,HEIGHT,.73)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=global_transform*Transform3D(Basis.IDENTITY,Vector3(0,HEIGHT*.5,0))
	query.collision_mask=WHO
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _physics_process(delta:float)->void:
	if not is_open and occupied():
		is_open=true
		reversals+=1
	var end:=1.0 if is_open else 0.0
	fraction=move_toward(fraction,end,SPEED*delta)
	for i in leaves.size():
		leaves[i].position.x=(-1.0 if i==0 else 1.0)*(HALF_LEAF*.5+SLIDE*fraction)
	if fraction==end:set_physics_process(false)
