extends SceneTree
## Only spawn the three matching registry rows in the detached keyboard yard.
const Demo := preload("res://runtime/stage/driver_demo.tscn")
const Fleet := preload("res://fleet.gd")
const HUBS := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const PANELS := ["DoorFL","DoorFR","DoorRL","DoorRR","Bonnet","Hatch"]
var fleet := Fleet.new()
var game: Node3D
var mounts := []
var onboard := false
var headlamps := false
var opened := {}
var time := 0.0
var keys := {}

func hotkeys() -> void:
	for key in [KEY_C, KEY_L, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]:
		var down := Input.is_physical_key_pressed(key)
		if down and not keys.get(key,false):
			command(key)
		keys[key] = down

func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	fleet.directory = OS.get_cmdline_user_args()[0]
	game = Demo.instantiate()
	root.add_child(game)
	# The yard reads its rows before its first frame, then spawns on subsequent ticks.
	game.rows = game.rows.filter(func(row): return row.model_key == "opel_astra_g")
	for i in 150:
		await physics_frame
		if game.ready_drive:
			break
	if not game.ready_drive or game.cars.size() != 3:
		push_error("Could not spawn the three LR-127 Astra bodies")
		quit(1)
		return
	game.set_process(false)
	game.camera.near = .016
	for car in game.cars:
		var mount := Node3D.new()
		car.add_child(mount)
		mount.position = car.get_visual_datum_local_m() - Vector3(0,0,.037)
		mounts.append(mount)
		car.get_node("FleetVisual").hide()
		for hub in car._art.hubs:
			hub.hide()
		opened[car] = {}
	game.hud.add_theme_font_size_override("font_size",14)
	game.hud.add_theme_constant_override("outline_size",4)
	var sun: DirectionalLight3D = game.find_children("*","DirectionalLight3D",true,false)[0]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30
	var env: Environment = game.find_children("*","WorldEnvironment",true,false)[0].environment
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = .54
	process_frame.connect(update_pose)
	if DisplayServer.get_name() == "headless":
		await check_all()

func command(key: int) -> void:
	match key:
		KEY_C: onboard = not onboard
		KEY_L: headlamps = not headlamps
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
			var car: Node3D = game.cars[game.index]
			if car.linear_velocity.length() < .1:
				var id: String = PANELS[key-KEY_1]
				opened[car][id] = not opened[car].get(id,false)

func registration(rig, number: String) -> void:
	var model: Node3D = rig.chassis
	if model.has_meta("registered"):
		return
	model.set_meta("registered",true)
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			if part.get_active_material(i).resource_name == "PlateInk":
				var hidden := StandardMaterial3D.new()
				hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hidden.albedo_color.a = 0
				part.set_surface_override_material(i,hidden)
	for rear in [false,true]:
		var text := Label3D.new()
		text.text = number
		text.font_size = 58
		text.pixel_size = .00093
		text.modulate = Color("131722")
		text.outline_size = 0
		model.add_child(text)
		text.position = Vector3(0,.725,2.023) if rear else Vector3(0,.46,-2.077)
		if not rear:
			text.rotation.y = PI
		if rear:
			text.reparent(rig.parts.Hatch,true)

func update_pose() -> void:
	hotkeys()
	var dt: float = game.get_process_delta_time()
	time += dt
	var active: Node3D = mounts[game.index]
	var eye := Vector3(-.36,1.155,.05) if onboard else Vector3(-2.8,2.35,6.5)
	var aim := Vector3(-.36,.96,-.65) if onboard else Vector3(0,.62,-.5)
	game.camera.fov = 67 if onboard else 35
	game.camera.look_at_from_position(active.to_global(eye),active.to_global(aim))
	if not fleet.refresh(mounts,game.camera.global_position):
		quit(1)
		return
	for j in mounts.size():
		var mount: Node3D = mounts[j]
		var car = game.cars[j]
		var rig = fleet.bindings[mount]
		rig.paint(game.rows[j].paint)
		if fleet.levels[mount] == 2:
			continue
		for i in 4:
			var hub = car._art.hubs[i]
			rig.wheel(HUBS[i],hub.position.y-mount.position.y-.30,hub.rotation.y,car._art.rolls[i].rotation.x)
		var selected: bool = game.index == j
		rig.lamps(selected and headlamps, selected and Input.is_physical_key_pressed(KEY_SPACE))
		rig.wipers(game.wet,time)
		if car.linear_velocity.length() > .1:
			opened[car].clear()
		for id in PANELS:
			var key: String = id+"_fraction"
			var amount := move_toward(float(car.get_meta(key,0.)),float(opened[car].get(id,false)),dt*1.6)
			car.set_meta(key,amount)
			rig.panel(id,amount)
		if fleet.levels[mount] != 0:
			continue
		registration(rig,game.rows[j].fictional_plate)
		var reading: Dictionary = game.adapter.observe(car)
		var gear: int = reading.gear
		var stick := Vector2(floorf((gear-1)/2.)-1,1 if gear%2 else -1) if gear>0 else Vector2.ZERO
		rig.cockpit(rad_to_deg(car.get_telemetry().steering_center_rad)*15,absf(reading.forward_speed_m_s)*3.6,
			reading.engine_rpm,reading.fuel_ml/52000.,.5,stick)

func press(key: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check_all() -> void:
	for i in 150:
		await physics_frame
	for key in [KEY_C, KEY_L, KEY_1, KEY_R]:
		press(key,true)
		await process_frame
		press(key,false)
		await process_frame
	for tick in 48:
		await process_frame
	var rig = fleet.bindings[mounts[0]]
	if not onboard or not headlamps or not game.wet or rig.parts.DoorFL.transform.is_equal_approx(rig.rest.DoorFL):
		push_error("Panel, wet mode, headlamps or camera unavailable")
		quit(1)
		return
	for key in [KEY_C, KEY_L, KEY_1, KEY_R]:
		press(key,true)
		await process_frame
		press(key,false)
		await process_frame
	for tick in 48:
		await process_frame
	await physics_frame
	for j in 3:
		var car = game.cars[j]
		if j > 0:
			press(KEY_TAB,true)
			await physics_frame
			press(KEY_TAB,false)
			await physics_frame
		press(KEY_E,true)
		await physics_frame
		press(KEY_E,false)
		await physics_frame
		if game.seat.occupied() != car or fleet.levels[mounts[j]] != 0:
			push_error("Seat unavailable on %d %s %s" % [j, game.reason, fleet.levels.values()])
			quit(1)
			return
		press(KEY_W,true)
		for tick in 96:
			await physics_frame
		press(KEY_W,false)
		var reading: Dictionary = game.adapter.observe(car)
		print(game.rows[j].fictional_plate," ",game.rows[j].paint," m/s ",reading.forward_speed_m_s)
		if reading.forward_speed_m_s < 1 or reading.hull_contacts != 0:
			quit(1)
			return
		press(KEY_SPACE,true)
		for tick in 180:
			await physics_frame
		press(KEY_E,true)
		await physics_frame
		press(KEY_E,false)
		press(KEY_SPACE,false)
		await physics_frame
		if game.seat.occupied() != null:
			quit(1)
			return
	quit(0)
