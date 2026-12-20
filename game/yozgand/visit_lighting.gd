extends Node
## Opt-in clarity review for the isolated district visit. No world clock, lamp
## positions, autosave, LAN, weather or original scene changes.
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

func setup(view: SubViewport, ui: Control, avatar: Node3D, menu_rows: VBoxContainer = null) -> bool:
	if view==null or ui==null or avatar==null or not is_instance_valid(avatar.camera):
		return false
	for child in view.get_children():
		if child is WorldEnvironment:
			_env=child.environment
		elif child is DirectionalLight3D:
			_sun=child
	if _env==null or _env.sky==null or _sun==null: return false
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
		"sun_color":_sun.light_color,"sun_specular":_sun.light_specular,"shadow":_sun.shadow_enabled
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
	return true

func set_mode(value: int) -> void:
	if _sky==null or _sun==null: return
	mode=clampi(value,0,2)
	if is_instance_valid(_mosque_threshold) and _mosque_threshold.has_method("set_district_lighting_mode"):
		_mosque_threshold.set_district_lighting_mode(mode)
	if is_instance_valid(_shelter_receivers):_shelter_receivers.set_shelter_daylight(mode==0)
	lighting_mode_changed.emit(mode)
	# Keep diffuse moonlight for navigation. The night light has no shadows;
	# its full daylight specular response otherwise catches polished tin and
	# glass even in shelter. Preserve real local torches/fixtures and day/dusk.
	_sun.light_specular = float(_neutral.sun_specular) * (.12 if mode == 2 else 1.0)
	mode_button.text="Намоиш: "+MODES[mode]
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

func _set_torch(enabled: bool) -> void:
	if not is_instance_valid(torch): return
	torch.visible=enabled and not _vehicle_aboard

func set_vehicle_aboard(value: bool) -> void:
	_vehicle_aboard=value
	if is_instance_valid(torch_button):
		torch_button.disabled=value
		_set_torch(torch_button.button_pressed)
