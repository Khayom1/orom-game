extends SceneTree
## Native primary scene, real controls and original skinned mesh; not a device
## performance test. The old sideways wrist still passed generic 5-pad checks.
const HandSkin=preload("res://qa/hand_skin.gd")
const Visual=preload("res://game/character_visual.gd")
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
	var pinky_base_gap:=INF
	var thumb_side_gap:=INF
	var outside_x:float=-INF
	for v:Dictionary in vertices:
		var pt:Vector3=p.model.to_local(HandSkin.world_point(rig,v))
		if v.palm:outside_x=maxf(outside_x,pt.x)
		if v.label.begins_with("Bip01 R Finger4") and pt.y<-.08085 and absf(pt.x)<.035:
			pinky_base_gap=minf(pinky_base_gap,pt.distance_to(Vector3(pt.x,-.08085,clampf(pt.z,-.0041,.0041))))
		if v.label.begins_with("Bip01 R Finger0") and pt.x>.03475 and pt.y>-.075:
			thumb_side_gap=minf(thumb_side_gap,pt.distance_to(Vector3(.039,pt.y,clampf(pt.z,-.0041,.0041))))
		if pt.z<-.004 and pt.z>-.045:
			for y:float in [.055,.033,.011]:
				lens_gap=minf(lens_gap,Vector2(pt.x+.023,pt.y-y).length())
	expect(lens_gap>.009,label+" grip clears all three back optical windows",lens_gap)
	var contact:=HandSkin.phone_contacts(a,p.model.global_transform,vertices)
	expect(wrist.y<-.060 and wrist.x<.070 and outside_x<.070,label+" palm supports the bottom corner instead of protruding sideways",{"wrist":wrist,"palm_max_x":outside_x})
	expect(contact.screen_intrusions==0 and contact.deep_case_intrusions==0,label+" weighted skin does not pierce the display or case",contact)
	var max_back_gap:=0.
	for digit in range(1,4):
		max_back_gap=maxf(max_back_gap,float(contact.digits.get("Bip01 R Finger%d"%digit,INF)))
	expect(max_back_gap<.006,label+" index, middle and ring rest close to the backplate",max_back_gap)
	expect(pinky_base_gap<.006 and thumb_side_gap<.006,label+" little finger braces bottom, thumb opposes side",{"base_gap_m":pinky_base_gap,"thumb_gap_m":thumb_side_gap})
	var max_angle:=0.0
	var min_parallel:=1.0
	var min_lane_gap:=INF
	var max_length_change:=0.0
	var previous:Array[Vector2]=[]
	for digit in range(1,5):
		var base:=rig.find_bone("Bip01 R Finger%d"%digit)
		var first:=rig.find_bone("Bip01 R Finger%d1"%digit)
		var second:=rig.find_bone("Bip01 R Finger%d2"%digit)
		var start:=rig.get_bone_global_pose(base).origin
		var middle:=rig.get_bone_global_pose(first).origin
		var tip:=rig.get_bone_global_pose(second)
		max_angle=maxf(max_angle,rad_to_deg((middle-start).angle_to(tip.origin-middle)))
		max_angle=maxf(max_angle,rad_to_deg(tip.basis.x.angle_to(tip.origin-middle)))
		max_length_change=maxf(max_length_change,absf(start.distance_to(middle)-rig.get_bone_rest(first).origin.length()))
		max_length_change=maxf(max_length_change,absf(middle.distance_to(tip.origin)-rig.get_bone_rest(second).origin.length()))
		var lane_axis:=Vector2(.908,.418)
		var digits:Array[Vector2]=[]
		for at:Vector3 in [start,middle,tip.origin,tip.origin+tip.basis.x*.014]:
			var q:Vector3=p.model.to_local(rig.global_transform*at)
			digits.append(Vector2(q.x,q.y))
		if not previous.is_empty():
			min_parallel=minf(min_parallel,(digits[3]-digits[0]).normalized().dot((previous[3]-previous[0]).normalized()))
			min_lane_gap=minf(min_lane_gap,previous.map(func(v):return v.dot(lane_axis)).min()-digits.map(func(v):return v.dot(lane_axis)).max())
		previous=digits
	expect(max_angle<45. and max_length_change<.0005,label+" fingers bend gently without changing phalanx lengths",{"max_bend_deg":max_angle,"length_change_m":max_length_change})
	expect(min_parallel>.9 and min_lane_gap>.008,label+" four digit chains follow distinct uncrossed lanes",{"parallel":min_parallel,"lane_gap_m":min_lane_gap})
	expect(a.phone_contact_ready(p.hand_target(),p.model.global_transform),label+" evaluated wrist and digits follow the physical handset")
func ready(game:Node)->bool:
	return is_instance_valid(game.session) and game.mount_stage=="ready" and not game.menu.visible and game.session.active() and is_instance_valid(game.session.visitor) and is_instance_valid(game.session.handset)

func touch(at:Vector2)->void:
	for pressed:bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=root.get_final_transform()*at
		event.index=0
		event.pressed=pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

func action(session:CanvasLayer, id:StringName)->bool:
	var centers:Dictionary=session.visit_controls.action_centers()
	if not centers.has(id):return false
	await touch(centers[id])
	return true

func check_transition(s:CanvasLayer,actor:CharacterBody3D,opening:bool,label:String)->void:
	var ownership:=true
	var layers:=true
	var gameplay_seen:=false
	var phone_seen:=false
	for i in 80:
		if opening and i==45:
			expect(not phone_seen and gameplay_seen,label+" fully raised without taking player camera")
			expect(await action(s,&"camera"),label+" explicit viewpoint button")
		await tick(1)
		# Sample camera state after player/handset pose updates for this tick.
		await process_frame
		var p:Node3D=s.handset.phone
		var camera:Camera3D=s.viewport.get_camera_3d()
		if camera==actor.camera:
			gameplay_seen=true
		elif is_instance_valid(p) and camera==p.focus_camera and p.focus_mode:
			phone_seen=true
			layers=layers and (camera.cull_mask & Visual.LOCAL_PHONE_BODY_LAYER)==0 and (camera.cull_mask & Visual.LOCAL_PHONE_ARMS_LAYER)!=0 and actor.avatar.arms.visible
		else:ownership=false
	expect(ownership,label+" camera never becomes null, selfie lens, or stale camera")
	expect(layers,label+" focused view suppresses the local head while preserving evaluated hand rig")
	expect(phone_seen if opening else gameplay_seen,label+" hands control to the expected camera")
	expect(s.viewport.get_camera_3d()==(s.handset.phone.focus_camera if opening else actor.camera),label+" ends on correct native camera")

func run()->void:
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(2)
		return
	for _i in 8:await process_frame
	var game:Node=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	if not is_instance_valid(solo):
		printerr("District title did not offer solo play")
		quit(2)
		return
	await touch(solo.get_global_rect().get_center())
	var deadline:=Time.get_ticks_msec()+45000
	while not ready(game) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not ready(game):
		printerr("District never staged gameplay/handset ready: ",game.mount_stage)
		quit(2)
		return
	var s:CanvasLayer=game.session
	var actor:CharacterBody3D=s.visitor
	var a:Node3D=actor.avatar
	var vertices:=HandSkin.points(a,"R")
	expect(vertices.size()>100,"using imported weighted player hand")
	expect(await action(s,&"camera"),"native viewpoint button opens first-person")
	await tick(65)
	expect(a._first_person,"on-foot first-person arm skin is visible before phone")
	s.handset.directory="user://qa-primary-phone-grip"
	expect(await action(s,&"phone"),"actual gameplay phone button raises handset")
	await check_transition(s,actor,true,"first-person open")
	var p:Node3D=s.handset.phone
	if not is_instance_valid(p):
		printerr("Physical phone did not initialize")
		quit(2)
		return
	expect(p.focus_mode and p.focus_camera==s.viewport.get_camera_3d(),"raise and focus through the player control")
	expect(not a._first_person and a.arms.visible and (p.lens.cull_mask & Visual.LOCAL_PHONE_ARMS_LAYER)==0 and (p.lens.cull_mask & Visual.LOCAL_PHONE_BODY_LAYER)!=0,"selfie lens sees full authored body, without duplicate first-person arms")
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
	expect(p.selfie and not a._first_person and p.lens.global_position.distance_to(rear)>.008 and p.camera_viewport.world_3d==s.viewport.world_3d,"front lens switches to full character in user's actual district")
	expect(await action(s,&"phone"),"actual phone button pockets from first person")
	await check_transition(s,actor,false,"first-person close")
	expect(not p.focus_mode and not p.model.visible and p.grip_weight==0.0 and a._phone_weight==0.0 and not a.held_pose_update.is_valid(),"pocket hides prop and completely releases hand update")
	expect(a._first_person and a.arms.visible and actor.camera==s.viewport.get_camera_3d(),"original first-person camera and arms restored")
	expect(await action(s,&"camera"),"native viewpoint button switches into third-person")
	await tick(65)
	expect(not a._first_person and not a.arms.visible and s.viewport.get_camera_3d()==actor.camera,"third-person normally shows the original mesh without duplicate arms")
	expect(await action(s,&"phone"),"actual phone button raises the handset in third person")
	await check_transition(s,actor,true,"third-person open")
	inspect(a,p,vertices,"third-person held")
	expect(await action(s,&"phone"),"actual phone button pockets from third person")
	await check_transition(s,actor,false,"third-person close")
	expect(not a._first_person and not a.arms.visible and actor.camera==s.viewport.get_camera_3d(),"original third-person view and body restored after pocket")
	expect(p.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and p.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"pocket stops both rendering viewports")
	print("YOZGAND_PHONE_GRIP ",checks-errors,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if errors else 0)
