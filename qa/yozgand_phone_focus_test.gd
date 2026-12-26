extends SceneTree
## Player-view camera regression. Checks actual focus camera ownership and
## complete camera/skin mask separation, and optionally renders native lift,
## focus and lower frames. The same local original assets stay mounted.
const Visual=preload("res://game/character_visual.gd")
const Model=preload("res://game/phone_model.gd")
var checks:=0
var errors:=0
var output:=""
var _render_fixture:PackedScene
func _initialize()->void:run.call_deferred()
func expect(ok:bool,label:String,detail:Variant="")->void:
	checks+=1
	if not ok:errors+=1;printerr("FAIL ",label," ",detail)
	else:print("PASS ",label," ",detail)
func tick(n:int)->void:
	for _i in n:await physics_frame
func image_of(view:Viewport)->Image:
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	return view.get_texture().get_image()
func capture(view:Viewport,label:String)->void:
	if output.is_empty():return
	expect(image_of(view).save_png(output.path_join(label+".png"))==OK,"native "+label)
func layer_config(avatar:Node3D,phone:Node3D)->bool:
	var focus:Camera3D=phone.focus_camera
	var lens:Camera3D=phone.lens
	return (avatar.arms.visible and
		(focus.cull_mask&Visual.LOCAL_PHONE_BODY_LAYER)==0 and
		(focus.cull_mask&Visual.LOCAL_PHONE_ARMS_LAYER)!=0 and
		(focus.cull_mask&Model.LAYER)!=0 and
		(lens.cull_mask&Visual.LOCAL_PHONE_BODY_LAYER)!=0 and
		(lens.cull_mask&Visual.LOCAL_PHONE_ARMS_LAYER)==0)
func run()->void:
	output=OS.get_environment("OROM_CAPTURE")
	if not output.is_empty():
		# Warm the world outside the optical test. The graphical standalone
		# source checkout loader can race runtime resource imports, unlike the
		# normal headless launch and fully exported pack.
		_render_fixture=load("res://game/yozgand/yozgand_real.tscn") as PackedScene
		RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo:=current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	await process_frame
	await process_frame
	var s:CanvasLayer
	var deadline:=Time.get_ticks_msec()+240000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		s=current_scene.get("session")
		if is_instance_valid(s) and is_instance_valid(s.visitor) and is_instance_valid(s.visitor.avatar) and s.active() and current_scene.mount_stage=="ready" and not current_scene._loading:break
	if not is_instance_valid(s) or not is_instance_valid(s.visitor) or not is_instance_valid(s.visitor.avatar) or current_scene.mount_stage!="ready":quit(2);return
	await tick(4)
	var actor:CharacterBody3D=s.visitor
	var a:Node3D=actor.avatar
	for first_person in [false,true]:
		if actor.first_person!=first_person:actor.toggle_camera()
		await tick(55)
		var prefix:="first-person" if first_person else "third-person"
		expect(s.viewport.get_camera_3d()==actor.camera and a._first_person==first_person,prefix+" baseline camera and skin")
		s.visit_controls.action_requested.emit(&"phone")
		await tick(8)
		var p:Node3D=s.handset.phone
		expect(s.viewport.get_camera_3d()==actor.camera and not p.focus_mode,prefix+" no premature camera switch during lift")
		if not first_person:capture(s.viewport,"phone-lift")
		await tick(48)
		expect(not p.focus_mode and s.viewport.get_camera_3d()==actor.camera,prefix+" fully drawn without changing viewpoint")
		s.visit_controls._activate(&"camera")
		await tick(8)
		expect(p.focus_mode and s.viewport.get_camera_3d()==p.focus_camera,prefix+" native phone camera enters")
		expect(layer_config(a,p),prefix+" display sees only local arms; selfie sees full local body")
		var full:Skeleton3D=a.skeleton
		var fp:Skeleton3D=a.arms_skeleton
		var full_wrist:Vector3=(full.global_transform*full.get_bone_global_pose(full.find_bone("Bip01 R Hand"))).origin
		var fp_wrist:Vector3=(fp.global_transform*fp.get_bone_global_pose(fp.find_bone("Bip01 R Hand"))).origin
		expect(full_wrist.distance_to(fp_wrist)<.001,prefix+" original and display rigs hold the same physical phone",full_wrist.distance_to(fp_wrist))
		if first_person and not output.is_empty():
			capture(s.viewport,"phone-focus")
		s.visit_controls.action_requested.emit(&"phone")
		await tick(2)
		expect(not p.focus_mode and s.viewport.get_camera_3d()==actor.camera,prefix+" leaves focus on the correct player camera")
		if first_person:capture(s.viewport,"phone-lower")
		await tick(45)
		expect(not p.model.visible and a._first_person==first_person and a.arms.visible==first_person,prefix+" no extra display arms after pocketing")
	# Swim-state transition fixture: exercise the actual session/handset
	# ownership state with the game mounted; not a claim about water physics.
	s.handset.toggle();await tick(55)
	var held:Node3D=s.handset.phone
	expect(held.is_open and s.viewport.get_camera_3d()==actor.camera,"unfocused phone open before swim state")
	actor.swimming=true
	s._physics_process(0.)
	expect(not held.is_open and not held.focus_mode and not s.visit_controls.phone_focus and s.viewport.get_camera_3d()==actor.camera,"swimming pockets held phone without taking the camera")
	actor.swimming=false;await tick(45)
	s.handset.toggle();await tick(55)
	expect(held.is_open,"phone can reopen after returning to dry state")
	s.handset.pocket();await tick(45)
	var opponent:=Visual.new()
	opponent.position=actor.position+Vector3(30,0,0)
	s.world.add_child(opponent)
	expect(opponent._meshes.size()>0 and opponent._meshes[0].layers&Visual.LOCAL_PHONE_BODY_LAYER==0,"another character remains on the standard render layer")
	print("YOZGAND_PHONE_FOCUS ",checks-errors,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if errors else 0)
