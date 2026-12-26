extends Control
## Native isolated vehicle presentation. No production world, physics, or NPC
## scene is mounted here; the optional asset is the same real authored car.
const CAR_PATH := "res://assets/panj_bmw/BMW-M5-CS.gltf"
const REFRESH_HZ := 12.0
const VIEW_SIZE := Vector2i(640, 360)
var _active := false
var _pending := false
var _missing := false
var _hold := 0.0
var _time := 0.0
var _angle := -0.82
var _viewport: SubViewport
var _camera: Camera3D
var _image: TextureRect
var _target := Vector3.ZERO
var _radius := 6.5
var _label: Label
var _updates := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = Color.TRANSPARENT
	style.set_border_width_all(0)
	style.set_corner_radius_all(12)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := VBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",4)
	panel.add_child(row)
	_image = TextureRect.new()
	_image.name = "ActualVehicleFrame"
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_image)
	# Fade the real isolated render at its edges instead of placing a
	# rectangular showroom screenshot over the full-screen scenery.
	var dissolve:=Shader.new()
	dissolve.code="""shader_type canvas_item;
	void fragment() {
		vec4 frame=texture(TEXTURE,UV);
		float mask=smoothstep(0.0,0.13,UV.x)*smoothstep(0.0,0.13,1.0-UV.x)*smoothstep(0.0,0.19,UV.y)*smoothstep(0.0,0.14,1.0-UV.y);
		COLOR=vec4(frame.rgb,frame.a*mask);
	}"""
	var mask:=ShaderMaterial.new();mask.shader=dissolve;_image.material=mask
	_label = Label.new()
	_label.name = "ActualVehicleCaption"
	_label.text = "BMW M5 CS  ·  3D"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size",14)
	_label.add_theme_color_override("font_color",Color("#ffe5d2"))
	_label.add_theme_color_override("font_shadow_color",Color("#18101bcc"))
	_label.add_theme_constant_override("shadow_offset_y",2)
	row.add_child(_label)
	set_process(false)

func set_active(enabled: bool, release: bool=false) -> void:
	# Native headless tests do not pretend to show a rendered object.
	_active = enabled and DisplayServer.get_name() != "headless"
	if release:
		_active = false
		_release_view()
	visible = _active and is_instance_valid(_viewport)
	_hold = 0.0 if not _active else _hold
	set_process((_active and not _missing) or _pending)
	if is_instance_valid(_viewport) and not _active:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func has_pending_load() -> bool:
	return _pending

func has_live_model() -> bool:
	return is_instance_valid(_viewport) and is_instance_valid(_camera)

func _process(delta: float) -> void:
	if _pending:
		var status := ResourceLoader.load_threaded_get_status(CAR_PATH)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(CAR_PATH) as PackedScene
			_pending = false
			if _active and packed != null:
				_make_view(packed)
			elif packed == null:
				_missing = true
		elif status in [ResourceLoader.THREAD_LOAD_FAILED,ResourceLoader.THREAD_LOAD_INVALID_RESOURCE]:
			_pending = false
			_missing = true
	if not _active:
		set_process(_pending)
		return
	if _missing:
		set_process(false)
		return
	if not is_instance_valid(_viewport):
		if not _pending:
			_hold += delta
			# Leave the home controls responsive during an immediate launch.
			if _hold >= 0.75:
				_hold = 0.0
				if not ResourceLoader.exists(CAR_PATH,"PackedScene"):
					_missing = true
					set_process(false)
					return
				var result := ResourceLoader.load_threaded_request(CAR_PATH,"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)
				if result in [OK,ERR_BUSY]: _pending = true
				else:
					_missing = true
					set_process(false)
		return
	_time += minf(delta,0.15)
	if _time < 1.0 / REFRESH_HZ: return
	_angle = fposmod(_angle + _time * 0.075, TAU)
	_time = fposmod(_time,1.0 / REFRESH_HZ)
	_position_camera()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_updates += 1

func _make_view(packed: PackedScene) -> void:
	var object := packed.instantiate() as Node3D
	if object == null:
		_missing = true
		return
	var viewport := SubViewport.new()
	viewport.name = "NativeVehicleViewport"
	viewport.own_world_3d = true
	viewport.size = VIEW_SIZE
	viewport.scaling_3d_scale = 1.0
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.physics_object_picking = false
	add_child(viewport)
	var stage := Node3D.new()
	stage.name = "UnconnectedVehicleStudio"
	viewport.add_child(stage)
	stage.add_child(object)
	object.process_mode = Node.PROCESS_MODE_DISABLED
	var box := AABB()
	var first := true
	var meshes := 0
	for mesh: MeshInstance3D in object.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh == null: continue
		var ext := mesh.global_transform * mesh.mesh.get_aabb()
		box = ext if first else box.merge(ext)
		first = false
		meshes += 1
	if meshes == 0 or box.size.length() < 0.1:
		viewport.queue_free()
		_missing = true
		return
	_target = box.get_center()
	_radius = maxf(4.8,box.size.length()*1.02)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#171226")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9b9c2")
	env.ambient_light_energy = 0.58
	env.ambient_light_sky_contribution = 0.0
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var light_box := ProceduralSkyMaterial.new()
	light_box.sky_top_color = Color("#899aab")
	light_box.sky_horizon_color = Color("#d3c1a0")
	light_box.ground_bottom_color = Color("#30352f")
	light_box.ground_horizon_color = Color("#54584c")
	sky.sky_material = light_box
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	stage.add_child(env_node)
	_light(stage,Vector3(-42,-52,0),Color("#fff0d4"),1.45,true)
	_light(stage,Vector3(-22,118,0),Color("#c1b5fb"),0.68,false)
	_light(stage,Vector3(-58,170,0),Color("#ffac8d"),0.86,false)
	var podium := MeshInstance3D.new()
	podium.name = "NeutralStudioFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(20.0,20.0)
	podium.mesh = plane
	var matte := StandardMaterial3D.new()
	matte.albedo_color = Color("#211b2b")
	matte.roughness = 0.89
	matte.cull_mode = BaseMaterial3D.CULL_DISABLED
	podium.material_override = matte
	stage.add_child(podium)
	podium.position = Vector3(_target.x,box.position.y-0.009,_target.z)
	_cyclorama(stage,podium.position,matte)
	_camera = Camera3D.new()
	_camera.fov = 35.0
	_camera.near = 0.1
	_camera.far = 55.0
	stage.add_child(_camera)
	_camera.make_current()
	_viewport = viewport
	_time = 0.0
	_image.texture = viewport.get_texture()
	_position_camera()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	visible = _active

func _cyclorama(stage: Node3D, center: Vector3, material: Material) -> void:
	# A continuous real circular studio backdrop: the low orbit no longer
	# sees a cut-off flat plane or artificial polygonal horizon.
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_smooth_group(0)
	var profile := [Vector2(9.0,0.0),Vector2(10.0,0.13),Vector2(11.0,0.49),Vector2(12.0,1.18),Vector2(12.80,2.16),Vector2(13.38,3.46),Vector2(13.66,4.94),Vector2(13.73,6.4),Vector2(13.73,9.5)]
	for i in range(96):
		var t0 := TAU*float(i)/96.0
		var t1 := TAU*float(i+1)/96.0
		for j in range(profile.size()-1):
			var lo:Vector2=profile[j]
			var hi:Vector2=profile[j+1]
			var a:=Vector3(lo.x*cos(t0),lo.y,lo.x*sin(t0))
			var b:=Vector3(hi.x*cos(t0),hi.y,hi.x*sin(t0))
			var c:=Vector3(hi.x*cos(t1),hi.y,hi.x*sin(t1))
			var d:=Vector3(lo.x*cos(t1),lo.y,lo.x*sin(t1))
			for vertex:Vector3 in [a,d,c,a,c,b]:builder.add_vertex(vertex)
	builder.index()
	builder.generate_normals()
	var wall := MeshInstance3D.new()
	wall.name = "ContinuousCurvedStudioCyclorama"
	wall.mesh = builder.commit()
	wall.material_override = material
	stage.add_child(wall)
	wall.position = center

func _light(stage: Node3D, angles: Vector3, tint: Color, strength: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = strength
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 24.0
	stage.add_child(light)

func _position_camera() -> void:
	if not is_instance_valid(_camera): return
	_camera.position = _target + Vector3(sin(_angle)*_radius,maxf(0.92,_radius*0.19),-cos(_angle)*_radius)
	_camera.look_at(_target+Vector3.UP*0.03,Vector3.UP)

func _release_view() -> void:
	if is_instance_valid(_image): _image.texture = null
	if is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_viewport.queue_free()
	_viewport = null
	_camera = null
	visible = false
	_time = 0.0
