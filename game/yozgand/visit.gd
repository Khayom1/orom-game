extends CanvasLayer
## An opt-in, read-only visit. The native main player, physics world, checkpoint,
## actors and phone stay in their own world; none gets moved into a visit.
const VISIT_SCENE := "res://game/yozgand/yozgand_real.tscn"
const Player = preload("res://game/player.gd")
const Avatar = preload("res://game/character_visual.gd")
const Controls = preload("res://game/yozgand/visit_controls.gd")
const Drive = preload("res://game/yozgand/visit_drive.gd")
const DistrictPhone = preload("res://game/yozgand/district_handset.gd")
const DistrictHUDMap = preload("res://game/yozgand/district_minimap.gd")
const DistrictFleet = preload("res://game/yozgand/district_fleet.gd")
const Resume = preload("res://game/yozgand/district_resume.gd")
const Spawn = preload("res://game/yozgand/district_spawn.gd")
const SoloCheckpoint:=preload("res://game/yozgand/district_solo_checkpoint.gd")
const SoloFleetCheckpoint:=preload("res://game/yozgand/district_solo_fleet_checkpoint.gd")
const SoloWarmup:=preload("res://game/yozgand/solo_spawn_preparation.gd")
var _solo_pending_cars:Array[Dictionary]=[]
var _solo_occupied_restore:Dictionary={}
var solo_resume_recovered:=false
var _solo_resume_motion:=Vector3.ZERO
var _solo_resume_crouch:=false
var _solo_next_car_restore_ms:=0
var _solo_car_restore_cursor:=0
var fleet: Node3D
var solo_openings:Node
var district_sound: Node
var primary := false
var lan_role:=""
var lan_car_slot:=-1
var sidearm: Node
var handset: Node
var district_map: Control
var game: Node3D
var show_scene := VISIT_SCENE
var layer_ui: Control
var viewport: SubViewport
var visitor: CharacterBody3D
var world: Node3D
var back_button: Button
var menu_button: Button
var live_fps_label:Label
var copy_diagnostics_button:Button
var options_panel: PanelContainer
var options_rows: VBoxContainer
var _recovery_pending:=false
var _recovery_next_ms:=0
var waypoint_panel: PanelContainer
var navigation_button: Button
var start_button: Button
var drive_button: Button
var taxi_ride:Node
var visit_drive: Node
var _queued_drive := false
var _app_paused := false
var _app_focused := true
var notice: Label
var visit_controls: Control
var busy := false
var _previous_mode := Node.PROCESS_MODE_INHERIT
var _previous_visible := true
var _last_focus := Vector3.INF
var _frame_guard: RefCounted
var _ultra_visual_policy: RefCounted
var _reflection_bank:Node3D
var _reflection_clock:Node
var _map_suspended_world_draw := false
var _local_weather: Node3D
var _spawn_input_locked:=false
var _spawn_probes_allowed:=false

func setup(owner_game: Node3D) -> void:
	game = owner_game
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_physics_process(false)
	if not ResourceLoader.exists(show_scene, "PackedScene"):
		return
	start_button = _button("Боздид аз Ёзғанд")
	start_button.name = "YozgandVisit"
	var rows: VBoxContainer = game.settings_panel.rows
	rows.add_child(start_button)
	rows.move_child(start_button, 0)
	drive_button = _button("Ёзғанд → Панҷ бо мошин")
	drive_button.name = "PanjDriveVisit"
	rows.add_child(drive_button)
	rows.move_child(drive_button, 1)
	drive_button.pressed.connect(func(): _begin(true))
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.x = 350.0
	notice.hide()
	rows.add_child(notice)
	rows.move_child(notice, 2)
	start_button.pressed.connect(_begin)

# QA benchmark diagnostics only; no quality, rendering, physics or input changes.
func _bench_mount_trace(stage:String)->void:
	if OS.get_name()!="Android" and OS.get_environment("OROM_UHD_DIAG")=="1":
		print("UHD_MOUNT ",stage," ms=",Time.get_ticks_msec()," process_frames=",Engine.get_process_frames()," physics_frames=",Engine.get_physics_frames())

func open_primary(owner_game:Node3D,source:PackedScene)->void:
	primary=true
	_spawn_input_locked=lan_role.is_empty()
	game=owner_game
	layer=110
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_physics_process(false)
	await _open(source)

func release_spawn_input()->void:
	if not _spawn_input_locked:return
	_spawn_input_locked=false
	visit_controls.reset_input()
	visitor.controls=visit_controls
	visit_controls.enabled=true
	viewport.gui_disable_input=false
	if not _solo_occupied_restore.is_empty():
		SoloFleetCheckpoint.activate(fleet,_solo_occupied_restore)
		_solo_occupied_restore.clear()
	else:
		if _solo_resume_crouch:visitor.toggle_crouch_walk()
		if _solo_resume_motion.length_squared()>0.:visitor.velocity=_solo_resume_motion
	_solo_resume_motion=Vector3.ZERO
	_solo_resume_crouch=false

func _quality()->int:
	return clampi(int(game.quality if primary else game.settings.quality),0,3 if primary and game.mobile_startup_profile else 2)

func _button(label: String) -> Button:
	var result := Button.new()
	result.text = label
	result.custom_minimum_size.y = 46.0
	result.add_theme_font_size_override("font_size", 18)
	return result

func active() -> bool:
	return is_instance_valid(layer_ui) and is_instance_valid(visitor)

func _blocked() -> String:
	if not game.settings_panel.visible:
		return "Боздидро аз Танзимот оғоз кунед."
	if game.products.lan.state in ["connecting", "hosting", "connected"]:
		return "Аввал аз бозии маҳаллӣ (LAN) бароед."
	if game.device_benchmark.recording:
		return "Аввал санҷиши дастгоҳро ба охир расонед."
	if bool(game.world_save.diagnostics().pending):
		return "То барқароршавии бозӣ интизор шавед."
	return ""

func _report(message: String) -> void:
	if is_instance_valid(notice):
		notice.text = message
		notice.visible = not message.is_empty()

func _begin(wants_drive := false) -> void:
	if busy or active(): return
	var blocked := _blocked()
	if not blocked.is_empty():
		_report(blocked)
		return
	busy = true
	_queued_drive = wants_drive
	start_button.disabled = true
	drive_button.disabled = true
	_report("Манзара бор мешавад…")
	var status := ResourceLoader.load_threaded_request(show_scene, "PackedScene")
	if status != OK:
		_failed()
		return
	set_process(true)

func _process(_delta: float) -> void:
	if _frame_guard != null:
		if game._loading or game.mount_stage != "ready" or _app_paused or not _app_focused or visit_controls.menu_open or not visible:
			_frame_guard.interrupt()
		else:
			_frame_guard.observe(Time.get_ticks_usec())
		return
	if not busy: return
	match ResourceLoader.load_threaded_get_status(show_scene):
		ResourceLoader.THREAD_LOAD_LOADED:
			var source := ResourceLoader.load_threaded_get(show_scene) as PackedScene
			if source == null:
				_failed()
				return
			busy = false
			set_process(false)
			start_button.disabled = false
			drive_button.disabled = false
			var blocked := _blocked()
			if not blocked.is_empty():
				_report(blocked)
				return
			_open(source)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()

func _failed() -> void:
	busy = false
	set_process(false)
	start_button.disabled = false
	drive_button.disabled = false
	_queued_drive = false
	_report("Манзараи Ёзғанд кушода нашуд.")

# A stretched SubViewportContainer uses logical UI units. The district renders
# one 3D surface at actual window pixels and maps its HUD back to logical units.
# Oversized unsupported windows fail visibly; the game never substitutes a
# lower resolution. Desktop Compatibility has no RenderingDevice limit query.
const NATIVE_MAX_PIXELS := 33_177_600 # 7680 × 4320; allocation rejection only.
const COMPAT_MAX_TEXTURE_EDGE := 4096
const AA4_MAX_PIXELS := 2_592_000
const AA2_MAX_PIXELS := 3_686_400
var _native_surface_limit := COMPAT_MAX_TEXTURE_EDGE
var _native_surface_notice: Label

func _native_surface_supported(target: Vector2i) -> bool:
	return target.x >= 2 and target.y >= 2 and target.x <= _native_surface_limit and target.y <= _native_surface_limit and target.x * target.y <= NATIVE_MAX_PIXELS

func _native_surface_samples(pixels: int) -> Viewport.MSAA:
	if pixels <= AA4_MAX_PIXELS: return Viewport.MSAA_4X
	if pixels <= AA2_MAX_PIXELS: return Viewport.MSAA_2X
	return Viewport.MSAA_DISABLED

func _fit_native_surface(container: SubViewportContainer) -> void:
	if not is_instance_valid(layer_ui) or not is_instance_valid(viewport) or not is_instance_valid(container): return
	var logical := layer_ui.size
	var target := get_window().size
	if logical.x < 2.0 or logical.y < 2.0 or target.x < 2 or target.y < 2:
		container.hide()
		return
	if not _native_surface_supported(target):
		container.hide()
		if not is_instance_valid(_native_surface_notice):
			_native_surface_notice = Label.new()
			_native_surface_notice.name = "DistrictNativeSurfaceNotice"
			_native_surface_notice.text = "Ин андозаи экран дастгирӣ намешавад. Тирезаро хурдтар кунед."
			_native_surface_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_native_surface_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_native_surface_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_native_surface_notice.z_index = 100
			layer_ui.add_child(_native_surface_notice)
			_native_surface_notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_native_surface_notice.show()
		return
	if is_instance_valid(_native_surface_notice): _native_surface_notice.hide()
	var ultra: bool = viewport.get_meta(&"orom_ultra", false)
	var wants_samples: bool = ultra if game.mobile_startup_profile else _quality() >= 2
	var aa := _native_surface_samples(target.x * target.y) if wants_samples else Viewport.MSAA_DISABLED
	if ultra and game.mobile_startup_profile and game.get("ultra_smaa")==true and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		aa=Viewport.MSAA_DISABLED
	if ultra: viewport.set_meta(&"orom_ultra_target_aa", aa)
	# Reduce samples before growing, but never transiently allocate samples
	# using the previous larger size while shrinking.
	if viewport.msaa_3d > aa: viewport.msaa_3d = aa
	container.size = Vector2(target)
	if ultra and _frame_guard != null: _frame_guard.apply_sample_budget()
	elif viewport.msaa_3d != aa: viewport.msaa_3d = aa
	if _ultra_visual_policy!=null:_ultra_visual_policy.apply_antialias(viewport)
	container.scale = logical / Vector2(target)
	viewport.size_2d_override = Vector2i(logical.round())
	viewport.size_2d_override_stretch = true
	container.show()

func _open(source: PackedScene) -> void:
	var instance := source.instantiate()
	world = instance as Node3D
	if world == null:
		instance.free()
		_failed()
		return
	if not world.get_node_or_null("VisitSpawn") is Marker3D:
		world.free()
		world = null
		_failed()
		return
	layer_ui = Control.new()
	layer_ui.name = "VillageVisit"
	layer_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer_ui)
	layer_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var container := SubViewportContainer.new()
	container.name = "VillageSurface"
	container.stretch = true
	layer_ui.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport = SubViewport.new()
	viewport.set_meta(&"orom_ultra",_quality()==3)
	viewport.set_meta(&"district_fixed_presentation", primary)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if primary else SubViewport.UPDATE_ALWAYS
	viewport.scaling_3d_scale = 1.0 if primary else game.get_viewport().scaling_3d_scale
	viewport.msaa_3d = game.get_viewport().msaa_3d
	# Profiles choose filters, shadows and samples, never fewer 3D pixels.
	if primary and game.mobile_startup_profile:
		viewport.msaa_3d=Viewport.MSAA_DISABLED
		viewport.anisotropic_filtering_level=Viewport.ANISOTROPY_8X if _quality()>=2 else Viewport.ANISOTROPY_2X
		if _quality()==3:
			viewport.anisotropic_filtering_level=Viewport.ANISOTROPY_16X
			viewport.mesh_lod_threshold=.65
	elif world.has_method("valid_visit_position") and _quality()>=2:
		viewport.scaling_3d_scale=1.0
		viewport.msaa_3d=Viewport.MSAA_DISABLED if primary else Viewport.MSAA_4X
		viewport.anisotropic_filtering_level=Viewport.ANISOTROPY_8X
	container.add_child(viewport)
	if primary:
		var rd := RenderingServer.get_rendering_device()
		if rd != null:
			_native_surface_limit = int(rd.limit_get(RenderingDevice.LIMIT_MAX_TEXTURE_SIZE_2D))
		container.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		var fit := _fit_native_surface.bind(container)
		layer_ui.resized.connect(fit,CONNECT_DEFERRED)
		get_window().size_changed.connect(fit,CONNECT_DEFERRED)
		fit.call()
	world.name = "Yozgand"
	var staged:bool=primary and world.has_signal("initial_build_finished")
	if staged:
		world.stagger_initial_build=true
		if world.has_signal("initial_build_stage"):world.initial_build_stage.connect(game.record_mount_stage)
	viewport.add_child(world)
	if staged:
		var success:bool=await world.initial_build_finished
		_bench_mount_trace("world_signal_returned")
		if not success or is_queued_for_deletion() or not is_instance_valid(world):return
		# Optional single-frame diagnostic bisection, off by default. Compare
		# only on real desktop Vulkan; never affect an Android session.
		if OS.get_name()!="Android" and OS.get_environment("OROM_UHD_DIAG")=="1" and OS.get_environment("OROM_UHD_DIAG_POST_BUILD_YIELD")=="1":
			_bench_mount_trace("post_build_yield_begin")
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(world):return
			_bench_mount_trace("post_build_yield_end")
	_bench_mount_trace("lighting_policy_begin")
	# Fixture and small scene variants can omit lighting; don't add another
	# light/environment when the built village already provides its own.
	if not _has_type(world, &"WorldEnvironment"): _add_environment()
	if not _has_type(world, &"DirectionalLight3D"): _add_light()
	if primary and _quality()==3:
		_ultra_visual_policy=preload("res://game/yozgand/ultra_visual_policy.gd").new()
		_ultra_visual_policy.setup(viewport,_frame_guard_sun())

	_bench_mount_trace("lighting_policy_end")
	_bench_mount_trace("trunk_contacts_begin")
	# All fresh/rejoining primary players see the same lower bark contact
	# before any native ground/capsule spawn probe. No branch or grass shape.
	if primary and world.has_method("install_trunk_contacts"):
		world.install_trunk_contacts(lan_role.is_empty())
	_bench_mount_trace("trunk_contacts_end")
	_bench_mount_trace("spawn_player_begin")
	var spawn := world.get_node("VisitSpawn") as Marker3D
	var hud := CanvasLayer.new()
	viewport.add_child(hud)
	visit_controls = Controls.new()
	hud.add_child(visit_controls)
	visit_controls.has_handset=primary
	if primary and lan_role.is_empty():
		visit_controls.solo_crouch_enabled=true
		visit_controls.solo_handbrake_enabled=game.menu.get_settings().solo_handbrake
	if not primary:
		visit_controls.touch_scale = game.controls.touch_scale
		visit_controls.left_handed = game.controls.left_handed
	visitor = Player.new()
	visitor.district_ground_motion = primary and lan_role.is_empty()
	if primary and is_instance_valid(world.get("panj")):
		# Fixed furniture uses the same authored geometry on either peer.
		# Preserve Solo-only curb, traction and pedestrian assists.
		world.panj.matching_public_prop_contacts_enabled=true
		world.panj.lower_homes_enabled=true
		world.panj.solo_arrival_contact_enabled=visitor.district_ground_motion
	var spawn_position:=spawn.global_position
	var facing:=spawn.global_rotation.y
	if primary and lan_role.is_empty() and game.menu.solo_start==&"panj" and is_instance_valid(world.get("panj")):
		# Let the streamed civic floor, furniture and car park register before
		# exposing a character or the first visible game frame.
		var site:Node3D=world.panj
		spawn_position=site.to_global(preload("res://game/yozgand/bmw_m5_cs.gd").PLAYER_START)
		_bench_mount_trace("panj_focus_begin")
		world.set_visit_focus(spawn_position)
		_bench_mount_trace("panj_focus_end")
		while not site.built:
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(world):return
		for _tick in 2:
			await get_tree().physics_frame
			if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(world):return
		var probe:=Spawn.new()
		probe.setup(world)
		var foot:Vector3=probe._sample_ground(spawn_position,1.6,1.6)
		if not foot.is_finite() or not probe.can_restore(foot):
			foot=probe.outdoor(spawn_position,spawn_position)
		if not foot.is_finite():
			visitor.free()
			visitor=null
			return
		spawn_position=foot
		var aim:Vector3=site.to_global(preload("res://game/yozgand/bmw_m5_cs.gd").PARK_LOCAL)-foot
		facing=atan2(-aim.x,-aim.z)
	if primary and not lan_role.is_empty():
		# Same real trunk/road collision streamed on Host and Guest before
		# either actor is exposed. Retain the existing guest offset and keep
		# the original host marker unless a real capsule obstruction exists.
		if world.has_method("set_visit_focus"):world.set_visit_focus(spawn_position)
		for _i in 2:
			await get_tree().physics_frame
			if is_queued_for_deletion() or not is_instance_valid(world):return
		var probe:=Spawn.new()
		probe.setup(world)
		var safe:=spawn_position
		if lan_role=="guest" or not probe._fits(spawn_position):
			safe=probe.outdoor(spawn_position,spawn_position,lan_car_slot if lan_role=="guest" else 1)
		if not safe.is_finite():
			# Leave the primary mount incomplete, so the title gives its
			# existing load failure instead of publishing an unsafe actor.
			layer_ui.queue_free()
			layer_ui=null
			visitor.free()
			visitor=null
			return
		spawn_position=safe
	visitor.position = spawn_position
	visitor.last_safe_position = spawn_position
	visitor.yaw = facing
	visitor.controls = null if _spawn_input_locked else visit_controls
	if _spawn_input_locked:
		visit_controls.enabled=false
		viewport.gui_disable_input=true
	visitor.water_height = func(_x: float, _z: float) -> float: return -INF
	var authored_water:=world.get_node_or_null("DocumentedWaterPoints")
	if visitor.district_ground_motion and is_instance_valid(authored_water):
		authored_water.enable_solo_water()
		visitor.swim_motion.dive_enabled=is_instance_valid(authored_water.get("solo_basin"))
		visitor.water_height=Callable(authored_water,"solo_surface_at")
		visitor.water_bed_height=Callable(authored_water,"solo_bed_at")
	# The authored area's physics decides support; the main coast's world
	# boundary does not apply in this independent local coordinate space.
	if world.has_method("valid_visit_position"):
		visitor.playable_position = Callable(world, "valid_visit_position")
		visitor.playable_floor = Callable(world, "visit_floor_at")
	else:
		visitor.playable_position = func(at: Vector3) -> bool:
			return at.is_finite() and absf(at.x - spawn.global_position.x) <= 1100.0 and absf(at.z - spawn.global_position.z) <= 1100.0
	viewport.add_child(visitor)
	if is_instance_valid(world.get_node_or_null("RegionalVisualOnlyTerrain")):
		visitor.camera.far=5200.0
	if not primary:
		visitor.sensitivity = game.player.sensitivity
		visitor.invert_y = game.player.invert_y
	_bench_mount_trace("player_attached")
	_bench_mount_trace("avatar_begin")
	var avatar := Avatar.new()
	avatar.model_index = 0
	visitor.add_child(avatar)
	visitor.avatar = avatar
	_bench_mount_trace("avatar_end")
	_bench_mount_trace("options_lighting_begin")
	visit_controls.action_requested.connect(_action)

	_build_options()
	if world.has_method("valid_visit_position") and is_instance_valid(world.corridor):
		waypoint_panel = preload("res://game/yozgand/route_wayfinder.gd").new()
		waypoint_panel.name = "PanjRouteWayfinder"
		layer_ui.add_child(waypoint_panel)
		waypoint_panel.setup(world.corridor, visitor, world.panj)
		waypoint_panel.set_compact(true)
		waypoint_panel.hide()
		navigation_button.show()
	var light_preview: Node
	if world.has_method("valid_visit_position"):
		light_preview = preload("res://game/yozgand/visit_lighting.gd").new()
		light_preview.name = "DistrictLightingPreview"
		layer_ui.add_child(light_preview)
		# The lighting system lives independently of the optional menu controls.
		if not light_preview.setup(viewport, layer_ui, visitor, options_rows, primary):
			light_preview.queue_free()
			light_preview = null
	_bench_mount_trace("options_lighting_end")
	if _queued_drive: _start_drive()
	if primary:
		_bench_mount_trace("handset_map_begin")
		viewport.audio_listener_enable_3d=true
		handset=DistrictPhone.new()
		handset.name="DistrictHandset"
		viewport.add_child(handset)
		handset.setup(self,visitor,world,visit_controls,game.handset_directory,game.get("lan") if not lan_role.is_empty() else null)
		district_map=DistrictHUDMap.new()
		district_map.name="DistrictHUDMap"
		layer_ui.add_child(district_map)
		district_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		district_map.setup(world,visitor)
		_bench_mount_trace("handset_map_end")
		_bench_mount_trace("fleet_begin")
		district_map.map_open_changed.connect(_map_focus_changed)
		fleet=DistrictFleet.new()
		fleet.name="YozgandParkingFleet"
		world.add_child(fleet)
		fleet.setup(self,world,visitor,visit_controls,layer_ui)
		_bench_mount_trace("fleet_end")
		fleet.occupant_changed.connect(_fleet_phone_mount)
		if is_instance_valid(light_preview):fleet.occupant_changed.connect(light_preview.set_vehicle_aboard)
		if lan_role.is_empty():
			_bench_mount_trace("verge_begin")
			var verge_walk=preload("res://game/yozgand/solo_verge_walk.gd").new()
			verge_walk.name="SoloVergeWalk"
			world.add_child(verge_walk)
			verge_walk.setup(self)
			_bench_mount_trace("verge_end_market_people_begin")
			var market_life := preload("res://game/yozgand/district_market_life.gd").new()
			market_life.name = "DistrictMarketLife"
			world.add_child(market_life)
			market_life.setup(self)
			_bench_mount_trace("market_people_end_taxi_begin")
			var taxi:=preload("res://game/yozgand/panj_market_taxi.gd").new()
			taxi.name="PanjMarketTaxi"
			world.add_child(taxi)
			taxi.setup(self,market_life.clock)
			_bench_mount_trace("taxi_end_checkpoint_begin")
			var market_checkpoint=preload("res://game/yozgand/market_checkpoint.gd").new()
			market_checkpoint.name="MarketCheckpoint"
			world.add_child(market_checkpoint)
			market_checkpoint.setup(market_life.clock)
			district_map.bind_market_invoice(market_life.clock)
			if is_instance_valid(light_preview): light_preview.bind_district_clock(market_life.clock)
			market_life.market_docket_changed.connect(market_checkpoint.flush)
		_bench_mount_trace("checkpoint_end_landscape_begin")
		if lan_role.is_empty():
			if world.has_method("install_solo_landscape"):world.install_solo_landscape()
			if is_instance_valid(world.get("family_layer")):
				solo_openings=preload("res://game/yozgand/solo_openings.gd").new()
				solo_openings.name="SoloNativeOpenings"
				viewport.add_child(solo_openings)
				solo_openings.setup(self)
			sidearm=preload("res://game/yozgand/district_sidearm.gd").new()
			sidearm.name="SoloHandheldController"
			viewport.add_child(sidearm)
			sidearm.setup(self)
			var trails=preload("res://game/yozgand/solo_ground_traces.gd").new()
			trails.name="SoloGroundTraces"
			world.add_child(trails)
			trails.setup(self)
		_bench_mount_trace("landscape_openings_props_end_weather_begin")
		if lan_role.is_empty() and world.has_method("set_district_weather"):
			_local_weather = preload("res://game/yozgand/district_weather.gd").new()
			_local_weather.name = "DistrictLocalWeather"
			world.add_child(_local_weather)
			_local_weather.setup(world, viewport, light_preview, _quality())
		_bench_mount_trace("weather_end_sound_begin")
		_setup_district_sound(light_preview)
		_bench_mount_trace("sound_end_reflection_begin")
		if _quality()==3 and is_instance_valid(light_preview) and world.has_method("arrival_marker"):
			_reflection_bank=preload("res://game/yozgand/district_reflection_bank.gd").new()
			_reflection_bank.name="DistrictReflectionBank"
			world.add_child(_reflection_bank)
			_reflection_bank.setup(world)
			_reflection_clock=light_preview
		if game.mobile_startup_profile and _quality() > 0:
			_frame_guard = preload("res://game/yozgand/android_frame_guard.gd").new()
			_frame_guard.setup(viewport, _frame_guard_sun())
			# The fixed presentation has no per-frame quality hysteresis to sample.
			set_process(not bool(viewport.get_meta(&"district_fixed_presentation",false)))
	_bench_mount_trace("reflection_guard_end")
	_queued_drive = false
	if is_instance_valid(visit_drive) and (_app_paused or not _app_focused):
		visit_drive.pause_inputs()
	if not primary: _suspend_main_world()
	if world.has_method("set_visit_focus"):
		_last_focus = visitor.global_position
		_bench_mount_trace("initial_focus_begin")
		world.call("set_visit_focus", _last_focus)
		_bench_mount_trace("initial_focus_end")
		set_physics_process(true)
	_report("")
	_bench_mount_trace("open_complete")

func _frame_guard_sun() -> DirectionalLight3D:
	for child in viewport.get_children():
		if child is DirectionalLight3D: return child
	return null

func capture_solo_checkpoint(district:StringName)->Dictionary:
	if not primary or not lan_role.is_empty() or _spawn_input_locked or not active():return {}
	var foot:=visitor.global_position
	var boarded:bool=is_instance_valid(fleet) and fleet.aboard and is_instance_valid(fleet.current)
	var identity:String=fleet.current.instance_id if boarded else ""
	var seat:int=fleet.seat_index if boarded else -1
	var movement:=visitor.velocity
	if boarded:
		# Capture a real walkable staging point beside the saved car.
		var exit:Dictionary=fleet._safe_exit(fleet.current,seat)
		if exit.is_empty():return {}
		foot=exit.at
		movement=Vector3.ZERO
	elif not visitor.enabled:
		# An unrelated taxi/animation/transition must not record an invalid
		# player body in a private car. Keep the previous safe checkpoint.
		return {}
	elif visitor.manual_drop_active or (not visitor.is_on_floor() and not visitor.swimming):
		# A manual recovery can be requested while the prior floor contact is
		# still cached. Always checkpoint its verified landing, never the air.
		foot=visitor.last_safe_position
		movement=Vector3.ZERO
	if not Resume.position_ok(world,foot):return {}
	var life:Node=world.get_node_or_null("DistrictMarketLife")
	var seconds:float=life.clock.elapsed if is_instance_valid(life) else 0.
	return SoloCheckpoint.validate({"district":String(district),"foot":SoloCheckpoint.values(foot),
		"yaw":wrapf(visitor.yaw,-PI,PI),"pitch":visitor.pitch,"velocity":SoloCheckpoint.values(movement),
		"sitting":visitor.sitting,"first_person":visitor.first_person,"crouching":visitor.crouch_active() and not visitor.manual_drop_active,"clock":seconds,
		"cars":SoloFleetCheckpoint.capture(fleet,_solo_pending_cars),"occupied":identity,"seat":seat})

func _nearby_resume_geography(at:Vector3)->Vector3:
	for radius:float in [2.8,5.5,8.,12.,17.,24.]:
		for d:Vector2i in Spawn.DIRS:
			var offset:=Vector2(d).normalized()*radius
			var p:=at+Vector3(offset.x,0.,offset.y)
			if not Resume.position_ok(world,p):continue
			p.y=float(world.visit_floor_at(p.x,p.z))+.10
			if Resume.position_ok(world,p):return p
	return Vector3.INF

func _warm_solo_resume_focus(foot:Vector3)->bool:
	# Keep the title completely opaque. Move only the local streaming focus;
	# no input, captures, or provisional spawn may be published.
	visitor.enabled=false
	visitor.global_position=foot
	_last_focus=foot
	world.set_visit_focus(foot)
	game.record_mount_stage("spawn_area")
	var warm:=SoloWarmup.new()
	var ready_ticks:=0
	var active_ms:=0
	var previous:=Time.get_ticks_msec()
	while ready_ticks<3 and active_ms<SoloWarmup.TIMEOUT_MS:
		await get_tree().physics_frame
		if not is_inside_tree() or is_queued_for_deletion() or not active():return false
		var now:=Time.get_ticks_msec()
		if _app_paused or not _app_focused:
			ready_ticks=0
			previous=now
			continue
		active_ms+=mini(10000,now-previous)
		previous=now
		var queues:=warm._queues(self)
		if not warm.error.is_empty():return false
		ready_ticks=ready_ticks+1 if int(queues.sites)==0 and int(queues.parking)==0 else 0
	return ready_ticks>=3

func restore_solo_checkpoint(raw:Dictionary)->bool:
	if not primary or not lan_role.is_empty() or not _spawn_input_locked or not active():return false
	var save:=SoloCheckpoint.validate(raw)
	if save.is_empty():return false
	var initial:Vector3=visitor.last_safe_position
	var foot:=SoloCheckpoint.vector(save.foot)
	if not Resume.position_ok(world,foot):
		solo_resume_recovered=true
		foot=_nearby_resume_geography(foot)
		if not foot.is_finite():foot=initial
	if not Resume.position_ok(world,foot):return false
	if not await _warm_solo_resume_focus(foot):return false
	if not _resume_foot_clear(foot):
		solo_resume_recovered=true
		var probe:=Spawn.new()
		probe.setup(world,[visitor.get_rid()])
		var nearby:=probe.recovery_floor(foot,foot,visitor.water_surface_at)
		if nearby.is_finite() and _resume_foot_clear(nearby):
			foot=nearby
		else:foot=initial
		if not Resume.position_ok(world,foot):return false
		if not await _warm_solo_resume_focus(foot):return false
		if not _resume_foot_clear(foot):return false
	var life:Node=world.get_node_or_null("DistrictMarketLife")
	if is_instance_valid(life):life.clock.elapsed=float(save.clock)
	visitor.reset_motion()
	visitor.yaw=float(save.yaw)
	visitor.pitch=float(save.pitch)
	visitor.first_person=bool(save.first_person)
	visitor.avatar.set_first_person(visitor.first_person)
	visitor.last_safe_position=foot
	visitor.reset_physics_interpolation()
	_solo_pending_cars.assign(save.cars)
	_solo_car_restore_cursor=0
	if not String(save.occupied).is_empty():
		if not solo_resume_recovered:
			for row:Dictionary in save.cars:
				if row.id!=save.occupied:continue
				if is_instance_valid(SoloFleetCheckpoint.restore(fleet,row,int(save.seat))):
					_solo_occupied_restore=row
					_solo_pending_cars.erase(row)
					return true
				break
		# Keep the original owned car as a deferred row; resume on safe foot.
		solo_resume_recovered=true
	visitor.enabled=true
	if solo_resume_recovered:
		_solo_resume_motion=Vector3.ZERO
		_solo_resume_crouch=false
		return true
	if bool(save.sitting):
		visitor.sitting=true
		visitor.seated_facing=visitor.yaw
		visitor.posture_changed.emit(true)
	_solo_resume_crouch=bool(save.crouching)
	_solo_resume_motion=SoloCheckpoint.vector(save.velocity)
	return true

func solo_start_supported()->bool:
	return SoloFleetCheckpoint.supported(fleet) if is_instance_valid(fleet) and fleet.aboard else (visitor.is_on_floor() or visitor.swimming)

# A deferred parked vehicle still belongs to the player. The handset must
# reconcile that identity before treating a new order as a new car.
func pending_solo_car(identity:String)->Dictionary:
	for row:Dictionary in _solo_pending_cars:
		if row.id==identity:return row.duplicate(true)
	return {}

func consume_pending_solo_car(identity:String)->void:
	for i in range(_solo_pending_cars.size()-1,-1,-1):
		if _solo_pending_cars[i].id==identity:_solo_pending_cars.remove_at(i)
	if not _solo_pending_cars.is_empty():_solo_car_restore_cursor=posmod(_solo_car_restore_cursor,_solo_pending_cars.size())
	else:_solo_car_restore_cursor=0

func _restore_nearby_checkpoint_car(now:int,at:Vector3)->void:
	# A blocked parking slot must not monopolize the one restoration
	# solver attempt per interval. Rotate fairly through nearby saved IDs.
	if _solo_pending_cars.is_empty() or now<_solo_next_car_restore_ms:return
	_solo_next_car_restore_ms=now+900
	var size:=_solo_pending_cars.size()
	for offset in size:
		var i:=posmod(_solo_car_restore_cursor+offset,size)
		var row:Dictionary=_solo_pending_cars[i]
		if at.distance_squared_to(SoloCheckpoint.vector(row.at))>85.*85.:continue
		if is_instance_valid(SoloFleetCheckpoint.restore(fleet,row,-1)):
			_solo_pending_cars.remove_at(i)
			_solo_car_restore_cursor=posmod(i,_solo_pending_cars.size()) if not _solo_pending_cars.is_empty() else 0
		else:_solo_car_restore_cursor=posmod(i+1,size)
		return

func restore_guest_checkpoint(receipt:Array,condition:=PackedByteArray())->void:
	if lan_role!="guest" or not is_instance_valid(visitor) or not is_instance_valid(world):return
	var restored:=Resume.read(world,receipt)
	if restored.is_empty():return
	var foot:Vector3=restored[0]
	var fallback:=visitor.global_position
	var fallback_yaw:float=visitor.yaw
	# Let both authored parking spaces finish instantiating before moving the
	# actor away from the known-safe baseline. No snapshots or default-spawn
	# flash should be visible while streamed collision is being prepared.
	hide();visitor.enabled=false
	for _i in 16:
		if not is_inside_tree() or is_queued_for_deletion():return
		if is_instance_valid(fleet) and bool(fleet.parking_ready):break
		await get_tree().physics_frame
	if not is_inside_tree() or is_queued_for_deletion():return
	visitor.global_position=foot
	_last_focus=foot
	if world.has_method("set_visit_focus"):world.set_visit_focus(foot)
	for _i in 6:
		await get_tree().physics_frame
		if not is_inside_tree() or is_queued_for_deletion():return
	visitor.reset_motion()
	visitor.yaw=restored[1]
	visitor.pitch=restored[2]
	if is_instance_valid(fleet) and not condition.is_empty():fleet.restore_guest_condition(condition)
	var in_car:bool=is_instance_valid(fleet) and fleet.restore_guest_car(restored)
	if not in_car:
		if _resume_foot_clear(foot):
			visitor.last_safe_position=foot
			visitor.velocity=restored[3]
			if bool(restored[4]):
				# sit_at normally observes a prior physics tick. We already
				# checked real support and may restore the exact seated marker.
				visitor.sitting=true
				visitor.seated_facing=visitor.yaw
				visitor.velocity=Vector3.ZERO
				visitor.posture_changed.emit(true)
		else:
			visitor.global_position=fallback
			visitor.last_safe_position=fallback
			visitor.yaw=fallback_yaw
			visitor.velocity=Vector3.ZERO
			_last_focus=fallback
			if world.has_method("set_visit_focus"):world.set_visit_focus(fallback)
		visitor.enabled=true
	show()

func _resume_foot_clear(at:Vector3)->bool:
	if not Resume.position_ok(world,at):return false
	var probe:=Spawn.new()
	probe.setup(world,[visitor.get_rid()])
	return probe.can_restore(at,visitor.water_surface_at(at.x,at.z))

func _setup_district_sound(visual_clock:Node)->void:
	const SOUND_PATH = "res://game/yozgand/district_sound.gd"
	if not ResourceLoader.exists(SOUND_PATH):return
	var script := load(SOUND_PATH) as Script
	if script==null:return
	district_sound=script.new()
	district_sound.name="PanjDistrictSound"
	world.add_child(district_sound)
	district_sound.setup(world,visitor)
	district_sound.bind_vehicle_view(self)
	if visitor.district_ground_motion:
		visitor.footing_surface_at=Callable(district_sound,"material_at")
		visitor.footing_damp_at=Callable(district_sound,"damp_ground_weight")
	district_sound.set_period_source(func()->int:return int(visual_clock.mode) if is_instance_valid(visual_clock) else 0)
	var local_mix:=_button("Садои ноҳия")
	local_mix.name="DistrictAudio"
	local_mix.toggle_mode=true
	local_mix.button_pressed=true
	local_mix.toggled.connect(district_sound.set_enabled)
	if is_instance_valid(fleet):local_mix.toggled.connect(fleet.set_voice_enabled)
	options_rows.add_child(local_mix)

func _start_drive()->void:
	# Primary gameplay offers only the active district roster. Keep the separate
	# legacy drive available in its old scene, not in this district's menu.
	if primary:return
	if is_instance_valid(visit_drive) or not is_instance_valid(world):return
	visit_drive=Drive.new()
	visit_drive.name="PrivatePanjDrive"
	world.add_child(visit_drive)
	if not visit_drive.setup(world,visitor,visit_controls,layer_ui):
		visit_drive.queue_free()
		visit_drive=null
		return
	viewport.audio_listener_enable_3d=true
	var lighting:=layer_ui.get_node_or_null("DistrictLightingPreview")
	if is_instance_valid(lighting):visit_drive.occupant_changed.connect(lighting.set_vehicle_aboard)

func _build_options() -> void:
	menu_button = _button("⋯")
	menu_button.name = "VisitMenu"
	menu_button.tooltip_text = "Менюи боздид"
	menu_button.custom_minimum_size = Vector2(48, 46)
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.add_theme_font_size_override("font_size", 26)
	layer_ui.add_child(menu_button)
	menu_button.position = Vector2(188 if primary else 14, 12)
	menu_button.pressed.connect(func(): _show_options(not options_panel.visible))

	options_panel = PanelContainer.new()
	options_panel.name = "VisitOptions"
	options_panel.position = Vector2(188 if primary else 14, 64)
	layer_ui.add_child(options_panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.075, .09, .095, .95)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	options_panel.add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 190
	options_panel.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.name = "Options"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	options_rows = rows
	layer_ui.resized.connect(_size_options)
	var keep_playing := _button("Идомаи бозӣ")
	keep_playing.name = "ResumeVisit"
	keep_playing.pressed.connect(func(): _show_options(false))
	rows.add_child(keep_playing)
	navigation_button = _button("Самтнамо")
	navigation_button.name = "ToggleWayfinder"
	navigation_button.toggle_mode = true
	navigation_button.hide()
	navigation_button.toggled.connect(func(_enabled:bool): _refresh_visit_hud())
	rows.add_child(navigation_button)
	var photo := _button("Экран бе тугмаҳо")
	photo.name = "CleanView"
	photo.pressed.connect(func():
		_show_options(false)
		_set_clean_view(true))
	rows.add_child(photo)
	if primary:
		copy_diagnostics_button=_button("Нусхаи ташхис")
		copy_diagnostics_button.name="CopyGameplayDiagnostics"
		copy_diagnostics_button.pressed.connect(_copy_gameplay_diagnostics)
		rows.add_child(copy_diagnostics_button)
		live_fps_label=Label.new();live_fps_label.name="GameplayFPS";live_fps_label.text="FPS --"
		live_fps_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		live_fps_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		live_fps_label.add_theme_font_size_override("font_size",16)
		live_fps_label.add_theme_color_override("font_color",Color("#ffffff"))
		live_fps_label.add_theme_color_override("font_outline_color",Color("#141b22"))
		live_fps_label.add_theme_constant_override("outline_size",5)
		layer_ui.add_child(live_fps_label);live_fps_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		live_fps_label.offset_left=-55.;live_fps_label.offset_right=55.
		live_fps_label.offset_top=5.;live_fps_label.offset_bottom=27.
		var title_button:=_button("Ба менюи асосӣ")
		title_button.name="ReturnDistrictTitle"
		title_button.pressed.connect(func():game.return_to_menu())
		rows.add_child(title_button)
		options_panel.hide()
		return
	back_button = _button("Бозгашт аз Ёзғанд")
	back_button.name = "ReturnFromYozgand"
	rows.add_child(back_button)
	back_button.pressed.connect(close_visit)
	options_panel.hide()

func set_live_fps(value:int)->void:
	if is_instance_valid(live_fps_label):
		var next:="FPS %d"%maxi(0,value)
		if live_fps_label.text!=next:live_fps_label.text=next

func gameplay_diagnostics_text()->String:
	var sample:String=game.menu.last_perf_sample
	return sample if not sample.is_empty() else "VEYLROAD: ҳанӯз намунаи бозии фаъол нест. Камаш 3 сония бозӣ карда, боз нусха гиред."

func _copy_gameplay_diagnostics()->void:
	if not is_instance_valid(copy_diagnostics_button):return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		copy_diagnostics_button.text="Нусха дастрас нест";return
	DisplayServer.clipboard_set(gameplay_diagnostics_text())
	copy_diagnostics_button.text="Нусха шуд"

func _size_options() -> void:
	if not is_instance_valid(options_panel) or not is_instance_valid(options_rows): return
	var screen := layer_ui.get_rect().size
	if screen.y <= 0: return
	options_panel.size = Vector2(210, minf(options_rows.get_combined_minimum_size().y + 20, maxf(70, screen.y - 76)))

func _map_focus_changed(open:bool)->void:
	if not active():return
	if open:
		if is_instance_valid(handset):handset.pocket()
		options_panel.hide()
	visit_controls.menu_open=open or options_panel.visible
	visit_controls.reset_input()
	visit_controls.queue_redraw()
	if is_instance_valid(visit_drive):
		if open or options_panel.visible or _app_paused or not _app_focused:visit_drive.pause_inputs()
		else:visit_drive.resume_inputs()
	_refresh_visit_hud()

func _show_options(value: bool) -> void:
	if not active(): return
	if value and is_instance_valid(handset):handset.pocket()
	if value and is_instance_valid(district_map) and district_map.is_large_open():district_map.close_map()
	options_panel.visible = value
	if value:
		if is_instance_valid(copy_diagnostics_button):copy_diagnostics_button.text="Нусхаи ташхис"
		_size_options()
	visit_controls.menu_open = value
	visit_controls.reset_input()
	visit_controls.queue_redraw()
	if is_instance_valid(visit_drive):
		if value or _app_paused or not _app_focused: visit_drive.pause_inputs()
		else: visit_drive.resume_inputs()
	_refresh_visit_hud()

func _can_recovery_drop()->bool:
	return primary and active() and not _spawn_input_locked and not _app_paused and _app_focused and visitor.enabled and not visitor.manual_drop_active and not visit_controls.vehicle_mode and not visit_controls.menu_open and not visit_controls.phone_focus and (not is_instance_valid(fleet) or not fleet.aboard) and Time.get_ticks_msec()>=_recovery_next_ms

func _recover_from_stuck()->void:
	if not _can_recovery_drop():return
	var probe:=Spawn.new()
	probe.setup(world,[visitor.get_rid()])
	var ground:=probe.recovery_floor(visitor.global_position,visitor.last_safe_position,visitor.water_surface_at)
	if not ground.is_finite():
		_recovery_next_ms=Time.get_ticks_msec()+850
		if is_instance_valid(fleet):fleet._message("Ҷои бехатар нест.")
		return
	if is_instance_valid(fleet) and fleet._entry_seat>=0:fleet._cancel_solo_entry()
	if is_instance_valid(handset):handset.pocket()
	if not visitor.begin_manual_drop(ground):return
	_recovery_next_ms=Time.get_ticks_msec()+5000
	_show_options(false)
	_last_focus=ground
	world.set_visit_focus(ground)

func _set_clean_view(value: bool) -> void:
	if not active(): return
	visit_controls.hud_visible = not value
	visit_controls.reset_input()
	visit_controls.queue_redraw()
	_refresh_visit_hud()

func _refresh_visit_hud() -> void:
	if is_instance_valid(sidearm):sidearm.refresh_availability()
	menu_button.visible = visit_controls.hud_visible
	menu_button.text = "×" if options_panel.visible else "⋯"
	var map_open:bool=is_instance_valid(district_map) and district_map.is_large_open()
	menu_button.visible=menu_button.visible and not map_open
	if is_instance_valid(live_fps_label):live_fps_label.visible=visit_controls.hud_visible and not map_open and not options_panel.visible
	if is_instance_valid(district_map):
		district_map.visible=visit_controls.hud_visible
	_update_map_render_occlusion(map_open)
	if is_instance_valid(waypoint_panel):
		waypoint_panel.visible = visit_controls.hud_visible and not options_panel.visible and not map_open and navigation_button.button_pressed

func _update_map_render_occlusion(map_open: bool) -> void:
	# The large map paints an opaque rect in the parent canvas, over the entire
	# district viewport. Keep both canvases and the World3D simulation alive,
	# but skip invisible 3D color/shadow draws until the map is dismissed.
	if not is_instance_valid(viewport): return
	if map_open and district_map.is_visible_in_tree():
		if not viewport.disable_3d:
			viewport.disable_3d = true
			_map_suspended_world_draw = true
	elif _map_suspended_world_draw:
		viewport.disable_3d = false
		_map_suspended_world_draw = false

func handle_system_back() -> void:
	if not active() or _app_paused or not _app_focused: return
	if is_instance_valid(district_map) and district_map.is_large_open():
		district_map.close_map()
	elif options_panel.visible:
		_show_options(false)
	elif not visit_controls.hud_visible:
		_set_clean_view(false)
	elif is_instance_valid(handset) and handset.is_out() and not handset.phone.call_to_ear:
		if handset.phone.focus_mode:handset.phone.back()
		else:handset.pocket()
	else:
		_show_options(true)

func _input(event: InputEvent) -> void:
	# The parent sees Escape before the visit viewport when menu input is locked.
	if not active() or not is_instance_valid(options_panel) or not options_panel.visible: return
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
		_show_options(false)
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not active(): return
	if _recovery_pending:
		_recovery_pending=false
		_recover_from_stuck()
	visit_controls.set_recovery_available(_can_recovery_drop())
	if is_instance_valid(_local_weather) and not _app_paused and _app_focused and visible and not visit_controls.menu_open:
		_local_weather.tick(_delta, self)
	if is_instance_valid(sidearm):sidearm.refresh_availability()
	if is_instance_valid(visit_drive) and (not is_instance_valid(fleet) or not fleet.aboard):
		visit_drive.tick(_delta)
	if is_instance_valid(fleet):
		fleet.pause_inputs(visit_controls.menu_open or _app_paused or not _app_focused)
		fleet.tick(_delta,visit_drive)
	if is_instance_valid(solo_openings):solo_openings.refresh(_delta)
	if visit_controls.solo_crouch_enabled:
		var posture=visitor._crouch
		visit_controls.set_solo_crouch_hud(visitor.in_water or visitor.sitting or not visitor.enabled or (is_instance_valid(handset) and handset.is_out()),visitor.crouch_active(),posture!=null and posture.stand_blocked)
	if visitor.swimming and lan_role.is_empty() and is_instance_valid(handset) and handset.is_out():handset.pocket()
	if visitor.swim_motion.dive_enabled:
		var swimmer=visitor.swim_motion
		visit_controls.set_solo_swim_hud(visitor.swimming,swimmer.dive_action(),swimmer.dive_air/swimmer.DIVE_AIR_SECONDS)
	var at: Vector3 = (visit_drive.focus_position() if is_instance_valid(visit_drive) and (visit_drive.aboard or visit_drive._phase==1) else visitor.global_position)
	if primary and not _spawn_input_locked and lan_role.is_empty() and at.is_finite():
		_restore_nearby_checkpoint_car(Time.get_ticks_msec(),at)
	if at.is_finite() and at.distance_squared_to(_last_focus) >= 64.0:
		_last_focus = at
		world.call("set_visit_focus", _last_focus)
	if is_instance_valid(_reflection_bank) and is_instance_valid(_reflection_clock) and not _app_paused and _app_focused and visible and not visit_controls.menu_open and (not _spawn_input_locked or _spawn_probes_allowed):
		var travel_speed:=0.
		if is_instance_valid(fleet) and fleet.aboard and is_instance_valid(fleet.current):
			travel_speed=Vector2(fleet.current.linear_velocity.x,fleet.current.linear_velocity.z).length()
		elif is_instance_valid(visit_drive) and visit_drive.aboard and is_instance_valid(visit_drive.car):
			travel_speed=Vector2(visit_drive.car.linear_velocity.x,visit_drive.car.linear_velocity.z).length()
		elif is_instance_valid(taxi_ride) and taxi_ride.aboard:
			# The authoritative shared taxi is an AnimatableBody. Its
			# world position belongs to the ride, not a local rigid body.
			var speed_candidate:Variant=taxi_ride._active_unit.get("car")
			if speed_candidate is RefCounted and is_instance_valid(speed_candidate):travel_speed=float(speed_candidate.speed)
			else:travel_speed=4. # no capture while riding an unmeasured local loop
		_reflection_bank.tick(at,_reflection_clock.reflection_period(),float(world.get("district_pavement_wetness")) if world.has_method("set_district_weather") else 0.,_delta,travel_speed)

func _suspend_main_world() -> void:
	_previous_mode = game.process_mode
	_previous_visible = game.visible
	game._toggle_settings()
	# Do not pause SceneTree: that would also stop the independent physics
	# space. Suspend the main branch while this ALWAYS branch keeps moving.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.visible = false

func _fleet_phone_mount(aboard:bool)->void:
	if not is_instance_valid(handset):return
	var glass:MeshInstance3D
	if aboard and fleet.is_driver() and is_instance_valid(fleet.current):
		var cabin:Node=fleet.current._art.get("cabin_courtesy")
		if is_instance_valid(cabin):glass=cabin.handset.get_node_or_null("Screen") as MeshInstance3D
	handset.set_vehicle_mount(glass)

func _action(action: StringName) -> void:
	if _spawn_input_locked:return
	if is_instance_valid(district_map) and district_map.is_large_open():return
	if action==&"recovery_drop":
		if _can_recovery_drop():_recovery_pending=true
		return
	if is_instance_valid(taxi_ride) and taxi_ride.input_action(action):return
	if action==&"crouch_walk":
		if not visit_controls.menu_open and not visit_controls.vehicle_mode and (not is_instance_valid(handset) or not handset.is_out()):visitor.toggle_crouch_walk()
		return
	if action in [&"phone",&"district_vehicle_enter",&"vehicle_enter"] and visitor.request_crouch_stand():return
	if is_instance_valid(sidearm) and sidearm.input_action(action):return
	# Drawing and looking at the phone are deliberately different actions.
	if is_instance_valid(handset):
		if action==&"phone":
			if is_instance_valid(sidearm) and sidearm.phase!=0:sidearm.interrupt()
			handset.toggle()
			if is_instance_valid(sidearm):sidearm.refresh_availability()
			return
		if action==&"camera" and handset.is_out():
			handset.toggle_view()
			return
	if is_instance_valid(solo_openings) and solo_openings.input_action(action):return
	if is_instance_valid(fleet) and fleet.input_action(action):return
	if is_instance_valid(visit_drive) and visit_drive.input_action(action): return
	match action:
		&"camera":visitor.toggle_camera()
		&"jump": visitor.request_jump()
		&"swim_depth": visitor.request_swim_depth()
		&"settings": close_visit.call_deferred()
		&"photo": _set_clean_view(visit_controls.hud_visible)

func _exit_tree()->void:
	if _ultra_visual_policy!=null:_ultra_visual_policy.release()

func close_visit() -> void:
	if not active() or primary: return
	set_physics_process(false)
	if is_instance_valid(visit_drive): visit_drive.pause_inputs()
	viewport.audio_listener_enable_3d = false
	visit_controls.reset_input()
	game.controls.reset_input()
	# Destroy the complete viewport & isolate its physics life cycle (including
	# light textures, terrain, avatar and generated buildings).
	layer_ui.hide()
	layer_ui.process_mode = Node.PROCESS_MODE_DISABLED
	layer_ui.queue_free()
	layer_ui = null
	viewport = null
	visitor = null
	visit_drive = null
	world = null
	back_button = null
	menu_button = null
	options_panel = null
	options_rows = null
	live_fps_label=null
	copy_diagnostics_button=null
	waypoint_panel = null
	navigation_button = null
	visit_controls = null
	game.visible = _previous_visible
	game.process_mode = _previous_mode

func _has_type(node: Node, name_type: StringName) -> bool:
	if node.is_class(name_type): return true
	for child in node.get_children():
		if _has_type(child, name_type): return true
	return false

func _add_environment() -> void:
	var resource := Environment.new()
	resource.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.26, 0.48, 0.72)
	sky_material.sky_horizon_color = Color(0.77, 0.86, 0.9)
	sky_material.ground_horizon_color = sky_material.sky_horizon_color
	sky.sky_material = sky_material
	resource.sky = sky
	resource.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	resource.ambient_light_energy = 0.62
	var environment := WorldEnvironment.new()
	environment.environment = resource
	viewport.add_child(environment)

func _add_light() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-54.0, 115.0, 0.0)
	light.light_energy = 1.0
	light.light_color = Color(1.0, 0.93, 0.80)
	light.shadow_enabled = _quality() > 0
	light.directional_shadow_max_distance = [22.0, 42.0, 64.0, 80.0][_quality()]
	if _quality()==3:
		# Keep the near splits dense while extending the last cascade.
		light.directional_shadow_split_1=.09
		light.directional_shadow_split_2=.22
		light.directional_shadow_split_3=.48
	viewport.add_child(light)

func _notification(what: int) -> void:
	# Focus and suspend can arrive in either order on Android. Neither
	# notification alone clears the other condition or restores stale input.
	match what:
		NOTIFICATION_APPLICATION_PAUSED: _app_paused = true
		NOTIFICATION_APPLICATION_RESUMED: _app_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT: _app_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN: _app_focused = true
		_: return
	if _frame_guard != null: _frame_guard.interrupt()
	if not active(): return
	if is_instance_valid(sidearm):sidearm.refresh_availability()
	if _app_paused or not _app_focused:
		visitor.reset_motion()
		if is_instance_valid(visit_drive): visit_drive.pause_inputs()
	elif is_instance_valid(visit_drive) and not visit_controls.menu_open:
		visit_drive.resume_inputs()
