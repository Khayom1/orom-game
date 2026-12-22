extends "res://qa/yozgand_minimap_test.gd"
## Normal Android-safe Title/Solo and real map gestures. The optional GL view
## additionally isolates a QA-only 3D mesh behind the actual full-window map to
## test draw retirement and first displayed frame, not world art or device FPS.
var view: SubViewport
var subject: CanvasLayer
var camera: Camera3D
var prior_mode: int
var prior_scale: float
var prior_world: World3D
var prior_cam: Camera3D
var capture: bool = "--capture-map-render" in OS.get_cmdline_user_args()

func check(ok: bool, label: String) -> void:
	super.check(ok, label)
	if label == "collapsed gameplay HUD":
		subject = current_scene.session
		view = subject.viewport
		prior_mode = view.render_target_update_mode
		prior_scale = view.scaling_3d_scale
		prior_world = view.world_3d
		prior_cam = view.get_camera_3d()
		super.check(not view.disable_3d and not subject._map_suspended_world_draw, "ordinary district draws")
	elif label == "actual HUD tap opens and locks controls":
		super.check(view.disable_3d and subject._map_suspended_world_draw, "real opaque map retires only hidden world draw")
		super.check(view.render_target_update_mode == prior_mode and view.scaling_3d_scale == prior_scale
			and view.world_3d == prior_world and view.get_camera_3d() == prior_cam, "map does not modify target, scaling, world, or active camera")
	elif label == "pressing actual X returns to small map":
		super.check(not view.disable_3d and not subject._map_suspended_world_draw, "actual X immediately restores active renderer")
	elif label == "mouse closes via same actual button":
		super.check(not view.disable_3d, "mouse restores active renderer")
		_extra_cases()

func _extra_cases() -> void:
	var mini: Vector2 = map.mini_center()
	touch(13,mini,true); touch(13,mini,false)
	super.check(view.disable_3d, "2nd close path begins covered")
	subject._show_options(true)
	super.check(not map.is_large_open() and not view.disable_3d and subject.options_panel.visible,
		"opening normal Options first restores world through shared close signal")
	subject._show_options(false)
	map.open_map()
	subject._set_clean_view(true)
	super.check(not map.visible and not view.disable_3d, "clean-camera screenshot view never inherits inactive 3D")
	subject._set_clean_view(false)
	super.check(map.visible and view.disable_3d, "re-exposed full opaque map reclaims retirement")
	subject._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	subject._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	super.check(view.disable_3d, "focus lifecycle preserves retirement under still-open map")
	subject.handle_system_back()
	super.check(not view.disable_3d and not map.is_large_open(), "system Back restores world")
	view.disable_3d = true
	map.open_map()
	map.close_map()
	super.check(view.disable_3d and not subject._map_suspended_world_draw, "pre-existing independent 3D disable stays owned by its caller")
	view.disable_3d = false
	super.check(view.world_3d == prior_world and view.get_camera_3d() == prior_cam, "simulation and lens untouched through repeated toggles")
	print("MAP_OCCLUSION_CONTRACT ", checks-failures, "/", checks)

func run() -> void:
	if not capture:
		root.size = Vector2i(1280,720)
		await super.run()
		return
	root.size = Vector2i(960,540)
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame; await process_frame
	var b := current_scene.find_child("SoloButton",true,false) as Button
	if b == null: quit(2); return
	b.pressed.emit()
	for _i:int in 2200:
		await physics_frame
		subject = current_scene.session
		if is_instance_valid(subject) and subject.active() and subject.visitor.is_on_floor() and not current_scene._loading: break
	if not is_instance_valid(subject) or not subject.active() or not subject.visitor.is_on_floor(): quit(2); return
	map = subject.district_map
	view = subject.viewport
	camera = view.get_camera_3d()
	var original := camera.cull_mask
	var original_environment := camera.environment
	var test_mask := 1 << 19
	camera.cull_mask = test_mask
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color(.053,.072,.10)
	var marker := MeshInstance3D.new()
	marker.layers = test_mask
	marker.mesh = BoxMesh.new()
	var unshaded := StandardMaterial3D.new()
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	unshaded.albedo_color = Color(.09,.83,.32)
	marker.material_override = unshaded
	camera.add_child(marker); marker.position = Vector3(0,0,-4)
	var before := await rendered_frame()
	var regular_tris := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var roi: Vector2i = before.get_size()/2
	var green := before.get_pixelv(roi)
	var mini: Vector2 = map.mini_center()
	touch(17,mini,true); touch(17,mini,false)
	super.check(map.large and view.disable_3d, "GL normal map input opened real full-window control")
	var drawing_retired := await rendered_frame()
	var retired_tris := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	view.disable_3d = false # Matched original world rendered beneath still-open exact map.
	var drawing_redundant := await rendered_frame()
	var redundant_tris := view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	view.disable_3d = true
	super.check(regular_tris >= 12 and redundant_tris == regular_tris and retired_tris == 0, "under-map world triangles removed")
	super.check(drawing_retired.get_data() == drawing_redundant.get_data(), "all displayed map/UI pixels unchanged")
	var close := map.get_node("CloseMap") as Button
	touch(17,close.get_rect().get_center(),true); touch(17,close.get_rect().get_center(),false)
	var restored := await rendered_frame(1)
	super.check(not view.disable_3d and not map.large and green.g > .6 and restored.get_pixelv(roi).is_equal_approx(green),
		"first exposed draw restores same active 3D pixel")
	print("MAP_GL rendered_triangles_closed=", regular_tris, " retired=", retired_tris, " redundant=",redundant_tris,
		" map_render_equal=",drawing_retired.get_data()==drawing_redundant.get_data()," size=",before.get_size(),
		" renderer=",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	camera.cull_mask = original
	camera.environment = original_environment
	current_scene.queue_free()
	await process_frame
	print("MAP_OCCLUSION_GL ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)

func rendered_frame(count: int = 2) -> Image:
	for _i:int in count:
		await process_frame
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		RenderingServer.force_draw(false)
		await process_frame
	return root.get_texture().get_image()
