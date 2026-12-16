extends SceneTree
## One closed comparison, then a QA-only placement in the real offline Main.
## This gate verifies a vehicle class; it is NOT a shipping population count.
const Main = preload("res://game/main.tscn")
const Stock = preload("res://game/village_vehicle.gd")
const Bus = preload("res://game/passenger_minibus.gd")
const DATA := {"id":"qa_coach","owner":"qa_owner","home":"qa_home"}
var game: Node3D
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Engine.max_fps = 0
	root.size = Vector2i(1280,720)
	await comparison()
	await gameplay()
	print("PASSENGER_MINIBUS ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)

func frames(n: int) -> void:
	for i in n: await physics_frame

func check(label: String, ok: bool, data: Variant="") -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ")+label+" "+str(data))

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func box(world: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	world.add_child(body)
	return body

func art_budget(bus: RigidBody3D) -> void:
	var triangles := 0
	var surfaces := 0
	var cabinet := false
	var valid := true
	for part in bus.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null: continue
		triangles += part.mesh.get_faces().size()/3
		surfaces += part.mesh.get_surface_count()
		if part.name=="CoachCabin": cabinet = part.visibility_range_end==38
		for i in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_NORMAL]!=null:
				for n in arrays[Mesh.ARRAY_NORMAL]:
					if not n.is_finite() or absf(n.length_squared()-1.0)>.025: valid = false
	check("Bounded near mesh and cabin LOD",triangles>5000 and triangles<20000 and surfaces<=42 and cabinet,[triangles,surfaces])
	check("Finite unit normals",valid)
	check("Shared rotating wheel mesh",bus.wheels.size()==4 and bus.wheels.all(func(w): return w.get_child(0).mesh==bus.wheels[0].get_child(0).mesh))
	check("Six assemblies, two lamps, no extra voices",bus.doors.size()==6 and bus.headlights.size()==2 and bus.find_children("*","AudioStreamPlayer3D",true,false).size()==3)
	var shell := bus.art.get_node("MinibusShell") as MeshInstance3D
	var size := shell.get_aabb().size
	check("Long high-roof coach, restrained paint",size.z>5.22 and size.y>1.93 and size.x>2.0 and bus.paint_color==Color("e4e7e3"),size)

func comparison() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	box(stage,Vector3(0,9.5,126),Vector3(42,1,230))
	var bus := Bus.new()
	var suv := Stock.new()
	bus.configure_owned(DATA,func(_x: float,_z: float)->float:return 10.0)
	suv.configure_owned({"id":"ref","home":"ref","owner":"ref"},func(_x: float,_z: float)->float:return 10.0)
	for car in [bus,suv]:
		car.position = Vector3(4 if car==bus else -4,10.7,175)
		car.audio_enabled = false
		stage.add_child(car)
		car.set_observer(car.position)
	await frames(165)
	art_budget(bus)
	check("Loaded stance and four patches",bus.mass>3100 and bus.wheel_contacts.count(true)==4 and bus.compression[2]>suv.compression[2]+.025,[bus.compression.duplicate(),suv.compression.duplicate()])
	bus.set_observer(Vector3.ZERO)
	await frames(140)
	check("Settled distant vehicle sleeps",bus.freeze and bus._hibernating)
	bus.set_observer(bus.position)
	await frames(8)
	check("Nearby wake",not bus.freeze and not bus._hibernating)
	var sliding: Node3D = bus.doors[3]
	var post := box(stage,bus.global_transform*Vector3(1.187,.66,1.749),Vector3(.11,1,.11))
	sliding.set_open(true)
	await frames(82)
	check("Slider stops at post",sliding.obstructed and sliding.fraction>.22 and sliding.fraction<.98,sliding.fraction)
	post.queue_free()
	await frames(67)
	check("Panel and collider follow guide",sliding.fraction>.999 and sliding.leaf.position.z>1.0 and sliding.leaf.position.x>.16 and sliding.collider.get_parent()==sliding.leaf,sliding.leaf.position)
	var snap := bus.get_network_state()
	sliding.set_open(false)
	await frames(75)
	bus.set_network_authority(false)
	bus.apply_network_state(snap)
	await frames(5)
	check("Snapshot restores slide without hinge rotation",sliding.fraction>.999 and sliding.leaf.position.z>1.0 and sliding.leaf.basis.is_equal_approx(Basis.IDENTITY))
	bus.set_network_authority(true)
	# Bench driver flags are used only in this isolated comparative fixture.
	bus.engine_running = true
	bus.allow_unoccupied_input = true
	bus.set_drive_input(1,0,0)
	var mark := bus.position
	await frames(65)
	check("Open door prevents launch",bus.interlocked and bus.position.distance_to(mark)<.07,bus.position.distance_to(mark))
	bus.set_drive_input(0,0,1)
	sliding.set_open(false)
	await frames(80)
	for car in [bus,suv]:
		car.engine_running = true
		car.allow_unoccupied_input = true
		car.set_drive_input(1,0,0)
	await frames(160)
	check("Matched departure, slower coach",not bus.interlocked and bus.speed_mps>2.0 and bus.speed_mps<suv.speed_mps*.85 and bus.wheel_contacts.count(true)==4,[bus.speed_mps,suv.speed_mps])
	for car in [bus,suv]: car.set_drive_input(0,0,1)
	await frames(147)
	check("Controlled brake then standstill",bus.movement_speed()<.1 and suv.movement_speed()<.1,[bus.movement_speed(),suv.movement_speed()])
	bus.set_drive_input(-1,0,0)
	await frames(220)
	check("Limited reverse on wettable tyres",bus.speed_mps< -2 and bus.speed_mps>= -4.04,bus.speed_mps)
	stage.queue_free()
	await frames(6)

func focus(bus: RigidBody3D, index: int, relative: Vector3) -> void:
	var at: Vector3 = bus.global_transform*relative
	at.y = game._shore_height(at.x,at.z)+.045
	game.player.global_position = at
	game.player.reset_motion()
	game.player.first_person = true
	await frames(22)
	var d: Vector3 = bus.doors[index].interaction_point()-game.player.camera.global_position
	game.player.yaw = atan2(-d.x,-d.z)
	game.player.pitch = clampf(asin(d.normalized().y),-1.18,.68)
	await frames(16)
	game.interaction.capture_context_target()
	check("Real context picks door "+str(index),game.interaction.pinned_mechanism==bus.doors[index],game.interaction.action)

func gameplay() -> void:
	game = Main.instantiate()
	game.inspection = true
	root.add_child(game)
	await frames(42)
	var product: Node = game.products
	# Temporary offline fixture, no alteration to shipping fleet, save or LAN.
	var bus := Bus.new()
	bus.configure_owned(DATA,game._shore_height,game.climate)
	bus.position = Vector3(24,game._shore_height(24,12.5)+.66,12.5)
	bus.rotation.y = -PI*.5
	bus.audio_enabled = false
	game.add_child(bus)
	bus.set_meta("fleet_index",product.fleet.size())
	product.fleet.append(bus)
	bus.board_requested.connect(product._board_requested.bind(bus))
	bus.exit_requested.connect(product._exit_requested)
	bus.wildlife_disturbed.connect(game.life.notify_birds)
	await frames(128)
	check("Owned and initially locked",bus.get_meta("vehicle_kind")=="minibus" and not bus.can_guest_board(game.player) and not bus.board(game.player,0))
	bus.set_guest_access(true)
	await focus(bus,0,Vector3(-1.85,0,-.117))
	product.handle_action(&"vehicle_enter")
	await frames(156)
	check("Driver boards with no bench controls",product.vehicle==bus and product.seat==0 and bus.seat_of(game.player)==0 and not product.transition and not bus.allow_unoccupied_input and bus.doors[0].fraction<.002,[product.seat,bus.doors[0].fraction])
	if product.seat==0 and product.vehicle==bus:
		var grip := bus.steering_grip_frame().origin
		check("Hand grip and raised cabin",grip.distance_to(bus.steering_wheel.global_position)<.002 and bus.camera_transform(true).origin.y>grip.y+.18)
		bus.audio_enabled = true
		bus.toggle_lights()
		bus.toggle_wipers()
		var start := bus.global_position
		key(KEY_W,true)
		await frames(147)
		key(KEY_W,false)
		check("Main W departure",bus.global_position.x>start.x+3.0 and bus.movement_speed()>2 and bus.wheel_contacts.count(true)==4,[start.distance_to(bus.global_position),bus.movement_speed()])
		check("Engine voicing tracks actual RPM",bus.engine_sound.playing and is_equal_approx(bus.engine_sound.pitch_scale,clampf(bus.engine_rpm/1380.0,.57,2.72)),[bus.engine_sound.pitch_scale,bus.engine_rpm])
		check("Real headlamps and moving wipers",bus.headlights[0].visible and bus.headlights_material.emission_energy_multiplier>1 and absf(bus.wiper_nodes[0].rotation.z)>.01)
		check("Moving exit refused",not bus.request_exit(game.player))
		key(KEY_SPACE,true)
		await frames(124)
		check("Stopped and red brake lamps",bus.movement_speed()<.1 and bus.brake_material.emission_energy_multiplier>1,bus.movement_speed())
		key(KEY_SPACE,false)
		product.handle_action(&"exit_vehicle")
		await frames(104)
		check("Driver exits",product.seat==-1 and not product.transition and bus.occupants.is_empty())
		await focus(bus,3,Vector3(1.914,0,.349))
		product.handle_action(&"vehicle_enter")
		await frames(64)
		check("Rear passenger uses moving slider",bus.doors[3].leaf.position.z>.70,bus.doors[3].fraction)
		await frames(125)
		check("Rear seat, engine remains off",product.seat==3 and bus.seat_of(game.player)==3 and not bus.engine_running and bus.doors[3].fraction<.002,[product.seat,bus.doors[3].fraction])
		product.handle_action(&"exit_vehicle")
		await frames(115)
		check("Passenger exits",product.seat==-1 and bus.occupants.is_empty())
	game.queue_free()
	await frames(8)
