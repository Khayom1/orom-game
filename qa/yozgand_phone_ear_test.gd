extends SceneTree
## Actual primary district phone/controller and imported player skin. The
## injectable voice fixture drives call states, never real microphone I/O.
const Phone=preload("res://game/phone.gd")
const HandSkin=preload("res://qa/hand_skin.gd")
class VoiceFixture extends Node:
	signal peer_presence_changed(present:bool)
	signal call_state_changed(state:String)
	signal call_status_changed(text:String)
	signal ping_changed(ms:int)
	var call_state:="idle"
	var call_muted:=false
	var answers:=0
	var answer_gate:Callable
	func set_handset_answer_gate(gate:Callable)->void:answer_gate=gate
	func phone_ready()->bool:return true
	func phone_ping_ms()->int:return 1
	func call_answer(accept:bool)->bool:
		if call_state!="incoming" or (accept and (not answer_gate.is_valid() or not answer_gate.call())):return false
		answers+=1
		change("active" if accept else "idle")
		return true
	func call_hangup()->void:change("idle")
	func call_set_muted(next:bool)->void:call_muted=next
	func change(state:String)->void:
		call_state=state
		call_state_changed.emit(state)

var errors:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func tick(n:int)->void:
	for i in n:await physics_frame
func expect(ok:bool,label:String,detail:Variant="")->void:
	checks+=1
	if not ok:errors+=1;printerr("FAIL ",label," ",detail)
	else:print("PASS ",label," ",detail)

func head_vertices(avatar:Node3D)->Array[Vector3]:
	var rig:Skeleton3D=avatar.skeleton
	var head:=rig.find_bone("Bip01 Head")
	var result:Array[Vector3]=[]
	for mesh:MeshInstance3D in avatar.body.find_children("*","MeshInstance3D",true,false):
		if mesh.skin==null:continue
		for surface in mesh.mesh.get_surface_count():
			var src:Array=mesh.mesh.surface_get_arrays(surface)
			var positions:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=src[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=src[Mesh.ARRAY_WEIGHTS]
			if weights.is_empty():continue
			for i in positions.size():
				for j in 4:
					var id:int=indices[4*i+j]
					if weights[4*i+j]>.90 and rig.find_bone(mesh.skin.get_bind_name(id))==head:
						result.append(mesh.skin.get_bind_pose(id)*positions[i])
	return result

func inspect_motion(avatar:Node3D,phone:Node3D,head:Array[Vector3])->Dictionary:
	var frame:Transform3D=avatar.phone_head_frame()
	var case:Transform3D=phone.model.global_transform
	var inverse:=case.affine_inverse()*frame
	var clashes:=0
	var gap:=INF
	for v:Vector3 in head:
		var pt:=inverse*v
		if absf(pt.x)<.039 and absf(pt.y)<.08085:
			if pt.z>.0:gap=minf(gap,pt.z-.0043)
			if absf(pt.z)<.0043:clashes+=1
	var rig:Skeleton3D=avatar.skeleton
	var wrist:Vector3=(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand"))).origin
	return {"collisions":clashes,"head_clearance_m":gap,"wrist_error_m":wrist.distance_to(phone.hand_target())}

func capture(session:CanvasLayer,phone:Node3D)->void:
	var path:=OS.get_environment("OROM_CAPTURE")
	if path.is_empty():return
	var camera:=Camera3D.new()
	camera.near=.025;camera.far=12.;camera.fov=41.0
	session.world.add_child(camera)
	camera.make_current()
	var actor:Node3D=session.visitor
	var basis:=Basis(Vector3.UP,actor.yaw)
	camera.global_position=actor.global_position+basis*Vector3(.86,1.67,-.88)
	camera.look_at(phone.model.global_position.lerp(actor.global_position+Vector3.UP*1.48,.34))
	await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	RenderingServer.force_draw(false)
	expect(root.get_texture().get_image().save_png(path.path_join("call-at-ear.png"))==OK,"native close-up written")
	camera.global_position=actor.global_position+basis*Vector3(.64,1.77,-1.92)
	camera.look_at(actor.global_position+Vector3.UP*1.40)
	await process_frame
	RenderingServer.force_draw(false)
	await process_frame
	RenderingServer.force_draw(false)
	expect(root.get_texture().get_image().save_png(path.path_join("call-gameplay.png"))==OK,"native gameplay view written")
	camera.queue_free()
	actor.camera.make_current()

func run()->void:
	if not OS.get_environment("OROM_CAPTURE").is_empty():RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo:=current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	await process_frame
	await process_frame
	for _i in 1200:
		await physics_frame
		if is_instance_valid(current_scene.session) and is_instance_valid(current_scene.session.visitor) and current_scene.session.active():break
	if not is_instance_valid(current_scene.session) or not is_instance_valid(current_scene.session.visitor):quit(2);return
	var s:CanvasLayer=current_scene.session
	if not is_instance_valid(s):quit(2);return
	var actor:CharacterBody3D=s.visitor
	var avatar:Node3D=actor.avatar
	var voice:=VoiceFixture.new()
	s.add_child(voice)
	s.handset.setup(s,actor,s.world,s.visit_controls,"user://qa-phone-ear",voice)
	var head:=head_vertices(avatar)
	expect(head.size()>100,"using real imported head vertices",head.size())
	actor.toggle_camera()
	await tick(35)
	voice.change("incoming")
	await tick(3)
	expect(not s.handset.is_out() and voice.answers==0,"incoming call does not summon handset or answer")
	s.visit_controls.action_requested.emit(&"phone")
	await tick(65)
	var phone:Node3D=s.handset.phone
	expect(not phone.focus_mode and not s.handset.focused_call_recipient(),"drawing for an incoming call cannot answer without explicit view")
	s.visit_controls._activate(&"camera")
	await tick(8)
	var button:=phone.ui.find_child("DistrictPhoneAnswer",true,false) as Button
	expect(is_instance_valid(button) and phone.focus_mode and phone.ui.current_app=="phone","accept button is on the physical phone",phone.ui.current_app)
	if not is_instance_valid(button):quit(1);return
	var chest:Vector3=phone.model.global_position
	expect(not phone.call_to_ear and phone.call_ear_weight==0.,"ringing keeps readable pose")
	button.pressed.emit()
	await tick(2)
	expect(voice.call_state=="active" and voice.answers==1 and phone.call_to_ear,"physical accept raises the phone only after ACTIVE")
	var wrist_gap:=0.0
	var collisions:=0
	for i in 34:
		await tick(1)
		var info:=inspect_motion(avatar,phone,head)
		wrist_gap=maxf(wrist_gap,info.wrist_error_m)
		collisions+=int(info.collisions)
	expect(phone.call_ear_weight>=.999 and phone.model.visible and phone.model.global_position.distance_to(chest)>.19,"phone moves from chest to right ear")
	expect(not phone.focus_mode and not actor.first_person and not avatar._first_person and s.viewport.get_camera_3d()==actor.camera,"regular third-person camera shows character accepting")
	expect(phone.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and phone.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"unused phone and lens viewports pause at ear")
	expect(collisions==0 and wrist_gap<.012,"lift arc avoids head and wrist stays on case",{"head_vertex_overlaps":collisions,"wrist_error_m":wrist_gap})
	var ear_gap:=float(inspect_motion(avatar,phone,head).head_clearance_m)
	expect(ear_gap>=.006 and ear_gap<=.025,"real right-ear geometry sits beside the speaker",ear_gap)
	var skin:=HandSkin.phone_contacts(avatar,phone.model.global_transform,HandSkin.points(avatar,"R"))
	expect(skin.screen_intrusions==0 and skin.deep_case_intrusions==0,"held grip stays out of the glass and shell",skin)
	await capture(s,phone)
	actor.yaw+=1.6
	await tick(8)
	var ear:Transform3D=Phone.ear_phone_transform(avatar)
	expect(phone.model.global_position.distance_to(ear.origin)<.001,"turn follows evaluated head without object drift")
	voice.call_hangup()
	await tick(4)
	expect(not phone.call_to_ear and phone.call_ear_weight<1.0 and phone.call_ear_weight>0.,"hang-up reverses the gesture smoothly")
	await tick(75)
	expect(not phone.is_open and not phone.model.visible and phone.grip_weight==.0 and not avatar.phone_ear_pose_update.is_valid(),"hangup releases the prop and stops the ear solver")
	expect(actor.first_person and avatar._first_person,"original camera mode is restored after the call")
	print("YOZGAND_PHONE_EAR ",checks-errors,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if errors else 0)
