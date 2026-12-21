extends RefCounted
## A four-metre car can already occupy the screen when its centre is just
## outside a frustum. Be conservative, including a live independent phone lens.
static func _in_view(c:Camera3D,feet:Vector3,profile:Dictionary={})->bool:
	if not is_instance_valid(c) or not c.is_inside_tree():return false
	if not profile.is_empty():
		# Even an oblique long van may enter view before its centre. The
		# AABB encloses every yaw, mirrors and wheels. Camera planes face out.
		var hull:Array=profile.hull
		var center:Array=profile.hull_center
		var r:=.22+Vector2(float(hull[0])*.5,float(hull[2])*.5).length()+Vector2(float(center[0]),float(center[2])).length()
		var h:=float(hull[1])*.5+.28
		var middle:=feet+Vector3.UP*float(center[1])
		for plane:Plane in c.get_frustum():
			var n:=plane.normal
			if plane.distance_to(middle)>r*(absf(n.x)+absf(n.z))+h*absf(n.y):return false
		return true
	if c.is_position_in_frustum(feet+Vector3.UP*.90):return true
	for dx:float in [-2.3,2.3]:
		for dz:float in [-2.3,2.3]:
			for dy:float in [.16,1.62]:
				if c.is_position_in_frustum(feet+Vector3(dx,dy,dz)):return true
	# If the camera is literally inside that guard volume, do not conjure a
	# vehicle around it even if none of the corners is within the field of view.
	return c.global_position.distance_squared_to(feet+Vector3.UP*.89)<10.8
static func observed(session:CanvasLayer,world:Node3D,p:Vector3,profile:Dictionary={})->bool:
	if _in_view(world.get_viewport().get_camera_3d(),p,profile):return true
	var handset:=session.get("handset") as Node
	if not is_instance_valid(handset):return false
	var phone:=handset.get("phone") as Node
	if not is_instance_valid(phone):return false
	var vp:=phone.get("camera_viewport") as SubViewport
	var lens:=phone.get("lens") as Camera3D
	return is_instance_valid(vp) and vp.render_target_update_mode!=SubViewport.UPDATE_DISABLED and _in_view(lens,p,profile)
