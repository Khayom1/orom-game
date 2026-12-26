extends Node
## Primary Solo reads the market clock. Compatible rooms may attach their
## own authoritative day. Standalone/legacy art previews remain manual.
const REGION_ATMOSPHERE := preload("region_atmosphere.gd")
var atmosphere = REGION_ATMOSPHERE.new()
const MODES := ["Рӯз","Шом","Шаб"]
const TORCH_LENGTH := 55.0
const TORCH_HALF_CUTOFF := 24.0
const TORCH_INTENSITY := 2.2
signal lighting_mode_changed(value:int)
var mode := 0
var _vehicle_aboard := false
var mode_button: Button
var torch_button: Button
var torch: SpotLight3D
var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _neutral: Dictionary = {}
var _shelter_receivers: Node
var _mosque_threshold: Node

# Cache three existing end states rather than duplicating the art direction.
# All clock interpolation is in game minutes. No radiance or shadow refresh on
# daytime/night plateaus; only changed minute buckets write scene parameters.
const SKY_COLORS := [&"sky_zenith",&"sky_in_mist",&"soil_horizon",&"cloud_lit",&"cloud_under",&"sun_tint"]
const SKY_RANGES := [&"sun_strength",&"cloud_strength"]
# The visible sun is independent of accelerated resident/market schedules.
# Godot district coordinates are +X east / +Z south. One authored late spring
# 17:00 art direction: a low western key, not real-time ephemeris or device time.
const FIXED_MINUTE := 17*60
const FIXED_SUN_DEGREES := Vector3(-24.,-82.,0.)
# Display transform for the fixed late-afternoon scene. A linear output clips
# specular roof, wet asphalt and vehicle highlights. The built-in Mobile /
# Compatibility Reinhard rolloff retains near-white distinctions without a
# screen-copy/LUT, extra render pass, altered material, or auto-exposure loop.
# Exposure 1.13 and white 2.0 were calibrated against the authored street,
# school, house, hospital and textured player samples at native scale: lower
# near-white clipping while retaining midtones and shaded readable features.
const FIXED_TONEMAP_EXPOSURE := 1.13
const FIXED_TONEMAP_WHITE := 2.0
var _fixed_afternoon := false
var _fixed_sky: Sky
var _fixed_shadow_distance := 0.
var _fixed_shadow_mode := DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
var _clock: RefCounted
var _states: Array[Dictionary] = []
var _last_pose := Vector3i(-1,-1,-1)
var _last_minute := -1

func _ready() -> void: set_physics_process(false)

func setup(view: SubViewport, ui: Control, avatar: Node3D, menu_rows: VBoxContainer = null, fixed_afternoon := false) -> bool:
	if view==null or ui==null or avatar==null or not is_instance_valid(avatar.camera):
		return false
	_fixed_afternoon = fixed_afternoon
	for child in view.get_children():
		if child is WorldEnvironment:
			_env=child.environment
		elif child is DirectionalLight3D:
			_sun=child
	if _env==null or _env.sky==null or _sun==null: return false
	var highway_lamps:=view.get_node_or_null("Yozgand/RouteHighwayStreetLights")
	if is_instance_valid(highway_lamps):
		lighting_mode_changed.connect(highway_lamps.set_lighting_mode)
	_mosque_threshold=view.get_node_or_null("Yozgand/CivicDestinations/mosque/ExistingAyvonLightSpill")
	atmosphere.ultra_daylight = bool(view.get_meta(&"orom_ultra",false))
	if atmosphere.ultra_daylight:
		_shelter_receivers=view.get_node_or_null("Yozgand/ExteriorOnlyBuildings")
		if is_instance_valid(_shelter_receivers) and _shelter_receivers.has_method("set_shelter_daylight"):
			_shelter_receivers.set_shelter_daylight(true)
		else:
			_shelter_receivers=null
	_sky=_env.sky.sky_material as ProceduralSkyMaterial
	if _sky==null: return false
	_neutral={
		"top":_sky.sky_top_color, "horizon":_sky.sky_horizon_color,
		"ground":_sky.ground_horizon_color,"ambient":_env.ambient_light_energy,
		"source":_env.ambient_light_source,"ambient_color":_env.ambient_light_color,
		"sun_rotation":_sun.rotation_degrees,"sun_energy":_sun.light_energy,
		"sun_color":_sun.light_color,"sun_specular":_sun.light_specular,"shadow":_sun.shadow_enabled,
		"shadow_opacity":_sun.shadow_opacity
	}
	var column:=VBoxContainer.new()
	column.name="LightingPreviewControls"
	column.mouse_filter=Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation",7)
	if is_instance_valid(menu_rows):
		menu_rows.add_child(column)
		menu_rows.move_child(column, 2)
	else:
		# Stand-alone diagnostics may show their own preview controls.
		ui.add_child(column)
		column.set_anchors_preset(Control.PRESET_TOP_LEFT)
		column.offset_left=17.0
		column.offset_right=175.0
		var small := ui.get_viewport_rect().size.x <780.0
		column.offset_top=130.0 if small else 68.0
		column.offset_bottom=column.offset_top+88.0
	mode_button=Button.new()
	mode_button.name="YozgandPreviewSky"
	mode_button.text="Намоиш: Рӯз"
	mode_button.custom_minimum_size=Vector2(138.0,40.0)
	mode_button.pressed.connect(func(): set_mode(posmod(mode+1,3)))
	column.add_child(mode_button)
	torch_button=Button.new()
	torch_button.name="YozgandPreviewTorch"
	torch_button.text="Чароғи дастӣ"
	torch_button.custom_minimum_size=Vector2(138.0,40.0)
	torch_button.toggle_mode=true
	torch_button.toggled.connect(_set_torch)
	column.add_child(torch_button)
	torch=SpotLight3D.new()
	torch.name="VisitPersonalTorch"
	torch.position=Vector3(.17,-.13,-.13)
	torch.light_color=Color("#fff3db")
	torch.light_energy=TORCH_INTENSITY
	torch.spot_range=TORCH_LENGTH
	torch.spot_angle=TORCH_HALF_CUTOFF
	torch.spot_angle_attenuation=1.32
	torch.light_specular=.32
	torch.shadow_enabled=false
	torch.hide()
	avatar.camera.add_child(torch)
	atmosphere.apply(_env,_sky,_sun,mode)
	if _fixed_afternoon:
		atmosphere._material.set_shader_parameter(&"cloud_lit",Color("#fff4e2"))
		atmosphere._material.set_shader_parameter(&"cloud_under",Color("#a6b8c7"))
		_fixed_sky = _env.sky
		_fixed_shadow_distance = _sun.directional_shadow_max_distance
		_fixed_shadow_mode = _sun.directional_shadow_mode
		var district := view.get_node_or_null("Yozgand")
		if is_instance_valid(district):district.set_meta(&"district_display_minute", FIXED_MINUTE)
		mode_button.hide()
		_last_minute = FIXED_MINUTE
		_last_pose = Vector3i.ZERO
		_apply_fixed_afternoon()
	return true

func _apply_fixed_afternoon() -> void:
	if not is_instance_valid(_sun) or _fixed_sky == null:return
	# Keep the same compiled material and sky RID through streaming and resume.
	# Only repair lost bindings; never regenerate a radiance cube every frame.
	if _env.sky != _fixed_sky:_env.sky = _fixed_sky
	var material:ShaderMaterial = atmosphere._material
	if _fixed_sky.sky_material != material:_fixed_sky.sky_material = material
	if _sun.rotation_degrees.distance_squared_to(FIXED_SUN_DEGREES) > .000001:
		_sun.rotation_degrees = FIXED_SUN_DEGREES
	_sun.light_color = Color("#ffebcc")
	_sun.light_energy = 1.01
	_sun.light_specular = float(_neutral.sun_specular)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = _fixed_shadow_distance
	_sun.directional_shadow_mode = _fixed_shadow_mode
	# Blend parallel shadow-cascade boundaries even below Ultra. Abrupt
	# bands are not natural 17:00 shadows; this retains the same atlas/range.
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_opacity = .87
	# Diffuse skylight keeps faces, shaded sides and cabin trim legible. The
	# shadow stays directional rather than darkening everything with exposure.
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_color = Color("#c0cedb")
	_env.ambient_light_sky_contribution = .43
	_env.ambient_light_energy = .64
	# Set only on the fixed art path and repair on resume. Dynamic weather,
	# every material's BRDF, physical sun and existing shadow budget stay intact.
	if _env.tonemap_mode != Environment.TONE_MAPPER_REINHARDT:
		_env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	if not is_equal_approx(_env.tonemap_exposure,FIXED_TONEMAP_EXPOSURE):
		_env.tonemap_exposure = FIXED_TONEMAP_EXPOSURE
	if not is_equal_approx(_env.tonemap_white,FIXED_TONEMAP_WHITE):
		_env.tonemap_white = FIXED_TONEMAP_WHITE
	var direct := _sun.global_basis.z.normalized()
	if material.get_shader_parameter(&"sun_position") != direct:
		material.set_shader_parameter(&"sun_position",direct)
	if material.get_shader_parameter(&"sun_tint") != _sun.light_color:
		material.set_shader_parameter(&"sun_tint",_sun.light_color)
	if mode != 0:_set_period(0)

func _notification(what:int)->void:
	if _fixed_afternoon and (what==NOTIFICATION_APPLICATION_RESUMED or what==NOTIFICATION_APPLICATION_FOCUS_IN):
		_apply_fixed_afternoon()


func set_mode(value: int) -> void:
	if _fixed_afternoon or _sky==null or _sun==null: return
	_set_period(clampi(value,0,2))
	_apply_art(mode)

func _set_period(value:int) -> void:
	mode=value
	if is_instance_valid(_mosque_threshold) and _mosque_threshold.has_method("set_district_lighting_mode"):
		_mosque_threshold.set_district_lighting_mode(mode)
	if is_instance_valid(_shelter_receivers):_shelter_receivers.set_shelter_daylight(mode==0)
	lighting_mode_changed.emit(mode)
	mode_button.text="Намоиш: "+MODES[mode]

func _apply_art(mode: int) -> void:
	_sun.shadow_opacity = _neutral.shadow_opacity
	# Keep diffuse moonlight for navigation. The night light has no shadows;
	# its full daylight specular response otherwise catches polished tin and
	# glass even in shelter. Preserve real local torches/fixtures and day/dusk.
	_sun.light_specular = float(_neutral.sun_specular) * (.12 if mode == 2 else 1.0)
	if mode==0:
		_sky.sky_top_color=_neutral.top
		_sky.sky_horizon_color=_neutral.horizon
		_sky.ground_horizon_color=_neutral.ground
		_env.ambient_light_source=_neutral.source
		_env.ambient_light_energy=_neutral.ambient
		_env.ambient_light_color=_neutral.ambient_color
		_sun.rotation_degrees=_neutral.sun_rotation
		_sun.light_energy=_neutral.sun_energy
		_sun.light_color=_neutral.sun_color
		_sun.shadow_enabled=_neutral.shadow
		atmosphere.apply(_env,_sky,_sun,mode)
		atmosphere._material.set_shader_parameter(&"clock_sky_bridge",0.)
		return
	_env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	if mode==1:
		_sky.sky_top_color=Color("#2a4161")
		_sky.sky_horizon_color=Color("#b37663")
		_sky.ground_horizon_color=Color("#6e676a")
		_env.ambient_light_color=Color("#828bad")
		_env.ambient_light_energy=.36
		_sun.rotation_degrees=Vector3(-9.,115.,0.)
		_sun.light_energy=.51
		_sun.light_color=Color("#ffd4a1")
		_sun.shadow_enabled=_neutral.shadow
	else:
		_sky.sky_top_color=Color("#0a1429")
		_sky.sky_horizon_color=Color("#253148")
		_sky.ground_horizon_color=Color("#1b2536")
		_env.ambient_light_color=Color("#a3b7e2")
		_env.ambient_light_energy=.13
		_sun.rotation_degrees=Vector3(-39.,-64.,0.)
		_sun.light_energy=.085
		_sun.light_color=Color("#bacbef")
		_sun.shadow_enabled=false
	atmosphere.apply(_env,_sky,_sun,mode)
	atmosphere._material.set_shader_parameter(&"clock_sky_bridge",0.)

func bind_district_clock(source: RefCounted) -> void:
	if _fixed_afternoon:return # Schedules advance; sunlight and phone time do not.
	if source==null or not source.has_method("now") or _sky==null or _sun==null: return
	_clock=source
	_states.clear()
	for k in 3:
		_apply_art(k)
		var m: ShaderMaterial=atmosphere._material
		var params: Dictionary={}
		for key in SKY_COLORS+SKY_RANGES: params[key]=m.get_shader_parameter(key)
		_states.append({"params":params, "rotation":_sun.quaternion, "energy":_sun.light_energy,
			"direct":_sun.light_color, "specular":_sun.light_specular, "shadows":_sun.shadow_enabled,
			"ambient":_env.ambient_light_color, "fill":_env.ambient_light_energy,
			"source":_env.ambient_light_source, "sky_factor":_env.ambient_light_sky_contribution,
			"fog_mode":_env.fog_mode, "density":_env.fog_density, "fog_color":_env.fog_light_color,
			"fog_energy":_env.fog_light_energy, "scatter":_env.fog_sun_scatter,
			"depth_start":_env.fog_depth_begin,"depth_end":_env.fog_depth_end,"curve":_env.fog_depth_curve})
	mode_button.hide()
	_last_minute=-1
	_last_pose=Vector3i(-1,-1,-1)
	_physics_process(0.)
	set_physics_process(true)

# A legacy peer can join a previously enhanced room. Restore exactly the
# previous manual preview selection; never detach a different clock's owner.
func release_room_clock(source:RefCounted,previous_mode:int,was_visible:bool)->void:
	if _fixed_afternoon or _clock!=source:return
	_clock=null;_states.clear();_last_minute=-1;_last_pose=Vector3i(-1,-1,-1)
	set_physics_process(false)
	# On whole-world teardown, the viewport sun already left the tree. Drop
	# our reference, but never read a dead world transform or touch old UI.
	if not is_inside_tree() or not is_instance_valid(_sun) or not _sun.is_inside_tree() or not is_instance_valid(mode_button) or not mode_button.is_inside_tree():return
	set_mode(previous_mode);mode_button.visible=was_visible

# 05:00–06:00 night→twilight, 06:00–07:00 twilight→day; 17:30–18:30
# day→twilight and 19:00–20:00 twilight→night. Static between those windows.
static func clock_pose(minute:int)->Vector3i:
	var m:=posmod(minute,1440)
	if m<300 or m>=1200:return Vector3i(2,2,0)
	if m<360:return Vector3i(2,1,m-300)
	if m<420:return Vector3i(1,0,m-360)
	if m<1050:return Vector3i(0,0,0)
	if m<1110:return Vector3i(0,1,m-1050)
	if m<1140:return Vector3i(1,1,0)
	return Vector3i(1,2,m-1140)

func _physics_process(_dt:float)->void:
	if _clock==null: return
	var minute:int=_clock.call("now")
	if minute==_last_minute: return
	_last_minute=minute
	var pose:=clock_pose(minute)
	if pose==_last_pose: return
	_last_pose=pose
	var w:=smoothstep(0.,60.,float(pose.z))
	var chosen:=pose.y if w>=.5 else pose.x
	if mode!=chosen: _set_period(chosen)
	if pose.x==pose.y or pose.z==0:
		_apply_art(pose.x)
		return
	var a:=_states[pose.x];var b:=_states[pose.y]
	var discrete:=_states[chosen]
	_sun.quaternion=(a.rotation as Quaternion).slerp(b.rotation,w)
	_sun.light_color=(a.direct as Color).lerp(b.direct,w)
	_sun.light_energy=lerpf(a.energy,b.energy,w)
	_sun.light_specular=lerpf(a.specular,b.specular,w)
	# Fade before the prior shadow-off threshold; never add frames of shadow
	# map work. Reverse the easing when the morning brings shadows back.
	_sun.shadow_enabled=discrete.shadows
	var shadow_scale:=1.
	if a.shadows and not b.shadows:shadow_scale=1.-smoothstep(.05,.50,w)
	elif b.shadows and not a.shadows:shadow_scale=smoothstep(.50,.95,w)
	_sun.shadow_opacity=float(_neutral.shadow_opacity)*shadow_scale
	_env.ambient_light_color=(a.ambient as Color).lerp(b.ambient,w)
	_env.ambient_light_energy=lerpf(a.fill,b.fill,w)
	# Source/color and sky blend: fold sky contribution to zero before changing source.
	_env.ambient_light_source=discrete.source
	var aw:float=a.sky_factor if a.source==Environment.AMBIENT_SOURCE_SKY else 0.
	var bw:float=b.sky_factor if b.source==Environment.AMBIENT_SOURCE_SKY else 0.
	_env.ambient_light_sky_contribution=(lerpf(aw,0.,minf(2.*w,1.))+lerpf(0.,bw,maxf(2.*w-1.,0.))) if a.source!=b.source else lerpf(aw,bw,w)
	_env.fog_mode=discrete.fog_mode
	_env.fog_depth_begin=discrete.depth_start
	_env.fog_depth_end=discrete.depth_end
	_env.fog_depth_curve=discrete.curve
	# A depth-mode density (~0.5) must never be fed into exponential fog (~0.001).
	_env.fog_density=lerpf(a.density,b.density,w) if a.fog_mode==b.fog_mode else float(discrete.density)*absf(1.-2.*w)
	_env.fog_light_color=(a.fog_color as Color).lerp(b.fog_color,w)
	_env.fog_light_energy=lerpf(a.fog_energy,b.fog_energy,w)
	_env.fog_sun_scatter=lerpf(a.scatter,b.scatter,w)
	var mat:ShaderMaterial=atmosphere._material
	mat.set_shader_parameter(&"clear_day",chosen==0)
	# The two authored cloud/ridge algorithms need not both run per pixel.
	# Fade to the same cheap horizon shape on both sides of their hand-off.
	var minute_in_blend:=float(pose.z)
	var bridge:=smoothstep(12.,30.,minute_in_blend)*(1.-smoothstep(30.,48.,minute_in_blend)) if pose.x==0 or pose.y==0 else 0.
	mat.set_shader_parameter(&"clock_sky_bridge",bridge)
	for key in SKY_COLORS: mat.set_shader_parameter(key,(a.params[key] as Color).lerp(b.params[key],w))
	for key in SKY_RANGES: mat.set_shader_parameter(key,lerpf(a.params[key],b.params[key],w))
	mat.set_shader_parameter(&"sun_position",_sun.global_basis.z.normalized())

## Reflections captured against a stationary authored lighting state.
## During interpolation the environment radiance is the live reference.
func reflection_period()->int:
	if _clock!=null and (_last_pose.x<0 or _last_pose.x!=_last_pose.y):return -1
	return mode

func _set_torch(enabled: bool) -> void:
	if not is_instance_valid(torch): return
	torch.visible=enabled and not _vehicle_aboard

func set_vehicle_aboard(value: bool) -> void:
	_vehicle_aboard=value
	if is_instance_valid(torch_button):
		torch_button.disabled=value
		_set_torch(torch_button.button_pressed)
