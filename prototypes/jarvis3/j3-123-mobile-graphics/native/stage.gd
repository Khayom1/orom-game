extends Node3D

const Chunk = preload("res://chunk_builder.gd")
const Wind = preload("res://phase.gd")
const WindShader = preload("res://sway.gdshader")

var source_plan: Dictionary
var air: WorldEnvironment
var key_light: DirectionalLight3D
var terrain: Node3D
var banner: Label
var meshes: Dictionary = {}
var materials: Dictionary = {}
var active_models: Node3D
var is_batched := true
var all_near := false
var with_fog := false
var play := true
var tick := 0

func _ready() -> void:
	source_plan = JSON.parse_string(FileAccess.get_file_as_string("res://plan.json"))
	_setup_lights()
	_setup_camera()
	_setup_ground()
	_setup_assets()
	_setup_labels()
	apply_mode(true,false,false)

func _setup_lights() -> void:
	air = WorldEnvironment.new()
	add_child(air)
	key_light = DirectionalLight3D.new()
	key_light.shadow_enabled = false
	add_child(key_light)

func _setup_camera() -> void:
	var camera := Camera3D.new()
	var pos: Array = source_plan.eye
	var look: Array = source_plan.centre
	camera.position = Vector3(pos[0],pos[1],pos[2])
	camera.fov = 46.0
	camera.near = 0.1
	camera.far = 180.0
	add_child(camera)
	camera.look_at(Vector3(look[0],look[1],look[2]))
	camera.make_current()

func _setup_ground() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55,0.48,0.39)
	mat.roughness = 1.0
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(84,106)
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.position = Vector3(0,-0.045,-31.0)
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	terrain = ground

func _setup_assets() -> void:
	for model: String in source_plan.models:
		var packed := load("res://assets/"+model+".gltf") as PackedScene
		if packed == null:
			push_error("missing pinned model "+model)
			continue
		var root_node := packed.instantiate() as Node3D
		var discovered := root_node.find_children("*","MeshInstance3D",true,false)
		if root_node is MeshInstance3D:
			discovered.push_front(root_node)
		if discovered.size()!=1:
			push_error("not one mesh: "+model)
		else:
			meshes[model] = discovered[0].mesh
		root_node.free()
	for name: String in Wind.PROFILE.keys():
		var row: Dictionary = Wind.PROFILE[name]
		var material := ShaderMaterial.new()
		material.shader = WindShader
		material.set_shader_parameter("amplitude_m", row.amplitude)
		material.set_shader_parameter("inverse_height_m", 1.0 / float(row.height))
		material.set_shader_parameter("species_offset_cycles", row.offset)
		materials[name]=material

func _setup_labels() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	banner = Label.new()
	banner.position = Vector2(14,12)
	banner.add_theme_font_size_override("font_size",16)
	banner.add_theme_color_override("font_outline_color",Color(0.04,0.06,0.08))
	banner.add_theme_constant_override("outline_size",4)
	overlay.add_child(banner)

func apply_mode(batched: bool, full: bool, fog: bool) -> void:
	is_batched = batched
	all_near = full
	with_fog = fog
	var lit := (load("res://%s.tscn" % ("fog" if fog else "day")) as PackedScene).instantiate()
	air.environment = lit.get_node("Environment").environment
	key_light.rotation_degrees = lit.get_node("Key").rotation_degrees
	key_light.light_energy = lit.get_node("Key").light_energy
	lit.free()
	if active_models != null:
		remove_child(active_models)
		active_models.free()
	active_models = Node3D.new()
	active_models.name = "OptInVisuals"
	add_child(active_models)
	var selected: Array = source_plan.full if all_near else source_plan.mixed
	for group in selected:
		var model: String = group.model
		if model=="ground":
			continue
		var mesh: Mesh = meshes.get(model)
		var species := model.rsplit("_",true,1)[0]
		var material: Material = materials.get(species)
		if is_batched:
			var block := Chunk.make(mesh,group.entries,material)
			if block == null:
				push_error("invalid static chunk "+model)
				continue
			active_models.add_child(block)
		else:
			for row in group.entries:
				var copy := MeshInstance3D.new()
				copy.mesh=mesh
				copy.material_override=material
				copy.scale=Vector3.ONE*float(row.scale)
				copy.position=Vector3(row.origin[0],row.origin[1],row.origin[2])
				copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				copy.extra_cull_margin=Chunk.WIND_MARGIN_M*float(row.scale)+0.01
				active_models.add_child(copy)
	banner.text="Solo / chunked: B  •  mixed / full LOD: L  •  fog: F  •  pause: Space\n%d visual groups, %s LOD, fog %s. Standalone, no timing claim." % [active_models.get_child_count()+1, "full" if all_near else "mixed", "on" if fog else "off"]

func _physics_process(_delta: float) -> void:
	if not play:
		return
	tick=posmod(tick+1,Wind.PERIOD_TICKS)
	for mat: ShaderMaterial in materials.values():
		mat.set_shader_parameter("phase_cycles",Wind.phase_at(tick))

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_B: apply_mode(not is_batched,all_near,with_fog)
		KEY_L: apply_mode(is_batched,not all_near,with_fog)
		KEY_F: apply_mode(is_batched,all_near,not with_fog)
		KEY_SPACE: play = not play
