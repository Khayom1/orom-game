extends "res://prototypes/astra_studio/viewer/entry.gd"
## Exploration only; neither the camera nor seat authority is changed.
## Adapt original authored chair motion with earlier stable hand placement,
## a concentrated sill lift and actual native driver-foot target spacing.
var invalid_solves:=0

func aim(index:int,child:int,target:Vector3)->void:
	var joint:=skeleton.get_bone_global_pose(index)
	var initial:=skeleton.get_bone_global_pose(child).origin-joint.origin
	var desired:=skeleton.to_local(target)-joint.origin
	if not initial.is_finite() or not desired.is_finite() or minf(initial.length_squared(),desired.length_squared())<.000001:
		invalid_solves+=1;return
	var a:=initial.normalized();var b:=desired.normalized()
	var rotation:Quaternion
	if a.dot(b)<-.9999:
		var side:=Vector3.UP.slide(a)
		if side.length_squared()<.01:side=Vector3.RIGHT.slide(a)
		rotation=Quaternion(side.normalized(),PI)
	else:rotation=Quaternion(a,b)
	joint.basis=Basis(rotation)*joint.basis
	if not joint.is_finite():
		invalid_solves+=1;return
	skeleton.set_bone_global_pose(index,joint)

func reach(side:String,arm:bool,target:Vector3,pole:Vector3,weight:float)->void:
	if weight<.001:return
	var a:=bone(side+(" UpperArm" if arm else " Thigh"))
	var b:=bone(side+(" Forearm" if arm else " Calf"))
	var c:=bone(side+(" Hand" if arm else " Foot"))
	if min(a,b,c)<0:invalid_solves+=1;return
	var origin:=point(a);var end_point:=point(c);var middle:=point(b)
	var p:=end_point.lerp(target,weight);var direction:=p-origin
	var u:=origin.distance_to(middle);var v:=middle.distance_to(end_point)
	if not direction.is_finite() or direction.length_squared()<.000001 or minf(u,v)<.001:
		invalid_solves+=1;return
	var axis:=direction.normalized()
	var d:=clampf(direction.length(),absf(u-v)+.001,u+v-.001)
	var h:=(u*u+d*d-v*v)/(2.*d)
	var perpendicular:=pole.slide(axis)
	if perpendicular.length_squared()<.0001:perpendicular=(middle-origin).slide(axis)
	if perpendicular.length_squared()<.0001:perpendicular=Vector3.UP.slide(axis)
	if perpendicular.length_squared()<.0001:perpendicular=Vector3.RIGHT.slide(axis)
	var offset:=perpendicular.normalized()*sqrt(maxf(u*u-h*h,0.))
	var end:=skeleton.get_bone_global_pose(c).basis
	aim(a,b,origin+axis*h+offset)
	aim(b,c,origin+axis*d)
	if not arm:
		var foot:=skeleton.get_bone_global_pose(c)
		foot.basis=end
		skeleton.set_bone_global_pose(c,foot)

var right_mid:=Vector3(-.10,.51,-.14)
var right_mid_start:=1.45
var right_mid_end:=1.90
var right_final_start:=2.12
var right_final_end:=2.69
var right_forward_start:=1.15
var right_forward_end:=1.50
var right_bias:=Vector3.ZERO

func pose(t:float)->void:
	var sit:=smoothstep(0.,2.85,t)
	var turn:=smoothstep(1.12,2.46,t)
	actor.global_position=Vector3.ZERO
	player.seek(sit*player.current_animation_length,true)
	var yaw_basis:=Basis(Vector3.UP,lerpf(-PI/2.,-PI,turn))
	actor.basis=yaw_basis
	var authored_height:=point(bone("Pelvis")).y
	actor.basis=Basis(Vector3.RIGHT,deg_to_rad(25.)*smoothstep(1.65,2.85,t))*yaw_basis
	var hip:=point(bone("Pelvis"))
	var slide:=smoothstep(.36,2.18,t)
	actor.global_position+=Vector3(lerpf(-1.064,-.36,slide),authored_height-.064*smoothstep(.7,1.44,t),lerpf(-.06,.042,slide))-hip
	var spine:=bone("Spine1")
	var spine_pose:=skeleton.get_bone_global_pose(spine)
	var duck:=.35*smoothstep(.45,1.1,t)*(1.-smoothstep(1.67,2.4,t))
	spine_pose.basis=Basis(Vector3.RIGHT,duck)*spine_pose.basis
	skeleton.set_bone_global_pose(spine,spine_pose)
	hip=point(bone("Pelvis"))
	for side:String in ["L","R"]:
		var sx:float=-1. if side=="L" else 1.
		var foot_t:=smoothstep(1.35,2.57,t) if side=="L" else smoothstep(.78,1.84,t)
		# Lift only while crossing the actual sill, then settle down instead
		# of raising both knees into the wheel/column after entering.
		var ankle:=Vector3(-1.09,.10,-.06-sx*.1).lerp(Vector3(-.36+sx*.16,.3767,-.413),foot_t)
		ankle.y+=.235*exp(-pow((foot_t-.40)/.25,2.))
		if side=="R":ankle.z=lerpf(-.16,-.413,smoothstep(right_forward_start,right_forward_end,t))
		var seat_knee:=Vector3(-.615,.720,-.239) if side=="L" else Vector3(-.067,.706,-.237)
		var final_pole:=seat_knee-point(bone(side+" Thigh"))
		var knee_turn:=smoothstep(1.42,2.57,t) if side=="L" else smoothstep(1.65,2.37,t)
		var knee:=Vector3(-1.,.18,0.).lerp(final_pole.normalized(),knee_turn)
		if side=="R":
			var low_pole:Vector3=right_mid-point(bone("R Thigh"))
			knee=Vector3(-1.,.18,0.).lerp(low_pole.normalized(),smoothstep(right_mid_start,right_mid_end,t))
			knee=knee.lerp(final_pole.normalized(),smoothstep(right_final_start,right_final_end,t))
			knee+=right_bias*pow(sin(PI*clampf((t-1.35)/.72,0.,1.)),2.)
		reach(side,false,ankle,knee,smoothstep(.22,.79,t))
		# Keep hands in front of bent torso, not behind through the B-pillar.
		var brace:=smoothstep(.52,.94,t)*(1.-smoothstep(2.1,2.62,t))
		var local_hand:=hip+Vector3.UP*.14+actor.global_basis.z.normalized()*.24+actor.global_basis.x.normalized()*sx*.16
		var pole:=actor.global_basis.x.normalized()*sx*.5+Vector3.DOWN
		reach(side,true,local_hand,pole,brace)
		var hand_t:=smoothstep(2.1,2.94,t) if side=="L" else smoothstep(1.95,2.65,t)
		var wheel_basis:=Basis(Vector3.RIGHT,-.36)
		var radial:=Vector3(sx*.16,.112,0.).normalized()
		var wrist:=Vector3(-.36,.812,-.313)+wheel_basis*(radial*.215+Vector3.BACK*.070)
		reach(side,true,wrist,Vector3(sx*.45,-1.,.24),hand_t)
