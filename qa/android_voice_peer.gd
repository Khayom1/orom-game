extends SceneTree
## A real ENet callee for the native Android microphone test. This fixture never
## supplies world state or synthetic voice; every received PCM byte came from
## the connected Android game's production microphone/transport path.

const LAN = preload("res://game/lan_session.gd")
var service: Node
var output := ""
var started := 0
var last_write := 0
var events: Array[Dictionary] = []
var incoming := false
var active := false
var ended := false
var ended_at := 0
var source_peer := 0
var packets := 0
var packet_bytes := 0
var invalid_packets := 0
var nonzero_samples := 0
var peak_sample := 0
var packets_at_end := 0
var last_packet_at := 0
var ready := false
var finished := false
var failure := ""

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Usage: android_voice_peer.gd -- /absolute/voice-peer.json")
		quit(2)
		return
	output = args[0]
	started = Time.get_ticks_msec()
	# Match the actual Android scene's RPC NodePath exactly.
	var scene := Node.new()
	scene.name = "StillWaters"
	root.add_child(scene)
	var systems := Node.new()
	systems.name = "WorldSystems"
	scene.add_child(systems)
	service = LAN.new()
	service.name = "LAN"
	service.storage_path = "user://android-voice-fixture.json"
	systems.add_child(service)
	service.call_changed.connect(_call_changed)
	service.voice_packet_received.connect(_voice_received)
	var error: Error = service.host("OROM Voice QA", LAN.DEFAULT_PORT)
	ready = error == OK
	if not ready:
		failure = "Could not bind real LAN host: " + error_string(error)
		_finish(2)
		return
	_write()
	print("OROM_ANDROID_VOICE_PEER_READY " + str(service.get_path()))

func _call_changed(state: String, peer: int) -> void:
	events.append({"state": state, "peer": peer, "at_ms": Time.get_ticks_msec() - started})
	if events.size() > 24:
		events.pop_front()
	if state == "incoming":
		incoming = true
		source_peer = peer
		call_deferred("_answer")
	elif state == "active":
		active = true
	elif state == "ended" and active:
		ended = true
		ended_at = Time.get_ticks_msec()
		packets_at_end = packets
	_write()

func _answer() -> void:
	# A remote test participant explicitly accepts the real incoming call. The
	# Linux Dummy audio driver is deliberately not presented as a microphone.
	if service.call_state == "incoming":
		service.accept_call()

func _voice_received(peer: int, pcm: PackedByteArray) -> void:
	if peer != source_peer or pcm.size() != LAN.VOICE_PACKET_BYTES or service.call_state != "active":
		invalid_packets += 1
		return
	packets += 1
	packet_bytes += pcm.size()
	last_packet_at = Time.get_ticks_msec()
	# Save aggregate statistics only, never the caller's raw audio samples.
	for index in range(0, pcm.size(), 2):
		var value := absi(pcm.decode_s16(index))
		if value != 0:
			nonzero_samples += 1
		peak_sample = maxi(peak_sample, value)

func _process(_delta: float) -> bool:
	if output.is_empty() or finished or not ready:
		return false
	var now := Time.get_ticks_msec()
	if now - last_write >= 200:
		_write()
	if FileAccess.file_exists(output + ".stop"):
		if not incoming or not active or not ended:
			failure = "UI test stopped before a real accepted call and hangup"
		elif packets != packets_at_end or invalid_packets > 0:
			failure = "Invalid or post-hangup voice packet accepted"
		_finish(0 if failure.is_empty() else 2)
	elif now - started > 220000:
		failure = "Android voice fixture reached its bounded timeout"
		_finish(2)
	return false

func _write() -> void:
	if output.is_empty():
		return
	last_write = Time.get_ticks_msec()
	var report := {"ready": ready, "finished": finished, "failure": failure,
		"scope": "Real callee only; Android production scene supplies all voice bytes",
		"rpc_path": str(service.get_path()) if is_instance_valid(service) else "",
		"protocol": LAN.PROTOCOL_VERSION, "port": LAN.DEFAULT_PORT,
		"host_audio_driver": AudioServer.get_driver_name(), "synthetic_audio_sent": false,
		"incoming": incoming, "active": active, "ended": ended, "source_peer": source_peer,
		"received_packets": packets, "received_bytes": packet_bytes,
		"invalid_packets": invalid_packets, "nonzero_samples": nonzero_samples,
		"peak_sample": peak_sample, "packets_at_end": packets_at_end,
		"last_packet_at_ms": last_packet_at - started if last_packet_at > 0 else -1,
		"ended_elapsed_ms": last_write - ended_at if ended else -1,
		"silence_only": packets > 0 and nonzero_samples == 0,
		"events": events, "elapsed_ms": last_write - started}
	var file := FileAccess.open(output + ".tmp", FileAccess.WRITE)
	if file == null:
		printerr("Could not write Android voice evidence")
		quit(2)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	DirAccess.rename_absolute(output + ".tmp", output)

func _finish(code: int) -> void:
	finished = true
	_write()
	if is_instance_valid(service):
		service.leave()
	print("OROM_ANDROID_VOICE_PEER_FINISHED packets=%d incoming=%s active=%s ended=%s" % [packets, incoming, active, ended])
	quit(code)
