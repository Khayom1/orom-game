extends RefCounted
## Cohesive valley sky/far haze while keeping the core game's world and time unchanged.
const ATMOSPHERE := preload("region_sky.gdshader")
var _material: ShaderMaterial

func apply(env: Environment, colors: ProceduralSkyMaterial, sun: DirectionalLight3D, mode: int) -> void:
	if env == null or env.sky == null or colors == null or sun == null:
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = ATMOSPHERE
		var s := Sky.new()
		s.radiance_size = Sky.RADIANCE_SIZE_64
		s.process_mode = Sky.PROCESS_MODE_QUALITY
		s.sky_material = _material
		env.sky = s
	var day := mode == 0
	var dusk := mode == 1
	_material.set_shader_parameter("sky_zenith", colors.sky_top_color)
	_material.set_shader_parameter("sky_in_mist", colors.sky_horizon_color)
	_material.set_shader_parameter("soil_horizon", colors.ground_horizon_color)
	_material.set_shader_parameter("cloud_lit", Color("#ebe8de") if day else Color("#c8967f"))
	_material.set_shader_parameter("cloud_under", Color("#9ea5a5") if day else Color("#665f76"))
	_material.set_shader_parameter("sun_tint", sun.light_color)
	_material.set_shader_parameter("sun_position", sun.global_basis.z.normalized())
	_material.set_shader_parameter("cloud_strength", .56 if day else .64 if dusk else 0.0)
	_material.set_shader_parameter("sun_strength", .47 if day else .28 if dusk else 0.0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = .00083 if day else .00116 if dusk else .00067
	env.fog_light_color = Color("#b6c0bf") if day else Color("#797985") if dusk else Color("#26354b")
	env.fog_light_energy = .76
	env.fog_sun_scatter = .04 if day else .12 if dusk else .0
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
