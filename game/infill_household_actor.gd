extends CharacterBody3D
## Bounded, offline-only household walker. This is not a village job,
## conversation, dynamic nav or replica subsystem.
const Character=preload("res://game/character_visual.gd")
const Fit=preload("res://game/household_appearance.gd")
const CAPSULE_MASK:=1|2|4|16
var member:Dictionary={}
var actor_id:=""
var lane:=0
var cursor:=0
var dwell:=0.0
var travelled:=0.0
var ready_for_visit:=false
var avatar:Node3D
var fitted:BoneAttachment3D
var observer:Node3D
var path:Array[Vector3]=[]
var _yaw:=0.0
var _animation_accumulator:=0.0
var _pace:=1.08

static func capsule(fit:Dictionary)->CapsuleShape3D:
	var size:=CapsuleShape3D.new()
	size.height=float(fit.height)*.967
	size.radius=clampf(size.height*.164,.18,.28)
	return size

func configure(person:Dictionary,viewer:Node3D,scene_path:Array[Vector3],lane_id:int,resume:Dictionary)->void:
	member=person
	actor_id=str(person.id);observer=viewer;path=scene_path;lane=lane_id
	cursor=clampi(int(resume.get("cursor",1)),0,path.size()-1)
	dwell=clampf(float(resume.get("dwell",0.0)),0,10)
	_yaw=float(resume.get("yaw",0.0))

func _ready()->void:
	var fit:Dictionary=Fit.describe(member)
	if fit.is_empty() or path.size()<2:
		set_physics_process(false);return
	name=actor_id
	avatar=Character.new()
	avatar.set("model_index",int(fit.model))
	add_child(avatar)
	fitted=Fit.equip(avatar,actor_id,[member])
	if fitted==null:
		hide();set_physics_process(false);return
	var body_shape:=capsule(fit)
	var shape:=CollisionShape3D.new()
	shape.shape=body_shape;shape.position.y=body_shape.height*.5
	add_child(shape)
	collision_layer=4;collision_mask=CAPSULE_MASK
	floor_snap_length=.34
	floor_stop_on_slope=true
	_pace=.81 if fit.stage in ["child","elder"] else 1.08
	add_to_group("orom_infill_resident")
	set_meta("display_name",str(member.name))
	ready_for_visit=true

func capture(into:Dictionary)->void:
	into.position=global_position
	into.cursor=cursor
	into.dwell=dwell
	into.yaw=_yaw

func park()->void:
	set_physics_process(false)
	collision_layer=0;collision_mask=0
	hide()

func _physics_process(delta:float)->void:
	if not ready_for_visit:return
	var here:=global_position
	var towards:=path[cursor]-here;towards.y=0.0
	var player_close:=is_instance_valid(observer) and here.distance_squared_to(observer.global_position)<.76*.76
	var target:=Vector3.ZERO
	if dwell>0:
		dwell=maxf(0,dwell-delta)
	elif towards.length()<.095:
		cursor=(cursor+1)%path.size()
		dwell=1.15+float(posmod(actor_id.hash()+cursor,5))*.34
	elif not player_close:
		target=towards.normalized()*_pace
		_yaw=atan2(-towards.x,-towards.z)
	velocity.x=move_toward(velocity.x,target.x,delta*6.0)
	velocity.z=move_toward(velocity.z,target.z,delta*6.0)
	if not is_on_floor():velocity.y-=9.8*delta
	move_and_slide()
	var slide_velocity:=get_real_velocity()
	travelled+=Vector2(global_position.x-here.x,global_position.z-here.z).length()
	_animation_accumulator+=delta
	if _animation_accumulator>=.048:
		avatar.update_motion(_animation_accumulator,slide_velocity,false,false,is_on_floor(),_yaw,false)
		_animation_accumulator=0.0
