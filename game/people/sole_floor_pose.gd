extends SkeletonModifier3D
## Correct articulated shoes only at the close tier, after authored animation.
## The physics tick owns body support; do not trace or move a collider here.
const Sole=preload("res://game/people/sole_hulls.gd")
var actor:CharacterBody3D
var legs:Array=[]
func bind(a:CharacterBody3D,s:Skeleton3D,key:String)->void:
	actor=a
	for side:String in ["L","R"]:
		legs.append([s.find_bone("Bip01 "+side+" Thigh"),s.find_bone("Bip01 "+side+" Calf"),s.find_bone("Bip01 "+side+" Foot"),Sole.markers(key,side)])
	s.add_child(self)
func _process_modification()->void:
	if not actor or not actor.is_inside_tree() or not actor.is_near or actor.seated_transit or not actor.is_on_floor():return
	var s:=get_skeleton();var norm:=actor.get_floor_normal()
	if not s or norm.y<.57:return
	var floor_pt:=actor.global_position
	for k in 2:
		var leg:Array=legs[k];var fid:int=leg[2]
		if fid<0 or leg[3].is_empty():continue
		var foot:=s.get_bone_global_pose(fid)
		var marker:=Sole.lowest(leg[3],s.global_transform*foot,norm)
		var h:=floor_pt.y-(norm.x*(marker.x-floor_pt.x)+norm.z*(marker.z-floor_pt.z))/norm.y
		var target_y:float=actor._shoe_support.skin_y(actor,Vector3(marker.x,h,marker.z))
		var edge:=Sole.edge_inset(actor,actor._shoe_support,leg[3],s.global_transform*foot,marker,Vector3(marker.x,h,marker.z),norm)
		var correction:=clampf(maxf(target_y-marker.y,edge)+.001,0.,.18)
		if correction>.003:_solve(s,leg,foot,correction)
static func _solve(s:Skeleton3D,leg:Array,foot:Transform3D,rise:float)->void:
	var a:int=leg[0];var b:int=leg[1];var c:int=leg[2]
	if a<0 or b<0:return
	var hip:=s.get_bone_global_pose(a);var knee:=s.get_bone_global_pose(b)
	var target:=foot.origin+s.global_basis.inverse()*(Vector3.UP*rise)
	var l1:=hip.origin.distance_to(knee.origin);var l2:=knee.origin.distance_to(foot.origin)
	var dir:=(target-hip.origin).normalized()
	var d:=clampf(hip.origin.distance_to(target),absf(l1-l2)+.001,l1+l2-.001)
	var along:=(l1*l1-l2*l2+d*d)/(2.*d)
	var pole:=(knee.origin-hip.origin).slide(dir)
	if pole.length_squared()<.00016:pole=Vector3.BACK.slide(dir)
	var dest:=hip.origin+dir*along+pole.normalized()*sqrt(maxf(0.,l1*l1-along*along))
	hip.basis=Basis(Quaternion((knee.origin-hip.origin).normalized(),(dest-hip.origin).normalized()))*hip.basis;s.set_bone_global_pose(a,hip)
	knee=s.get_bone_global_pose(b)
	var ankle:=s.get_bone_global_pose(c)
	knee.basis=Basis(Quaternion((ankle.origin-knee.origin).normalized(),(target-knee.origin).normalized()))*knee.basis;s.set_bone_global_pose(b,knee)
	ankle=s.get_bone_global_pose(c);ankle.basis=foot.basis;s.set_bone_global_pose(c,ankle)
