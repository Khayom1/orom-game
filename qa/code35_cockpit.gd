extends SceneTree
## Real title menu -> Panj -> authored door interaction -> real camera action.
## Capture is opt-in; headless can test framing/rotation but not actual pixels.
var total:=0
var bad:=0
func ck(ok:bool,label:String)->bool:
	total+=1
	if not ok:bad+=1
	print("COCKPIT35 ",("PASS" if ok else "FAIL")," ",label)
	return ok
func _initialize()->void:go.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func capture(label:String)->void:
	if DisplayServer.get_name()=="headless" or OS.get_environment("OROM_CAM_DIR").is_empty():return
	RenderingServer.set_render_loop_enabled(true)
	for i in 4:
		await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	ck(im!=null and im.save_png(OS.get_environment("OROM_CAM_DIR")+"/"+label+".png")==OK,"actual "+label+" image")
	RenderingServer.set_render_loop_enabled(false)
func go()->void:
	RenderingServer.set_render_loop_enabled(false)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(4)
	var g:=current_scene
	var solo:=g.find_child("SoloButton",true,false) as Button
	if not ck(is_instance_valid(solo),"stock Solo"):quit(1);return
	solo.pressed.emit()
	for i in 1600:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and is_instance_valid(g.session.fleet) and g.session.fleet.parking_ready and is_instance_valid(g.session.fleet.panj_bmw):break
	var s:CanvasLayer=g.session
	if not ck(is_instance_valid(s) and is_instance_valid(s.fleet.panj_bmw),"actual Panj loaded"):quit(1);return
	var f:Node3D=s.fleet;var ctrl:Control=s.visit_controls
	var spawn:Vector3=s.visitor.global_position
	for car:RigidBody3D in f.cars:
		if car.global_position.distance_to(spawn)>16:continue
		var door:Vector3=f.door_position(car,0)
		var model:String=car.model_key
		s.visitor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
		s.visitor.last_safe_position=s.visitor.global_position;s.visitor.reset_motion();await ticks(12)
		ctrl._activate(&"context");await ticks(5)
		if not ck(f.is_driver() and f.current==car,model+" driver door/HUD"):continue
		ctrl._activate(&"reverse");ctrl._activate(&"range_d") # P -> D
		ctrl.keyboard_keys[KEY_W]=true;await ticks(30)
		ck(car.get_longitudinal_speed_mps()>.1,"moving: "+model)
		ctrl.look_delta=Vector2(-300.,60.);await ticks(2)
		ck(f._look.length()>.2,model+" external free orbit active")
		ctrl.look_delta=Vector2(-300.,100.);ctrl._activate(&"camera");await ticks(1)
		var b:=car.global_basis.orthonormalized()
		var local_forward:Vector3=b.inverse()*(-f.camera.global_basis.z)
		ck(f._interior and f._look==Vector2.ZERO and absf(local_forward.x)<.002 and local_forward.z<-.93,model+" moving: interior faces forward after left orbit + residual drag")
		if model=="bmw_m5_cs":
			var eye:Vector3=car.to_local(f.camera.global_position)-car.get_visual_datum_local_m()
			ck(eye.distance_to(Vector3(-.39,1.19,-.033))<.002 and absf(local_forward.y-sin(-.045))<.003,"BMW eye/direction "+str([eye,local_forward]))
			ck(car.has_near_visual(),"real detailed BMW cabin loaded")
			ctrl.keyboard_keys.erase(KEY_W)
			await capture("bmw-cockpit")
		ctrl.look_delta=Vector2(-240.,-55.);await ticks(2)
		ck(f._look.length()>.2,model+" interior free look still works")
		ctrl.look_delta=Vector2(-360.,-100.);ctrl._activate(&"camera");await ticks(1)
		var rel:Vector3=Basis(Vector3.UP,car.global_rotation.y).inverse()*(f.camera.global_position-(car.global_position+Vector3.UP*.67))
		ck(not f._interior and f._look==Vector2.ZERO and absf(rel.x)<.02 and rel.z>1.0,model+" exterior returns behind car immediately "+str(rel))
		ctrl.keyboard_keys.erase(KEY_W);ctrl.keyboard_keys[KEY_SPACE]=true;await ticks(100);ctrl.keyboard_keys.erase(KEY_SPACE)
		ctrl._activate(&"exit_vehicle");await ticks(8)
		ck(not f.aboard,model+" real exit")
	print("COCKPIT35_TOTAL ",total-bad,"/",total)
	quit(1 if bad else 0)
