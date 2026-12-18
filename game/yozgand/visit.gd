extends CanvasLayer
## An opt-in, read-only visit. The native main player, physics world, checkpoint,
## actors and phone stay in their own world; none gets moved into a visit.
const VISIT_SCENE := "res://game/yozgand/yozgand_real.tscn"
const Player = preload("res://game/player.gd")
const Avatar = preload("res://game/character_visual.gd")
const Controls = preload("res://game/yozgand/visit_controls.gd")
const Drive = preload("res://game/yozgand/visit_drive.gd")
var game: Node3D
var show_scene := VISIT_SCENE
var layer_ui: Control
var viewport: SubViewport
var visitor: CharacterBody3D
var world: Node3D
var back_button: Button
var start_button: Button
var drive_button: Button
var visit_drive: Node
var _queued_drive := false
var _app_paused := false
var _app_focused := true
var notice: Label
var visit_controls: Control
var busy := false
var _previous_mode := Node.PROCESS_MODE_INHERIT
var _previous_visible := true
var _last_focus := Vector3.INF

func setup(owner_game: Node3D) -> void:
	game = owner_game
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_physics_process(false)
	if not ResourceLoader.exists(show_scene, "PackedScene"):
		return
	start_button = _button("Боздид аз Ёзғанд")
	start_button.name = "YozgandVisit"
	var rows: VBoxContainer = game.settings_panel.rows
	rows.add_child(start_button)
	rows.move_child(start_button, 0)
	drive_button = _button("Ёзғанд → Панҷ бо мошин")
	drive_button.name = "PanjDriveVisit"
	rows.add_child(drive_button)
	rows.move_child(drive_button, 1)
	drive_button.pressed.connect(func(): _begin(true))
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.x = 350.0
	notice.hide()
	rows.add_child(notice)
	rows.move_child(notice, 2)
	start_button.pressed.connect(_begin)

func _button(label: String) -> Button:
	var result := Button.new()
	result.text = label
	result.custom_minimum_size.y = 46.0
	result.add_theme_font_size_override("font_size", 18)
	return result

func active() -> bool:
	return is_instance_valid(layer_ui)

func _blocked() -> String:
	if not game.settings_panel.visible:
		return "Боздидро аз Танзимот оғоз кунед."
	if game.products.lan.state in ["connecting", "hosting", "connected"]:
		return "Аввал аз бозии маҳаллӣ (LAN) бароед."
	if game.device_benchmark.recording:
		return "Аввал санҷиши дастгоҳро ба охир расонед."
	if bool(game.world_save.diagnostics().pending):
		return "То барқароршавии бозӣ интизор шавед."
	return ""

func _report(message: String) -> void:
	if is_instance_valid(notice):
		notice.text = message
		notice.visible = not message.is_empty()

func _begin(wants_drive := false) -> void:
	if busy or active(): return
	var blocked := _blocked()
	if not blocked.is_empty():
		_report(blocked)
		return
	busy = true
	_queued_drive = wants_drive
	start_button.disabled = true
	drive_button.disabled = true
	_report("Манзара бор мешавад…")
	var status := ResourceLoader.load_threaded_request(show_scene, "PackedScene")
	if status != OK:
		_failed()
		return
	set_process(true)

func _process(_delta: float) -> void:
	if not busy: return
	match ResourceLoader.load_threaded_get_status(show_scene):
		ResourceLoader.THREAD_LOAD_LOADED:
			var source := ResourceLoader.load_threaded_get(show_scene) as PackedScene
			if source == null:
				_failed()
				return
			busy = false
			set_process(false)
			start_button.disabled = false
			drive_button.disabled = false
			var blocked := _blocked()
			if not blocked.is_empty():
				_report(blocked)
				return
			_open(source)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()

func _failed() -> void:
	busy = false
	set_process(false)
	start_button.disabled = false
	drive_button.disabled = false
	_queued_drive = false
	_report("Манзараи Ёзғанд кушода нашуд.")

func _open(source: PackedScene) -> void:
	var instance := source.instantiate()
	world = instance as Node3D
	if world == null:
		instance.free()
		_failed()
		return
	if not world.get_node_or_null("VisitSpawn") is Marker3D:
		world.free()
		world = null
		_failed()
		return
	layer_ui = Control.new()
	layer_ui.name = "VillageVisit"
	layer_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer_ui)
	layer_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var container := SubViewportContainer.new()
	container.name = "VillageSurface"
	container.stretch = true
	layer_ui.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.scaling_3d_scale = game.get_viewport().scaling_3d_scale
	viewport.msaa_3d = game.get_viewport().msaa_3d
	container.add_child(viewport)
	world.name = "Yozgand"
	viewport.add_child(world)
	# Fixture and small scene variants can omit lighting; don't add another
	# light/environment when the built village already provides its own.
	if not _has_type(world, &"WorldEnvironment"): _add_environment()
	if not _has_type(world, &"DirectionalLight3D"): _add_light()

	var spawn := world.get_node("VisitSpawn") as Marker3D
	var hud := CanvasLayer.new()
	viewport.add_child(hud)
	visit_controls = Controls.new()
	hud.add_child(visit_controls)
	visit_controls.touch_scale = game.controls.touch_scale
	visit_controls.left_handed = game.controls.left_handed
	visitor = Player.new()
	visitor.position = spawn.global_position
	visitor.last_safe_position = spawn.global_position
	visitor.yaw = spawn.global_rotation.y
	visitor.controls = visit_controls
	visitor.water_height = func(_x: float, _z: float) -> float: return -INF
	# The authored area's physics decides support; the main coast's world
	# boundary does not apply in this independent local coordinate space.
	if world.has_method("valid_visit_position"):
		visitor.playable_position = Callable(world, "valid_visit_position")
		visitor.playable_floor = Callable(world, "visit_floor_at")
	else:
		visitor.playable_position = func(at: Vector3) -> bool:
			return at.is_finite() and absf(at.x - spawn.global_position.x) <= 1100.0 and absf(at.z - spawn.global_position.z) <= 1100.0
	viewport.add_child(visitor)
	visitor.sensitivity = game.player.sensitivity
	visitor.invert_y = game.player.invert_y
	var avatar := Avatar.new()
	avatar.model_index = 0
	visitor.add_child(avatar)
	visitor.avatar = avatar
	visit_controls.action_requested.connect(_action)

	back_button = _button("←  Бозгашт аз Ёзғанд")
	back_button.name = "ReturnFromYozgand"
	layer_ui.add_child(back_button)
	back_button.position = Vector2(28.0, 17.0)
	back_button.pressed.connect(close_visit)
	if world.has_method("valid_visit_position") and is_instance_valid(world.corridor):
		var guidance: PanelContainer = preload("res://game/yozgand/route_wayfinder.gd").new()
		guidance.name = "PanjRouteWayfinder"
		layer_ui.add_child(guidance)
		guidance.setup(world.corridor, visitor, world.panj)
	var light_preview: Node
	if world.has_method("valid_visit_position"):
		light_preview = preload("res://game/yozgand/visit_lighting.gd").new()
		light_preview.name = "DistrictLightingPreview"
		layer_ui.add_child(light_preview)
		if not light_preview.setup(viewport, layer_ui, visitor):
			light_preview.queue_free()
			light_preview = null
	if _queued_drive:
		visit_drive = Drive.new()
		visit_drive.name = "PrivatePanjDrive"
		world.add_child(visit_drive)
		if visit_drive.setup(world, visitor, visit_controls, layer_ui):
			viewport.audio_listener_enable_3d = true
			if is_instance_valid(light_preview):
				visit_drive.occupant_changed.connect(light_preview.set_vehicle_aboard)
		else:
			visit_drive.queue_free()
			visit_drive = null
	_queued_drive = false
	if is_instance_valid(visit_drive) and (_app_paused or not _app_focused):
		visit_drive.pause_inputs()
	_suspend_main_world()
	if world.has_method("set_visit_focus"):
		_last_focus = visitor.global_position
		world.call("set_visit_focus", _last_focus)
		set_physics_process(true)
	_report("")

func _physics_process(_delta: float) -> void:
	if not active(): return
	if is_instance_valid(visit_drive):
		visit_drive.tick(_delta)
	var at: Vector3 = visit_drive.focus_position() if is_instance_valid(visit_drive) else visitor.global_position
	if at.is_finite() and at.distance_squared_to(_last_focus) >= 64.0:
		_last_focus = at
		world.call("set_visit_focus", _last_focus)

func _suspend_main_world() -> void:
	_previous_mode = game.process_mode
	_previous_visible = game.visible
	game._toggle_settings()
	# Do not pause SceneTree: that would also stop the independent physics
	# space. Suspend the main branch while this ALWAYS branch keeps moving.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.visible = false

func _action(action: StringName) -> void:
	if is_instance_valid(visit_drive) and visit_drive.input_action(action): return
	match action:
		&"camera": visitor.toggle_camera()
		&"jump": visitor.request_jump()
		&"settings": close_visit.call_deferred()
		&"photo":
			visit_controls.hud_visible = not visit_controls.hud_visible
			visit_controls.queue_redraw()

func close_visit() -> void:
	if not active(): return
	set_physics_process(false)
	if is_instance_valid(visit_drive): visit_drive.pause_inputs()
	viewport.audio_listener_enable_3d = false
	visit_controls.reset_input()
	game.controls.reset_input()
	# Destroy the complete viewport & isolate its physics life cycle (including
	# light textures, terrain, avatar and generated buildings).
	layer_ui.hide()
	layer_ui.process_mode = Node.PROCESS_MODE_DISABLED
	layer_ui.queue_free()
	layer_ui = null
	viewport = null
	visitor = null
	visit_drive = null
	world = null
	back_button = null
	visit_controls = null
	game.visible = _previous_visible
	game.process_mode = _previous_mode

func _has_type(node: Node, name_type: StringName) -> bool:
	if node.is_class(name_type): return true
	for child in node.get_children():
		if _has_type(child, name_type): return true
	return false

func _add_environment() -> void:
	var resource := Environment.new()
	resource.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.26, 0.48, 0.72)
	sky_material.sky_horizon_color = Color(0.77, 0.86, 0.9)
	sky_material.ground_horizon_color = sky_material.sky_horizon_color
	sky.sky_material = sky_material
	resource.sky = sky
	resource.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	resource.ambient_light_energy = 0.62
	var environment := WorldEnvironment.new()
	environment.environment = resource
	viewport.add_child(environment)

func _add_light() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-54.0, 115.0, 0.0)
	light.light_energy = 1.0
	light.light_color = Color(1.0, 0.93, 0.80)
	light.shadow_enabled = int(game.settings.quality) > 0
	light.directional_shadow_max_distance = [22.0, 42.0, 64.0][int(game.settings.quality)]
	viewport.add_child(light)

func _notification(what: int) -> void:
	# Focus and suspend can arrive in either order on Android. Neither
	# notification alone clears the other condition or restores stale input.
	match what:
		NOTIFICATION_APPLICATION_PAUSED: _app_paused = true
		NOTIFICATION_APPLICATION_RESUMED: _app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT: _app_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN: _app_focused = true
		_: return
	if not active(): return
	if _app_paused or not _app_focused:
		visitor.reset_motion()
		if is_instance_valid(visit_drive): visit_drive.pause_inputs()
	elif is_instance_valid(visit_drive):
		visit_drive.resume_inputs()
