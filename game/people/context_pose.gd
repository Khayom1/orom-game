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
	actor=w;kind=Kit.kind(w.person);contour=Face.profile(w.person);rig.add_child(self)
	palm=rig.find_bone("Bip01 L Hand")
	if kind=="" or palm<0:return
	grip=MeshInstance3D.new();grip.name="Work_"+kind;grip.mesh=Kit.get_mesh(kind)
	grip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;grip.top_level=true
	add_child(grip);rig.skeleton_updated.connect(_place_item)
	_place_item()
func _place_item()->void:
	if not is_instance_valid(grip) or not is_inside_tree() or not is_instance_valid(actor):return
	var s:=get_skeleton()
	if not s:return
	var at:=s.global_transform*s.get_bone_global_pose(palm).origin
	var b:Basis=actor.body_art.global_basis.orthonormalized()
	if kind!="basket":b=b.rotated(b.x,-.18+sin(t*.9)*.045)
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
	if kind in ["lesson","clinic","desk","ledger","exercise"]:
		var shoulder:=Vector3(.14,-.91,.32) if not working else Vector3(.16,-.78,.52)
		Pose.aim(s,"L UpperArm","L Forearm",shoulder)
		Pose.aim(s,"L Forearm","L Hand",Vector3(-.30,.18 if working else -.35,.88))
		if kind=="lesson" and working:
			Pose.aim(s,"R UpperArm","R Forearm",Vector3(-.34,-.55,.70))
			Pose.aim(s,"R Forearm","R Hand",Vector3(-.36+.24*sin(t*.7),.43+.22*cos(t*.8),.84))
		elif kind in ["desk","clinic"] and working:
			Pose.aim(s,"R UpperArm","R Forearm",Vector3(-.15,-.85,.46))
			Pose.aim(s,"R Forearm","R Hand",Vector3(.45,-.1,.76))
	elif kind=="basket":
		Pose.aim(s,"L UpperArm","L Forearm",Vector3(.32,-.88,.03))
		Pose.aim(s,"L Forearm","L Hand",Vector3(.17,-.90,.28))
	if working and actor.activity in ["tend_fruit","vine_check"]:
		# The actor faces the actual retained tree/trellis. The arm moves
		# from the basket towards the branch and back at a modest cadence.
		var handoff:=smoothstep(.04,.85,.5+.5*sin(t*1.05))
		Pose.aim(s,"R UpperArm","R Forearm",Vector3(-.26,lerpf(-.90,.18,handoff),lerpf(.25,.86,handoff)))
		Pose.aim(s,"R Forearm","R Hand",Vector3(.38,lerpf(-.52,.32,handoff),.82))
		Pose.aim(s,"Neck","Head",Vector3(-.06,.98,lerpf(.19,-.06,handoff)))
	if actor.speaking>0.:
		Pose.aim(s,"Neck","Head",Vector3(.03*sin(t*1.7),.98,.07+.05*sin(t*3.1)))
