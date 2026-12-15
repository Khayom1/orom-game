extends SceneTree
## Two complete production worlds exchange real ENet packets while the car moves.
const Scene = preload("res://game/main.tscn")
var role := ""
var port := 0
var game: Node3D
var product: Node
var lan: Node
var car: RigidBody3D
var messages: Array[String] = []
var checks: Array[Dictionary] = []
var elapsed := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	call_deferred("run")

func check(passed: bool, label: String, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": passed, "detail": str(detail)})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))

func wait_for(condition: Callable, seconds := 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func stand_at_door(index: int) -> void:
	var point: Vector3 = car.global_transform * Vector3(-1.7 if index % 2 == 0 else 1.7, 0, 0.1 if index < 2 else 1.2)
	point.y = game._shore_height(point.x, point.z) + 0.045
	game.player.global_position = point
	game.player.reset_motion()
	await frames(18)

func say(target: int, text: String) -> void:
	var result: int = lan.send_message(target, text)
	if result != OK:
		check(false, "QA control message delivered: " + text, result)

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 100.0:
		push_error("Integrated LAN test timeout")
		quit(2)
	return false

func run() -> void:
	Engine.max_fps = 60
	root.size = Vector2i(1280, 720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	product = game.products
	lan = product.lan
	car = product.vehicle
	lan.chat_received.connect(func(message: Dictionary): messages.append(str(message.text)))
	await frames(30)
	check(game.initialized and product.phone != null and car.doors.size() == 6, "Complete main scene initialized")
	if role == "host":
		await host_run()
	else:
		await client_run()
	var passed := checks.all(func(row): return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build/product-lan")
	var result := {"role": role, "passed": passed, "checks": checks,
		"scope": "Two native Godot main-scene processes; host-authoritative physics and replica. Not physical Android Wi-Fi evidence."}
	var file := FileAccess.open("res://build/product-lan/" + role + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("OROM_PRODUCT_LAN_PEER_OK" if passed else "OROM_PRODUCT_LAN_PEER_FAILED")
	lan.leave()
	game.queue_free()
	await frames(3)
	quit(0 if passed else 1)

func panel_debug(actor: CharacterBody3D, panel: Node3D) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP*1.3, panel.interaction_point(), 1|16)
	query.exclude = [actor.get_rid()]
	var hit := game.get_world_3d().direct_space_state.intersect_ray(query)
	return {"actor":actor.global_position, "panel":panel.interaction_point(), "hit":str(hit), "speed":car.movement_speed()}

func exit_debug() -> Dictionary:
	return {"position":car.global_position,"velocity":car.movement_speed(),"safe":car.safe_exit_position(game.player,product.seat),"seat":product.seat,"transition":product.transition,"waiting":product._awaiting_exit,"owners":lan.seat_owners}

func host_run() -> void:
	check(lan.host("QA_HOST", port) == OK, "Host begins from production phone service")
	check(await wait_for(func(): return lan.peers.size() == 2, 15.0), "Client joins complete scene")
	if lan.peers.size() != 2:
		return
	var client := 0
	for id in lan.peers:
		if int(id) != 1:
			client = int(id)
	check(await wait_for(func(): return product.remote_guests.has(client)), "Host creates actual skinned remote guest")
	check(car.network_authority and not car.freeze, "Host remains sole physical vehicle authority")
	check(lan.metrics.world_wire_bytes > 0 and lan.metrics.world_wire_bytes <= lan.MAX_WORLD_BYTES+256 and (lan.metrics.world_wire_bytes <= lan.WORLD_DATAGRAM_BYTES or lan.metrics.reliable_worlds > 0), "Full production snapshot stays within validated transport budget", lan.metrics)
	game.climate.elapsed_seconds = 245.0
	game._update_climate(0.0)
	say(client, "QA_WORLD")
	check(await wait_for(func(): return messages.has("QA_WORLD_OK")), "Client confirms clock weather and NPC snapshot")
	say(client, "QA_OPEN_PANEL")
	check(await wait_for(func(): return car.doors[1].is_open), "Client's proximity-validated request opens host door", panel_debug(product.remote_guests[client], car.doors[1]))
	check(await wait_for(func(): return messages.has("QA_PANEL_OK")), "Opening hinge replicates to client")
	await stand_at_door(0)
	check(car.doors[0].use(game.player, &"vehicle_enter"), "Host deliberately requests driver entry")
	check(await wait_for(func(): return product.seat == 0 and not product.transition), "Driver animation and authoritative seat complete")
	say(client, "QA_BOARD")
	check(await wait_for(func(): return messages.has("QA_PASSENGER_READY")), "Remote passenger completes physical entry")
	check(lan.seat_owners.get(1, 0) == client and car.seat_of(product.remote_guests[client]) == 1, "Host renders client in the shared vehicle seat")
	var start: Vector3 = car.global_position
	say(client, "QA_DRIVE")
	key(KEY_W, true)
	await frames(100)
	key(KEY_W, false)
	check(car.global_position.distance_to(start) > 1.2 and car.linear_velocity.length() > 1.2,
		"Keyboard throttle moves real host rigid body", [car.global_position.distance_to(start), car.linear_velocity.length()])
	check(await wait_for(func(): return messages.has("QA_MOVING_OK"), 3.0), "Client observes motion and refuses moving exit")
	key(KEY_SPACE, true)
	await frames(120)
	key(KEY_SPACE, false)
	check(car.linear_velocity.length() < 1.2, "Host brake stops shared vehicle", car.linear_velocity.length())
	say(client, "QA_STOPPED")
	check(await wait_for(func(): return messages.has("QA_EXITED")), "Client completes exit only after authoritative release ACK")
	check(not lan.seat_owners.has(1) and car.seat_of(product.remote_guests[client]) == -1, "Host removes departed passenger occupancy")
	product.handle_action(&"exit_vehicle")
	print("EXIT_DEBUG ", exit_debug())
	check(await wait_for(func(): return product.seat == -1 and not product.transition), "Host returns to on-foot mode")
	say(client, "QA_PHONE")
	check(await wait_for(func(): return product.remote_states.get(client, {}).get("pose", "") == "phone"), "Phone action changes the other world's character pose")
	check(await wait_for(func(): return messages.has("QA_PHONE_OK")), "Client phone uses live LAN contacts and chat")
	say(client,"QA_SWIM")
	check(await wait_for(func():return messages.has("QA_SWIM_READY") and product.remote_guests[client].swim_motion.weight>.9,20.0),"Actual client shoreline entry reaches the host as swimming")
	var guest:CharacterBody3D=product.remote_guests[client]
	check(guest.swimming and guest.swim_motion.pitch>.7 and guest.collision_shape.global_basis.y.normalized().dot(guest.avatar.body.global_basis.y.normalized())>.9999,"Host replica inclines both the imported skin and real capsule")
	say(client,"QA_SWIM_TURN")
	check(await wait_for(func():return messages.has("QA_SWIM_TURNED") and absf(angle_difference(float(product.remote_states[client].yaw),PI*.5))<.24),"Actual swim heading crosses ENet independently of unchanged camera yaw",product.remote_states.get(client,{}))
	check(guest.collision_shape.global_basis.y.normalized().dot(guest.avatar.body.global_basis.y.normalized())>.9999,"Network turn preserves capsule and evaluated skin alignment")
	say(client,"QA_SWIM_RELEASE")
	check(await wait_for(func():return guest.swimming and Vector2(guest.velocity.x,guest.velocity.z).length()<.03 and guest.swim_motion.pitch<.10),"Released remote input returns to upright treading without a falling pose")
	say(client, "QA_LEAVE")
	check(await wait_for(func(): return lan.peers.size() == 1 and product.remote_guests.is_empty()), "Disconnect removes the actual remote scene actor")
	check(car.network_authority and game.life.humans[0].is_physics_processing(), "Host simulation remains alive after guest leaves")

func client_run() -> void:
	check(lan.join("127.0.0.1", "QA_CLIENT", port) == OK, "Client starts loopback connection")
	check(await wait_for(func(): return lan.state == "connected", 15.0), "Client receives live roster")
	if lan.state != "connected":
		return
	check(await wait_for(func(): return product.remote_guests.has(1)), "Client creates actual remote host actor")
	check(car.freeze and not car.network_authority and not game.life.humans[0].is_physics_processing(), "Replica suppresses conflicting car physics and NPC AI")
	check(await wait_for(func(): return messages.has("QA_WORLD") and game.climate.elapsed_seconds > 244.0), "World clock converges on host")
	check(await wait_for(func(): return game.climate.conditions.rain > 0.5 and absf(game.climate.elapsed_seconds - float(lan.world_state.get("clock", 0))) < 0.5),
		"Actual client weather is sampled from synchronized clock", [game.climate.conditions.rain, game.climate.elapsed_seconds])
	await frames(20)
	var residents: Array = product.world_target.get("residents", [])
	check(residents.size() == 6 and game.life.humans[0].global_position.distance_to(residents[0].position) < 0.5, "Resident actor follows host position")
	say(1, "QA_WORLD_OK")
	check(await wait_for(func(): return messages.has("QA_OPEN_PANEL")), "Door phase arrives")
	await stand_at_door(1)
	product._request_panel.rpc_id(1, "vehicle", 1)
	check(await wait_for(func(): return car.doors[1].is_open and car.doors[1].fraction > 0.12), "Host door state animates actual client hinge")
	say(1, "QA_PANEL_OK")
	check(await wait_for(func(): return messages.has("QA_BOARD")), "Shared vehicle boarding begins")
	await stand_at_door(1)
	check(car.doors[1].use(game.player, &"vehicle_enter"), "Passenger invokes real contextual door action")
	check(await wait_for(func(): return product.seat == 1 and not product.transition), "Client enters passenger mode after host grant")
	check(car.seat_of(product.remote_guests[1]) == 0 and game.controls.vehicle_mode and not game.controls.driver_controls,
		"Both characters occupy correct seats without passenger driving controls")
	say(1, "QA_PASSENGER_READY")
	check(await wait_for(func(): return messages.has("QA_DRIVE")), "Host starts driving phase")
	var start: Vector3 = car.global_position
	check(await wait_for(func(): return absf(car.speed_mps) > 1.25), "Replica receives actual driving velocity")
	product.handle_action(&"exit_vehicle")
	check(product.seat == 1 and not product.transition, "Moving replicated vehicle rejects exit before animation")
	say(1, "QA_MOVING_OK")
	check(await wait_for(func(): return messages.has("QA_STOPPED") and absf(car.speed_mps) < 1.2), "Stop propagates to replica")
	check(car.global_position.distance_to(start) > 1.2, "Replica travelled with host", car.global_position.distance_to(start))
	await frames(15)
	check(car.global_position.distance_to(car._remote_target.origin) < 0.5, "Vehicle interpolation converges without desync")
	product.handle_action(&"exit_vehicle")
	print("EXIT_DEBUG ", exit_debug())
	check(await wait_for(func(): return product.seat == -1 and not product._awaiting_exit), "Client release ACK restores on-foot mode")
	await frames(2)
	check(not game.player.collision_shape.disabled and not game.controls.vehicle_mode and not lan.seat_owners.has(1), "Passenger collision and HUD are restored")
	say(1, "QA_EXITED")
	check(await wait_for(func(): return messages.has("QA_PHONE")), "Phone phase arrives")
	product.handle_action(&"phone")
	await frames(35)
	check(product.phone.is_open and product.phone.hold_weight > 0.9, "Physical handset opens in actual client world")
	check(product.phone.contacts().any(func(row): return row.peer_id == 1 and row.online), "Phone contacts show real host")
	check(product.phone.send_message(1, "QA_PHONE_OK") == OK, "Phone application sends real LAN message")
	check(await wait_for(func():return messages.has("QA_SWIM")),"Host acknowledges phone pose and starts water phase")
	product.phone.put_away()
	await frames(30)
	# Like the existing door setup, this is a disclosed initial placement.
	# Entry, turning and treading below use only real movement input/physics.
	game.player.global_position=Vector3(0,game._shore_height(0,3)+.035,3)
	game.player.reset_motion();game.player.yaw=0
	await frames(10);key(KEY_W,true)
	check(await wait_for(func():return game.player.swimming and game.player.swim_motion.weight>.9 and game.player.velocity.z< -1.2,20.0),"Real forward input enters deep water in the connected client")
	say(1,"QA_SWIM_READY")
	check(await wait_for(func():return messages.has("QA_SWIM_TURN")),"Host requests lateral swimming phase")
	key(KEY_W,false);key(KEY_A,true);await frames(40)
	check(game.player.swimming and game.player.velocity.x< -1.2 and absf(game.player.yaw)<.001,"Lateral swim input rotates the body while preserving independent look yaw")
	say(1,"QA_SWIM_TURNED")
	check(await wait_for(func():return messages.has("QA_SWIM_RELEASE")),"Host observes actual swimmer heading before release")
	key(KEY_A,false)
	check(await wait_for(func(): return messages.has("QA_LEAVE")), "Host observes stopped treading before disconnect")
	lan.leave()
	await frames(15)
	check(car.network_authority and not car.freeze and game.life.humans[0].is_physics_processing() and product.remote_guests.is_empty(),
		"Leaving LAN restores standalone world simulation")
