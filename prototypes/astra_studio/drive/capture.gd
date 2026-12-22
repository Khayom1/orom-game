extends SceneTree
## Run against a fresh LR-127 stage. Never install the experiment in the game.
const Demo := preload("res://runtime/stage/driver_demo.tscn")
const WHEELS := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const EYE := Vector3(-.36, 1.155, .05)
const DRIVE_TICK := 180
const BRAKE_TICK := 510
const END_TICK := 660

var game: Node3D
var chassis: RigidBody3D
var model: Node3D
var rig: RefCounted
var camera: Camera3D
var hud: Label
var baseline := false
var output: String
var peak_speed := 0.0
var peak_gear := 0
var min_travel := INF
var max_travel := -INF

func _initialize() -> void:
	record.call_deferred()

func press(key: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func mount(studio: String) -> bool:
	if not game.ready_drive or game.cars.size() != 24:
		return false
	chassis = game.cars[0]
	if chassis.model_key != "opel_astra_g":
		return false
	if baseline:
		return true
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(studio.path_join("out/Astra.glb"), state) != OK:
		return false
	model = doc.generate_scene(state)
	rig = load(studio.path_join("viewer/rig.gd")).new()
	if not rig.bind(model):
		model.free()
		return false
	# Leave all 24 native bodies, collisions, seat markers and wheel motion
	# active. Suppress earlier visual meshes at their parent nodes only.
	for car in game.cars:
		car.get_node("FleetVisual").hide()
		for hub in car._art.hubs:
			hub.hide()
	chassis.add_child(model)
	# LR-127 datum is midway between axles. The model origin is midway
	# between bumpers, 37 mm ahead of the axle midpoint.
	model.position = chassis.get_visual_datum_local_m() - Vector3(0,0,.037)
	rig.paint(game.rows[0].paint)
	camera = Camera3D.new()
	model.add_child(camera)
	camera.near = .018
	camera.far = 280
	camera.make_current()
	var sun: DirectionalLight3D = game.find_children("*","DirectionalLight3D",true,false)[0]
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 1.1
	sun.shadow_bias = .08
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 16
	sun.rotation_degrees = Vector3(-45,40,0)
	sun.light_color = Color("fff4df")
	var env: Environment = game.find_children("*","WorldEnvironment",true,false)[0].environment
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = .50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	# Limit specular reflection on the native test slab in direct sun.
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("383a40")
	asphalt.roughness = .91
	asphalt.metallic_specular = .16
	var slab: MeshInstance3D = game.find_children("*","StaticBody3D",true,false)[0].find_children("*","MeshInstance3D",true,false)[0]
	slab.material_override = asphalt
	hud = Label.new()
	game.hud.hide()
	game.hud.get_parent().add_child(hud)
	hud.add_theme_color_override("font_outline_color",Color("223344"))
	hud.add_theme_constant_override("outline_size",5)
	hud.add_theme_font_size_override("font_size", 16)
	hud.position = Vector2(20,15)
	return true

func frame_camera(t: int) -> void:
	var eye: Vector3
	var target: Vector3
	if t < 180:
		# Approach from the left rear quarter to clear the open driver's door.
		var approach := smoothstep(24.0, 106.0, t)
		var enter := smoothstep(96.0, 156.0, t)
		eye = Vector3(-5.4,1.8,3.1).lerp(Vector3(-1.62,1.12,.03), approach).lerp(EYE, enter)
		target = Vector3(0,.77,0).lerp(Vector3(-.24,.82,-.35), approach).lerp(Vector3(-.36,.96,-.65), enter)
		camera.fov = lerpf(25,65,approach)
	elif t < 260:
		eye = EYE
		target = Vector3(-.36,.96,-.65)
		camera.fov = 65
	elif t < 480:
		eye = Vector3(-4.9,1.65,5.1).lerp(Vector3(-6.8,1.17,1.1),smoothstep(260.0,480.0,t))
		target = Vector3(0,.7,0)
		camera.fov = 24
	else:
		eye = Vector3(-2.3,.50,-1.65)
		target = Vector3(-.76,.41,-1.266)
		camera.fov = 39
	camera.position = eye
	camera.look_at(model.to_global(target))

func sync_instruments(t: int, reading: Dictionary, telemetry: Dictionary, front_travel: float) -> bool:
	var gap := smoothstep(18.0, 75.0, t) - smoothstep(144.0, 180.0, t)
	rig.panel("DoorFL", gap)
	for i in 4:
		var hub: Node3D = chassis._art.hubs[i]
		var roll: Node3D = chassis._art.rolls[i]
		var displacement: float = hub.position.y - model.position.y - .30
		rig.wheel(WHEELS[i], displacement, hub.rotation.y, roll.rotation.x)
		# The GLB must follow the native center to within half a millimetre.
		if hub.global_position.distance_to(rig.parts[WHEELS[i]].global_position) > .0005:
			push_error("Suspension mismatch on " + WHEELS[i])
			return false
	var kmh: float = Vector2(chassis.linear_velocity.x, chassis.linear_velocity.z).length() * 3.6
	var stick := Vector2.ZERO
	if reading.gear > 0:
		stick = Vector2(floorf((reading.gear - 1) / 2.0)-1,1 if reading.gear % 2 else -1)
	rig.cockpit(rad_to_deg(telemetry.steering_center_rad)*15,kmh,reading.engine_rpm,reading.fuel_ml/52000.0,.5,stick)
	rig.lamps(false,t >= BRAKE_TICK)
	var action := "Virtual seat occupied" if game.seat.occupied() == chassis else "Approach"
	hud.text = "OROM   /   LR-127   ·   %s\n%4.1f km/h      %4.0f rpm      Gear %d      FL travel  %+.1f mm" % [
		action, absf(kmh), reading.engine_rpm, reading.gear, front_travel]
	return true

func record() -> void:
	var args := OS.get_cmdline_user_args()
	baseline = args.size() == 3 and args[2] == "--baseline"
	if (not baseline and args.size() != 2) or DisplayServer.get_name() == "headless" or Engine.physics_ticks_per_second != 60:
		quit(2)
		return
	output = args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	root.size = Vector2i(960,540)
	RenderingServer.set_render_loop_enabled(false)
	game = Demo.instantiate()
	root.add_child(game)
	for i in 145:
		await physics_frame
	if not mount(args[0]):
		push_error("Failed to mount Astra into the detached LR-127 yard")
		quit(2)
		return
	var trace := FileAccess.open(output.path_join("drive.csv"),FileAccess.WRITE)
	if not trace:
		quit(2)
		return
	trace.store_line("tick,sample,virtual_seat,speed_mps,rpm,gear,front_left_travel_mm,applied_nm,contacts")
	for t in END_TICK:
		match t:
			87: press(KEY_E,true)
			92: press(KEY_E,false)
			DRIVE_TICK: press(KEY_W,true)
			310: press(KEY_A,true)
			318: press(KEY_A,false)
			BRAKE_TICK:
				press(KEY_W,false)
				press(KEY_SPACE,true)
		await process_frame
		var reading: Dictionary = game.adapter.observe(chassis)
		var seated: bool = game.seat.occupied() == chassis
		if (t >= 92 and not seated) or not reading.hold.is_empty() or reading.hull_contacts != 0:
			push_error("LR-127 gate failed at tick %d: %s" % [t,game.reason])
			quit(1)
			return
		# Sample after the game updates native steering and hub travel.
		await create_timer(0).timeout
		var travel: float = 1000 * (chassis._art.hubs[0].position.y - chassis.get_visual_datum_local_m().y - .30)
		min_travel = minf(min_travel,travel)
		max_travel = maxf(max_travel,travel)
		peak_speed = maxf(peak_speed,Vector2(chassis.linear_velocity.x, chassis.linear_velocity.z).length() * 3.6)
		peak_gear = maxi(peak_gear,reading.gear)
		if not baseline and not sync_instruments(t,reading,chassis.get_telemetry(),travel):
			quit(1)
			return
		trace.store_line("%d,%d,%d,%.6f,%.3f,%d,%.5f,%.3f,%d" % [
			t,reading.sample,int(seated),reading.forward_speed_m_s,reading.engine_rpm,
			reading.gear,travel,reading.applied_total_wheel_nm,reading.contact_count])
		if not baseline and t % 4 == 0:
			frame_camera(t)
			RenderingServer.force_draw()
			var image := root.get_texture().get_image()
			if image == null or image.is_empty() or image.save_png(output.path_join("frame-%04d.png" % (t/4))) != OK:
				quit(1)
				return
	trace.close()
	press(KEY_SPACE,false)
	game.queue_free()
	await process_frame
	print("Peak km/h ",peak_speed,", gear ",peak_gear,", FL travel range (mm) ",min_travel," to ",max_travel)
	quit(0 if peak_speed > 30 and peak_gear >= 2 and max_travel - min_travel > 5 else 1)
