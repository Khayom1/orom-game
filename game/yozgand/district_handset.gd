extends Node
## The native 3D handset is lazy: a walk or drive with it pocketed never renders
## the app screen or lens. Settings/media are separate from the coastal save.
const Phone = preload("res://game/phone.gd")
var phone:Node3D
var actor:CharacterBody3D
var district:Node3D
var controls:Control
var session:CanvasLayer
var directory:String
var _focus_requested:=false

func setup(owner:CanvasLayer,player:CharacterBody3D,land:Node3D,input:Control,path:String)->void:
	session=owner;actor=player;district=land;controls=input;directory=path
	set_physics_process(false)

func toggle()->void:
	if not is_instance_valid(phone):
		phone=Phone.new()
		phone.save_directory=directory
		phone.district_world=district
		add_child(phone)
		phone.setup(actor,null)
		phone.pose_driven_externally=true
		phone.state_changed.connect(_changed)
	if phone.is_open:
		pocket()
		return
	_focus_requested=true
	# The pose callback runs after the body turns and before its wrist/digits
	# solve, so even an abrupt turn cannot leave the phone in last tick's hand.
	actor.avatar.held_pose_update=_sync_grip
	phone.toggle()
	set_physics_process(true)

func pocket()->void:
	_focus_requested=false
	if is_out():phone.put_away()

func is_out()->bool:return is_instance_valid(phone) and phone.is_open

func _changed(open:bool,focused:bool)->void:
	controls.phone_focus=open
	controls.reset_input()
	controls.queue_redraw()
	actor.avatar.set_phone_camera_active(focused,actor.first_person)

func _sync_grip(delta:float)->void:
	if phone.sync_held_pose(delta,actor.avatar.global_rotation.y-PI):
		actor.avatar.set_phone_pose(phone.hand_target(),phone.grip_weight,phone.grip_basis(),true)

func _physics_process(_delta:float)->void:
	if not is_instance_valid(phone):return
	if _focus_requested and phone.is_open and phone.hold_weight>=.999:
		if actor.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform):
			phone.set_focus(true)
			_focus_requested=false
	if not phone.is_open and phone.grip_weight<=0.:
		actor.avatar.held_pose_update=Callable()
		set_physics_process(false)

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		pocket()
