extends SceneTree
## Same-project native scene captures for the title slideshow.
## Desktop QA camera only; no synthetic background/geometry or screenshot upscale.
## Does not claim device FPS or substitute the production Android readiness gate.
var game: Node
var session: CanvasLayer
var view: SubViewport
var lens: Camera3D
var output := ""
var records: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func idle(n: int) -> void:
	for i in n: await process_frame

func ticks(n: int) -> void:
	for i in n: await physics_frame

func fail(reason: String) -> void:
	printerr("VEYLROAD_NATIVE_SLIDES_FAIL ", reason)
	quit(2)

func ready_now() -> bool:
	return is_instance_valid(game.session) and game.session.active() and not game._loading and game.session.fleet.parking_ready

func move_to(at: Vector3) -> Vector3:
	session.world.set_visit_focus(at)
	var p := Vector3(at.x, session.world.visit_floor_at(at.x,at.z)+0.12, at.z)
	session.visitor.reset_motion()
	session.visitor.global_position = p
	session.visitor.last_safe_position = p
	return p

func frame_at(key: String, eye: Vector3, target: Vector3) -> bool:
	var forward := target - eye
	forward.y = 0.0
	var a := move_to(eye - forward.normalized()*3.15)
	session.world.set_visit_focus(eye)
	lens.global_position = eye
	lens.look_at(target)
	lens.make_current()
	await ticks(75)
	# Render the real SubViewport; do not alter lighting or replace scenery.
	for i in 4:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
	var im := view.get_texture().get_image()
	if im == null or im.is_empty() or im.get_width() < 640 or im.get_height() < 360: return false
	var draws := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	if draws <= 0 or tris < 100: return false
	var path := output.path_join(key+".png")
	if im.save_png(path) != OK: return false
	records.append({"location":key,"eye":str(lens.global_transform),"world":str(session.world.name),"pixels":[im.get_width(),im.get_height()],"scale":view.scaling_3d_scale,"draws":draws,"triangles":tris,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"quality":game.quality,"source":"genuine Godot SubViewport, QA lens only; no replacement assets","player_anchor":str(a)})
	return true

func run() -> void:
	output = OS.get_environment("VEYLROAD_GAMEPLAY_CAPTURE")
	if output.is_empty() or not DirAccess.dir_exists_absolute(output) or DisplayServer.get_name() == "headless":
		fail("native display and existing capture directory required");return
	if FileAccess.file_exists("user://district-start.cfg"):
		fail("fresh isolated data path required");return
	root.size = Vector2i(1280, 720)
	# This explicit desktop-only capture mode is already supported by the
	# production readiness code. Rendering happens at the real QA viewpoints.
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await idle(6)
	game = current_scene
	if not is_instance_valid(game): fail("main scene missing");return
	game.menu.solo_start = &"yozgand"
	game.find_child("SoloButton",true,false).pressed.emit()
	var stop := Time.get_ticks_msec()+210000
	while not ready_now() and Time.get_ticks_msec() < stop: await physics_frame
	if not ready_now(): fail("actual stock Solo failed");return
	session = game.session
	if not session.world.build_ok: fail("actual district did not build");return
	view = session.viewport
	session._set_clean_view(true)
	lens = Camera3D.new()
	lens.fov = 65.0
	lens.far = 5200.0
	view.add_child(lens)
	var a := Vector3(-147.0, session.world.height_local(-147.0,-16.8)+1.67, -16.8)
	var b := Vector3(-114.9, session.world.height_local(-114.9,-19.65)+1.20, -19.65)
	if not await frame_at("native_slide_yozgand",a,b): fail("Yozgand native frame");return
	var road: Node = session.world.corridor
	a = road.point_at(3500.0)+Vector3.UP*1.81
	b = road.point_at(3550.0)+Vector3.UP*1.45
	if not await frame_at("native_slide_highway",a,b): fail("highway native frame");return
	var panj: Node3D = session.world.panj
	move_to(panj.approach_origin)
	stop = Time.get_ticks_msec()+60000
	while (not panj.built or panj.art.size() != 6) and Time.get_ticks_msec() < stop: await physics_frame
	if not panj.built or panj.art.size() != 6: fail("native Panj civic streaming failed");return
	var school: Node3D = panj.art.school
	a = school.to_global(Vector3(1.1,1.7,16.4))
	b = school.to_global(Vector3(0.0,1.0,1.8))
	if not await frame_at("native_slide_panj",a,b): fail("Panj native frame");return
	var bazaar: Node3D = panj.art.bazaar
	a = bazaar.to_global(Vector3(0.0,1.7,15.5))
	b = bazaar.to_global(Vector3(0.0,1.6,1.0))
	if not await frame_at("native_slide_market",a,b): fail("Panj market native frame");return
	var f := FileAccess.open(output.path_join("native-capture.json"),FileAccess.WRITE)
	if f == null: fail("capture report");return
	f.store_string(JSON.stringify({"capture_backend":"native Godot desktop software render; not Android performance","records":records},"  ")+"\n")
	print("VEYLROAD_NATIVE_SLIDES_OK ",records.size())
	game.queue_free()
	await idle(6)
	quit(0)
