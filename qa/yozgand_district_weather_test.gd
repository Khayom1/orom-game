extends "res://qa/yozgand_cold_start_test.gd"
## Stock native menu regression. Test-only deadlines/phase positions advance
## the same clock without waiting minutes; there is no shipping weather override.

const KEY := &"district_pavement_wetness"

func physics_ticks(n: int) -> void:
	for _i in n: await physics_frame

func material_for(n: Node) -> ShaderMaterial:
	var mesh := n as MeshInstance3D
	return mesh.get_active_material(0) as ShaderMaterial if is_instance_valid(mesh) and mesh.mesh != null else null

func amount(m: ShaderMaterial) -> float:
	if not is_instance_valid(m): return -1.0
	var v: Variant = m.get_shader_parameter(KEY)
	return float(v) if v is float else 0.0

func fail_exit() -> void:
	quit(1)

func run() -> void:
	safe_profile = "--android-safe-profile" in OS.get_cmdline_user_args()
	root.size = Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game = current_scene
	game.lan.bind_address = "127.0.0.1"
	game.lan.session_port = 27887
	if not check(await tap("SoloButton") and await wait_for(playing,85.),"stock touch title mounts playable Solo"): fail_exit(); return
	var visit: CanvasLayer = game.session
	var world: Node3D = visit.world
	var weather: Node3D = visit._local_weather
	var first := material_for(world.get_node_or_null("RoadsFieldsAndRills/RoadFieldSurface"))
	var road: ShaderMaterial = world.corridor.road_mat
	var panj: Node3D = world.panj
	if not check(is_instance_valid(weather) and is_instance_valid(first) and is_instance_valid(road) and is_instance_valid(panj),"three existing asphalt owners and local Solo weather"): fail_exit(); return
	check(weather._until_rain >= 209. and weather._until_rain <= 450. and weather._span == 0.0,"production first delay is randomized in the rare band")
	check(world.district_rain_amount == 0.0 and amount(first) == 0.0 and amount(road) == 0.0 and weather._drops == null,"fresh Solo dry with zero drop batch")
	check(await tap("VisitMenu") and button_named("ToggleAfterRainPreview") == null and active_button("ResumeVisit"),"old after-rain button removed; normal menu works")
	check(await tap("ResumeVisit"),"normal menu resumes visit")
	visit.handset.toggle()
	await physics_ticks(8)
	var phone: Node3D = visit.handset.phone
	if not check(is_instance_valid(phone),"real district handset mounted"): fail_exit(); return
	phone.open_app("weather")
	var status := phone.ui.find_child("DistrictDryWeather",true,false) as Label
	check(is_instance_valid(status) and status.text == "Бе борон","existing phone app shows actual dry state")
	var light: Node = visit.layer_ui.get_node("DistrictLightingPreview")
	var fog: float = light._env.fog_density
	var lux: float = light._sun.light_energy
	var at: Vector3 = visit.visitor.global_position
	var water: float = visit.visitor.water_surface_at(at.x,at.z)
	weather._until_rain = .08
	await physics_ticks(16)
	check(weather._span >= 38.0 and weather._span <= 64.0 and weather._drying >= 85.0 and weather._drying <= 135.0 and world.district_rain_amount < .03,"stock clock starts its randomly bounded smooth shower, no visibility spike")
	weather._age = 3.4
	await physics_ticks(15)
	var early: float = world.district_rain_amount
	weather._age = 19.0
	await physics_ticks(16)
	var mature: float = world.district_pavement_wetness
	check(early > .05 and early < world.district_rain_amount and mature > .73 and mature <= 1.0,"same native scheduler ramps precipitation then wet film")
	phone.ui._refresh_live()
	check(is_instance_valid(status) and status.text == "Борони сабук","existing weather app live-updates to rain")
	check(is_instance_valid(weather._drops) and weather._drops.visible and weather._drops.multimesh.instance_count <= 320 and weather._drops.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"outdoor active shower uses one capped shadow-free native batch")
	check(is_equal_approx(amount(first),mature) and is_equal_approx(amount(road),mature),"original village asphalt and link use same live weather")
	check(light._env.fog_density == fog and light._sun.light_energy == lux and visit.visitor.water_surface_at(at.x,at.z) == water,"unchanged fog, lighting and existing water query")
	visit.handset.pocket()
	await physics_ticks(10)
	var startup_roads := {}
	for n: Variant in world.corridor.roads.values():
		if is_instance_valid(n): startup_roads[n.get_instance_id()] = true
	var mapped: Vector3 = panj.to_global(Vector3(-10.0,.04,-47.5))
	visit.visitor.global_position = mapped
	visit.visitor.last_safe_position = mapped
	visit.visitor.reset_motion()
	world.set_visit_focus(mapped)
	if not check(await wait_for(func()->bool: return panj.built,30.0),"real Panj mounts while raining"): fail_exit(); return
	var fan := material_for(panj.get_node_or_null("ArrivalPaving"))
	var pad := material_for(panj.get_node_or_null("CivicPad"))
	var court := material_for(panj.get_node_or_null("PanjPublicRealm/CourtAndCrossings"))
	if not check(is_instance_valid(fan) and is_instance_valid(pad) and is_instance_valid(court),"native Panj owner/negative mats mounted"): fail_exit(); return
	var support: Vector3 = panj.to_global(Vector3(9.35,0.,-11.))
	var road_support: bool = panj.arrival_asphalt_at(support)
	var old_wet: Variant = court.get_shader_parameter(&"wet")
	check(is_equal_approx(amount(fan),mature) and amount(pad) == 0.0 and court.get_shader_parameter(KEY) == null and road_support,"newly streamed fan inherits wetness, not civic pad, inner town, or contact classifier")
	var streamed := 0
	var clean := true
	for n: Variant in world.corridor.roads.values():
		if is_instance_valid(n) and not startup_roads.has(n.get_instance_id()):
			streamed += 1
			clean = clean and n.mesh.surface_get_material(0) == road and is_equal_approx(amount(road),mature)
	check(world.corridor.road_mat == road and streamed > 0 and clean,"at least one newly streamed real road mesh immediately shares current film")
	visit._app_paused = true
	var paused_age: float = weather._age
	await physics_ticks(10)
	visit._app_paused = false
	check(weather._age == paused_age,"background phase does not age or jump ahead")
	check(await tap("VisitMenu") and active_button("ResumeVisit"),"normal runtime menu pauses the active visit")
	var menu_age: float = weather._age
	await physics_ticks(10)
	check(weather._age == menu_age,"open pause menu holds the actual weather phase")
	check(await tap("ResumeVisit"),"normal Resume returns to active simulation")
	weather._age = weather._span + weather._drying * .45
	await physics_ticks(16)
	var film: float = world.district_pavement_wetness
	phone.ui._refresh_live()
	check(world.district_rain_amount == 0.0 and film > .1 and film < mature and is_equal_approx(amount(fan),film) and not weather._drops.visible,"drizzle ends, scene stays damp, surfaces continuously dry")
	check(is_instance_valid(status) and status.text == "Роҳ намнок аст","existing app reports after-rain conditions, no new menu")
	weather._age = weather._span + weather._drying + .05
	await physics_ticks(16)
	phone.ui._refresh_live()
	check(world.district_rain_amount == 0.0 and world.district_pavement_wetness == 0.0 and amount(fan) == 0.0 and amount(road) == 0.0 and amount(first) == 0.0 and not weather._drops.visible,"same roads return to exact dry scalar, no visible drop draw")
	check(weather._until_rain >= 479. and weather._until_rain <= 900. and court.get_shader_parameter(&"wet") == old_wet and panj.arrival_asphalt_at(support) == road_support,"separate long dry interval and unchanged inner weather/physical support")
	check(is_instance_valid(status) and status.text == "Бе борон","same phone widget returns to dry")
	if not await close_world("weather Solo"): fail_exit(); return
	if not await enter_host("weather private localhost",false): fail_exit(); return
	var host: CanvasLayer = game.session
	check(host._local_weather == null and host.world.district_pavement_wetness == 0.0,"actual localhost Host has original dry district, no local schedule")
	check(await tap("VisitMenu") and button_named("ToggleAfterRainPreview") == null,"actual Host also has no preview toggle")
	check(await tap("ReturnDistrictTitle") and await wait_for(title,12.),"normal return destroys rain session and controls")
	print("DISTRICT_WEATHER_NATIVE ",checks-failures,"/",checks)
	quit(0 if failures == 0 else 1)

func local_input(session: CanvasLayer) -> bool:
	var player: CharacterBody3D = session.visitor
	var start := player.global_position
	session.visit_controls.keyboard_keys[KEY_W] = true
	await physics_ticks(84)
	session.visit_controls.keyboard_keys.erase(KEY_W)
	await physics_ticks(6)
	return player.global_position.distance_to(start) > .22
