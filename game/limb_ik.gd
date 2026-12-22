extends RefCounted
## Analytic two-bone leg reach using evaluated lengths and a forward knee pole.
## No bone scaling, assumed local calf axis, or physics-body movement.
static func solve_leg(rig:Skeleton3D,bones:Dictionary,side:String,target:Transform3D) -> void:
	var thigh:int=bones.get(side+" Thigh",-1)
	var calf:int=bones.get(side+" Calf",-1)
	var foot_id:int=bones.get(side+" Foot",-1)
	if thigh<0 or calf<0 or foot_id<0:return
	var hip:=rig.get_bone_global_pose(thigh)
	var knee:=rig.get_bone_global_pose(calf)
	var foot:=rig.get_bone_global_pose(foot_id)
	var upper:=hip.origin.distance_to(knee.origin)
	var lower:=knee.origin.distance_to(foot.origin)
	var offset:=target.origin-hip.origin
	if upper<.001 or lower<.001 or offset.length_squared()<.000001:return
	var distance:=clampf(offset.length(),absf(upper-lower)+.002,upper+lower-.002)
	var direction:=offset.normalized()
	var pole:=Vector3.BACK
	var perpendicular:=(pole-direction*pole.dot(direction)).normalized()
	if perpendicular.length_squared()<.5:perpendicular=Vector3.RIGHT
	var along:=(upper*upper-lower*lower+distance*distance)/(2.0*distance)
	var knee_target:=hip.origin+direction*along+perpendicular*sqrt(maxf(upper*upper-along*along,0.0))
	hip.basis=Basis(Quaternion((knee.origin-hip.origin).normalized(),(knee_target-hip.origin).normalized()))*hip.basis
	rig.set_bone_global_pose(thigh,hip)
	knee=rig.get_bone_global_pose(calf)
	foot=rig.get_bone_global_pose(foot_id)
	knee.basis=Basis(Quaternion((foot.origin-knee.origin).normalized(),(target.origin-knee.origin).normalized()))*knee.basis
	rig.set_bone_global_pose(calf,knee)
	foot=rig.get_bone_global_pose(foot_id)
	foot.basis=target.basis
	rig.set_bone_global_pose(foot_id,foot)
