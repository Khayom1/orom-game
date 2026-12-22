extends "res://qa/yozgand_sidearm_touch_test.gd"
## Requires the stock licensed avatar and isolated user:// (tools/fetch_character.py).
## Exercises the real third-person and first-person bones, not just IK targets.
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"native stock Solo tap"):await finish();return
	prop=s.sidearm
	var a:CharacterBody3D=s.visitor
	var h:Node3D=a.avatar
	if not check(h.ready_for_animation and h.skeleton and h.arms_skeleton,"real rig and authored arms loaded"):await finish();return
	for first in [false,true]:
		if a.first_person!=first:touch(&"camera")
		a.pitch=-.07
		await frames(65)
		var initial:Vector3=h.hand_transform().origin
		var forward:=Vector3.FORWARD.rotated(Vector3.UP,a.yaw)
		touch(&"solo_punch");await frames(10)
		var pos:Vector3=h.hand_transform().origin
		var offset:=pos-initial
		var target_error:=pos.distance_to(h.solo_punch_target)
		print("PUNCH_RIG first=",first," forward=",forward.dot(offset)," displacement=",offset.length()," error=",target_error," pos=",pos," target=",h.solo_punch_target)
		check(h._first_person==first and h.arms.visible==first,"correct skinned rig selected for camera "+str(first))
		check(forward.dot(offset)>.20 and offset.length()>.25 and target_error<.185,"real wrist advances near authored pose "+str(first))
		check(a.camera.is_position_in_frustum(pos),"visible camera projects extended hand "+str(first))
		await frames(28)
		check(h.solo_punch_weight==0. and h.hand_transform().origin.distance_to(pos)>.2,"real wrist returns to locomotion "+str(first))
	print("PUNCH_SKIN ",checks-failures,"/",checks)
	await finish()
