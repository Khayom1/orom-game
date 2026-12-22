extends RefCounted
## Original contact-aware breaststroke/tread pose on the imported skin. Body
## inclination matches the owning capsule; local joint reach preserves length.
const LimbIK=preload("res://game/limb_ik.gd")
const WaterMotion=preload("res://game/swim_motion.gd")
var weight:=0.0
var glide:=0.0
var pitch:=0.0
var phase:=0.0
var _clock:=0.0

func advance(delta:float,active:bool,velocity:Vector3,physical_pose:=Vector2(-1,-1)) -> void:
	delta=clampf(delta,0,.25)
	if physical_pose.x>=0:
		weight=clampf(physical_pose.x,0,1);glide=clampf(physical_pose.y,0,1)
	else:
		weight=move_toward(weight,1.0 if active else 0.0,delta*2.8)
		var wanted:=smoothstep(.15,1.45,Vector2(velocity.x,velocity.z).length()) if active else 0.0
		glide=lerpf(glide,wanted,1.0-exp(-delta*5.5))
	pitch=WaterMotion.MAX_PITCH*weight*glide
	if active or weight>.001:_clock+=delta*lerpf(.55,1.15,glide)
	phase=fposmod(_clock,1.0)

func apply_body(visual:Node3D) -> void:
	# Rotate around hips rather than the feet, keeping the surface draft finite.
	var rotation:=Basis(Vector3.RIGHT,pitch)
	var hips:=Vector3(0,WaterMotion.HIP_HEIGHT,0)
	var offset:Vector3=(hips-rotation*hips)*(visual.target_height/1.74)
	visual.body.position=offset
	visual.body.rotation.x=pitch
	if visual.arms!=null:
		visual.arms.position=offset
		visual.arms.rotation.x=pitch

func apply_legs(rig:Skeleton3D,bones:Dictionary) -> void:
	if weight<.001:return
	var pull:=smoothstep(.18,.46,phase)*(1.0-smoothstep(.57,.82,phase))
	var spread:=smoothstep(.40,.60,phase)*(1.0-smoothstep(.65,.92,phase))
	for side:String in ["L","R"]:
		var index:int=bones.get(side+" Foot",-1)
		if index<0:continue
		var sign_x:=1.0 if side=="L" else -1.0
		var foot:=rig.get_bone_global_pose(index)
		var goal:=foot
		var flutter:=.5+.5*sin(phase*TAU+(PI if side=="R" else 0.0))
		var moving:=Vector3(sign_x*(.10+.09*pull+.14*spread),foot.origin.y+.40*pull,-.14*pull)
		var idle:=Vector3(sign_x*(.12+.035*flutter),foot.origin.y+.13*flutter,.08*sin(phase*TAU))
		goal.origin=foot.origin.lerp(idle.lerp(moving,glide),weight)
		LimbIK.solve_leg(rig,bones,side,goal)
	# Raise the face relative to the pitched torso; do not force the neck through
	# a global target or leave the face directed into the lake while travelling.
	var head:int=bones.get("Head",-1)
	if head>=0:
		var pose:=rig.get_bone_global_pose(head)
		pose.basis=Basis(Vector3.RIGHT,-pitch*.82)*pose.basis
		rig.set_bone_global_pose(head,pose)

func _stroke_hand(side:String) -> Vector3:
	var sign_x:=-1.0 if side=="R" else 1.0
	var extended:=Vector3(sign_x*.19,1.92,.015)
	var sweep:=Vector3(sign_x*.52,1.49,.05)
	var recovery:=Vector3(sign_x*.18,1.28,.22)
	if phase<.29:return extended.lerp(sweep,smoothstep(0.0,.29,phase))
	if phase<.54:return sweep.lerp(recovery,smoothstep(.29,.54,phase))
	if phase<.82:return recovery.lerp(extended,smoothstep(.54,.82,phase))
	return extended

func apply_arms(visual:Node3D,rig:Skeleton3D,bones:Dictionary) -> void:
	if weight<.001:return
	for side:String in ["R","L"]:
		var sign_x:=-1.0 if side=="R" else 1.0
		var idle:=Vector3(sign_x*(.40+.08*sin(phase*TAU)),1.27+.055*cos(phase*TAU),.22+.10*cos(phase*TAU))
		var target:Vector3=visual.body.global_transform*idle.lerp(_stroke_hand(side),glide)
		var pole:=Vector3(sign_x*.65,-.25,.48)
		visual._reach_hand(rig,bones,side,target,weight,pole)
		# Actual skinned palm/finger measurements: hand X follows fingers and
		# +Y faces out of the palm, on both hands. Pitch puts local +Z downward.
		var upright:=Basis(Vector3.BACK,Vector3.DOWN,Vector3.RIGHT)
		var prone:=Basis(Vector3.UP,Vector3.BACK,Vector3.RIGHT)
		var hand_basis:=upright.slerp(prone,glide)
		visual._pose_hand_basis(rig,bones,side,visual.body.global_basis*hand_basis,weight)
		visual._grip_fingers(rig,bones,side,.13,weight)

func diagnostics() -> Dictionary:
	return {"weight":weight,"glide":glide,"pitch_radians":pitch,"stroke_phase":phase}
