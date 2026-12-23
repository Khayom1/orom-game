extends RefCounted
const Frusta:=preload("res://game/yozgand/view_frustum_snapshot.gd")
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
		for plane:Plane in Frusta.planes(c):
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
# Regional skins end at 173 m + 9 m fade. The 10 m margin additionally covers
# the long van, pivot offset and rounding. No in-view spawn within this range.
const SAFE_EYE_M:=192.
const FORWARD_IN:=232.
const FORWARD_OUT:=250.

static func _phone_eye(session:CanvasLayer)->Camera3D:
	var handset:=session.get("handset") as Node
	if not is_instance_valid(handset):return null
	var phone:=handset.get("phone") as Node
	if not is_instance_valid(phone):return null
	var vp:=phone.get("camera_viewport") as SubViewport
	var lens:=phone.get("lens") as Camera3D
	return lens if is_instance_valid(vp) and vp.render_target_update_mode!=SubViewport.UPDATE_DISABLED else null

static func observed(session:CanvasLayer,world:Node3D,p:Vector3,profile:Dictionary={})->bool:
	var main:=world.get_viewport().get_camera_3d()
	if is_instance_valid(main) and main.global_position.distance_squared_to(p)<=SAFE_EYE_M*SAFE_EYE_M and _in_view(main,p,profile):return true
	var phone:=_phone_eye(session)
	return is_instance_valid(phone) and phone.global_position.distance_squared_to(p)<=SAFE_EYE_M*SAFE_EYE_M and _in_view(phone,p,profile)

static func beyond_visible_ahead(session:CanvasLayer,world:Node3D,p:Vector3)->bool:
	var main:=world.get_viewport().get_camera_3d()
	if not is_instance_valid(main) or main.global_position.distance_squared_to(p)<=SAFE_EYE_M*SAFE_EYE_M:return false
	if not main.is_position_in_frustum(p+Vector3.UP*.9):return false
	var phone:=_phone_eye(session)
	return not is_instance_valid(phone) or phone.global_position.distance_squared_to(p)>SAFE_EYE_M*SAFE_EYE_M
