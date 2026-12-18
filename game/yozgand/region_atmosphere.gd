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
	# Day and dusk only: spend less of the old budget on the direct beam so
	# chalky ground/white render do not wash out, and keep airy shade neutral
	# instead of using the saturated blue sky radiance as the full bounce.
	# Fixed values make repeated requests idempotent; azimuth, shadow range,
	# nocturnal preset, point/spot lights, exposures and time never change.
	var top := colors.sky_top_color
	var horizon := colors.sky_horizon_color
	if day:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#bec9ce")
		env.ambient_light_energy = .49
		sun.light_energy = .77
		sun.light_color = Color(1.0,.948,.863)
		top = Color(.30,.49,.67)
		horizon = Color(.76,.84,.88)
	elif dusk:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#99a2b7")
		env.ambient_light_energy = .34
		sun.light_energy = .42
		sun.light_color = Color("#ffddb9")
		top = Color("#344863")
		horizon = Color("#ad907f")
	_material.set_shader_parameter("sky_zenith", top)
	_material.set_shader_parameter("sky_in_mist", horizon)
	_material.set_shader_parameter("soil_horizon", colors.ground_horizon_color)
	_material.set_shader_parameter("cloud_lit", Color("#ebe8de") if day else Color("#c8967f"))
	_material.set_shader_parameter("cloud_under", Color("#9ea5a5") if day else Color("#665f76"))
	_material.set_shader_parameter("sun_tint", sun.light_color)
	_material.set_shader_parameter("sun_position", sun.global_basis.z.normalized())
	_material.set_shader_parameter("cloud_strength", .52 if day else .61 if dusk else 0.0)
	_material.set_shader_parameter("sun_strength", .43 if day else .27 if dusk else 0.0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = .00083 if day else .00116 if dusk else .00067
	env.fog_light_color = Color("#b6c0bf") if day else Color("#797985") if dusk else Color("#26354b")
	env.fog_light_energy = .76
	env.fog_sun_scatter = .04 if day else .12 if dusk else .0
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
