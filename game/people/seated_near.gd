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
var rig:Skeleton3D
var settled:=false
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
	rig=sk
	var mesh:MeshInstance3D=visual.find_children("*","MeshInstance3D",true,false)[0]
	Art.tint(mesh,p)
	driver=SeatDriver.new();driver.contour=Face.profile(p);driver.note=write;driver.phase=float(posmod(String(p.id).hash(),97))/11.;sk.add_child(driver)
	anim=visual.find_children("*","AnimationPlayer",true,false)[0]
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip:=anim.get_animation("idle");clip.loop_mode=Animation.LOOP_LINEAR
	anim.play("idle");anim.advance(driver.phase);driver.height=Pose.solve(sk,write,driver.phase)
	visual.position.y=(.075-driver.height)*size_factor
# Physics parenting remains live. The taxi/household rider already held a
# static authored pose, but disabling the parent callback did not disable its
# independently processed SkeletonModifier3D. Resolve the final BASE pose once;
# restoring an engine modifier's transient result would leave a standing body.
func freeze_cabin_pose()->void:
	if settled or not is_instance_valid(rig) or not driver:return
	settled=true;set_process(false)
	driver.active=false
	rig.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	# setup() installed the base seated pose. Compose the same face/jaw and
	# neck as the ordinary post-animation modifier, then keep bone-local values.
	driver.height=Pose.solve(rig,driver.note,driver.phase)
	Face.shape(rig,driver.contour);Face.jaw(rig,driver.mouth_level)
	if not driver.note:
		Pose.aim(rig,"Neck","Head",Vector3(.055*sin(driver.phase*.43),.985,.04+.034*sin(driver.phase*.69)))
func set_voice_level(value:float)->void:
	if not is_instance_valid(driver):return
	var level:=clampf(value,0.,1.)
	if driver.mouth_level==level:return
	driver.mouth_level=level
	if settled and is_instance_valid(rig):Face.jaw(rig,level)
func _exit_tree()->void:
	if is_instance_valid(visual):Art.detach_rig_mesh(visual)
func _process(dt:float)->void:
	tick+=dt;stamp+=dt
	if tick<1./17.:return
	driver.phase+=tick;anim.advance(tick);tick=0.
	if driver.height>.1:visual.position.y=(.075-driver.height)*size_factor
