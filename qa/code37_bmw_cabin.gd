extends SceneTree
## Shipped solo title -> Panj visitor parking -> actual interaction. Optional native capture via OROM_CAM_DIR.
var total:=0
var bad:=0
func ck(ok:bool,label:String)->bool:
	total+=1
	if not ok:bad+=1
	print("CABIN37 ",("PASS" if ok else "FAIL")," ",label)
	return ok
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func capture(label:String)->void:
	var dir:=OS.get_environment("OROM_CAM_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless":return
	RenderingServer.set_render_loop_enabled(true)
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	ck(im!=null and im.save_png(dir+"/"+label+".png")==OK,"stock "+label+" image")
	RenderingServer.set_render_loop_enabled(false)
func run()->void:
	# Native display must present real warm-up frames while the Solo loading fence is active.
	RenderingServer.set_render_loop_enabled(DisplayServer.get_name()!="headless")
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(4)
	var g:=current_scene
	var solo:=g.find_child("SoloButton",true,false) as Button
	if not ck(is_instance_valid(solo),"Solo button"):quit(1);return
	solo.pressed.emit()
	for i in 2400:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and is_instance_valid(g.session.fleet) and g.session.fleet.parking_ready and is_instance_valid(g.session.fleet.panj_bmw):break
	var s:CanvasLayer=g.session
	if not ck(is_instance_valid(s) and is_instance_valid(s.fleet.panj_bmw),"Panj BMW fully built"):quit(1);return
	RenderingServer.set_render_loop_enabled(false)
	var f:Node3D=s.fleet
	var car:RigidBody3D=f.panj_bmw
	var c:Node3D=car._art.cabin_courtesy
	ck(not c.handset.visible and not c.courtesy.visible and not c.is_processing(),"unused BMW: dock empty, lamp and processing off")
	var door:Vector3=f.door_position(car,0)
	s.visitor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
	s.visitor.last_safe_position=s.visitor.global_position
	s.visitor.reset_motion();await ticks(12)
	var ctrl:Control=s.visit_controls;ctrl._activate(&"context");await ticks(5)
	if not ck(f.is_driver() and f.current==car,"BMW driver entered by normal door"):quit(1);return
	ck(c.occupied and c.handset.visible and c._last_speed==0,"original mounted device screen on with live telemetry")
	ck(c.courtesy.visible and c.courtesy.light_energy>.5 and c.front_lens.material_override.emission_energy_multiplier>1.0,"door lights both diffuser surfaces and casts local light")
	ck(c.front_lens.position.y>1.20 and c.rear_lens.position.y>1.20 and not c.courtesy.shadow_enabled,"overhead mounting/no extra shadow map")
	ctrl._activate(&"camera");await ticks(5)
	var cam:Camera3D=f.camera
	var screen:MeshInstance3D=c.handset.get_node("Screen")
	ck(f._interior and cam.is_position_in_frustum(screen.global_position) and c.handset.global_transform.is_finite(),"physical handset screen inside stock interior camera")
	await capture("bmw37-arrival")
	await ticks(230)
	ck(c.intensity<.005 and not c.courtesy.visible and c.sky_fill.visible and c.handset.visible,"courtesy fades out; dock remains on")
	# Test telemetry independent of transmission starting in P.
	var before:Vector3=car.linear_velocity
	car.linear_velocity=car.global_basis*(-Vector3.BACK)*10.0
	c._update_reading()
	ck(absi(c._last_speed-36)<=2 and c._last_bearing>=0 and c._last_bearing<360,"36 km/h and real world heading")
	car.linear_velocity=before
	s.handset.toggle();await ticks(90)
	ck(s.handset.phone.model.visible and not c.handset.visible,"drawing the handheld turns off the mounted display")
	s.handset.pocket();await ticks(90)
	ck(c.handset.visible and not s.handset.phone.model.visible,"pocket restores the mounted display")
	await capture("bmw37-driving")
	ctrl._activate(&"exit_vehicle");await ticks(8)
	ck(not f.aboard and not c.handset.visible and c.courtesy.visible,"exit takes phone and illuminates headliner")
	await ticks(300)
	ck(not c.courtesy.visible and not c.is_processing(),"no remaining update/light after exit")
	print("CABIN37_TOTAL ",total-bad,"/",total)
	quit(1 if bad else 0)
