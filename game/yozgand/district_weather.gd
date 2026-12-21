extends Node3D
## Local Solo shower/drying clock; independent of tires and hydrology.
const FIRST_DRY := Vector2(210., 450.)
const BETWEEN_SHOWERS := Vector2(480., 900.)
const SHOWER_SECONDS := Vector2(38., 64.)
const DRYING_SECONDS := Vector2(85., 135.)
const UPDATE_STEP := .10
const ROOF_STEP := .25
const RAIN_MAX := 320
const SHOWER_RAMP := 7.0

var _random := RandomNumberGenerator.new()
var _land: Node3D
var _view: SubViewport
var _lighting: Node
var _until_rain := INF
var _age := 0.0
var _span := 0.0
var _drying := 0.0
var _peak := 0.0
var _update_in := 0.0
var _roof_in := 0.0
var _under_roof := false
var _wind := Vector2.ZERO
var _count := 128
var _drops: MultiMeshInstance3D
var _finish: ShaderMaterial
var _ray := PhysicsRayQueryParameters3D.new()

func setup(land: Node3D, viewport: SubViewport, lighting: Node, quality: int) -> void:
	_land = land
	_view = viewport
	_lighting = lighting
	_count = [128, 192, 256, RAIN_MAX][clampi(quality, 0, 3)]
	_random.randomize()
	_until_rain = _random.randf_range(FIRST_DRY.x, FIRST_DRY.y)
	# World shell only; real fleet chassis are on layer 16, not roof masks.
	_ray.collision_mask = 1

func tick(delta: float, visit: CanvasLayer) -> void:
	if delta <= 0.0: return
	if _span <= 0.0:
		_until_rain -= delta
		if _until_rain > 0.0: return
		_span = _random.randf_range(SHOWER_SECONDS.x, SHOWER_SECONDS.y)
		_drying = _random.randf_range(DRYING_SECONDS.x, DRYING_SECONDS.y)
		_peak = _random.randf_range(.75, 1.0)
		_wind = Vector2(_random.randf_range(-.34, .34), _random.randf_range(-.24, .24))
		_age = maxf(-_until_rain, 0.0)
		_update_in = 0.0
		_roof_in = 0.0
		_under_roof = false
	else:
		_age += delta
	if _age >= _span + _drying:
		_land.set_district_weather(0., 0.)
		_update_breeze(0.,Vector2.ZERO)
		if is_instance_valid(_drops): _drops.hide()
		_span = 0.0
		_until_rain = _random.randf_range(BETWEEN_SHOWERS.x, BETWEEN_SHOWERS.y)
		return
	var fade_in := smoothstep(0.0, SHOWER_RAMP, _age)
	var rain := _peak * fade_in * (1.0 - smoothstep(_span - SHOWER_RAMP, _span, _age))
	var wetness := _peak * smoothstep(1.0, 16.0, _age) * (1.0 - smoothstep(_span, _span + _drying, _age))
	_update_in -= delta
	if _update_in <= 0.0:
		_update_in = UPDATE_STEP
		_land.set_district_weather(rain, wetness)
		_update_breeze(rain,_wind)
	if rain < .025:
		if is_instance_valid(_drops): _drops.hide()
		return
	var lens := _view.get_camera_3d()
	if not is_instance_valid(lens):
		if is_instance_valid(_drops): _drops.hide()
		return
	var in_cabin: bool = is_instance_valid(visit.fleet) and visit.fleet.aboard and visit.fleet._interior
	_set_drops(rain, lens.global_position, visit.visitor.get_rid(), in_cabin, delta)

func _set_drops(rain: float, eye: Vector3, walker: RID, cabin: bool, delta: float) -> void:
	_roof_in -= delta
	if _roof_in <= 0.0:
		_roof_in = ROOF_STEP
		_ray.from = eye + Vector3.UP * .07
		_ray.to = eye + Vector3.UP * 5.5
		_ray.exclude = [walker]
		_under_roof = not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
	if _under_roof:
		if is_instance_valid(_drops): _drops.hide()
		return
	if not is_instance_valid(_drops): _build_drops()
	# Stable world trajectories wrap only at the edge of this short volume.
	_drops.global_position = eye
	_drops.multimesh.visible_instance_count = clampi(ceili(lerpf(.2, 1., rain) * _count), 1, _count)
	_finish.set_shader_parameter(&"rain_anchor", eye)
	_finish.set_shader_parameter(&"rain_clock", _age)
	_finish.set_shader_parameter(&"rain_strength", rain)
	_finish.set_shader_parameter(&"rain_drift", _wind)
	var mode: int = _lighting.mode if is_instance_valid(_lighting) else 0
	_finish.set_shader_parameter(&"rain_light", [1.0, .65, .30][clampi(mode, 0, 2)])
	_finish.set_shader_parameter(&"near_fade", 3.0 if cabin else 1.35)
	_drops.show()

func _build_drops() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = _count
	var seeds := RandomNumberGenerator.new()
	seeds.seed = 20061220
	for i in _count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
		batch.set_instance_custom_data(i, Color(seeds.randf(), seeds.randf(), seeds.randf(), seeds.randf()))
	_finish = ShaderMaterial.new()
	_finish.shader = preload("res://game/yozgand/district_drizzle.gdshader")
	_drops = MultiMeshInstance3D.new()
	_drops.name = "LocalDrizzle"
	_drops.multimesh = batch
	_drops.material_override = _finish
	_drops.custom_aabb = AABB(Vector3(-9., -6., -9.), Vector3(18., 12., 18.))
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_drops.hide()
	add_child(_drops)

func _update_breeze(amount:float,drift:Vector2)->void:
	if not is_instance_valid(_view) or not _view.has_meta(&"orom_breeze_bank"):return
	var link:WeakRef=_view.get_meta(&"orom_breeze_bank")
	var bank:Node=link.get_ref()
	if is_instance_valid(bank):bank.set_breeze_weather(amount,drift)
