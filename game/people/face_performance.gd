extends RefCounted
## Reuses the 25-bone original skins. Real jaw/eye weights stay with their base
## mesh. Never replace identity textures or add draw calls, bones or new actors.
const Mouth:=preload("res://game/people/voice_jaws.json")
static func profile(p:Dictionary)->Vector3:
	if p.own_art:return Vector3.ONE
	var h:=String(p.id).hash()
	# Conservative per-character casting silhouette. Width/depth/height move
	# the entire weighted head incl. jaw, eyes, rims, and hair, avoiding seams.
	var a:=float(posmod(h^(h>>12),21)-10)/10.
	var b:=float(posmod((h>>4)^(h>>17),19)-9)/9.
	return Vector3(1.+a*.055,1.+b*.036,1.-a*.026+b*.012)
static func shape(s:Skeleton3D,scale_:Vector3)->void:
	var head:=s.find_bone("Bip01 Head")
	if head>=0 and scale_!=Vector3.ONE:s.set_bone_pose_scale(head,scale_)
static func level(row:Array,t:float)->float:
	if row.size()!=2 or t<=0. or t>=float(row[0])*.001:return 0.
	var digits:String=row[1];if digits.length()==0:return 0.
	var at:=t*float(Mouth.data.samples_per_second)
	var i:=clampi(floori(at),0,digits.length()-1);var j:=mini(i+1,digits.length()-1)
	return lerpf(digits.substr(i,1).hex_to_int()/15.,digits.substr(j,1).hex_to_int()/15.,at-floorf(at))
static func jaw(s:Skeleton3D,level_:float)->void:
	var i:=s.find_bone("Bip01 Jaw")
	if i<0:return
	# Compose against bind-rest rather than repeatedly multiplying last
	# frame's pose; silence closes exactly. No cumulative jaw dislocation.
	var neutral:=s.get_bone_rest(i).basis.get_rotation_quaternion()
	s.set_bone_pose_rotation(i,neutral*Quaternion(Vector3.RIGHT,clampf(level_,0.,1.)*.125))
