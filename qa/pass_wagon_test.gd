extends SceneTree
## Production entry path + matched low-overhang clearance on a closed fixture.
const Scene = preload("res://game/main.tscn")
const Owned = preload("res://game/village_vehicle.gd")
const Layout = preload("res://game/village_layout.gd")
var checks: Array[Dictionary] = []
var samples: Array[Dictionary] = []
var game: Node3D

func _initialize() -> void: _run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func check(label: String, ok: bool, data: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"data":data})
	print(("PASS " if ok else "FAIL ")+label+" "+str(data))

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func stand(at: Vector3) -> void:
	game.player.global_position = at
	game.player.reset_motion()
	await frames(20)

func _run() -> void:
	Engine.max_fps = 0
	root.size = Vector2i(1280,720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	await frames(40)
	var product: Node = game.products
	var fleet: Array = product.fleet
	check("Stable fleet IDs",fleet.map(func(c):return c.get_meta("vehicle_id"))==["beach","family_01_car","family_03_car","bogiston_pickup"])
	var car: RigidBody3D = fleet[2]
	check("Two unconverted Sarbands, separate pass wagon and Dehqon",fleet[0].mass==2600 and fleet[1].mass==2600 and car.mass==2830 and car.get_meta("vehicle_kind","")=="pass_wagon" and fleet[3].has_method("cargo_manifest"))
	var locker := car.get_node_or_null("PassLocker") as MeshInstance3D
	var kit := car.get_node_or_null("PassStitching") as MeshInstance3D
	if locker==null or kit==null:
		check("Both model batches present",false)
		await finish()
		return
	var tris := 0
	var valid := true
	for part in [locker,kit]:
		var arrays: Array = part.mesh.surface_get_arrays(0)
		tris += part.mesh.surface_get_array_len(0)/3
		valid = valid and part.mesh.get_surface_count()==1
		for n in arrays[Mesh.ARRAY_NORMAL]: valid = valid and n.is_normalized()
	check("Two bounded opaque batches; no new audio players or active lights",valid and tris<1000 and locker.visibility_range_end==105 and kit.visibility_range_end==38 and kit.material_override==locker.material_override and car.find_children("*","AudioStreamPlayer3D",true,false).size()==3 and car.headlights.size()==2,tris)
	check("Roof and rear load shift COM and all principal moments",car.center_of_mass.y>fleet[1].center_of_mass.y and car.center_of_mass.z>fleet[1].center_of_mass.z and car.inertia.x>5700 and car.inertia.y>6500 and car.inertia.z>1900,[car.center_of_mass,car.inertia])
	for person in game.village.humans: person.set_physics_process(false)
	game.village.set_process(false)
	check("No private seat grant merely from map identity",not car.can_guest_board(game.player) and not car.guest_access)
	var owner: Node3D = product._owner_by_id("bahrom")
	await stand(owner.global_position+Vector3(0,0,2.15))
	game.player.first_person = true
	await frames(3)
	var d: Vector3 = owner.global_position+Vector3.UP*1.05-game.player.camera.global_position
	game.player.yaw = atan2(-d.x,-d.z)
	game.player.pitch = clampf(asin(d.normalized().y),-1.18,0.68)
	await frames(16)
	game.interaction.refresh_context()
	check("Owner is the real loan target",game.interaction.target==owner and game.interaction.action==&"borrow_vehicle")
	game._handle_action(&"borrow_vehicle")
	check("Loan belongs only to Bahrom",car.guest_access and not fleet[1].guest_access and not fleet[3].guest_access)
	var at: Vector3 = car.global_transform*Vector3(-1.7,0,0.1)
	at.y = game._shore_height(at.x,at.z)+0.045
	await stand(at)
	check("Door tap dispatches real board request",car.doors[0].use(game.player,&"vehicle_enter"))
	await frames(115)
	check("Driver enters selected body, without touching another seat",product.seat==0 and product.vehicle==car and car.seat_of(game.player)==0 and not product.transition and fleet[1].occupants.is_empty())
	if product.seat!=0:
		await finish()
		return
	car.audio_enabled = true
	var start := car.global_position
	key(KEY_W,true)
	await frames(118)
	var distance := start.distance_to(car.global_position)
	check("Actual controls power front departure",distance>3 and car.global_position.x>start.x and car.movement_speed()>2 and car.wheel_contacts.count(true)==4,[distance,car.telemetry()])
	check("Powered engine uses lower loop pitch",car.engine_sound.playing and is_equal_approx(car.engine_sound.pitch_scale,clampf(car.engine_rpm/1230.0,0.62,3.2)),[car.engine_sound.pitch_scale,car.engine_rpm])
	check("Moving exit refused",not car.request_exit(game.player))
	key(KEY_W,false)
	key(KEY_SPACE,true)
	await frames(125)
	key(KEY_SPACE,false)
	check("Controlled stop",car.movement_speed()<0.12 and not car.freeze,car.telemetry())
	product.handle_action(&"exit_vehicle")
	await frames(85)
	check("Ordinary exit clears seat",product.seat==-1 and not product.transition and car.occupants.is_empty())
	var saved: Dictionary = game.world_save.capture_state()
	check("Existing offline save schema remains valid",game.world_save._valid(saved) and saved.cars[2].access and saved.cars[2].id=="family_03_car" and not saved.cars[2].has("cargo"))
	game.queue_free()
	await frames(6)
	await fixture()
	await wet_curve()
	await finish()

func box(world: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	world.add_child(body)

func fixture() -> void:
	var world := Node3D.new()
	root.add_child(world)
	box(world,Vector3(0,9.5,154),Vector3(80,1,120))
	# Both lanes see the same 40 mm ridge, then a 2.15 m overhead beam.
	box(world,Vector3(0,10.02,167),Vector3(20,0.04,1.3))
	box(world,Vector3(0,12.40,158),Vector3(20,0.5,0.6))
	var cars: Array[RigidBody3D] = []
	for i in 2:
		var car := Owned.new()
		car.configure_owned(Layout.PARKING[i],func(_x: float,_z: float)->float:return 10.0)
		car.position = Vector3(-4+i*8,10.68,174)
		car.audio_enabled = false
		world.add_child(car)
		car.set_observer(car.position)
		cars.append(car)
	await frames(160)
	check("Heavier wagon compresses rear springs further",cars[1].compression[2]>cars[0].compression[2]+0.01 and cars[1].wheel_contacts.count(true)==4,[cars[0].compression.duplicate(),cars[1].compression.duplicate()])
	var touched := false
	for car in cars:
		car.allow_unoccupied_input = true
		car.engine_running = true
		car.contact_monitor = true
		car.max_contacts_reported = 8
		car.set_drive_input(1,0,0)
	for i in 255:
		await physics_frame
		touched = touched or not cars[1].get_colliding_bodies().is_empty()
		if i%10==0:
			samples.append({"frame":i,"stock":cars[0].telemetry(),"wagon":cars[1].telemetry()})
		if i==110: check("Matched acceleration differs",cars[0].speed_mps>cars[1].speed_mps+0.2 and cars[1].speed_mps>1.0,[cars[0].speed_mps,cars[1].speed_mps])
	check("Stock clears overhead beam; high roof physically stops",touched and cars[0].position.z<155 and cars[1].position.z>157,[cars[0].position,cars[1].position])
	world.queue_free()
	await frames(5)

func wet_curve() -> void:
	var world := Node3D.new()
	root.add_child(world)
	box(world,Vector3(0,9.5,154),Vector3(180,1,180))
	var car := Owned.new()
	car.configure_owned(Layout.PARKING[1],func(_x: float,_z: float)->float:return 10.0)
	car.position = Vector3(0,10.68,174)
	car.audio_enabled = false
	world.add_child(car)
	car.set_observer(car.position)
	var dry := car.surface_grip(&"gravel")
	car.set_weather(1,1)
	await frames(150)
	car.allow_unoccupied_input = true
	car.engine_running = true
	car.set_drive_input(0.85,0,0)
	await frames(150)
	car.set_drive_input(0.65,0.6,0)
	await frames(120)
	check("Wet turn bends trajectory on four tyres",absf(car.rotation.y)>0.25 and car.global_basis.y.y>0.9 and car.wheel_contacts.count(true)==4 and car.surface_grip(&"gravel")<dry,[car.position,car.rotation.y,car.steering_angle,car.telemetry()])
	var snapshot := car.get_network_state()
	var replica := Owned.new()
	replica.configure_owned(Layout.PARKING[1],func(_x: float,_z: float)->float:return 10.0)
	replica.audio_enabled = false
	replica.position = Vector3(0,10.68,114)
	world.add_child(replica)
	replica.set_network_authority(false)
	# Place the replica outside the host lane. Reconcile a valid in-world
	# snapshot but remove it before the two identical bodies could collide.
	replica.apply_network_state(snapshot,1.0/60.0)
	check("Frozen non-authoritative peer reconstructs same conversion and steering",not replica.network_authority and replica.freeze and replica.mass==car.mass and replica._remote_valid and is_equal_approx(replica.steering_angle,car.steering_angle) and replica.compression==car.compression)
	replica.free()
	world.queue_free()
	await frames(5)

func finish() -> void:
	if is_instance_valid(game): game.queue_free()
	await frames(8)
	var passed := checks.all(func(c):return c.passed)
	var file := FileAccess.open("res://build/pass-wagon.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"samples":samples,"passed":passed,"engine":Engine.get_version_info().string,"hz":Engine.physics_ticks_per_second},"\t"))
	file.close()
	quit(0 if passed else 1)
