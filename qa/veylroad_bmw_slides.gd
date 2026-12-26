extends SceneTree
## Native gameplay only. Same shipped BMW; real boarding, transmission,
## steering/driver camera and physics. QA relocation merely stages the car
## on an existing mapped road before an actual supported drive.
var game: Node
var s: CanvasLayer
var view: SubViewport
var out := ""
var rows: Array[Dictionary] = []

func _initialize() -> void: run.call_deferred()
func ticks(n: int) -> void:
	for i in n: await physics_frame
func idle(n: int) -> void:
	for i in n: await process_frame
func fail(message: String) -> void:
	printerr("VEYLROAD_BMW_FRAME_FAIL ",message)
	quit(2)
func place(at: Vector3) -> void:
	s.world.set_visit_focus(at)
	var foot := Vector3(at.x,s.world.visit_floor_at(at.x,at.z)+0.065,at.z)
	s.visitor.reset_motion()
	s.visitor.global_position = foot
	s.visitor.last_safe_position = foot
func capture(key: String, car: RigidBody3D, context: String, speed: float=0.0) -> bool:
	for i in 4:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
	var image := view.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(1280,720): return false
	var draws := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	if draws <= 0 or tris < 100 or image.save_png(out.path_join(key+".png")) != OK: return false
	rows.append({"location":key,"source":"same actual playable BMW native scene","context":context,"car_model":str(car.model_key),"actual_vehicle_id":str(car.instance_id),"camera":str(view.get_camera_3d().global_transform),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"quality":game.quality,"pixels":[1280,720],"scale":view.scaling_3d_scale,"draws":draws,"triangles":tris,"observed_speed_mps":speed})
	return true

func run() -> void:
	out = OS.get_environment("VEYLROAD_GAMEPLAY_CAPTURE")
	if out.is_empty() or not DirAccess.dir_exists_absolute(out) or DisplayServer.get_name()=="headless":
		fail("native display and output folder required");return
	if FileAccess.file_exists("user://district-start.cfg"):
		fail("fresh isolated data required");return
	root.size=Vector2i(1280,720)
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await idle(6)
	game=current_scene
	game.menu.solo_start=&"panj"
	game.find_child("SoloButton",true,false).pressed.emit()
	var deadline := Time.get_ticks_msec()+210000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if is_instance_valid(game.session) and game.session.active() and not game._loading and is_instance_valid(game.session.fleet.panj_bmw):break
	if not is_instance_valid(game.session) or game._loading or not is_instance_valid(game.session.fleet.panj_bmw):
		fail("actual Panj BMW did not mount");return
	s=game.session
	view=s.viewport
	var fleet: Node3D=s.fleet
	var car: RigidBody3D=fleet.panj_bmw
	if car.model_key!="bmw_m5_cs":
		fail("unexpected actual car");return
	var car_base:Vector3=car.to_global(car.get_visual_datum_local_m())
	var eye:=car_base+car.global_basis*Vector3(4.4,1.75,-4.6)
	place(eye-car.global_basis*Vector3(0.0,0.0,-3.0))
	s._set_clean_view(true)
	var lens:=Camera3D.new()
	lens.fov=59.0
	lens.far=5200.0
	view.add_child(lens)
	lens.global_position=eye
	lens.look_at(car_base+Vector3.UP*0.72)
	lens.make_current()
	await ticks(65)
	if not await capture("native_slide_bmw_park",car,"actual authored Panj parking with QA camera near real car"):
		fail("native parked view");return
	lens.queue_free()
	s._set_clean_view(false)
	place(fleet.door_position(car,0))
	await ticks(18)
	if fleet.selected!=car or fleet.selected_seat!=0:
		fail("actual driver door not selected");return
	s.visit_controls._activate(&"context")
	await ticks(12)
	if not fleet.is_driver() or fleet.current!=car:
		fail("actual BMW boarding");return
	s.visit_controls._activate(&"camera")
	await ticks(8)
	if not fleet._interior or view.get_camera_3d()!=fleet.camera:
		fail("actual BMW cabin camera");return
	s._set_clean_view(true)
	if not await capture("native_slide_bmw_cabin",car,"native first-person BMW driver lens, occupied vehicle and real panel"):
		fail("native occupied interior");return
	# Move the actual existing rigid body to the existing route. Use the same
	# visual datum/center of mass convention as production parking and require
	# real collision-ground support and later forward travel. No imported art
	# or synthetic car camera/telemetry is substituted.
	var road: Node=s.world.corridor
	var station:=float(road.length_m)-420.0
	var center:Vector3=road.point_at(station)
	var direction:Vector3=road.point_at(station+8.0)-road.point_at(station-8.0)
	direction.y=0.0
	direction=direction.normalized()
	var right:=direction.cross(Vector3.UP)
	var lane:=center+right*1.55
	s.world.set_visit_focus(lane)
	await ticks(60)
	var sample:=PhysicsRayQueryParameters3D.create(lane+Vector3.UP*8.0,lane-Vector3.UP*8.0,fleet.LAND_MASK,[s.visitor.get_rid(),car.get_rid()])
	var ground: Dictionary=s.world.get_world_3d().direct_space_state.intersect_ray(sample)
	if ground.is_empty() or not s.world.valid_visit_position(ground.position):
		fail("road support unavailable");return
	var pose:=Basis.looking_at(direction,Vector3.UP)
	var origin:Vector3=ground.position-pose*car.get_visual_datum_local_m()+Vector3.UP*.025
	car.freeze=true
	car.global_transform=Transform3D(pose,origin)
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(origin)
	fleet._saved=car.global_transform
	s.world.set_visit_focus(origin)
	await ticks(45)
	car.freeze=false
	car.sleeping=false
	s._set_clean_view(false)
	fleet.input_action(&"range_d")
	await ticks(12)
	if car.driver_range!=1:
		fail("real drive selection");return
	s.visit_controls._activate(&"camera")
	await ticks(8)
	if fleet._interior or view.get_camera_3d()!=fleet.camera:
		fail("real third-person drive camera");return
	s._set_clean_view(true)
	var before:Vector3=car.global_position
	s.visit_controls.keyboard_keys[KEY_W]=true
	await ticks(110)
	var speed:=float(car.get_longitudinal_speed_mps())
	var travelled:=before.distance_to(car.global_position)
	if speed<0.25 or travelled<0.25 or int(car.observed().get("contact_count",0))<3:
		fail("physical road travel not verified: "+str([speed,travelled,car.observed().get("contact_count",0)]));return
	if not await capture("native_slide_bmw_road",car,"QA-positioned onto actual existing supported road; real powered drive and actual third-person camera",speed):
		fail("native physical road drive image");return
	s.visit_controls.keyboard_keys.erase(KEY_W)
	var f:=FileAccess.open(out.path_join("native-bmw-capture.json"),FileAccess.WRITE)
	if f==null:fail("report");return
	f.store_string(JSON.stringify({"records":rows,"measured_road_travel_m":travelled,"road_observation_speed_mps":speed},"  ")+"\n")
	print("VEYLROAD_BMW_FRAMES_OK ",rows.size())
	game.queue_free()
	await idle(6)
	quit(0)
