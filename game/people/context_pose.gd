extends SkeletonModifier3D
## Surface activity evaluated only when the actor's distance-tier animation ticks.
## Head and hands are local to the actual articulated rig; legs keep authored gait.
const Pose:=preload("res://game/people/seat_pose.gd")
const Face:=preload("res://game/people/face_performance.gd")
var contour:=Vector3.ONE
const Kit:=preload("res://game/people/work_kit.gd")
var actor:CharacterBody3D
var kind:=""
var t:=0.
var grip:MeshInstance3D
var palm:=-1
func bind(w:CharacterBody3D,rig:Skeleton3D)->void:
	actor=w;contour=Face.profile(w.person);rig.add_child(self)
	palm=rig.find_bone("Bip01 L Hand")
	if palm>=0:
		rig.skeleton_updated.connect(_place_item)
		_sync_item()
func _sync_item()->void:
	var next:=Kit.kind_for(actor.site,actor.activity)
	if next==kind:return
	kind=next
	if next.is_empty():
		if is_instance_valid(grip):grip.hide()
		return
	if not is_instance_valid(grip):
		grip=MeshInstance3D.new();grip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grip.top_level=true;add_child(grip)
	grip.name="Work_"+kind;grip.mesh=Kit.get_mesh(kind);grip.show()
func _place_item()->void:
	if not is_inside_tree() or not is_instance_valid(actor):return
	_sync_item()
	if not is_instance_valid(grip) or not grip.visible or not is_instance_valid(actor):return
	var s:=get_skeleton()
	if not s:return
	var at:=s.global_transform*s.get_bone_global_pose(palm).origin
	var b:Basis=actor.body_art.global_basis.orthonormalized()
	grip.global_transform=Transform3D(b,at)
func _process_modification()->void:
	var s:=get_skeleton()
	if not is_instance_valid(s) or not is_instance_valid(actor):return
	Face.shape(s,contour);Face.jaw(s,actor.mouth_level)
	if actor.seated_transit:
		var prior:Array[Quaternion]=[]
		for i in s.get_bone_count():prior.append(s.get_bone_pose_rotation(i))
		Pose.solve(s,false)
		for i in s.get_bone_count():s.set_bone_pose_rotation(i,prior[i].slerp(s.get_bone_pose_rotation(i),actor.fold))
		return
	var walking:=Vector2(actor.velocity.x,actor.velocity.z).length()>.16
	var working:bool=not walking and actor.speaking<=.0 and actor.activity!="departure"
	t=actor.phase*TAU+float(actor.step_count)*.033
	if palm>=0:_sync_item()
	if working and actor.site in ["y_school","panj_school"] and actor.activity=="teach":
		var cue:=.5+.5*sin(t*.72)
		Pose.aim(s,"R UpperArm","R Forearm",Vector3(-.34,-.66+.19*cue,.56+.17*cue))
		Pose.aim(s,"R Forearm","R Hand",Vector3(-.28+.22*sin(t*.9),.25+.23*cue,.82))
	elif kind=="basket":
		Pose.aim(s,"L UpperArm","L Forearm",Vector3(.32,-.88,.03))
		Pose.aim(s,"L Forearm","L Hand",Vector3(.17,-.90,.28))
	elif working and actor.activity in ["pharmacy_stock","stock_shelf","sell_produce","shop_counter","pharmacy_counter"]:
		var desk:=.5+.5*sin(t*1.10)
		Pose.aim(s,"R UpperArm","R Forearm",Vector3(-.16,-.95+.23*desk,.22+.40*desk))
		Pose.aim(s,"R Forearm","R Hand",Vector3(.05+.24*desk,-.68+.71*desk,.48+.22*desk))
	if actor.speaking>0.:
		Pose.aim(s,"Neck","Head",Vector3(.03*sin(t*1.7),.98,.07+.05*sin(t*3.1)))
