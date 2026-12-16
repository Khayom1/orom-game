extends SceneTree
## LR-048 isolated physics and Main entry gate; no fleet count, no real peer.
const Main = preload("res://game/main.tscn")
const Pickup = preload("res://game/rural_pickup.gd")
const Truck = preload("res://game/light_truck.gd")
const DATA := {"id":"qa_truck","owner":"qa_driver","home":"qa_service"}
var game: Node3D
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Engine.max_fps = 0
	root.size = Vector2i(1280,720)
	await comparison()
	await gameplay()
	print("LIGHT_TRUCK ",checks-failures,"/",checks)
	quit(0 if failures==0 and checks>=30 else 1)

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

func manifest() -> Array:
	var items: Array = []
	for i in 6:
		items.append({"item_id":"fixture_"+str(i),"slot":i,"mass_kg":125.0,"label":"Сабзавот"})
	return items

func budget(car: RigidBody3D) -> void:
	var triangles := 0
	var surfaces := 0
	var valid := true
	for part in car.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null: continue
		triangles += part.mesh.get_faces().size()/3
		surfaces += part.mesh.get_surface_count()
		for i in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_NORMAL]!=null:
				for n in arrays[Mesh.ARRAY_NORMAL]:
					if not n.is_finite() or absf(n.length_squared()-1.0)>.025: valid = false
	var cargo_tris: int = car._cargo_mesh.get_faces().size()/3*car._cargo_view.multimesh.visible_instance_count
	check("Near geometry including mounted boxes",triangles>4000 and cargo_tris>600 and triangles+cargo_tris<18000 and surfaces+1<=42,[triangles,cargo_tris,surfaces+1])
	check("Unit normals and bounded cockpit visibility",valid and car.art.get_node("TruckCockpit").visibility_range_end==35)
	var front: Mesh = car.wheels[0].get_child(0).mesh
	var rear: Mesh = car.wheels[2].get_child(0).mesh
	check("Single steer tires and twin rear wheels",front!=rear and rear==car.wheels[3].get_child(0).mesh and rear.get_aabb().size.x>front.get_aabb().size.x+.16)
	var cab := car.art.get_node("ForwardCab") as MeshInstance3D
	var deck := car.art.get_node("PlatformAndRails") as MeshInstance3D
	check("Forward cab and separate platform",cab.get_aabb().end.z<.10 and deck.get_aabb().end.z>2.42 and car.doors[5].position.z>2.46,[cab.get_aabb().end,deck.get_aabb().end])
	check("Six moving panels with no new audio voices",car.doors.size()==6 and car.find_children("*","AudioStreamPlayer3D",true,false).size()==3)

func comparison() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(65,1,230)
	floor_body.add_child(shape)
	floor_body.position = Vector3(0,9.5,125)
	stage.add_child(floor_body)
	var empty := Truck.new()
	var loaded := Truck.new()
	var pickup := Pickup.new()
	var cars := [empty,loaded,pickup]
	for i in cars.size():
		var car: RigidBody3D = cars[i]
		car.configure_owned({"id":"fixture_"+str(i),"home":"ref","owner":"ref"},func(_x: float,_z: float)->float:return 10.0)
		car.position = Vector3(i*8-8,10.66,180)
		car.audio_enabled = false
		stage.add_child(car)
		car.set_observer(car.position)
	check("Secure payload accepted",loaded.restore_cargo_manifest(manifest()))
	await frames(154)
	budget(loaded)
	check("Loaded posture and four contact patches",loaded.wheel_contacts.count(true)==4 and loaded.compression[2]>empty.compression[2]+.031,[empty.compression,loaded.compression])
	check("Distinct mass, centroid, inertia and axle geometry",loaded.mass==2900 and empty.mass==2150 and loaded.center_of_mass.z>empty.center_of_mass.z+.30 and loaded.inertia.x>empty.inertia.x and loaded.telemetry().wheelbase_m!=pickup.telemetry().wheelbase_m,[loaded.center_of_mass,empty.center_of_mass,loaded.inertia])
	check("Ownership and telemetry type",loaded.ownership_info().vehicle_kind=="light_truck" and loaded.telemetry().vehicle_kind=="light_truck" and loaded.get_meta("vehicle_kind")=="light_truck")
	var prior := loaded.cargo_manifest()
	var bad := manifest()
	bad[1].mass_kg = 126
	check("Overload rejected atomically",not loaded.restore_cargo_manifest(bad) and loaded.cargo_manifest()==prior and loaded.mass==2900)
	bad = manifest()
	bad[0].slot = 2
	check("Duplicate slot rejected",not loaded.restore_cargo_manifest(bad) and loaded.cargo_manifest()==prior)
	bad = manifest()
	bad[4].mass_kg = NAN
	check("Non-finite load rejected",not loaded.restore_cargo_manifest(bad) and loaded.cargo_manifest()==prior)
	var replica := Truck.new()
	replica.configure_owned(DATA,Callable())
	replica.audio_enabled = false
	stage.add_child(replica)
	replica.set_network_authority(false)
	var snapshot := loaded.get_network_state()
	snapshot.transform[9] = 16.0 # keep the local replica out of the test lane
	replica.apply_network_state(snapshot)
	await frames(3)
	check("Host manifest rebuilds on isolated replica",replica.cargo_manifest()==prior and replica.mass==loaded.mass and replica._cargo_view.multimesh.visible_instance_count==6)
	replica.queue_free()
	await frames(6)
	empty.set_observer(Vector3.ZERO)
	await frames(145)
	check("Settled idle hibernation",empty.freeze and empty._hibernating)
	empty.set_observer(empty.position)
	await frames(7)
	check("Observer wakes truck",not empty.freeze and not empty._hibernating)
	# Bench driver flag only for the three matched flat-road trials.
	for car in cars:
		car.engine_running = true
		car.allow_unoccupied_input = true
		car.set_drive_input(1,0,0)
	await frames(163)
	check("Payload costs acceleration",empty.speed_mps>loaded.speed_mps+.7 and loaded.speed_mps>2.65 and absf(pickup.speed_mps-loaded.speed_mps)>.5,[empty.speed_mps,loaded.speed_mps,pickup.speed_mps])
	var mark := loaded.position
	var initial_speed := loaded.speed_mps
	for car in cars: car.set_drive_input(0,0,1)
	await frames(120)
	var braking_m := loaded.position.distance_to(mark)
	check("Full stop without instant velocity overwrite",braking_m>.35 and braking_m<5.7 and loaded.movement_speed()<.09 and loaded.wheel_contacts.count(true)==4,[initial_speed,braking_m,loaded.movement_speed()])
	loaded.set_weather(.90,.82)
	var before := loaded.global_basis.z
	loaded.set_drive_input(.93,.53,0)
	await frames(151)
	check("Wet loaded turning with grip",before.angle_to(loaded.global_basis.z)>.09 and loaded.global_basis.y.dot(Vector3.UP)>.94 and loaded.wheel_contacts.count(true)==4,[before.angle_to(loaded.global_basis.z),loaded.speed_mps])
	loaded.set_drive_input(-1,0,0)
	await frames(347)
	check("Opposite-pedal stop and low reverse",loaded.speed_mps< -1.5 and loaded.speed_mps> -3.91,loaded.speed_mps)
	stage.queue_free()
	await frames(8)

func aim(truck: RigidBody3D, index: int, relative: Vector3) -> void:
	var at: Vector3 = truck.global_transform*relative
	at.y = game._shore_height(at.x,at.z)+.045
	game.player.global_position = at
	game.player.reset_motion()
	game.player.first_person = true
	await frames(18)
	var d: Vector3 = truck.doors[index].interaction_point()-game.player.camera.global_position
	game.player.yaw = atan2(-d.x,-d.z)
	game.player.pitch = clampf(asin(d.normalized().y),-1.18,.68)
	await frames(15)
	game.interaction.capture_context_target()
	check("Context picks panel "+str(index),game.interaction.target==truck.doors[index],game.interaction.action)

func gameplay() -> void:
	game = Main.instantiate()
	game.inspection = true
	root.add_child(game)
	await frames(39)
	var product: Node = game.products
	# Test-only offline hookup, no shipping catalog or saved state mutation.
	var truck := Truck.new()
	truck.configure_owned(DATA,game._shore_height,game.climate)
	truck.position = Vector3(24,game._shore_height(24,12.5)+.66,12.5)
	truck.rotation.y = -PI*.5
	truck.audio_enabled = false
	game.add_child(truck)
	truck.set_meta("fleet_index",product.fleet.size())
	product.fleet.append(truck)
	truck.board_requested.connect(product._board_requested.bind(truck))
	truck.exit_requested.connect(product._exit_requested)
	truck.wildlife_disturbed.connect(game.life.notify_birds)
	await frames(122)
	check("Private user denied",not truck.can_guest_board(game.player) and not truck.board(game.player,0))
	truck.set_guest_access(true)
	check("Gate closed, no load change",not truck.set_cargo_manifest(manifest(),game.player) and truck.cargo_manifest().is_empty())
	await aim(truck,5,Vector3(0,0,3.91))
	game.interaction.execute(&"door_open")
	await frames(73)
	check("Drop gate down before loading",truck.doors[5].fraction>.99 and truck.doors[5].leaf.basis.y.z>.97,truck.doors[5].fraction)
	check("No anonymous actions",not truck.set_cargo_manifest(manifest()))
	check("Authorized rear loading at rest",truck.set_cargo_manifest(manifest(),game.player) and truck.mass==2900 and truck._cargo_view.multimesh.visible_instance_count==6)
	await frames(6)
	check("Payload collisions present",truck._cargo_colliders.size()==6 and truck._cargo_colliders.all(func(c):return not c.disabled))
	check("Unload releases mass",truck.set_cargo_manifest([],game.player) and truck.mass==2150)
	await frames(5)
	check("Unused colliders disabled",truck._cargo_colliders.size()==6 and truck._cargo_colliders.all(func(c):return c.disabled))
	check("Reload reuses bounded pool",truck.set_cargo_manifest(manifest(),game.player) and truck._cargo_colliders.size()==6)
	await aim(truck,5,Vector3(0,0,3.95))
	game.interaction.execute(&"door_close")
	await frames(71)
	check("Closed tailgate",truck.doors[5].fraction<.001)
	await aim(truck,0,Vector3(-1.836,0,-1.515))
	product.handle_action(&"vehicle_enter")
	await frames(160)
	check("Real driver boarded without bench flag",product.vehicle==truck and product.seat==0 and truck.seat_of(game.player)==0 and not product.transition and not truck.allow_unoccupied_input,[product.seat,truck.doors[0].fraction])
	if product.seat==0 and product.vehicle==truck:
		var grip := truck.steering_grip_frame().origin
		check("Cab-over grip and eye placement",grip.distance_to(truck.steering_wheel.global_position)<.002 and truck.camera_transform(true).origin.y>grip.y+.18)
		truck.audio_enabled = true
		truck.toggle_lights()
		var start := truck.global_position
		key(KEY_W,true)
		await frames(152)
		key(KEY_W,false)
		check("Main loaded W departure",truck.global_position.x>start.x+3.0 and truck.movement_speed()>2 and truck.wheel_contacts.count(true)==4,[start.distance_to(truck.global_position),truck.movement_speed()])
		check("Engine under load",truck.engine_sound.playing and truck.engine_sound.pitch_scale<truck.engine_rpm/1280.0,[truck.engine_sound.pitch_scale,truck.engine_rpm])
		check("Moving unload and exit refused",not truck.set_cargo_manifest([],game.player) and not truck.request_exit(game.player))
		key(KEY_SPACE,true)
		await frames(125)
		check("Proper stop and working lights",truck.headlights[0].visible and truck.movement_speed()<.1 and truck.brake_material.emission_energy_multiplier>1,truck.movement_speed())
		key(KEY_SPACE,false)
		product.handle_action(&"exit_vehicle")
		await frames(99)
		check("Exit beside cab, cargo retained",product.seat==-1 and truck.occupants.is_empty() and truck.cargo_mass_kg==750 and absf(truck.to_local(game.player.global_position).z+1.69)<.45,truck.to_local(game.player.global_position))
	game.queue_free()
	await frames(8)
