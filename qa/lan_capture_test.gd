extends SceneTree
## Real AudioEffectCapture queue with an explicit synthetic oscillator.
## Tests one late game-frame drain, never Android/physical microphone capture.
class TransportSpy extends "res://game/lan_session.gd":
	var packets: Array[PackedByteArray] = []
	func _transmit_voice(pcm: PackedByteArray) -> void:
		packets.append(pcm)

var failures: Array[String] = []
var checks := 0
func _initialize() -> void: _run.call_deferred()
func check(condition: bool, label: String) -> void:
	checks += 1
	print(("PASS " if condition else "FAIL ") + label)
	if not condition: failures.append(label); push_error(label)

func _run() -> void:
	var service := TransportSpy.new()
	service.storage_path = "user://OROM-lan-capture-qa.json"
	root.add_child(service)
	service.set_process(false)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.12
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "OROMCaptureQueueQA")
	AudioServer.set_bus_mute(bus, true)
	AudioServer.add_bus_effect(bus, capture)
	var source := AudioStreamPlayer.new()
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 44100
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = 4410
	var samples := PackedByteArray()
	samples.resize(8820)
	for i in range(4410): samples.encode_s16(i * 2, int(sin(float(i) * TAU * 440.0 / 44100.0) * 8000))
	wave.data = samples
	source.stream = wave
	source.bus = "OROMCaptureQueueQA"
	root.add_child(source)
	source.play()
	# Native audio fills its finite queue while the game's drain is deliberately
	# not scheduled, as during the observed slow emulator render frame.
	await create_timer(0.35).timeout
	AudioServer.set_bus_effect_enabled(bus, 0, false)
	source.stop()
	var count := int(AudioServer.get_mix_rate() * float(service.VOICE_FRAMES) / service.VOICE_RATE)
	var available := capture.get_frames_available()
	var pushed := capture.get_pushed_frames()
	var discarded := capture.get_discarded_frames()
	check(available > count * 5 and pushed > 0, "Actual mixer filled capture beyond five packet intervals")
	service._capture = capture
	service.microphone_enabled = true
	service.call_state = "active"
	service.call_peer = 2
	service._process(0.35)
	check(service.packets.size() == 4, "A late frame sends four bounded queued packets instead of clearing all audio")
	var valid := not service.packets.is_empty()
	var peak := 0.0
	for pcm in service.packets:
		valid = valid and pcm.size() == service.VOICE_PACKET_BYTES
		for frame in service.decode_voice(pcm): peak = maxf(peak, absf(frame.x))
	check(valid and peak > 0.01, "Queued native mixer samples survive real PCM encoding")
	check(capture.get_frames_available() < count, "One drain leaves no growing packet backlog")
	var sent := service.packets.size()
	service._process(0.35)
	check(service.packets.size() == sent, "An empty capture queue cannot replay old voice")
	var report := {"checks": checks, "failures": failures, "input": "explicit synthetic oscillator through actual AudioEffectCapture",
		"physical_microphone_tested": false, "hardware_audio_quality_tested": false,
		"queued_frames": available, "pushed_frames": pushed, "discarded_frames": discarded,
		"packets": service.packets.size(), "decoded_peak": peak,
		"limitation": "Retains newest queued samples; overflow may already have discarded newer wall-time input."}
	var file := FileAccess.open("res://build/lan-capture.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t")); file.close()
	service.leave(); service.queue_free()
	source.stream = null; source.queue_free()
	await create_timer(0.10).timeout
	AudioServer.remove_bus(bus)
	print("OROM_LAN_CAPTURE_OK" if failures.is_empty() else "OROM_LAN_CAPTURE_FAILED")
	quit(0 if failures.is_empty() else 1)
