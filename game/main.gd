extends Node3D

const ProductWorld = preload("res://game/product_world.gd")
const Lodges = preload("res://game/lodges.gd")
const Shore = preload("res://game/shore.gd")
const Rural = preload("res://game/rural_layout.gd")
const WorldStream = preload("res://game/world_stream.gd")
const RuralWorld = preload("res://game/rural_world.gd")
const RuralLife = preload("res://game/rural_life.gd")
const RuralFauna = preload("res://game/rural_fauna.gd")
const RuralBanks = preload("res://game/rural_banks.gd")
const WorldSave = preload("res://game/world_save.gd")
const VillageLayout = preload("res://game/village_layout.gd")
const Settlement = preload("res://game/settlement.gd")
const VillageResidents = preload("res://game/village_residents.gd")
const Climate = preload("res://game/climate.gd")
const Atmosphere = preload("res://game/atmosphere.gd")
const BeachDetail = preload("res://game/beach_detail.gd")
const Player = preload("res://game/player.gd")
const Controls = preload("res://game/touch_controls.gd")
const CharacterVisual = preload("res://game/character_visual.gd")
const Interaction = preload("res://game/interaction.gd")
const SettingsPanel = preload("res://game/settings_panel.gd")
const PerformanceMeter = preload("res://game/performance_meter.gd")
const RenderBudget = preload("res://game/render_budget.gd")
const DeviceBenchmark = preload("res://game/device_benchmark.gd")
const LivingWorld = preload("res://game/living_world.gd")
const Soundscape = preload("res://game/audio_manager.gd")
const Ripple = preload("res://game/ripple.gd")
const Stone = preload("res://game/stone.gd")
const WATER = preload("res://shaders/water.gdshader")
const SKY = preload("res://shaders/panorama.gdshader")
const YozgandVisit = preload("res://game/yozgand/visit.gd")
const VISUAL := "res://assets/visual/"
var products: Node
var player: CharacterBody3D
var controls: Control
var camera: Camera3D
var interaction: Node
var settings_panel: Control
var performance_meter: CanvasLayer
var device_benchmark: Node
var life: Node3D
var nature: Node3D
var soundscape: Node
var water_material: ShaderMaterial
var terrain_material: ShaderMaterial
var climate := Climate.new()
var atmosphere: Atmosphere
var beach: BeachDetail
var lodges: Lodges
var settlement: Node3D
var village: Node3D
var world_stream: Node3D
var rural_world: Node3D
var rural_life: Node3D
var rural_fauna: Node3D
var rural_banks: Node3D
var world_save: Node
var foot := -1.0
var sky_material: ShaderMaterial
var rock_scene: PackedScene
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var ripples: Array[Ripple] = []
var active_ripple := 0
var ripple_count := 0
var stones: Node3D
var seats: Array[Node3D] = []
var initialized := false
var yozgand_visit: CanvasLayer
var inspection := false # Set by isolated SceneTree tests before _ready.
var smoke_test := false
var visual_test := false
var android_test := false
var clock_seconds := 0.0
var diagnostics_clock := 0.0
var save_clock := -1.0
var sample_clock := 0.0
var adaptive_scale := 0.85
var _render_ceiling := 0.85
var _render_floor := 0.60
var _render_budget:Dictionary={}
var healthy_windows := 0
var subtitle: Label
var subtitle_clock := 0.0
var diagnostic_label: Label
var frame_samples: Array[float] = []
var frame_sample_time_usec: int = 0
var frame_sampling_active := true
var _application_paused := false
var _application_focused := true
var settings := {"quality":1,"fps":0,"show_fps":false,"adaptive":true,"sensitivity":1.0,"touch_scale":1.0,"left_handed":false,"invert_y":false,"subtitles":true,"nature_volume":0.8,"effects_volume":0.75,"voice_volume":0.8,"music_volume":0.20,"diagnostics":false}

func _ready() -> void:
	visual_test = "--visual-test" in OS.get_cmdline_user_args()
	smoke_test = "--smoke-test" in OS.get_cmdline_user_args() or visual_test
	android_test = OS.is_debug_build() and "--android-test" in OS.get_cmdline_user_args()
	if OS.is_debug_build() and OS.get_name()=="Android":
		print("OROM_ANDROID_START: "+JSON.stringify({"test_mode":android_test,"user_data_dir":OS.get_user_data_dir(),"android_frame_pacing":ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing",true)}))
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	Engine.max_fps = 30
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = 0.85
	for name in ["lighting.hdr","ground_diff.jpg","ground_normal.jpg","ground_rough.jpg","rock/rock.glb"]:
		if not ResourceLoader.exists(VISUAL+name):
			push_error("Missing licensed world asset: "+name)
			get_tree().quit(2)
			return
	rock_scene = load(VISUAL+"rock/rock.glb")
	for i in range(8): ripples.append(Ripple.new())
	_create_environment()
	_create_water()
	_create_shore()
	_create_player()
	beach = BeachDetail.new()
	add_child(beach)
	beach.track_player(player)
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(world_environment.environment, sun, sky_material, water_material, terrain_material)
	_create_ui()
	interaction=Interaction.new()
	add_child(interaction)
	interaction.setup(player,controls)
	interaction.performed.connect(_interaction_performed)
	soundscape=Soundscape.new()
	add_child(soundscape)
	soundscape.setup(player,not smoke_test and not inspection)
	lodges = Lodges.new()
	add_child(lodges)
	lodges.door_sound.connect(func(p: Vector3, opening: bool): soundscape.event(&"slide" if opening else &"latch",p,0.78))
	settlement=Settlement.new()
	settlement.configure(_shore_height,climate)
	add_child(settlement)
	settlement.add_to_group("orom_map_provider")
	settlement.door_sound.connect(func(p: Vector3, opening: bool): soundscape.event(&"slide" if opening else &"latch",p,0.78))
	player.stepped.connect(_step)
	stones=Node3D.new()
	add_child(stones)
	_create_pickups()
	if ResourceLoader.exists("res://game/nature.gd"):
		nature=load("res://game/nature.gd").new()
		add_child(nature)
		nature.setup(_shore_height,player)
	life=LivingWorld.new()
	life.save_enabled=not smoke_test and not android_test and not inspection
	add_child(life)
	life.lodges = lodges
	life.setup(player,_shore_height)
	for human in life.humans:
		human.stepped.connect(_guest_step)
	village=VillageResidents.new()
	village.name="VillageHouseholds"
	village.save_enabled=not smoke_test and not android_test and not inspection
	add_child(village)
	village.setup(player,_shore_height,settlement,climate)
	village.subtitle_requested.connect(_show_subtitle)
	village.voice_requested.connect(soundscape.voice)
	village.stepped.connect(_guest_step)
	world_stream=WorldStream.new();world_stream.name="TerrainStream"
	add_child(world_stream);world_stream.configure(null)
	rural_world=RuralWorld.new();rural_world.name="RuralDistrict"
	add_child(rural_world);rural_world.setup(player,climate,world_stream)
	rural_world.door_sound.connect(func(p:Vector3,opening:bool):soundscape.event(&"slide" if opening else &"latch",p,.78))
	player.terrain_ready=rural_world.is_ground_ready
	# Local ambient hens share neither collision nor save/LAN authority.
	var hen_plot := settlement.get_node_or_null("home_02") as Node3D
	if hen_plot != null:
		var hens := preload("res://game/courtyard_hens.gd").new()
		hens.name = "CourtyardHens"
		add_child(hens)
		hens.setup(hen_plot,player,climate,rural_world.is_ground_ready)
	rural_banks=RuralBanks.new();rural_banks.name="RiverbankDetail"
	add_child(rural_banks);rural_banks.setup(player,rural_world.is_ground_ready)
	rural_life=RuralLife.new();rural_life.name="RuralLives"
	rural_life.save_enabled=false # One atomic world checkpoint owns the assembled product.
	add_child(rural_life);rural_life.setup(player,rural_world,climate)
	rural_life.subtitle_requested.connect(_show_subtitle)
	rural_life.voice_requested.connect(soundscape.voice)
	rural_life.stepped.connect(_guest_step)
	rural_fauna=RuralFauna.new();rural_fauna.name="PastureLives"
	add_child(rural_fauna);rural_fauna.setup(player,climate,world_stream)
	rural_world.service_requested.connect(_rural_service_requested)
	interaction.actor_available=_actor_available
	life.time_scale = 0.0
	life.automatic_weather = false
	_update_climate(0.0)
	if life.has_method("register_seat"):
		for seat in seats: life.register_seat(seat.global_position,float(seat.get_meta("facing",0.0)))
	life.subtitle_requested.connect(_show_subtitle)
	life.bird_called.connect(func(at:Vector3,variant:int):soundscape.event(&"bird",at,0.48,variant))
	life.voice_requested.connect(soundscape.voice)
	_load_settings()
	_apply_settings()
	products=ProductWorld.new()
	products.name="WorldSystems"
	add_child(products)
	products.setup(self)
	# Visual detail follows this client's live cameras, separately from LAN residency.
	rural_world.set_render_camera_sources(get_viewport(),products.phone.camera_viewport)
	world_save=WorldSave.new();world_save.name="WorldCheckpoint";add_child(world_save);world_save.setup(self)
	_setup_performance_tools()
	yozgand_visit = YozgandVisit.new()
	yozgand_visit.name = "YozgandVisitController"
	add_child(yozgand_visit)
	yozgand_visit.setup(self)
	initialized=true
	if android_test: print("OROM_ANDROID_READY: authored scene initialized")
	if smoke_test: _run_smoke_test.call_deferred()
	elif not android_test and not inspection: _show_subtitle("Соҳил шуморо интизор аст. Оҳиста қадам занед.","",5.0)

func _create_environment() -> void:
	world_environment = WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY
	sky_material.set_shader_parameter("light_probe", load(VISUAL + "lighting.hdr"))
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.fog_enabled = true
	environment.fog_density = 0.0015
	environment.fog_sky_affect = 0.08
	environment.fog_light_color = Color(0.68,0.75,0.79)
	world_environment.environment = environment
	add_child(world_environment)
	var sunlight := DirectionalLight3D.new()
	sun=sunlight
	sunlight.rotation_degrees = Vector3(-23.0, -42.0, 0.0)
	sunlight.light_color = Color(1.0, 0.83, 0.65)
	sunlight.light_energy = 0.78
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_max_distance = 22.0
	add_child(sunlight)

func _create_water() -> void:
	var surface := MeshInstance3D.new()
	surface.mesh = Shore.lake_mesh()
	water_material = ShaderMaterial.new()
	water_material.shader = WATER
	water_material.set_shader_parameter("bed", preload("res://assets/surfaces/coast_sand_02.jpg"))
	surface.material_override = water_material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _create_player() -> void:
	player=Player.new()
	player.position=Vector3(0,_shore_height(0,8)+0.1,8)
	player.terrain_height=_walk_height
	player.water_bed_height=Rural.height
	player.water_height=Rural.water_height
	add_child(player)
	var avatar:=CharacterVisual.new()
	avatar.model_index=0
	player.add_child(avatar)
	player.avatar=avatar
	camera=player.camera

func _shore_height(x:float,z:float) -> float:
	return Rural.height(x, z)

func _walk_height(x:float,z:float) -> float:
	if settlement!=null and VillageLayout.NAV_REGION.has_point(Vector2i(roundi(x),roundi(z))): return settlement.ground_height(x,z)
	if rural_world!=null: return rural_world.ground_height(x,z)
	return Rural.height(x,z)

func _create_shore() -> void:
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = preload("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("soil_albedo", load(VISUAL+"ground_diff.jpg"))
	terrain_material.set_shader_parameter("soil_normal", load(VISUAL+"ground_normal.jpg"))
	terrain_material.set_shader_parameter("soil_roughness", load(VISUAL+"ground_rough.jpg"))
	terrain_material.set_shader_parameter("sand", preload("res://assets/surfaces/sand_01.jpg"))
	terrain_material.set_shader_parameter("sand_normal", preload("res://assets/surfaces/sand_01_normal.jpg"))
	terrain_material.set_shader_parameter("coarse", preload("res://assets/surfaces/coast_sand_02.jpg"))
	terrain_material.set_shader_parameter("stone", preload("res://assets/surfaces/dry_river_pebbles.jpg"))
	terrain_material.set_shader_parameter("stone_normal", preload("res://assets/surfaces/dry_river_pebbles_normal.jpg"))
	terrain_material.set_shader_parameter("village_center",VillageLayout.CENTER)
	terrain_material.set_shader_parameter("village_road",Vector3(VillageLayout.ROAD_END,VillageLayout.ROAD_RADIUS,VillageLayout.ROAD_HALF_WIDTH))
	Shore.build_land(self,terrain_material)
	var rng:=RandomNumberGenerator.new()
	rng.seed=314159
	for i in range(106):
		var side:=-1.0 if i%2==0 else 1.0
		var x:=side*rng.randf_range(2.0,29.0) if i<48 else side*rng.randf_range(27.0,109.0)
		var z:=rng.randf_range(-0.5,20.0) if i<48 else rng.randf_range(-1.5,82.0)
		var diameter:=rng.randf_range(0.28,1.5) if i<32 else rng.randf_range(1.1,2.8)
		if Shore.open_ground(x,z) or (absf(x)<7.0 and z<5.0) or (absf(x)<15 and z>7): continue
		var rock:=_rock_instance(diameter)
		rock.position=Vector3(x,_shore_height(x,z)-diameter*0.05,z)
		rock.rotation.y=rng.randf_range(-PI,PI)
		add_child(rock)
		for mesh in rock.find_children("*","MeshInstance3D",true,false):
			mesh.lod_bias=0.45
			mesh.visibility_range_end=46.0 if diameter<1.1 else 90.0
			if diameter<0.50 or z>18.0: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rock_collision(rock,diameter*0.44,diameter*0.24)
	for at in [Vector2(-4,5.2),Vector2(5,5.6),Vector2(-8,8.2),Vector2(15,7.3)]:
		var marker:=Node3D.new()
		marker.position=Vector3(at.x,_shore_height(at.x,at.y)+0.02,at.y)
		marker.set_meta("facing",0.0)
		marker.add_to_group("orom_seat")
		add_child(marker)
		seats.append(marker)
		var seat:=_rock_instance(1.15)
		seat.position=Vector3(0,-0.04,0.5)
		var seat_height:=maxf(_bounds(seat,Transform3D.IDENTITY).size.y,0.1)
		seat.scale=Vector3(1.25,0.54/seat_height,1.0)
		marker.add_child(seat)
		_seat_collision(marker)
	# Terrain has tangible outer ridges; hidden collision prevents leaving its finite mesh.
	var depth := Rural.BOUNDS.size.y
	var midpoint := Rural.BOUNDS.get_center().y
	for pair in [[Vector3(Rural.BOUNDS.position.x,180,midpoint),Vector3(0.5,640,depth)], [Vector3(Rural.BOUNDS.end.x,180,midpoint),Vector3(0.5,640,depth)],
			[Vector3(0,180,Rural.BOUNDS.end.y),Vector3(Rural.BOUNDS.size.x,640,0.5)], [Vector3(0,180,Rural.BOUNDS.position.y),Vector3(Rural.BOUNDS.size.x,640,0.5)]]:
		var body:=StaticBody3D.new()
		body.position=pair[0]
		var collision:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=pair[1]
		collision.shape=shape
		body.add_child(collision)
		add_child(body)

func _rock_collision(rock:Node3D,radius:float,height:float) -> void:
	var body:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	var shape:=SphereShape3D.new()
	shape.radius=maxf(radius,0.1)
	collider.shape=shape
	collider.position.y=height
	body.add_child(collider)
	rock.add_child(body)

func _seat_collision(marker:Node3D) -> void:
	# Keep support behind the foot marker. A scaled sphere at the centre of
	# the rock overlaps the standing capsule and pushes a seated person away.
	var support:=StaticBody3D.new()
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.10,0.48,0.76)
	collision.shape=shape
	collision.position=Vector3(0,0.25,0.72)
	support.add_child(collision)
	marker.add_child(support)

func _create_pickups() -> void:
	var spots := [
		Vector2(-6.1, 3.9), Vector2(-4.2, 3.5), Vector2(-3.9, 3.1), Vector2(-1.3, 2.5),
		Vector2(1.8, 3.4), Vector2(2.3, 3.2), Vector2(2.94, 4.38), Vector2(7.27,3.71),
		Vector2(-7.8, 5.5), Vector2(-5.1, 6.2), Vector2(-2.6, 6.8), Vector2(-1.7, 5.8),
		Vector2(0.6, 6.2), Vector2(3.2, 5.3), Vector2(6.0, 6.6), Vector2(8.1, 4.0)]
	for i in spots.size():
		var x: float = spots[i].x
		var z: float = spots[i].y
		var stone:=Stone.new()
		stone.terrain_height=_shore_height
		stone.water_height=Rural.water_height
		stone.position=Vector3(x,_shore_height(x,z)+0.045,z)
		stones.add_child(stone)
		var model:=_rock_instance(0.118 + 0.014*(i % 4))
		model.rotation.y = i * 2.4
		for mesh in model.find_children("*","MeshInstance3D",true,false): mesh.lod_bias=0.15
		model.position.y=-0.04
		stone.add_child(model)
		stone.touched_water.connect(_add_ripple)
		stone.disturbed.connect(_disturbance)

func _rock_instance(diameter: float) -> Node3D:
	var holder := Node3D.new()
	var model := rock_scene.instantiate() as Node3D
	holder.add_child(model)
	var bounds: AABB = _bounds(model, Transform3D.IDENTITY)
	var biggest: float = maxf(maxf(bounds.size.x, bounds.size.y), maxf(bounds.size.z, 0.001))
	var factor: float = diameter / biggest
	model.scale = Vector3.ONE * factor
	model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * factor
	return holder

func _bounds(node: Node3D, parent: Transform3D) -> AABB:
	var transform_here: Transform3D = parent * node.transform
	var result := AABB()
	var found: bool = false
	if node is MeshInstance3D:
		result = transform_here * (node as MeshInstance3D).get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var other: AABB = _bounds(child as Node3D, transform_here)
			if other.size.length_squared() > 0.0:
				result = result.merge(other) if found else other
				found = true
	return result

func _create_ui() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	controls=Controls.new()
	layer.add_child(controls)
	controls.action_requested.connect(_handle_action)
	player.controls=controls
	subtitle=Label.new()
	subtitle.mouse_filter=Control.MOUSE_FILTER_IGNORE
	subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size",22)
	subtitle.add_theme_color_override("font_shadow_color",Color(0,0.02,0.025,0.95))
	subtitle.add_theme_constant_override("shadow_offset_y",2)
	subtitle.add_theme_constant_override("outline_size",5)
	layer.add_child(subtitle)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.offset_left=-400
	subtitle.offset_right=400
	subtitle.offset_top=-124
	subtitle.offset_bottom=-68
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	diagnostic_label=Label.new()
	diagnostic_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	diagnostic_label.add_theme_font_size_override("font_size",15)
	diagnostic_label.add_theme_color_override("font_shadow_color",Color.BLACK)
	diagnostic_label.add_theme_constant_override("outline_size",5)
	layer.add_child(diagnostic_label)
	diagnostic_label.position=Vector2(24,22)
	settings_panel=SettingsPanel.new()
	layer.add_child(settings_panel)
	settings_panel.changed.connect(_setting_changed)
	settings_panel.closed.connect(_toggle_settings)
	settings_panel.photo_requested.connect(func():
		_toggle_settings()
		controls.hud_visible=false
		controls.queue_redraw()
		_show_subtitle("Барои бозгашт экранро ду бор ламс кунед.","",3.5))
	settings_panel.diagnostics_requested.connect(func():
		var saved:=_write_diagnostics("user://OROM-diagnostics.json")
		_show_subtitle("Нишондиҳандаҳо дар дастгоҳ нигоҳ дошта шуданд." if saved else "Нигоҳ доштани нишондиҳандаҳо муяссар нашуд.","",4.0))

func _setup_performance_tools() -> void:
	performance_meter=PerformanceMeter.new();add_child(performance_meter)
	device_benchmark=DeviceBenchmark.new();add_child(device_benchmark)
	device_benchmark.setup(self,performance_meter)
	device_benchmark.status_changed.connect(func(value:Dictionary):settings_panel.set_benchmark_status(value))
	device_benchmark.report_saved.connect(func(_path:String,_summary:Dictionary):
		_show_subtitle("Натиҷаи санҷиш дар Танзимот омода аст.","",4.0))
	settings_panel.benchmark_requested.connect(_start_device_benchmark)
	settings_panel.benchmark_stop_requested.connect(func():device_benchmark.stop())
	settings_panel.set_benchmark_status(device_benchmark.status())
	get_viewport().size_changed.connect(_update_performance_visibility)
	get_viewport().size_changed.connect(_render_surface_changed)
	_update_performance_visibility()

func _start_device_benchmark(scenario:String,duration_seconds:int) -> void:
	if device_benchmark.start(scenario,duration_seconds)==OK and settings_panel.visible:
		_toggle_settings()

func _update_performance_visibility() -> void:
	if not is_instance_valid(performance_meter):return
	performance_meter.set_enabled(bool(settings.show_fps))
	performance_meter._update_layout()
	# Both optional displays remain outside the joystick and beside the safe
	# screen inset. The compact FPS switch does not reset adaptive resolution.
	diagnostic_label.position=performance_meter.label.position+Vector2(0,44 if bool(settings.show_fps) else 0)

func _handle_action(action:StringName) -> void:
	if products!=null and products.handle_action(action): return
	match action:
		&"jump": player.request_jump()
		&"camera": player.toggle_camera()
		&"settings": _toggle_settings()
		&"photo":
			controls.hud_visible=not controls.hud_visible
			controls.queue_redraw()
		_:
			if interaction!=null: interaction.execute(action)

func _toggle_settings() -> void:
	settings_panel.visible=not settings_panel.visible
	if settings_panel.visible:
		controls.hud_visible=true
		controls.queue_redraw()
	controls.enabled=not settings_panel.visible
	controls.reset_input()
	player.enabled=not settings_panel.visible
	if products!=null: products._update_input()

func _show_subtitle(text:String,speaker:String="",duration:float=4.0) -> void:
	subtitle.text=(speaker+" · " if not speaker.is_empty() else "")+text
	subtitle_clock=duration
	subtitle.visible=bool(settings.subtitles)

func _interaction_performed(kind:StringName,target:Node3D) -> void:
	if kind in [&"talk",&"observe"] and target!=null:
		if rural_life!=null and rural_life.owns(target):
			if products!=null and products._client():products.request_rural_talk(target,kind)
			else:rural_life.interact(target,kind,player)
		elif village!=null and village.owns(target): village.interact(target,kind,player)
		else: life.interact(target,kind,player)
	elif kind==&"borrow_vehicle" and target!=null and products!=null:
		products.request_vehicle_loan(target)
	elif kind==&"water":
		_add_ripple(Vector2(interaction.last_water_point.x,interaction.last_water_point.z),0.38)

func _rural_service_requested(site_id:String,actor:Node3D) -> void:
	if rural_life==null:return
	var kind:="bread" if site_id=="bogiston" else "tea"
	if products!=null and products._client():
		products.request_rural_service(site_id,kind)
		return
	var result: Dictionary=rural_life.service_request(site_id,actor,kind)
	_show_subtitle(str(result.get("text","")),"",4.5)

func _actor_available(actor: Node3D, observer: Node3D=null) -> bool:
	if rural_life!=null and rural_life.owns(actor): return rural_life.action_available(actor,observer)
	if village!=null and village.owns(actor): return village.action_available(actor,observer)
	return life.action_available(actor,observer)

func _foot_surface(at: Vector3) -> StringName:
	if (rural_world!=null and rural_world.under_roof(at+Vector3.UP*.8)) or (settlement!=null and settlement.under_roof(at+Vector3.UP*0.8)) or (lodges!=null and lodges.cabin_index(at)>=0): return &"wood"
	return Rural.surface(at)

func _guest_step(at: Vector3, facing: float, side: float, water: bool) -> void:
	var surface := &"water" if water else _foot_surface(at)
	if water: _add_ripple(Vector2(at.x,at.z),0.085)
	elif surface==&"sand": beach.stamp(at,facing,side)
	soundscape.event(surface,at,0.21)

func _step(at:Vector3,surface:StringName,intensity:float) -> void:
	if surface != &"water":
		surface = _foot_surface(at)
		# BeachDetail observes this tick's actual sole support transitions. The
		# distance/landing event still drives sound, never an airborne fake print.
	soundscape.event(surface,at,intensity)
	if life!=null: life.notify_event(at,intensity*0.4,&"footstep")
	if village!=null: village.notify_event(at,intensity*0.4,&"footstep")
	if rural_life!=null: rural_life.notify_event(at,intensity*.4,&"footstep")
	if surface==&"water": _add_ripple(Vector2(at.x,at.z),intensity*0.25)

func _disturbance(at:Vector3,loudness:float,kind:StringName) -> void:
	if life!=null: life.notify_event(at,loudness,kind)
	if village!=null: village.notify_event(at,loudness,kind)
	if rural_life!=null: rural_life.notify_event(at,loudness,kind)
	if kind==&"impact": soundscape.event(kind,at,loudness)

func _add_ripple(at:Vector2,power:float) -> void:
	var level:=Rural.water_height(at.x,at.y)
	if not is_finite(level):return
	if at.y>5.0:
		if rural_world==null or not rural_world.add_stream_ripple(at,power):return
	else:
		ripples[active_ripple].start(at,power)
		active_ripple=(active_ripple+1)%ripples.size()
	ripple_count+=1
	if soundscape!=null and power>0.2:soundscape.event(&"splash",Vector3(at.x,level,at.y),power)

func _update_climate(foreground: float) -> void:
	# Received host time already includes elapsed play. A stalled guest render
	# must not add its own whole wall interval to that authoritative snapshot.
	climate.advance(0.0 if products!=null and products.lan!=null and products.lan.state=="connected" else foreground)
	var state := climate.conditions
	life.hour = state.hour
	life.wind = state.wind
	life.rain = state.rain
	life.fog = state.fog
	life.storm_approaching = state.rain_in > 0.0 and state.rain_in < 1.25
	var village_inside: bool = (settlement!=null and settlement.under_roof(player.global_position+Vector3.UP*.8)) or (rural_world!=null and rural_world.under_roof(player.global_position+Vector3.UP*.8))
	var inside: bool = lodges.under_roof(player.global_position) or village_inside or (products!=null and products.seat>=0)
	if village!=null: village.apply_conditions(state)
	if rural_life!=null: rural_life.apply_conditions(state)
	if rural_fauna!=null: rural_fauna.apply_conditions(state)
	if world_stream!=null: world_stream.update_climate(state)
	if rural_banks!=null: rural_banks.update_climate(state)
	if settlement!=null:
		settlement.update_climate(state)
		settlement.set_observer(player.global_position)
	atmosphere.apply(state, camera.global_position, foreground, inside)
	lodges.light_scene(state, camera.global_position)
	soundscape.update_environment(state,inside)
	player.indoors = lodges.cabin_index(player.global_position) >= 0 or village_inside
	beach.advance(foreground,state.rain)
	terrain_material.set_shader_parameter("breeze", state.wind + 0.3)
	terrain_material.set_shader_parameter("clock_seconds", clock_seconds)

func _process(delta:float) -> void:
	if not initialized: return
	var wall_interval:=_record_frame_interval()
	clock_seconds=fmod(clock_seconds+wall_interval,36000.0)
	_update_rural_observers()
	_update_climate(wall_interval)
	water_material.set_shader_parameter("clock_seconds",clock_seconds)
	water_material.set_shader_parameter("breeze",life.wind+0.3)
	if rural_world!=null:rural_world.set_water_phase(clock_seconds,life.wind+0.3)
	if nature!=null: nature.set_wind(life.wind+0.2)
	for i in range(ripples.size()):
		ripples[i].advance(delta)
		water_material.set_shader_parameter("impulse_%d"%i,ripples[i].shader_data())
	if save_clock>=0:
		save_clock-=delta
		if save_clock<0: _save_settings()
	subtitle_clock=maxf(0.0,subtitle_clock-delta)
	subtitle.visible=bool(settings.subtitles) and subtitle_clock>0.0 and not settings_panel.visible
	diagnostics_clock+=wall_interval
	if diagnostics_clock>=0.5:
		diagnostics_clock=0.0
		if android_test and not _write_diagnostics("user://diagnostics.json"):
			push_error("Cannot write local Android diagnostic snapshot")
			get_tree().quit(7)
		if bool(settings.diagnostics):
			var info:=diagnostics()
			diagnostic_label.text="%d FPS · кадр p95 %.1f мс\nХотираи муҳаррик %.1f МиБ · %d фармони расмкашӣ"%[info.fps,info.frame_p95_ms,info.engine_memory_mib,info.draw_calls]
	sample_clock+=wall_interval
	if sample_clock>=5.0:
		sample_clock=0.0
		_adapt_quality()

func _update_rural_observers() -> void:
	if rural_world==null: return
	if world_save!=null and not world_save._pending.is_empty(): return
	var locations: Array[Vector3]=[player.global_position]
	if products!=null and products.lan.is_host():
		for actor in products.remote_guests.values():
			if is_instance_valid(actor): locations.append(actor.global_position)
	if rural_life!=null:rural_life.set_observers(locations)
	if rural_fauna!=null:rural_fauna.set_observers(locations) # Human observers only, before driver/home retention pins.
	# A real NPC trip retains its actual road support and home content even
	# when all human observers look elsewhere. It consumes one bounded slot.
	if rural_life!=null and rural_life.get("driver")!=null and rural_life.driver.is_active():
		var car:RigidBody3D=rural_life.driver.vehicle
		if is_instance_valid(car):locations.append(car.global_position)
	if rural_life!=null and rural_life.has_method("retained_sites"):
		for id in rural_life.retained_sites():
			for site in Rural.VILLAGES:
				if site.id==id:locations.append(Vector3(site.center.x,site.level,site.center.y))
	rural_world.set_observers(locations)
	if products==null: return
	for car in products.fleet:
		if not car.network_authority: continue
		var nearest:=INF
		for at in locations: nearest=minf(nearest,at.distance_to(car.global_position))
		var ahead: Vector3=car.global_position+car.linear_velocity*2.8
		car.streaming_blocked=not world_stream.is_area_ready(ahead,5.0)
		if car.occupants.is_empty() and car.linear_velocity.length()<.18 and nearest>112:
			car.freeze=true;car.set_meta("stream_frozen",true)
		elif bool(car.get_meta("stream_frozen",false)) and nearest<104 and world_stream.is_area_ready(car.global_position,5.0):
			car.freeze=false;car.set_meta("stream_frozen",false)
		if nearest<100 and car.streaming_blocked: world_stream.pin_ground(ahead,8.0,2.0)

func _record_frame_interval() -> float:
	# Godot may cap simulation delta after slow physics catch-up. Measure actual
	# foreground intervals instead; this is not GPU time or presentation timing.
	if not frame_sampling_active: return 0.0
	var now_usec:=Time.get_ticks_usec()
	var elapsed:=0.0
	if frame_sample_time_usec>0:
		elapsed=float(now_usec-frame_sample_time_usec)/1000000.0
		frame_samples.append(elapsed*1000.0)
		if frame_samples.size()>300: frame_samples.pop_front()
	frame_sample_time_usec=now_usec
	return elapsed

func _reset_frame_sampling(active:bool) -> void:
	frame_sampling_active=active
	frame_sample_time_usec=0
	frame_samples.clear()
	diagnostics_clock=0.0
	sample_clock=0.0

func diagnostics() -> Dictionary:
	var sorted:=frame_samples.duplicate()
	sorted.sort()
	var p95:float=sorted[mini(sorted.size()-1,int(sorted.size()*0.95))] if not sorted.is_empty() else 0.0
	var result:={"position":[player.position.x,player.position.y,player.position.z],"yaw":player.yaw,"pitch":player.pitch,"on_floor":player.is_on_floor(),"floor":player.is_on_floor(),"movement_finger":controls.movement_finger,"look_finger":controls.look_finger,"move_pointer":controls.movement_finger,"look_pointer":controls.look_finger,"max_touch_count":controls.max_touch_count,"jump_count":player.jump_count,"fps":Engine.get_frames_per_second(),"physics_frames":Engine.get_physics_frames(),"time_ms":Time.get_ticks_msec(),"engine_memory_mib":float(Performance.get_monitor(Performance.MEMORY_STATIC))/1048576.0,"video_memory_mib":float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))/1048576.0,"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"triangles":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"frame_p95_ms":p95,"frame_sample_count":frame_samples.size(),"frame_timing_source":"monotonic_process_interval","render_scale":get_viewport().scaling_3d_scale,"gpu_time_available":false,"platform":OS.get_name(),"engine":Engine.get_version_info().string,"android_frame_pacing":bool(ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing",true)),"physical_device_performance_verified":false}
	result.version=ProjectSettings.get_setting("application/config/version","")
	result.render_budget=_render_budget.duplicate(true)
	var estimate:Vector2i=RenderBudget.estimated_pixels(_render_surface_size(),get_viewport().scaling_3d_scale)
	result.render_budget.effective_scale=get_viewport().scaling_3d_scale
	result.render_budget.estimated_3d_pixels=[estimate.x,estimate.y]
	result.render_budget.pixel_size_is_estimate=true
	if is_instance_valid(performance_meter):
		result.performance_display=performance_meter.readout()
		result.performance_display.label_visible=performance_meter.label.visible
		result.performance_display.label_text=performance_meter.label.text
		result.performance_display.label_position=[performance_meter.label.position.x,performance_meter.label.position.y]
		result.performance_display.frame_cap=Engine.max_fps
		result.performance_display.quality=int(settings.quality)
	if android_test:
		result.settings_visible=settings_panel.visible
		result.settings_touch_points={}
		for key in [&"show_fps",&"fps"]:
			if settings_panel.widgets.has(key):
				var point:Vector2=settings_panel.widgets[key].get_global_rect().get_center()
				result.settings_touch_points[str(key)]=[point.x,point.y]
		if settings_panel.widgets.has(&"fps"):
			var popup:PopupMenu=settings_panel.widgets[&"fps"].get_popup()
			result.settings_fps_popup={"visible":popup.visible,"position":[popup.position.x,popup.position.y],"size":[popup.size.x,popup.size.y],"item_count":popup.item_count}
	result.rural=rural_world.diagnostics() if rural_world!=null else {}
	result.rural_population=rural_life.diagnostics() if rural_life!=null else {}
	result.rural_fauna=rural_fauna.diagnostics() if rural_fauna!=null else {}
	result.rural_banks=rural_banks.diagnostics() if rural_banks!=null else {}
	result.world_save=world_save.diagnostics() if world_save!=null else {}
	result.village_residents=village.humans.size() if village!=null else 0
	result.village_navigation_ready=village.nav_ready if village!=null else false
	result.village_active_lights=settlement.lights.filter(func(light):return light.visible).size() if settlement!=null else 0
	if products!=null:
		result.vehicle_count=products.fleet.size()
		result.vehicle_seat=products.seat
		result.vehicle_speed=products.vehicle.movement_speed()
		result.lan_state=products.lan.state
		result.microphone_active=products.lan.microphone_enabled
		if android_test:
			# Observations for native Android permission/call QA. No diagnostic
			# field starts a call, requests permission or injects audio samples.
			result.rendered_frames=Engine.get_frames_drawn()
			result.audio_driver=AudioServer.get_driver_name()
			var lan=products.lan
			result.lan_call_state=lan.call_state
			result.lan_call_peer=lan.call_peer
			result.lan_voice_available=lan.voice_available
			result.lan_microphone_requested=lan._microphone_requested
			result.lan_microphone_detail=lan.microphone_detail
			result.lan_voice_sent_packets=int(lan.metrics.get("sent_voice_packets",0))
			result.lan_voice_received_packets=int(lan.metrics.get("received_voice_packets",0))
			result.microphone_permission_granted=OS.get_name()=="Android" and OS.get_granted_permissions().has("android.permission.RECORD_AUDIO")
			result.microphone_capture_available=is_instance_valid(lan._capture)
			result.microphone_capture_pushed_frames=lan._capture.get_pushed_frames() if is_instance_valid(lan._capture) else 0
			result.microphone_capture_discarded_frames=lan._capture.get_discarded_frames() if is_instance_valid(lan._capture) else 0
			result.microphone_player_playing=false
			if is_instance_valid(lan._mic_player) and lan._mic_player.has_stream_playback():
				var playback=lan._mic_player.get_stream_playback()
				result.microphone_player_playing=lan._mic_player.stream is AudioStreamMicrophone and playback is AudioStreamPlayback and playback.is_playing()
		if products.phone!=null:
			result.phone_open=products.phone.is_open
			result.phone_focus=products.phone.focus_mode
			result.phone_app=products.phone.ui.current_app
			result.phone_media_count=products.phone.store.media.size()
			result.phone_gallery_viewing=is_instance_valid(products.phone.ui._media_picture)
			if android_test:
				# Observe the actual draw/contact transition; a slow device may need
				# several rendered frames before the close camera can safely open.
				result.phone_focus_pending=products._phone_focus_pending
				result.phone_hold_weight=products.phone.hold_weight
				result.phone_contact_ready=player.avatar.phone_contact_ready(products.phone.hand_target(),products.phone.model.global_transform)
				result.phone_pose_weight=player.avatar._phone_weight
				result.phone_driving_pose_weight=player.avatar._drive_weight
				result.player_first_person=player.first_person
			if android_test and products.phone.focus_mode:
				# Read-only projection for native MotionEvent validation. The test
				# still taps the real screen; this never changes app/game state.
				var points:={"maps":Vector2(70,407),"dock_camera":Vector2(410,907),"shutter":Vector2(240,875),"gallery":Vector2(78,875),"home":Vector2(240,972),"dock_gallery":Vector2(296,907),"gallery_thumb":Vector2(88,274),"map_zoom":Vector2(425,182),"lens":Vector2(402,877)}
				var projected:={}
				for key in points:
					var pixel: Vector2=products.phone.focus_camera.unproject_position(products.phone.screen_to_global(points[key]))
					projected[key]=[pixel.x,pixel.y]
				result.phone_touch_points=projected
	return result

func _write_diagnostics(path:String) -> bool:
	# Readers must see one complete frame, never a truncated file between writes.
	var snapshot:=JSON.stringify(diagnostics(),"\t")
	var temporary:=path+".tmp"
	var output:=FileAccess.open(temporary,FileAccess.WRITE)
	if output==null: return false
	output.store_string(snapshot)
	output.flush()
	var error:=output.get_error()
	output.close()
	if error!=OK: return false
	return DirAccess.rename_absolute(temporary,path)==OK

func _adapt_quality() -> void:
	if not bool(settings.adaptive) or smoke_test or settings_panel.visible: return
	var fps:=float(Engine.get_frames_per_second())
	var target:=float(Engine.max_fps)
	var ceiling:float=_render_ceiling
	if fps<target*0.84:
		adaptive_scale=maxf(_render_floor,adaptive_scale-0.06)
		healthy_windows=0
	elif fps>target*0.96:
		healthy_windows+=1
		if healthy_windows>=3:
			adaptive_scale=minf(ceiling,adaptive_scale+0.035)
			healthy_windows=0
	else: healthy_windows=0
	get_viewport().scaling_3d_scale=adaptive_scale

func _render_surface_size()->Vector2i:
	# canvas_items keeps3D at the actual output-window resolution. The
	# stretched2D visible rect is an input/UI coordinate system, not this size.
	var viewport:=get_viewport()
	if viewport is Window:return (viewport as Window).size
	return Vector2i(viewport.get_texture().get_size())

func _refresh_render_budget(reset:bool)->void:
	var budget:Dictionary=RenderBudget.limits(_render_surface_size(),int(settings.quality),bool(settings.adaptive))
	adaptive_scale=RenderBudget.resize_scale(adaptive_scale,_render_ceiling,budget,reset)
	_render_ceiling=float(budget.ceiling);_render_floor=float(budget.floor)
	_render_budget=budget
	if reset:healthy_windows=0
	get_viewport().scaling_3d_scale=adaptive_scale

func _render_surface_changed()->void:
	if initialized:_refresh_render_budget(false)

func _setting_changed(key:StringName,value:Variant) -> void:
	settings[key]=value
	if key==&"show_fps":
		_update_performance_visibility()
		settings_panel.sync(settings)
		_save_settings()
	else:
		# Volume, sensitivity, subtitles, diagnostics and the frame-cap control
		# must not repeatedly reset a settled automatic resolution upward.
		_apply_settings(key in [&"quality",&"adaptive"])
	save_clock=0.5

func _apply_settings(reset_render_budget:bool=true) -> void:
	var q:=clampi(int(settings.quality),0,2)
	settings.quality=q
	settings.fps=clampi(int(settings.fps),0,2)
	Engine.max_fps=PerformanceMeter.frame_cap(int(settings.fps))
	_refresh_render_budget(reset_render_budget)
	get_viewport().msaa_3d=Viewport.MSAA_2X if q==2 else Viewport.MSAA_DISABLED
	if sun!=null:sun.directional_shadow_max_distance=[22.0,42.0,64.0][q]
	sun.shadow_enabled=q>0
	player.sensitivity=clampf(float(settings.sensitivity),0.4,2.0)
	player.invert_y=bool(settings.invert_y)
	controls.touch_scale=clampf(float(settings.touch_scale),0.85,1.35)
	controls.left_handed=bool(settings.left_handed)
	controls.reset_input()
	diagnostic_label.visible=bool(settings.diagnostics)
	_update_performance_visibility()
	soundscape.set_level("Nature",float(settings.nature_volume))
	soundscape.set_level("Effects",float(settings.effects_volume))
	soundscape.set_level("Voices",float(settings.voice_volume))
	soundscape.set_level("Music",float(settings.music_volume))
	if nature!=null: nature.set_quality(q)
	beach.set_quality(q)
	atmosphere.quality=q
	lodges.quality=q
	if settlement!=null: settlement.quality=q
	settings_panel.sync(settings)

func _load_settings() -> void:
	var config:=ConfigFile.new()
	if not smoke_test and not android_test and not inspection and config.load("user://orom.cfg")==OK:
		for key in settings:
			settings[key]=config.get_value("settings",key,settings[key])

func _save_settings() -> void:
	if smoke_test or android_test or inspection: return
	var config:=ConfigFile.new()
	for key in settings: config.set_value("settings",key,settings[key])
	config.save("user://orom.cfg")

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_IN]:
		match what:
			NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
			NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
			NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
			NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		# These are independent OS states. A partial release must not advance
		# world time or import a background gap into adaptive frame sampling.
		var foreground:bool=not _application_paused and _application_focused
		if frame_sampling_active!=foreground:_reset_frame_sampling(foreground)
		if initialized and not foreground:
			player.reset_motion()
			_save_settings()
		return
	if not initialized:return
	if what in [NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_WM_CLOSE_REQUEST]:
		if is_instance_valid(yozgand_visit) and yozgand_visit.active():
			yozgand_visit.close_visit.call_deferred()
			return
		if products!=null and products.phone!=null and products.phone.focus_mode: products.phone.back()
		else: _toggle_settings()

func _test_key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _capture(name:String) -> void:
	await RenderingServer.frame_post_draw
	var image:=get_viewport().get_texture().get_image()
	if image==null or image.is_empty() or image.save_png("res://build/"+name+".png")!=OK:
		push_error("Actual gameplay capture failed: "+name)
		get_tree().quit(5)

func _run_smoke_test() -> void:
	await get_tree().create_timer(0.6).timeout
	var start:=player.position
	_test_key(KEY_W,true)
	await get_tree().create_timer(0.7).timeout
	_test_key(KEY_W,false)
	await get_tree().create_timer(0.3).timeout
	if player.position.distance_to(start)<0.5 or not player.is_on_floor() or not player.avatar.ready_for_animation:
		push_error("Playable scene movement or authored human failed")
		get_tree().quit(4)
		return
	var walked_distance:=player.position.distance_to(start)
	var thrown:RigidBody3D=stones.get_child(0)
	thrown.pick_up()
	thrown.release(Transform3D(Basis.IDENTITY,Vector3(0,0.28,-2.0)),Vector3(0,-0.55,-9.0))
	await get_tree().create_timer(1.5).timeout
	if ripple_count<1 or life.humans.size()!=6 or life.birds.size()!=7:
		push_error("Stone/water or living world integration failed")
		get_tree().quit(4)
		return
	if visual_test:
		await _capture("scene")
		player.toggle_camera()
		var pebble:RigidBody3D=stones.get_child(12)
		player.position=Vector3(pebble.position.x,_shore_height(pebble.position.x,pebble.position.z+0.75)+0.05,pebble.position.z+0.75)
		player.velocity=Vector3.ZERO
		player.yaw=0.0
		player.pitch=-1.10
		await get_tree().create_timer(0.6).timeout
		interaction.refresh_context()
		if interaction.target!=pebble or interaction.action!=&"pickup":
			print("OROM_AIM_DIAGNOSTIC ",JSON.stringify({"player":str(player.global_position),"camera":str(camera.global_position),"forward":str(-camera.global_basis.z),"stone":str(pebble.global_position),"velocity":str(pebble.linear_velocity),"score":interaction._visible_reachable(pebble,0.85),"target":str(interaction.target),"action":str(interaction.action)}))
			await _capture("aim-diagnostic")
			push_error("Visual playtest could not aim at reachable pebble")
			get_tree().quit(5)
			return
		_test_key(KEY_E,true)
		_test_key(KEY_E,false)
		await get_tree().create_timer(0.45).timeout
		await _capture("pickup")
		await get_tree().create_timer(0.65).timeout
		if interaction.held!=pebble:
			push_error("Authored contact event did not attach the selected stone")
			get_tree().quit(5)
			return
		player.pitch=-0.42
		await get_tree().create_timer(0.3).timeout
		await _capture("first-person")
		player.pitch=0.05
		_test_key(KEY_E,true)
		_test_key(KEY_E,false)
		await get_tree().create_timer(0.32).timeout
		await _capture("throwing")
		await get_tree().create_timer(0.55).timeout
		if interaction.held!=null:
			push_error("Authored throw contact did not release stone")
			get_tree().quit(5)
			return
		player.toggle_camera()
		player.pitch=-0.13
		player.yaw=0.65
		await get_tree().create_timer(0.6).timeout
		await _capture("lakeshore")
		player.position=seats[2].global_position
		await get_tree().create_timer(0.3).timeout
		player.sit_at(seats[2].global_position,0.0)
		player.yaw=-0.75
		await get_tree().create_timer(1.2).timeout
		await _capture("resting")
		controls.hud_visible=false
		await get_tree().create_timer(0.2).timeout
		await _capture("photo")
		controls.hud_visible=true
		_toggle_settings()
		await get_tree().create_timer(0.2).timeout
		await _capture("settings")
	var report:=FileAccess.open("res://build/gameplay.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"passed":true,"world_displacement":walked_distance,"ripples":ripple_count,"stone_skips":thrown.skips,"humans":life.humans.size(),"birds":life.birds.size(),"diagnostics":diagnostics(),"device_performance_claim":false},"\t"))
	print("OROM_SMOKE_OK: real input movement, authored humans, finite rigid stones, water, living world")
	get_tree().quit(0)
