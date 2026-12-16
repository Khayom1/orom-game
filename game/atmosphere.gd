extends Node3D
## Weather lighting, cloud motion and a finite, one-draw rain volume.
const FIELD = preload("res://assets/surfaces/cloud_field.png")
const RIDGES = preload("res://assets/surfaces/distant_ridges.png")
var env: Environment
var sunlight: DirectionalLight3D
var sky: ShaderMaterial
var water: ShaderMaterial
var earth: ShaderMaterial
var rain := MultiMeshInstance3D.new()
var rain_material := ShaderMaterial.new()
var quality := 1
var drift := Vector2.ZERO
var drops_clock := 0.0

func setup(environment: Environment, sun: DirectionalLight3D, sky_material: ShaderMaterial, water_material: ShaderMaterial, terrain: ShaderMaterial) -> void:
	env = environment
	sunlight = sun
	sky = sky_material
	water = water_material
	earth = terrain
	for mat in [sky, water, earth]:
		mat.set_shader_parameter("field", FIELD)
	for mat in [sky, water]:
		mat.set_shader_parameter("ridges", RIDGES)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.fog_sky_affect = 0.0
	sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = 2500
	var rng := RandomNumberGenerator.new()
	rng.seed = 897216
	for i in batch.instance_count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
		batch.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	rain.multimesh = batch
	rain.custom_aabb = AABB(Vector3(-12, -7, -12), Vector3(24, 14, 24))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_material.shader = preload("res://shaders/rain.gdshader")
	rain.material_override = rain_material
	rain.visible = false
	add_child(rain)

func apply(state: Dictionary, eye: Vector3, delta: float, indoors: bool) -> void:
	var day: float = state.daylight
	var dusk: float = state.twilight
	var clouds: float = state.cloud
	var mist: float = state.fog
	var strength: float = state.rain
	var sun_dir: Vector3 = state.sun
	var light_dir := sun_dir if day > 0.24 else -sun_dir
	light_dir.y = maxf(absf(light_dir.y), 0.055)
	sunlight.global_basis = Basis.looking_at(-light_dir.normalized(), Vector3.UP)
	var golden := Color(1.0, 0.67, 0.40)
	sunlight.light_color = Color(0.53, 0.67, 1.0).lerp(Color(1.0, 0.945, 0.845).lerp(golden, dusk), day)
	sunlight.light_energy = (0.105 * (1.0 - day) + smoothstep(-0.05, 0.46, sun_dir.y) * 1.12) * (1.0 - clouds * 0.86)
	sunlight.shadow_enabled = quality > 0 and sunlight.light_energy > 0.18
	env.ambient_light_color = Color(0.54, 0.66, 0.96).lerp(Color(0.85, 0.90, 0.99), day)
	env.ambient_light_energy = lerpf(0.14, 0.63, day) * (1.0 - 0.21 * clouds)
	env.tonemap_exposure = 1.04
	env.fog_density = (0.00072 if eye.z>216.0 else 0.0018) + mist * 0.071 + strength * 0.012
	# Clear-air scattering should share the cool blue/olive distant-ridge
	# palette. The old pale neutral fog turned real terrain into a white sheet
	# in front of the atlas, which is already authored with aerial depth.
	# Keep optical density, sun, exposure and adverse-weather tint unchanged.
	var weather_tint:=smoothstep(0.0,0.025,maxf(mist,strength))
	var aerial_tint:=Color(0.39,0.50,0.57).lerp(Color(0.77,0.82,0.87),weather_tint)
	env.fog_light_color = Color(0.106, 0.165, 0.29).lerp(aerial_tint.lerp(golden, dusk * 0.65), day)
	env.fog_light_energy = lerpf(0.61, 0.86 - clouds * 0.40, day)
	# Match the terrain's added weather extinction and linear fog color. Mist
	# occupies a shallower layer than rain, so upper sky retains some detail.
	var mist_extinction := mist * 0.071
	var rain_extinction := strength * 0.012
	var weather_extinction := mist_extinction + rain_extinction
	var rain_share := rain_extinction / weather_extinction if weather_extinction > 0.0 else 0.0
	var weather_layer_height := lerpf(8.0, 24.0, rain_share)
	var fog_linear := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	var weather_haze := Vector4(fog_linear.r, fog_linear.g, fog_linear.b, weather_extinction if env.fog_enabled else 0.0)
	# Integral of wind, so a gust never jumps the clouds to a new position.
	drift += Vector2(0.0044, 0.0014) * delta * (0.27 + state.wind)
	for mat in [sky, water]:
		mat.set_shader_parameter("dir_to_sun", sun_dir)
		mat.set_shader_parameter("sky_state", Vector4(day, dusk, clouds, state.front))
		mat.set_shader_parameter("drift", drift)
		mat.set_shader_parameter("mist", mist)
		mat.set_shader_parameter("weather_haze", weather_haze)
		mat.set_shader_parameter("weather_layer_height", weather_layer_height)
	water.set_shader_parameter("rain", strength)
	earth.set_shader_parameter("rain_wetness", state.wetness)
	drops_clock = fposmod(drops_clock + delta, 1800.0)
	rain.visible = strength > 0.012 and not indoors
	if rain.visible:
		rain.global_position = eye
		rain.multimesh.visible_instance_count = int([900, 1600, 2500][quality] * sqrt(strength))
		rain_material.set_shader_parameter("anchor", eye)
		rain_material.set_shader_parameter("amount", sqrt(strength))
		rain_material.set_shader_parameter("speed", drops_clock)
		rain_material.set_shader_parameter("breeze", state.wind)
		rain_material.set_shader_parameter("daylight", day)
