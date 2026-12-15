extends SceneTree
## Exercised by tools/test_lan.py in three independent native Godot processes.
const LAN = preload("res://game/lan_session.gd")
var service: Node
var role := ""
var port := 0
var token := ""
var failures: Array[String] = []
var checks := 0
var phase := 0
var messages: Array[Dictionary] = []
var voices: Array[PackedByteArray] = []
var seats: Array[Dictionary] = []
var controls: Array[Dictionary] = []
var disconnected := false
var elapsed := 0.0
var drive_mode := 0
var last_forged_drive := -1000

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	token = args[2]
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error("LAN " + role + ": " + label)

func wait_for(condition: Callable, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()

func has_message(text: String) -> bool:
	return messages.any(func(message: Dictionary) -> bool: return message.get("text", "") == text)

func other_id(name: String) -> int:
	for row in service.list_contacts():
		if row.name == name and row.online:
			return int(row.peer_id)
	return 0

func phase_at_least(value: int) -> bool:
	return int(service.world_state.get("phase", 0)) >= value

func report() -> void:
	var result := {"role": role, "checks": checks, "failures": failures,
		"metrics": service.metrics.duplicate(), "messages": messages.size(), "voice_packets": voices.size()}
	DirAccess.make_dir_recursive_absolute("res://build/lan")
	var file := FileAccess.open("res://build/lan/" + role + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print("OROM_LAN_PEER_RESULT ", JSON.stringify(result))
	print("OROM_LAN_PEER_OK" if failures.is_empty() else "OROM_LAN_PEER_FAILED")
	service.leave()
	service.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	service = LAN.new()
	service.name = "LAN"
	service.storage_path = "user://OROM-qa-lan-" + token + "-" + role + ".json"
	root.add_child(service)
	service.chat_received.connect(func(message: Dictionary): messages.append(message))
	service.voice_packet_received.connect(func(_id: int, pcm: PackedByteArray): voices.append(pcm))
	service.seat_result.connect(func(id: int, seat: int, accepted: bool, reason: String):
		seats.append({"id": id, "seat": seat, "accepted": accepted, "reason": reason}))
	service.vehicle_control_received.connect(func(id: int, throttle: float, steering: float, brake: float):
		controls.append({"id": id, "throttle": throttle, "steering": steering, "brake": brake}))
	service.status_changed.connect(func(status: String, _detail: String):
		if status == "error": disconnected = true)
	if role == "host":
		await host_run()
	elif role == "client":
		await client_run()
	else:
		await observer_run()
	await report()

func _process(delta: float) -> bool:
	elapsed += delta
	if service != null and is_instance_valid(service) and service.is_connected_session():
		service.publish_player_state({"position": Vector3(0, 1, 0) if role != "observer" else Vector3(2, 1, 1),
			"velocity": Vector3.ZERO, "yaw": 0.2, "pose": "idle"})
		if role == "client":
			if drive_mode == 2:
				# Match real held pedals: periodic state, not one UDP action packet.
				service.send_vehicle_controls(0.75, 0.3, 0.0)
			elif drive_mode == 1 and Time.get_ticks_msec()-last_forged_drive >= 50:
				last_forged_drive = Time.get_ticks_msec()
				service._drive.rpc_id(1, 1.0, 1.0, 0.0)
		if role == "host":
			service.configure_vehicle_access([Vector3(0,1,0), Vector3(1,1,0), Vector3(-1,1,0), Vector3(0,1,1)], 0.0)
			service.publish_world_state({"phase": phase, "clock": 14.5 + float(phase),
				"weather": {"rain": 0.4}, "vehicle": {"position": Vector3(0,1,0)}, "npc": [Vector3(5,0,3)]})
	if elapsed > 50.0:
		push_error("LAN test hard timeout")
		quit(2)
	return false

func voice_frame() -> PackedByteArray:
	var frames := PackedVector2Array()
	frames.resize(880)
	for i in range(frames.size()):
		frames[i] = Vector2.ONE * (0.18 * sin(float(i) * TAU / 44.0))
	return LAN.encode_voice(frames)

func host_run() -> void:
	check(service.host("QA_HOST", port) == OK, "Real host socket binds")
	check(await wait_for(func(): return service.peers.size() == 3, 12.0), "Three instances share a roster")
	var client := other_id("QA_CLIENT")
	var observer := other_id("QA_OBSERVER")
	check(client > 1 and observer > 1 and client != observer, "Distinct authenticated peer IDs")
	check(await wait_for(func(): return service.player_states.size() == 3), "Both remote transforms arrive")
	phase = 1
	check(await wait_for(func(): return has_message("Салом аз муштарӣ")), "Tajik chat arrives over ENet")
	check(service.send_message(client, "Салом аз мизбон") == OK, "Host sends direct reply")
	service.set_location_sharing(true)
	check(await wait_for(func(): return messages.any(func(row): return row.get("kind") == "location")), "Explicit location message arrives")
	check(service.share_location(client) == OK, "Host can explicitly share location")
	service.request_seat(0)
	phase = 2
	check(await wait_for(func(): return service.seat_owners.get(1, 0) == client), "Remote passenger boards available seat")
	check(service.seat_owners.size() == 2 and service.seat_owners.get(0, 0) == 1, "Occupied driver seat cannot be stolen")
	check(await wait_for(func(): return service.metrics.rejected_controls > 0, 2.0), "Host actually receives and rejects forged passenger controls")
	check(controls.is_empty(), "Passenger cannot drive through forged RPC")
	service.send_vehicle_controls(0.5, -0.4, 0.0)
	check(controls.size() == 1 and controls[0].id == 1, "Authoritative host driver controls accepted")
	service.release_seat()
	phase = 3
	check(await wait_for(func(): return service.seat_owners.get(0, 0) == client), "Released driver seat transfers to nearby client")
	check(await wait_for(func(): return controls.size() >= 3), "Repeated remote driver controls cross ENet")
	check(controls.back().id == client and absf(controls.back().steering - 0.3) < 0.001, "Driver payload is preserved")
	check(service.request_call(client) == OK, "Outgoing in-game call starts")
	check(await wait_for(func(): return service.call_state == "active"), "Receiver explicitly accepts call")
	check(not service.microphone_enabled, "Call signaling does not silently open microphone")
	var pcm := voice_frame()
	service._transmit_voice(pcm)
	service._transmit_voice(pcm)
	check(await wait_for(func(): return voices.size() == 2), "30 FPS voice burst returns through actual peer socket")
	check(voices[0] == pcm and voices[1] == pcm if voices.size() == 2 else false, "Both voice packets round-trip unchanged")
	service.end_call()
	check(await wait_for(func(): return service.call_state == "incoming"), "Client-originated call reaches host")
	service.accept_call()
	check(await wait_for(func(): return service.call_state == "active"), "Host accepts client-originated call")
	check(await wait_for(func(): return service.call_state == "ended"), "Client can end accepted call")
	service.set_location_sharing(false)
	phase = 4
	check(await wait_for(func(): return service.peers.size() == 2 and not service.seat_owners.values().has(client)), "Disconnect frees seat ownership")
	check(await wait_for(func(): return service.peers.size() == 3), "Client reconnects without restarting host")
	var rejoined := other_id("QA_CLIENT")
	check(rejoined > 1, "Rejoined client appears in roster")
	check(service.conversation(rejoined).size() >= 4, "Persistent conversation survives new network peer ID")
	check(not service.peers[rejoined].sharing_location, "Reconnect revokes live location consent")
	phase = 5
	check(await wait_for(func(): return has_message("DONE_CLIENT") and has_message("DONE_OBSERVER")), "Both peers complete checks")
	await create_timer(0.3).timeout

func client_run() -> void:
	check(service.join("127.0.0.1", "QA_CLIENT", port) == OK, "Client starts private-IP connection")
	check(await wait_for(func(): return service.state == "connected" and service.peers.size() == 3, 12.0), "Client receives complete roster")
	check(await wait_for(func(): return phase_at_least(1)), "Client receives world snapshot")
	check(service.world_state.clock == 15.5 and service.world_state.weather.rain == 0.4, "World clock and weather synchronized")
	check(await wait_for(func(): return service.player_states.size() == 3), "Client receives all player transforms")
	var rows: Array = service.list_contacts()
	check(rows.all(func(row): return not row.has("location")), "Phone map hides unshared peer locations")
	check(service.send_message(1, "Салом аз муштарӣ") == OK, "Client sends real Tajik message")
	check(await wait_for(func(): return has_message("Салом аз мизбон")), "Reply reaches correct recipient")
	check(await wait_for(func(): return service.list_contacts().any(func(row): return row.peer_id == 1 and row.has("location"))), "Consent enables live friend position")
	await create_timer(0.22).timeout
	check(service.share_location(1) == OK, "Client explicitly sends game-world location")
	check(await wait_for(func(): return messages.any(func(row): return row.get("kind") == "location" and row.get("from") == 1)), "Location message has a live Vector3")
	await wait_for(func(): return phase_at_least(2))
	service.request_seat(0)
	check(await wait_for(func(): return seats.any(func(row): return row.seat == 0 and not row.accepted)), "Client sees occupied-seat rejection")
	await create_timer(0.24).timeout
	service.request_seat(1)
	check(await wait_for(func(): return service.seat_owners.get(1, 0) == service.local_peer_id()), "Passenger seat grant is synchronized")
	drive_mode = 1
	check(await wait_for(func(): return phase_at_least(3)), "Host advances after ownership check")
	drive_mode = 0
	service.release_seat()
	await create_timer(0.25).timeout
	service.request_seat(0)
	check(await wait_for(func(): return service.seat_owners.get(0, 0) == service.local_peer_id()), "Client becomes authoritative driver")
	drive_mode = 2
	check(await wait_for(func(): return service.call_state == "incoming"), "Incoming call is signaled")
	drive_mode = 0
	check(not service.microphone_enabled and not service._microphone_requested, "Ringing never starts recording")
	service.accept_call()
	check(await wait_for(func(): return service.call_state == "active"), "Accept activates both endpoints")
	check(await wait_for(func(): return voices.size() == 2), "Actual two-packet voice burst arrives")
	check(voices[0] == voice_frame() and voices[1] == voice_frame() if voices.size() == 2 else false, "PCM burst arrives without corruption")
	service._transmit_voice(voice_frame())
	service._transmit_voice(voice_frame())
	check(await wait_for(func(): return service.call_state == "ended"), "Hangup propagates")
	check(not service.microphone_enabled, "Hangup leaves mic off")
	await create_timer(0.12).timeout
	check(service.request_call(1) == OK and service.call_state == "outgoing", "Client action immediately enables outgoing permission flow")
	check(await wait_for(func(): return service.call_state == "active"), "Host can accept client call")
	service.end_call()
	check(await wait_for(func(): return service.call_state == "ended"), "Client hangup acknowledged")
	check(await wait_for(func(): return phase_at_least(4)), "Reconnect phase arrives")
	check(await wait_for(func(): return service.list_contacts().all(func(row): return not row.has("location"))), "Revoking consent removes phone map position")
	service.leave()
	await create_timer(0.6).timeout
	check(service.reconnect() == OK, "Reconnect uses the last private endpoint")
	check(await wait_for(func(): return service.state == "connected"), "Reconnect handshake completes")
	check(await wait_for(func(): return phase_at_least(5)), "Reconnected client receives current world")
	check(service.conversation(1).size() >= 4, "Conversation history survives reconnect")
	check(service.send_message(1, "DONE_CLIENT") == OK, "Client completion reaches host")
	check(await wait_for(func(): return disconnected), "Host shutdown transitions back to offline play")

func observer_run() -> void:
	check(service.join("127.0.0.1", "QA_OBSERVER", port) == OK, "Observer joins same host")
	check(await wait_for(func(): return service.state == "connected" and service.peers.size() == 3, 12.0), "Third player shares roster")
	check(await wait_for(func(): return phase_at_least(3)), "Third player receives ongoing world state")
	check(service.player_states.size() == 3, "All three player transforms available")
	check(messages.is_empty(), "Private chat is not broadcast to bystander")
	check(voices.is_empty() and service.call_state == "idle", "Private call is not broadcast to bystander")
	check(not service.microphone_enabled, "Bystander microphone stays off")
	check(await wait_for(func(): return phase_at_least(5), 18.0), "Third player survives another peer reconnecting")
	check(service.send_message(1, "DONE_OBSERVER") == OK, "Third player can communicate independently")
	check(await wait_for(func(): return disconnected), "Third player handles host shutdown")
