extends "res://game/phone.gd"
## A BMW cradle uses the same real phone UI and its single screen viewport.
## The parked glass is source-derived, not a duplicate held device.
const GLASS_SIZE := Vector2(.065,.145)
var cabin_glass:MeshInstance3D
var _parked_mat:Material
var _hand_focus:Camera3D
var _mounted_focus:Camera3D

func mounted()->bool:return is_instance_valid(cabin_glass)

func _mount_lost()->void:
	set_mount(null)

func set_mount(glass:MeshInstance3D)->void:
	if glass==cabin_glass and (glass!=null or _hand_focus==null):return
	if is_instance_valid(_hand_focus):
		if is_inside_tree() and not is_queued_for_deletion() and is_open and not call_to_ear:put_away()
		focus_camera=_hand_focus
		_hand_focus=null
		if mounted():
			cabin_glass.material_override=_parked_mat
			if cabin_glass.tree_exiting.is_connected(_mount_lost):cabin_glass.tree_exiting.disconnect(_mount_lost)
		if is_instance_valid(_mounted_focus):_mounted_focus.queue_free()
		_mounted_focus=null
		_parked_mat=null
	cabin_glass=glass
	if not mounted():return
	_parked_mat=glass.material_override
	glass.material_override=screen_mesh.material_override
	_hand_focus=focus_camera
	_mounted_focus=Camera3D.new()
	_mounted_focus.name="DockFocus"
	_mounted_focus.fov=_hand_focus.fov
	_mounted_focus.near=_hand_focus.near
	_mounted_focus.far=_hand_focus.far
	_mounted_focus.cull_mask=_hand_focus.cull_mask
	_mounted_focus.position=Vector3(0,0,.225)
	glass.add_child(_mounted_focus)
	focus_camera=_mounted_focus
	glass.tree_exiting.connect(_mount_lost)
	model.visible=false
	_pose_settled=true
	_gesture_weight=0.;hold_weight=0.;grip_weight=0.
	if not _background and not is_open:screen_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _update_pose(delta:float)->bool:
	if not mounted():return super._update_pose(delta)
	model.visible=false
	if is_open and is_instance_valid(ui) and ui.current_app=="camera":
		lens.global_position=cabin_glass.to_global(PhoneModel.FRONT_LENS if selfie else PhoneModel.REAR_LENS)
		lens.global_basis=cabin_glass.global_basis.orthonormalized()*Basis(Vector3.UP,(PI if selfie else 0.)+_camera_yaw)*Basis(Vector3.RIGHT,_camera_pitch)
		lens.fov=43. if camera_mode=="portrait" else (90. if selfie else 78.)
	return false

func public_handset_pose()->int:
	return PUBLIC_POCKET if mounted() else super.public_handset_pose()

func screen_coordinates(point:Vector2)->Vector2:
	if not mounted():return super.screen_coordinates(point)
	var origin:=cabin_glass.to_local(focus_camera.project_ray_origin(point))
	var dir:=cabin_glass.global_basis.inverse()*focus_camera.project_ray_normal(point)
	if absf(dir.z)<.00001:return Vector2(-1,-1)
	var t:float=-origin.z/dir.z
	if t<0:return Vector2(-1,-1)
	var at:=origin+dir*t
	var uv:=Vector2(.5+at.x/GLASS_SIZE.x,.5-at.y/GLASS_SIZE.y)
	return uv*Vector2(SCREEN_SIZE) if uv.x>=0 and uv.x<=1 and uv.y>=0 and uv.y<=1 else Vector2(-1,-1)

func screen_to_global(point:Vector2)->Vector3:
	if not mounted():return super.screen_to_global(point)
	var uv:=point/Vector2(SCREEN_SIZE)
	return cabin_glass.to_global(Vector3((uv.x-.5)*GLASS_SIZE.x,(.5-uv.y)*GLASS_SIZE.y,0))

func _exit_tree()->void:
	if mounted():
		if cabin_glass.tree_exiting.is_connected(_mount_lost):cabin_glass.tree_exiting.disconnect(_mount_lost)
		cabin_glass.material_override=_parked_mat
	if is_instance_valid(_mounted_focus):_mounted_focus.queue_free()
	cabin_glass=null
	if is_instance_valid(_hand_focus):focus_camera=_hand_focus
	_hand_focus=null;_mounted_focus=null;_parked_mat=null
	super._exit_tree()
