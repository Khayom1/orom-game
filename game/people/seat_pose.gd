extends RefCounted
## Forward is +Z on the art rigs. Targets are directions, not baked offsets
## from an adult: the actual upper/lower leg and arm lengths remain intact.
static func aim(s:Skeleton3D, bone:String, child:String, v:Vector3)->void:
	var i:=s.find_bone("Bip01 "+bone);var j:=s.find_bone("Bip01 "+child)
	if i<0 or j<0:return
	var a:=s.get_bone_global_pose(i);var b:=s.get_bone_global_pose(j)
	var axis:=(b.origin-a.origin).normalized()
	var q:=Quaternion(axis,v.normalized())
	var parent:=s.get_bone_parent(i)
	var pq:=s.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent>=0 else Quaternion.IDENTITY
	s.set_bone_pose_rotation(i,(pq.inverse()*q*a.basis.orthonormalized().get_rotation_quaternion()).normalized())
static func solve(s:Skeleton3D, note:bool)->float:
	for side:String in ["L","R"]:
		var signx:=1. if side=="L" else -1.
		aim(s,side+" Thigh",side+" Calf",Vector3(.055*signx,-.07,1))
		aim(s,side+" Calf",side+" Foot",Vector3(.035*signx,-1,-.07))
		aim(s,side+" UpperArm",side+" Forearm",Vector3(.18*signx,-.8,.54))
		aim(s,side+" Forearm",side+" Hand",Vector3(-.27*signx,.13 if note else -.1,.9))
	if note:aim(s,"Neck","Head",Vector3(0,.90,.26))
	var hip:=s.get_bone_global_pose(s.find_bone("Bip01 Pelvis"))
	return hip.origin.y
