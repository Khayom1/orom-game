extends SceneTree
const LAN = preload("res://game/lan_session.gd")
var failures: Array[String] = []
var checks := 0
func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	for address in ["192.168.1.10", "10.0.0.1", "172.16.0.5", "172.31.255.254", "127.0.0.1", "169.254.42.3"]:
		check(LAN.is_lan_address(address), "Accept private address " + address)
	for address in ["8.8.8.8", "example.com", "172.32.0.1", "192.169.1.1", "256.1.1.1", "10.0.0.-1", "10.00.0.1", "::1", ""]:
		check(not LAN.is_lan_address(address), "Reject public/invalid address " + address)
	check(LAN._player_data({"position": Vector3(INF, 0, 0)}).is_empty(), "Reject infinite position")
	check(LAN._player_data({"position": Vector3(800, 0, 0)}).is_empty(), "Reject out-of-world position")
	check(LAN._player_data({"position": "invalid"}).is_empty(), "Reject non-vector position")
	var valid: Dictionary = LAN._player_data({"position": Vector3(3, 1, 4), "velocity": Vector3(200, 0, 0), "pose": "unsafe", "yaw": 100.0})
	check(valid.velocity.length() <= 80 and valid.pose == "idle" and absf(valid.yaw) <= PI, "Bound velocity, animation, yaw")
	var frames := PackedVector2Array()
	frames.resize(880)
	for i in range(880): frames[i] = Vector2.ONE * (0.2 * sin(float(i) * TAU / 40.0))
	var pcm: PackedByteArray = LAN.encode_voice(frames)
	check(pcm.size() == 440, "Voice packet is bounded 20ms 16bit mono")
	var decoded: PackedVector2Array = LAN.decode_voice(pcm)
	check(decoded.size() == 220 and absf(decoded[2].x) > 0.1, "Actual voice samples survive codec")
	check(LAN.decode_voice(PackedByteArray([1,2])).is_empty(), "Reject malformed voice packet")
	var service = LAN.new()
	service.name = "LAN"
	service.storage_path = "user://OROM-lan-unit.json"
	root.add_child(service)
	check(service.state == "offline" and service.peers.is_empty(), "Cold start is offline")
	check(not service.microphone_enabled and not service._microphone_requested, "Cold start never opens microphone")
	check(service._voice_budget(123) and service._voice_budget(123), "Voice allows two-packet bursts at 30 FPS")
	for i in range(4): service._voice_budget(123)
	check(not service._voice_budget(123), "Voice burst budget bounds malformed flooding")
	check(service.set_microphone_enabled(true) == ERR_UNAVAILABLE, "Microphone cannot start outside a call")
	check(service.join("8.8.8.8") == ERR_INVALID_PARAMETER, "Join cannot send traffic to public IP")
	check(service.host("QA", 24785) == OK, "Real ENet socket can host")
	check(service.state == "hosting" and service.peers.has(1), "Host roster includes local player")
	check(service.join("8.8.8.8") == ERR_INVALID_PARAMETER and service.state == "hosting", "Invalid Join retains live host authority")
	service.before_session_start = func(): return "Аввал аз мошин фароед."
	check(service.host("Other", 24786) == ERR_BUSY and service.state == "hosting", "Blocked Host preserves current session")
	check(service.join("127.0.0.1") == ERR_BUSY and service.state == "hosting", "Blocked Join preserves current session")
	service.before_session_start = Callable()
	check(not service.sharing_location, "Location sharing defaults off")
	service.publish_player_state({"position": Vector3(0,1,0), "velocity": Vector3.ZERO, "yaw": 0.0})
	service.configure_vehicle_access([Vector3(0,1,0),Vector3(1,1,0),Vector3(-1,1,0),Vector3(0,1,1)], 0.0)
	service.request_seat(0)
	check(service.seat_owners.get(0, 0) == 1, "Nearby host claims seat")
	service.request_seat(1)
	check(service.seat_owners.size() == 1, "One actor cannot claim two seats")
	var acknowledgments: Array[Dictionary] = []
	service.seat_result.connect(func(id: int, seat: int, accepted: bool, reason: String):
		acknowledgments.append({"id": id, "seat": seat, "accepted": accepted, "reason": reason}))
	service.configure_vehicle_access([Vector3(0,1,0),Vector3(1,1,0),Vector3(-1,1,0),Vector3(0,1,1)], 12.0)
	service.release_seat()
	check(service.seat_owners.get(0, 0) == 1 and not acknowledgments.back().accepted, "Moving exit rejected with explicit ACK")
	service.configure_vehicle_access([Vector3(0,1,0),Vector3(1,1,0),Vector3(-1,1,0),Vector3(0,1,1)], 0.0)
	service.release_seat()
	check(service.seat_owners.is_empty(), "Release frees seat")
	check(acknowledgments.back().seat == -1 and acknowledgments.back().accepted, "Safe exit receives affirmative ACK")
	service.configure_vehicle_access([Vector3(0,1,0),Vector3(1,1,0),Vector3(-1,1,0),Vector3(0,1,1)], 12.0)
	service.request_seat(0)
	check(service.seat_owners.is_empty(), "Moving vehicle boarding rejected")
	service.configure_vehicle_access([Vector3(40,1,0),Vector3(41,1,0),Vector3(39,1,0),Vector3(40,1,1)], 0.0)
	service.request_seat(0)
	check(service.seat_owners.is_empty(), "Distant boarding rejected")
	service.set_location_sharing(true)
	check(service.sharing_location, "Explicit sharing enables map visibility")
	service.leave()
	check(not service.sharing_location and service.peers.is_empty() and service.seat_owners.is_empty(), "Disconnect revokes sharing and ownership")
	service.queue_free()
	await process_frame
	print("OROM_LAN_UNIT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	print("OROM_LAN_UNIT_OK" if failures.is_empty() else "OROM_LAN_UNIT_FAILED")
	quit(0 if failures.is_empty() else 1)
