extends RefCounted
## Cohesive valley sky/far haze while keeping the core game's world and time unchanged.
const ATMOSPHERE := preload("region_sky.gdshader")
const VALLEY_HORIZON := preload("real_skyline.png")
var _material: ShaderMaterial
var ultra_daylight := false

func apply(env: Environment, colors: ProceduralSkyMaterial, sun: DirectionalLight3D, mode: int) -> void:
	if env == null or env.sky == null or colors == null or sun == null:
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = ATMOSPHERE
		_material.set_shader_parameter("valley_horizon",VALLEY_HORIZON)
		# One shared sky study on every production quality profile. In daylight
		# this replaces the older multi-octave procedural path on default Android.
		# Cube resolution and update policy remain profile-specific below.
		_material.set_shader_parameter("regional_cloud_optics",preload("clear_sky_optics.png"))
		_material.set_shader_parameter("regional_clouds",true)
		if ultra_daylight:
			var path:="res://assets/panj_yozgand_real/terrain/ultra_ridge.res"
			if ResourceLoader.exists(path):
				var atlas:=load(path) as Texture2D
				if atlas!=null:
					_material.set_shader_parameter("ridge_relief",atlas)
					_material.set_shader_parameter("ultra_ridge_relief",true)
		var s := Sky.new()
		s.radiance_size = Sky.RADIANCE_SIZE_256 if ultra_daylight else Sky.RADIANCE_SIZE_64
		# Identical high-quality importance sampling distributed over the seven
		# roughness layers, rather than recalculating all layers on one frame at
		# each minute of the slowly interpolated authored sky.
		s.process_mode = Sky.PROCESS_MODE_INCREMENTAL if ultra_daylight else Sky.PROCESS_MODE_QUALITY
		s.sky_material = _material
		env.sky = s
	var day := mode == 0
	var dusk := mode == 1
	# A warm direct key and quieter blue-grey shade separate surfaces at
	# street level. The deeper haze belongs to the valley, not the camera.
	# Dusk, night, sun direction, light sources and exposure are unchanged.
	var top := colors.sky_top_color
	var horizon := colors.sky_horizon_color
	if day:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#c1ccd3")
		env.ambient_light_energy = .43
		sun.light_energy = .91
		sun.light_color = Color(1.0,.968,.901)
		top = Color("#3479ae")
		horizon = Color("#bdcfd9")
		if ultra_daylight:
			# Lower the same sun, without adding a directional light: posts and real
			# door/window reveals read across flat yards. A cool diffuse hemisphere
			# and warm key are separate; no screen-copy, contrast LUT or bloom.
			sun.rotation_degrees = Vector3(-38.,115.,0.)
			sun.light_energy = 1.02
			sun.light_color = Color("#fff0d7")
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_color = Color("#bccbd8")
			env.ambient_light_sky_contribution = .48
			env.ambient_light_energy = .54
			top = Color("#356fa5")
			horizon = Color("#c4d1d4")
	elif dusk:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#99a2b7")
		env.ambient_light_energy = .34
		sun.light_energy = .42
		sun.light_color = Color("#ffddb9")
		top = Color("#344863")
		horizon = Color("#ad907f")
	_material.set_shader_parameter("clear_day", day)
	_material.set_shader_parameter("sky_zenith", top)
	_material.set_shader_parameter("sky_in_mist", horizon)
	_material.set_shader_parameter("soil_horizon", colors.ground_horizon_color)
	_material.set_shader_parameter("cloud_lit", Color("#fbf7ed") if day else Color("#c8967f"))
	_material.set_shader_parameter("cloud_under", Color("#aabdc9") if day else Color("#665f76"))
	_material.set_shader_parameter("sun_tint", sun.light_color)
	_material.set_shader_parameter("sun_position", sun.global_basis.z.normalized())
	_material.set_shader_parameter("cloud_strength", .43 if day else .61 if dusk else 0.0)
	_material.set_shader_parameter("sun_strength", .43 if day else .27 if dusk else 0.0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH if day else Environment.FOG_MODE_EXPONENTIAL
	# Keep the playable street and its signs neutral: daytime haze belongs to
	# the middle/far valley, not the next courtyard. Night/dusk stay exponential.
	env.fog_depth_begin = 76.0 if day else 10.0
	env.fog_depth_end = (1120.0 if ultra_daylight else 850.0) if day else 100.0
	env.fog_depth_curve = 1.1 if day else 1.0
	env.fog_density = .49 if day else .00116 if dusk else .00067
	env.fog_light_color = Color("#b8cbd7") if day else Color("#797985") if dusk else Color("#26354b")
	env.fog_light_energy = .79 if day else .76
	env.fog_sun_scatter = .07 if day else .12 if dusk else .0
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
