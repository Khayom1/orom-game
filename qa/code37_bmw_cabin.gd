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
func touch_at(point:Vector2)->void:
	for pressed:bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=17;e.position=point;e.pressed=pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

func touch_icon(s:CanvasLayer,action:StringName)->void:
	var p:Vector2=s.visit_controls.action_centers()[action]
	await touch_at(p/Vector2(s.viewport.size_2d_override)*Vector2(root.size))

func hold_icon(s:CanvasLayer,action:StringName,count:int)->void:
	var p:Vector2=s.visit_controls.action_centers()[action]
	p=p/Vector2(s.viewport.size_2d_override)*Vector2(root.size)
	var e:=InputEventScreenTouch.new();e.index=18;e.position=p;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events()
	await ticks(count)
	e=InputEventScreenTouch.new();e.index=18;e.position=p;e.pressed=false
	Input.parse_input_event(e);Input.flush_buffered_events();await ticks(3)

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
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
	for i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var g:=current_scene
	if not is_instance_valid(g):quit(2);return
	var solo:=g.find_child("SoloButton",true,false) as Button
	if not ck(is_instance_valid(solo),"Solo button"):quit(1);return
	solo.pressed.emit()
	for i in 4600:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.mount_stage=="ready" and is_instance_valid(g.session.fleet) and g.session.fleet.parking_ready:break
	var s:CanvasLayer=g.session
	if not is_instance_valid(s) or g.mount_stage!="ready":ck(false,"Panj world fully built");quit(1);return
	RenderingServer.set_render_loop_enabled(false)
	var f:Node3D=s.fleet
	var orders:RefCounted=f.orders
	var start:Vector3=s.visitor.global_position
	var row:Dictionary=orders._row_for("bmw_m5_cs")
	orders.request("bmw_m5_cs");await ticks(4)
	var car:RigidBody3D=orders.owned(row.instance_id)
	if not is_instance_valid(car):
		var dims:Vector3=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd").get_stage_spec("bmw_m5_cs").dims
		for ring:float in [8.,16.,26.,40.,58.,80.]:
			for angle:float in [0.,60.,120.,180.,240.,300.]:
				var pos:=start+Basis(Vector3.UP,deg_to_rad(angle)).z*ring
				pos.y=s.world.visit_floor_at(pos.x,pos.z)+.07
				if not s.world.valid_visit_position(pos):continue
				s.visitor.global_position=pos;s.visitor.last_safe_position=pos;s.visitor.reset_motion();s.world.set_visit_focus(pos)
				await ticks(6)
				if orders.find_delivery(pos,s.visitor.yaw,dims,null,"bmw_m5_cs").is_empty():continue
				orders.next_request=0;orders.request("bmw_m5_cs");await ticks(4)
				car=orders.owned(row.instance_id)
				if is_instance_valid(car):break
			if is_instance_valid(car):break
	if not ck(is_instance_valid(car) and car==f.panj_bmw,"Panj BMW truly ordered in current world"):quit(1);return
	car.far_visual(false)
	var c:Node3D=car._art.cabin_courtesy
	for i in 4:await process_frame
	ck(not c.handset.visible and not c.courtesy.visible and not c.is_processing(),"unused BMW: dock empty, lamp and processing off")
	var door:Vector3=f.door_position(car,0)
	s.visitor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
	s.visitor.last_safe_position=s.visitor.global_position
	s.visitor.reset_motion();await ticks(12)
	var ctrl:Control=s.visit_controls;f._update_near(false);ctrl._activate(&"context")
	for i in 150:
		await physics_frame
		if f.is_driver():break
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
	var ph:Node3D=s.handset.phone
	var walk_cam:Camera3D=ph._hand_focus
	ck(ph.mounted() and ph.cabin_glass==screen and screen.material_override==ph.screen_mesh.material_override and not ph.is_open and not ph.model.visible,"actual game phone in BMW holder before tapping it")
	await touch_icon(s,&"phone");await ticks(3)
	ck(ph.is_open and ph.focus_mode and s.viewport.get_camera_3d()==ph.focus_camera and not ph.model.visible and c.handset.visible and ph.public_handset_pose()==0,"HUD phone icon selects BMW holder, not the hand")
	var at:=Vector2(410,907)
	var point:Vector2=ph.focus_camera.unproject_position(ph.screen_to_global(at))
	ck(ph.screen_coordinates(point).distance_to(at)<1.,"selected physical glass has correct touch UV")
	await touch_at(point/Vector2(s.viewport.size_2d_override)*Vector2(root.size));await ticks(3)
	ck(ph.ui.current_app=="camera" and ph.camera_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"touching the dock Camera icon runs the real app")
	await touch_icon(s,&"camera");await ticks(3)
	ck(not ph.is_open and s.viewport.get_camera_3d()==cam and not ph.model.visible and c.handset.visible and ph.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and ph.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"returns to prior road view, no hidden rendering")
	# Test the actual drive/HUD path (not keyboard simulated). Use short
	# signed movement to keep the original valid parking footprint nearby.
	await touch_icon(s,&"reverse");await touch_icon(s,&"range_d")
	ck(car.driver_range==1,"actual HUD selects D")
	var origin:Vector3=car.global_position
	var gear_axis:Vector3=-car.global_basis.z
	await hold_icon(s,&"accelerate",90)
	ck((car.global_position-origin).dot(gear_axis)>.2,"actual held accelerator drives BMW forward")
	await hold_icon(s,&"brake",100)
	await touch_icon(s,&"reverse");await touch_icon(s,&"range_r")
	ck(car.driver_range==-1,"actual HUD selects R")
	origin=car.global_position
	gear_axis=-car.global_basis.z
	await hold_icon(s,&"accelerate",90)
	ck((car.global_position-origin).dot(gear_axis)<-.2,"actual held accelerator drives BMW backward")
	await hold_icon(s,&"brake",100)
	await touch_icon(s,&"reverse");await touch_icon(s,&"range_p")
	# Drive history cannot be overwritten by a predicted-valid yet invalid
	# current center. Preserve recorded legal point and public snapshot isolation.
	var honest:Transform3D=car.global_transform
	var saved:Transform3D=f._saved
	var trail:int=f._recovery_trail.size()
	f._remember_drive_recovery(false,true,false,4)
	ck(f._saved==saved and f._recovery_trail.size()==trail,"invalid current location never poisons legal recovery history")
	var public:Dictionary=car.get_telemetry()
	var grounded:int=car.get_grounded_wheel_count()
	var count:=0
	for wheel:Dictionary in public.get("wheels",[]):
		if wheel.get("grounded",false):count+=1
	ck(grounded==count,"scalar grounded count equals complete snapshot")
	if not public.get("wheels",[]).is_empty():public.wheels[0].grounded=not public.wheels[0].grounded
	ck(car.get_grounded_wheel_count()==grounded,"external snapshot still cannot mutate chassis state")
	# Replay the real offending route shoulder, with actual terrain streamed.
	# QA-only relocation; the production rescue must find its own legal target.
	var edge:=Vector3(740.333,0.,2852.604)
	s.world.set_visit_focus(edge);await ticks(3)
	edge.y=s.world.visit_floor_at(edge.x,edge.z)+.55
	var corridor:Node3D=s.world.corridor
	var near_trace:Vector3=corridor.nearest(Vector2(edge.x,edge.z))
	var heading:Vector3=(corridor.point_at(near_trace.x+1.)-corridor.point_at(near_trace.x-1.)).slide(Vector3.UP).normalized()
	var yaw:=atan2(-heading.x,-heading.z)
	var test_basis:=Basis(Vector3.UP,yaw)
	car.global_transform=Transform3D(test_basis,edge)
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(edge)
	f._recovery_trail.clear()
	s.world.set_visit_focus(edge);await ticks(3)
	ck(not s.world.valid_visit_position(edge) and s.world.valid_visit_position(edge+Vector3(-3.6373,0,1.6644)*.46),"actual route reproduces invalid center with valid inward prediction")
	f._bad_ticks=119;f._drive(1./60.)
	ck(s.world.valid_visit_position(car.global_position) and car.global_position.distance_to(edge)>1. and f._bad_ticks==0 and f._recovery_footprint_ok(car.global_transform),"real BMW rescues to an open legal footprint, not back to invalid edge")
	await ticks(45)
	ck(s.world.valid_visit_position(car.global_position) and f._bad_ticks==0,"rescued BMW does not immediately loop")
	await capture("bmw37-driving")
	ctrl._activate(&"exit_vehicle");await ticks(8)
	ck(not f.aboard and not c.handset.visible and c.courtesy.visible,"exit takes phone and illuminates headliner")
	ck(not ph.mounted() and not ph.model.visible and is_instance_valid(walk_cam) and ph.focus_camera==walk_cam,"exit restores surviving ordinary handset camera")
	await ticks(300)
	ck(not c.courtesy.visible and not c.is_processing(),"no remaining update/light after exit")
	g.return_to_menu();await ticks(12)
	g.queue_free()
	for i in 12:await process_frame
	print("CABIN37_TOTAL ",total-bad,"/",total)
	quit(1 if bad else 0)
