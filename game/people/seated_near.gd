extends Node3D
## At most two nearest pupils get living close-up handwriting / attention.
## All others remain actual articulated poses in the shared seating batches.
const Pose:=preload("res://game/people/seat_pose.gd")
const Face:=preload("res://game/people/face_performance.gd")
const Art:=preload("res://game/people/people_art.gd")
class SeatDriver extends SkeletonModifier3D:
	var contour:=Vector3.ONE
	var mouth_level:=0.
	var note:=true
	var phase:=0.
	var height:=0.
	func _process_modification()->void:
		var s:=get_skeleton()
		if not s:return
		height=Pose.solve(s,note,phase)
		Face.shape(s,contour);Face.jaw(s,mouth_level)
		if not note:
			Pose.aim(s,"Neck","Head",Vector3(.055*sin(phase*.43),.985,.04+.034*sin(phase*.69)))
var visual:Node3D
var anim:AnimationPlayer
var driver:SeatDriver
var p:Dictionary
var stamp:=0.
var tick:=0.
var size_factor:=1.
func setup(pupil:Dictionary,packed:PackedScene,write:bool)->void:
	p=pupil;name=String(p.id).validate_node_name()
	set_meta(&"seated_resident",p.id)
	size_factor=Art.adult_scale(p);visual=packed.instantiate();visual.scale=Vector3.ONE*size_factor
	add_child(visual)
	var sk:Skeleton3D=visual.find_children("*","Skeleton3D",true,false)[0]
	var mesh:MeshInstance3D=visual.find_children("*","MeshInstance3D",true,false)[0]
	Art.tint(mesh,p)
	driver=SeatDriver.new();driver.contour=Face.profile(p);driver.note=write;driver.phase=float(posmod(String(p.id).hash(),97))/11.;sk.add_child(driver)
	anim=visual.find_children("*","AnimationPlayer",true,false)[0]
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip:=anim.get_animation("idle");clip.loop_mode=Animation.LOOP_LINEAR
	anim.play("idle");anim.advance(driver.phase);driver.height=Pose.solve(sk,write,driver.phase)
	visual.position.y=(.075-driver.height)*size_factor
func set_voice_level(value:float)->void:
	if is_instance_valid(driver):driver.mouth_level=clampf(value,0.,1.)
func _exit_tree()->void:
	if is_instance_valid(visual):Art.detach_rig_mesh(visual)
func _process(dt:float)->void:
	tick+=dt;stamp+=dt
	if tick<1./17.:return
	driver.phase+=tick;anim.advance(tick);tick=0.
	if driver.height>.1:visual.position.y=(.075-driver.height)*size_factor
