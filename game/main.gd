extends Node3D

const Ripple = preload("res://game/ripple.gd")
const Stone = preload("res://game/stone.gd")
const WATER = preload("res://shaders/water.gdshader")
const SKY = preload("res://shaders/panorama.gdshader")
const VISUAL: String = "res://assets/visual/"
const AUDIO: String = "res://assets/audio/"
var camera: Camera3D
var water_material: ShaderMaterial
var sky_material: ShaderMaterial
var rock_scene: PackedScene
var world_environment: WorldEnvironment
var ripples: Array[Ripple] = []
var active_ripple: int = 0
var ripple_count: int = 0
var stones: Node3D
var ambience: AudioStreamPlayer
var splash_players: Array[AudioStreamPlayer3D] = []
var splash_next: int = 0
var yaw_target: float = 0.0
var pitch_target: float = -0.13
var pointer_start: Vector2
var pointer_travel: float = 0.0
var pointer_down: bool = false
var clock_seconds: float = 0.0
var sample_clock: float = 0.0
var fps_average: float = 30.0
var adaptive_scale: float = 0.85
var quality: int = 1
var throwing: bool = false
var muted: bool = false
var quality_button: Button
var mode_button: Button
var sound_button: Button
var info_label: Label
var status_label: Label
var ui_panel: Control
var quiet_seconds: float = 0.0
var photo: Texture2D
var photo_high: Texture2D
var initialized: bool = false
var smoke_test: bool = false
var visual_test: bool = false

func _ready() -> void:
	visual_test = "--visual-test" in OS.get_cmdline_user_args()
	smoke_test = "--smoke-test" in OS.get_cmdline_user_args() or visual_test
	Engine.max_fps = 30
	get_viewport().scaling_3d_scale = adaptive_scale
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var required := ["panorama_4k.jpg", "panorama_8k.jpg", "lighting.hdr", "ground_diff.jpg", "ground_normal.jpg", "ground_rough.jpg", "rock/rock.glb"]
	for asset_name in required:
		if not ResourceLoader.exists(VISUAL + asset_name):
			push_error("Missing required asset: " + asset_name)
			get_tree().quit(2)
			return
	photo = load(VISUAL + "panorama_4k.jpg") as Texture2D
	rock_scene = load(VISUAL + "rock/rock.glb") as PackedScene
	if photo == null or rock_scene == null:
		push_error("Photographic assets could not be imported")
		get_tree().quit(3)
		return
	for i in range(4):
		ripples.append(Ripple.new())
	_create_environment()
	_create_camera()
	_create_water()
	_create_shore()
	stones = Node3D.new()
	add_child(stones)
	_create_audio()
	_create_ui()
	_load_settings()
	_apply_quality()
	initialized = true
	if smoke_test:
		_run_smoke_test.call_deferred()

func _create_environment() -> void:
	world_environment = WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY
	sky_material.set_shader_parameter("photograph", photo)
	sky_material.set_shader_parameter("light_probe", load(VISUAL + "lighting.hdr"))
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world_environment.environment = environment
	add_child(world_environment)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-23.0, -42.0, 0.0)
	sunlight.light_color = Color(1.0, 0.83, 0.65)
	sunlight.light_energy = 0.78
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_max_distance = 22.0
	add_child(sunlight)

func _create_camera() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0.0, 1.55, 3.6)
	camera.rotation.x = pitch_target
	camera.fov = 66.0
	camera.near = 0.09
	camera.far = 220.0
	add_child(camera)
	camera.current = true

func _create_water() -> void:
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(220.0, 180.0)
	plane.subdivide_width = 112
	plane.subdivide_depth = 92
	surface.mesh = plane
	surface.position = Vector3(0.0, 0.0, -86.0)
	water_material = ShaderMaterial.new()
	water_material.shader = WATER
	water_material.set_shader_parameter("photograph", photo)
	surface.material_override = water_material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _shore_height(x: float, z: float) -> float:
	var shoreline: float = 1.1 + sin(x * 0.47) * 0.58 + sin(x * 1.12) * 0.18
	return clampf((z - shoreline) * 0.14, -0.9, 0.78) + sin(x * 1.7 + z * 0.8) * 0.045

func _create_shore() -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size: int = 64
	for z in range(size):
		for x in range(size):
			var px: float = -16.0 + float(x) * 0.5
			var pz: float = -3.0 + float(z) * 0.32
			_add_ground_vertex(builder, px, pz)
			_add_ground_vertex(builder, px + 0.5, pz)
			_add_ground_vertex(builder, px + 0.5, pz + 0.32)
			_add_ground_vertex(builder, px, pz)
			_add_ground_vertex(builder, px + 0.5, pz + 0.32)
			_add_ground_vertex(builder, px, pz + 0.32)
	builder.generate_normals()
	builder.generate_tangents()
	var ground := MeshInstance3D.new()
	ground.mesh = builder.commit()
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(VISUAL + "ground_diff.jpg") as Texture2D
	material.normal_enabled = true
	material.normal_texture = load(VISUAL + "ground_normal.jpg") as Texture2D
	material.roughness_texture = load(VISUAL + "ground_rough.jpg") as Texture2D
	material.roughness = 1.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ground.material_override = material
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 314159
	for i in range(17):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * rng.randf_range(1.55, 11.0)
		var z: float = rng.randf_range(0.6, 3.0)
		var rock := _rock_instance(rng.randf_range(0.20, 0.88))
		rock.position = Vector3(x, _shore_height(x, z) - 0.06, z)
		rock.rotation.y = rng.randf_range(-PI, PI)
		add_child(rock)

func _add_ground_vertex(builder: SurfaceTool, x: float, z: float) -> void:
	builder.set_uv(Vector2(x * 0.5, z * 0.5))
	builder.add_vertex(Vector3(x, _shore_height(x, z), z))

func _rock_instance(diameter: float) -> Node3D:
	var holder := Node3D.new()
	var model := rock_scene.instantiate() as Node3D
	holder.add_child(model)
	var bounds: AABB = _bounds(model, Transform3D.IDENTITY)
	var biggest: float = maxf(maxf(bounds.size.x, bounds.size.y), maxf(bounds.size.z, 0.001))
	var factor: float = diameter / biggest
	model.scale = Vector3.ONE * factor
	model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * factor
	return holder

func _bounds(node: Node3D, parent: Transform3D) -> AABB:
	var transform_here: Transform3D = parent * node.transform
	var result := AABB()
	var found: bool = false
	if node is MeshInstance3D:
		result = transform_here * (node as MeshInstance3D).get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var other: AABB = _bounds(child as Node3D, transform_here)
			if other.size.length_squared() > 0.0:
				result = result.merge(other) if found else other
				found = true
	return result

func _create_audio() -> void:
	ambience = AudioStreamPlayer.new()
	var stream := load(AUDIO + "lake.ogg") as AudioStreamOggVorbis
	if stream != null:
		stream.loop = true
		ambience.stream = stream
	ambience.volume_db = -8.0
	add_child(ambience)
	if stream != null and not smoke_test:
		ambience.play()
	for i in range(4):
		var player := AudioStreamPlayer3D.new()
		player.stream = load(AUDIO + "ripple.ogg") as AudioStream
		player.volume_db = -12.0
		player.unit_size = 3.0
		player.max_distance = 45.0
		add_child(player)
		splash_players.append(player)

func _create_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui_panel = Control.new()
	layer.add_child(ui_panel)
	ui_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	ui_panel.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 25.0
	top.offset_right = -25.0
	top.offset_top = 20.0
	top.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "O R O M   /   STILL WATERS"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.96, 0.94, 0.86))
	title.add_theme_color_override("font_shadow_color", Color(0.04, 0.12, 0.13, 0.85))
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	mode_button = _button(top, "Touch water", _toggle_mode)
	sound_button = _button(top, "Sound on", _toggle_sound)
	quality_button = _button(top, "Balanced", _cycle_quality)
	_button(top, "Reset view", _reset_view)
	info_label = Label.new()
	info_label.text = "Drag slowly to look around  |  Tap the water to make ripples"
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", Color(0.93, 0.94, 0.89, 0.92))
	info_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.06, 0.08, 0.9))
	info_label.add_theme_constant_override("shadow_offset_y", 2)
	ui_panel.add_child(info_label)
	info_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	info_label.offset_top = -65.0
	info_label.offset_bottom = -34.0
	status_label = Label.new()
	status_label.text = "Photography & scanned materials: Poly Haven / Original procedural audio"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.88, 0.8))
	ui_panel.add_child(status_label)
	status_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_top = -30.0
	status_label.offset_bottom = -8.0

func _button(parent: Control, label_text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(112.0, 49.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color(0.94, 0.95, 0.90))
	var base := StyleBoxFlat.new()
	base.bg_color = Color(0.04, 0.13, 0.15, 0.79)
	base.set_corner_radius_all(11)
	base.set_border_width_all(1)
	base.border_color = Color(0.74, 0.84, 0.79, 0.25)
	base.content_margin_left = 12.0
	base.content_margin_right = 12.0
	var active := base.duplicate() as StyleBoxFlat
	active.bg_color = Color(0.13, 0.28, 0.28, 0.9)
	button.add_theme_stylebox_override("normal", base)
	button.add_theme_stylebox_override("hover", active)
	button.add_theme_stylebox_override("pressed", active)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _input(event: InputEvent) -> void:
	if not initialized:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		quiet_seconds = 0.0
		if mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed and pointer_down:
			_end_pointer(mouse.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pointer_down:
		_drag_pointer((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not initialized:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed and not pointer_down:
			_begin_pointer(mouse.position)

func _begin_pointer(at: Vector2) -> void:
	pointer_start = at
	pointer_down = true
	pointer_travel = 0.0
	quiet_seconds = 0.0

func _drag_pointer(relative: Vector2) -> void:
	pointer_travel += relative.length()
	var scale_factor: float = 1.0 / maxf(get_viewport().get_visible_rect().size.x, 1.0)
	yaw_target = clampf(yaw_target - relative.x * scale_factor * 1.6, -0.78, 0.78)
	pitch_target = clampf(pitch_target - relative.y * scale_factor * 1.2, -0.43, 0.12)
	quiet_seconds = 0.0

func _end_pointer(at: Vector2) -> void:
	pointer_down = false
	if pointer_travel < 18.0 and at.distance_to(pointer_start) < 18.0:
		var origin: Vector3 = camera.project_ray_origin(at)
		var direction: Vector3 = camera.project_ray_normal(at)
		if direction.y < -0.025:
			var distance: float = -origin.y / direction.y
			var point: Vector3 = origin + direction * distance
			if distance > 0.0 and distance < 120.0 and point.z < 0.2:
				if throwing:
					_throw_stone(point)
				else:
					_add_ripple(Vector2(point.x, point.z), 0.72)

func _add_ripple(at: Vector2, power: float) -> void:
	ripples[active_ripple].start(at, power)
	active_ripple = (active_ripple + 1) % ripples.size()
	ripple_count += 1
	if not muted and not smoke_test:
		var player: AudioStreamPlayer3D = splash_players[splash_next]
		player.stop()
		player.position = Vector3(at.x, 0.0, at.y)
		player.pitch_scale = 0.93 + power * 0.10
		player.play()
		splash_next = (splash_next + 1) % splash_players.size()

func _throw_stone(target: Vector3) -> void:
	if stones.get_child_count() >= 4:
		return
	var stone := Stone.new()
	stones.add_child(stone)
	stone.position = camera.position + (-camera.global_transform.basis.z) * 0.7 + Vector3(0.26, -0.42, 0.0)
	var offset: Vector3 = target - stone.position
	var horizontal := Vector2(offset.x, offset.z).limit_length(18.0)
	var duration: float = clampf(horizontal.length() / 9.0, 0.8, 1.8)
	stone.velocity = Vector3(horizontal.x / duration, (0.025 - stone.position.y + 0.5 * Stone.GRAVITY * duration * duration) / duration, horizontal.y / duration)
	stone.add_child(_rock_instance(0.11))
	stone.touched_water.connect(_add_ripple)

func _process(delta: float) -> void:
	if not initialized:
		return
	clock_seconds = fmod(clock_seconds + delta, 36000.0)
	var smoothing: float = 1.0 - exp(-delta * 4.0)
	camera.rotation.y = lerp_angle(camera.rotation.y, yaw_target, smoothing)
	camera.rotation.x = lerpf(camera.rotation.x, pitch_target, smoothing)
	water_material.set_shader_parameter("clock_seconds", clock_seconds)
	for i in range(ripples.size()):
		ripples[i].advance(delta)
		water_material.set_shader_parameter("impulse_%d" % i, ripples[i].shader_data())
	quiet_seconds += delta
	var desired_alpha: float = 0.12 if quiet_seconds > 10.0 else 1.0
	ui_panel.modulate.a = lerpf(ui_panel.modulate.a, desired_alpha, smoothing * 0.65)
	fps_average = lerpf(fps_average, 1.0 / maxf(delta, 0.001), minf(delta * 0.5, 1.0))
	sample_clock += delta
	if sample_clock > 5.0:
		sample_clock = 0.0
		if quality != 0 and fps_average < float(Engine.max_fps) * 0.82:
			adaptive_scale = maxf(adaptive_scale - 0.08, 0.60)
			get_viewport().scaling_3d_scale = adaptive_scale

func _toggle_mode() -> void:
	throwing = not throwing
	mode_button.text = "Skip stone" if throwing else "Touch water"
	info_label.text = "Tap the water to skip a small stone" if throwing else "Drag slowly to look around  |  Tap the water to make ripples"

func _toggle_sound() -> void:
	muted = not muted
	if muted:
		ambience.stop()
		for player in splash_players:
			player.stop()
	elif ambience.stream != null:
		ambience.play()
	sound_button.text = "Sound off" if muted else "Sound on"
	_save_settings()

func _cycle_quality() -> void:
	quality = (quality + 1) % 3
	_apply_quality()
	_save_settings()

func _apply_quality() -> void:
	var labels := ["Battery", "Balanced", "High"]
	var scales := [0.68, 0.85, 1.0]
	quality_button.text = labels[quality]
	adaptive_scale = scales[quality]
	Engine.max_fps = 60 if quality == 2 else 30
	get_viewport().scaling_3d_scale = adaptive_scale
	if quality == 2 and photo_high == null:
		photo_high = load(VISUAL + "panorama_8k.jpg") as Texture2D
	var selected: Texture2D = photo_high if quality == 2 and photo_high != null else photo
	sky_material.set_shader_parameter("photograph", selected)
	water_material.set_shader_parameter("photograph", selected)
	if quality != 2:
		photo_high = null
	fps_average = float(Engine.max_fps)

func _reset_view() -> void:
	yaw_target = 0.0
	pitch_target = -0.13
	quiet_seconds = 0.0

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if not smoke_test and cfg.load("user://orom.cfg") == OK:
		quality = clampi(int(cfg.get_value("settings", "quality", 1)), 0, 2)
		muted = bool(cfg.get_value("settings", "muted", false))
		if muted:
			ambience.stop()
			sound_button.text = "Sound off"

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "quality", quality)
	cfg.set_value("settings", "muted", muted)
	cfg.save("user://orom.cfg")

func _notification(what: int) -> void:
	if not initialized:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		ambience.stream_paused = true
		pointer_down = false
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		ambience.stream_paused = false

func _run_smoke_test() -> void:
	_add_ripple(Vector2(0.0, -5.0), 0.7)
	_throw_stone(Vector3(0.0, 0.0, -6.0))
	await get_tree().create_timer(3.0).timeout
	if ripples[0].age <= 0.0 or ripple_count < 2:
		push_error("Ripple/stone integration smoke failed")
		get_tree().quit(4)
		return
	if visual_test:
		await RenderingServer.frame_post_draw
		var capture: Image = get_viewport().get_texture().get_image()
		if capture == null or capture.is_empty() or capture.save_png("res://build/scene.png") != OK:
			push_error("Visual capture failed")
			get_tree().quit(5)
			return
	print("OROM_SMOKE_OK: world, ripple, stone impact")
	get_tree().quit(0)
