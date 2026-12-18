extends SceneTree
## Native primary scene, real controls and original skinned mesh; not a device
## performance test. The old sideways wrist still passed generic 5-pad checks.
const HandSkin=preload("res://qa/hand_skin.gd")
var errors:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func expect(ok:bool,label:String,detail:Variant="")->void:
	checks+=1
	if not ok:errors+=1;printerr("FAIL ",label," ",detail)
	else:print("PASS ",label," ",detail)
func tick(n:int)->void:
	for i in n:await physics_frame
func inspect(a:Node3D,p:Node3D,vertices:Array[Dictionary],label:String)->void:
	var rig:Skeleton3D=a.skeleton
	var wrist:Vector3=p.model.to_local(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin)
	var hand_id:=rig.find_bone("Bip01 R Hand")
	var forearm:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Forearm")).origin
	var axis:Vector3=rig.global_basis*rig.get_bone_global_pose(hand_id).basis.x
	var angle:=rad_to_deg(axis.angle_to(p.model.to_global(wrist)-forearm))
	expect(angle<40.0,label+" relaxed wrist instead of a right-angle bend",angle)
	var screen_normal:Vector3=p.model.global_basis.z.normalized()
	expect(screen_normal.dot(p.model.global_position.direction_to(a.head_position_world()))>.92,label+" glass faces the character’s head")
	var lens_gap:=INF
	var outside_x:float=-INF
	for v:Dictionary in vertices:
		var pt:Vector3=p.model.to_local(HandSkin.world_point(rig,v))
		if v.palm:outside_x=maxf(outside_x,pt.x)
		if pt.z<-.004 and pt.z>-.035:
			for y:float in [.055,.033,.011]:
				lens_gap=minf(lens_gap,Vector2(pt.x+.023,pt.y-y).length())
	expect(lens_gap>.009,label+" grip clears all three back optical windows",lens_gap)
	var contact:=HandSkin.phone_contacts(a,p.model.global_transform,vertices)
	expect(wrist.y<-.060 and wrist.x<.070 and outside_x<.070,label+" palm supports the bottom corner instead of protruding sideways",{"wrist":wrist,"palm_max_x":outside_x})
	expect(contact.screen_intrusions==0 and contact.deep_case_intrusions==0 and contact.digits.size()==5 and contact.digits.values().all(func(distance):return distance<.008),label+" all five original pads touch without skin piercing glass/case",contact)
	expect(a.phone_contact_ready(p.hand_target(),p.model.global_transform),label+" evaluated wrist and digits follow the physical handset")
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tick(12)
	var s:CanvasLayer=current_scene.session
	var actor:CharacterBody3D=s.visitor
	var a:Node3D=actor.avatar
	var vertices:=HandSkin.points(a,"R")
	expect(vertices.size()>100,"using imported weighted player hand")
	actor.toggle_camera()
	await tick(65)
	expect(a._first_person,"on-foot first-person arm skin is visible before phone")
	s.handset.directory="user://qa-primary-phone-grip"
	s.visit_controls.action_requested.emit(&"phone")
	await tick(80)
	var p:Node3D=s.handset.phone
	expect(p.focus_mode and p.focus_camera==s.viewport.get_camera_3d(),"raise and focus through the player control")
	expect(not a._first_person and not a.arms.visible,"full character remains visible to selfie lens even when starting in first person")
	inspect(a,p,vertices,"held")
	var largest_delta:=0.0
	for change in [1.3,-2.3]:
		actor.yaw+=change
		for frame in 8:
			await tick(1)
			var rig:Skeleton3D=a.skeleton
			var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
			largest_delta=maxf(largest_delta,wrist.distance_to(p.hand_target()))
		inspect(a,p,vertices,"turn %.1f"%change)
	expect(largest_delta<.025,"no one-frame hand drift while turning",largest_delta)
	p.open_app("camera")
	var rear:=p.lens.global_position as Vector3
	p.switch_lens()
	await tick(4)
	expect(p.selfie and not a._first_person and p.lens.global_position.distance_to(rear)>.008,"front lens switches to full character, not invisible head/arms-only")
	s.visit_controls.action_requested.emit(&"phone")
	await tick(60)
	expect(not p.focus_mode and not p.model.visible and p.grip_weight==0.0 and a._phone_weight==0.0 and not a.held_pose_update.is_valid(),"pocket hides prop and completely releases hand update")
	expect(a._first_person and a.arms.visible and actor.camera==s.viewport.get_camera_3d(),"original first-person camera and arms restored")
	print("YOZGAND_PHONE_GRIP ",checks-errors,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if errors else 0)
