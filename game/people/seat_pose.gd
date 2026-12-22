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
static func to_page(s:Skeleton3D,side:String,target:Vector3)->void:
	var arm:=s.find_bone("Bip01 "+side+" UpperArm");var elbow:=s.find_bone("Bip01 "+side+" Forearm");var wrist:=s.find_bone("Bip01 "+side+" Hand")
	var a:=s.get_bone_global_pose(arm).origin;var b:=s.get_bone_global_pose(elbow).origin;var c:=s.get_bone_global_pose(wrist).origin
	var l1:=a.distance_to(b);var l2:=b.distance_to(c);var unit:=(target-a).normalized()
	var d:=clampf(a.distance_to(target),absf(l1-l2)+.001,l1+l2-.002)
	var along:=(d*d+l1*l1-l2*l2)/(2.*d)
	var pole:=Vector3(1. if side=="L" else -1.,-.8,-.2).slide(unit).normalized()
	var elbow_pos:=a+unit*along+pole*sqrt(maxf(0.,l1*l1-along*along))
	aim(s,side+" UpperArm",side+" Forearm",elbow_pos-a)
	aim(s,side+" Forearm",side+" Hand",a+unit*d-s.get_bone_global_pose(elbow).origin)
static func solve(s:Skeleton3D, note:bool, drift:float=0.)->float:
	var hip:=s.get_bone_global_pose(s.find_bone("Bip01 Pelvis"))
	for side:String in ["L","R"]:
		var signx:=1. if side=="L" else -1.
		aim(s,side+" Thigh",side+" Calf",Vector3(.055*signx,-.07,1))
		aim(s,side+" Calf",side+" Foot",Vector3(.035*signx,-1,-.07))
		if note:
			# The chair is 0.418m and desktop 0.758m above floor. Aim at that
			# actual plane instead of putting small children's wrists below it.
			var pen_trace:=.028*sin(drift*2.7) if side=="R" else 0.
			to_page(s,side,Vector3(signx*.108+pen_trace,hip.origin.y+.274,.324+.012*cos(drift*2.1)))
		else:
			aim(s,side+" UpperArm",side+" Forearm",Vector3(.18*signx,-.8,.54))
			aim(s,side+" Forearm",side+" Hand",Vector3(-.27*signx,-.1,.9))
	if note:aim(s,"Neck","Head",Vector3(0,.90,.26))
	return hip.origin.y
