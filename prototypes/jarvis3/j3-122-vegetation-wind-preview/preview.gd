extends Node3D

const Wind = preload("res://phase.gd")
const ShaderSource = preload("res://sway.gdshader")
const SPECIES := ["mountain_juniper", "sage_scrub", "alpine_cushion"]
const VARIANTS := ["near", "far"]
const ROW_Z := [-2.25, 2.25]

var tick := 0
var playing := true
var slots: Dictionary = {}
var materials_by_species: Dictionary = {}
var banner: Label

func _ready() -> void:
	_build_stage()
	for i in SPECIES.size():
		var species: String = SPECIES[i]
		var p: Dictionary = Wind.PROFILE[species]
		var mat := ShaderMaterial.new()
		mat.shader = ShaderSource
		mat.set_shader_parameter("amplitude_m", p.amplitude)
		mat.set_shader_parameter("inverse_height_m", 1.0 / float(p.height))
		mat.set_shader_parameter("species_offset_cycles", p.offset)
		materials_by_species[species] = mat
		for j in VARIANTS.size():
			var variant: String = VARIANTS[j]
			var res := "res://pack/%s_%s.gltf" % [species, variant]
			var asset := load(res) as PackedScene
			if asset == null:
				push_error("Pinned wind preview asset absent: " + res)
				continue
			var node := asset.instantiate() as Node3D
			if node == null:
				push_error("Pinned wind preview model is not a Node3D: " + res)
				continue
			node.name = species + "_" + variant
			node.position = Vector3((i - 1) * 3.60, 0.0, ROW_Z[j])
			add_child(node)
			var found := node.find_children("*", "MeshInstance3D", true, false)
			if node is MeshInstance3D:
				found.push_front(node)
			if found.size() != 1:
				push_error("Exactly one mesh instance required for " + res)
				continue
			var plant: MeshInstance3D = found[0]
			plant.material_override = mat
			plant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Orthogonal local-space cap plus tolerance; protects culling at the tips.
			plant.extra_cull_margin = Wind.MAX_AMPLITUDE_M + 0.01
			slots[node.name] = plant
	set_tick(0)

func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.43, 0.54, 0.57)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.91, 1.0)
	env.ambient_light_energy = 0.68
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-49.0, -22.0, 0.0)
	light.light_energy = 0.95
	light.shadow_enabled = false
	add_child(light)
	var stage := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(14.0, 0.10, 8.0)
	stage.mesh = plane
	stage.position.y = -0.052
	stage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color(0.43, 0.40, 0.30)
	clay.roughness = 1.0
	stage.material_override = clay
	add_child(stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 9.4
	camera.position = Vector3(0.0, 8.5, 9.2)
	add_child(camera)
	camera.look_at(Vector3(0, 1.15, 0))
	camera.make_current()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	banner = Label.new()
	banner.position = Vector2(16, 12)
	banner.add_theme_font_size_override("font_size", 18)
	banner.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.09))
	banner.add_theme_constant_override("outline_size", 4)
	overlay.add_child(banner)

func set_tick(value: int) -> void:
	tick = posmod(value, Wind.PERIOD_TICKS)
	var phase := Wind.phase_at(tick)
	for mat: ShaderMaterial in materials_by_species.values():
		mat.set_shader_parameter("phase_cycles", phase)
	if banner != null:
		var state := "running" if playing else "paused"
		banner.text = "J3 plant wind • back: near / front: far   |   Space: play/pause • Left/Right: step • Home: reset\nTick %s / %s (%s). Left to right: juniper, sage scrub, alpine cushion." % [tick, Wind.PERIOD_TICKS, state]

func _physics_process(_delta: float) -> void:
	if playing:
		set_tick(tick + 1)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			playing = not playing
			set_tick(tick)
		KEY_LEFT:
			playing = false
			set_tick(tick - 1)
		KEY_RIGHT:
			playing = false
			set_tick(tick + 1)
		KEY_HOME:
			playing = false
			set_tick(0)
		_:
			return
	get_viewport().set_input_as_handled()
