extends SceneTree
## LR-005: actual controls, capsule, Main step dispatch and offline Effects bus.
## Flat, registered test supports isolate contact timing from changing slopes.
const Game = preload("res://game/main.gd")
const Rural = preload("res://game/rural_layout.gd")
const DRY := Vector3(8, 1, 7)
const CREEK := Vector3(420, 84.12, 1472.5)
const STICK := Vector2(264, 500)
const SOURCES := ["game/player.gd", "game/swim_motion.gd", "game/touch_controls.gd",
	"game/main.gd", "game/rural_layout.gd", "game/audio_manager.gd", "qa/player_step_context_test.gd"]
var game := Game.new()
var player := Game.Player.new()
var controls := Game.Controls.new()
var sound := Game.Soundscape.new()
var world := Node3D.new()
var checks: Array[Dictionary] = []
var events: Array[Dictionary] = []
var capture := AudioEffectCapture.new()

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _touch(index: int, at: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = at
	touch.pressed = down
	Input.parse_input_event(touch)
	Input.flush_buffered_events()

func _run_right() -> void:
	_touch(0, STICK, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = STICK + Vector2.RIGHT * 112
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	for i in 35:
		if player.distance_since_step >= 0.90:
			break
		await physics_frame

func _floor(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at - Vector3.UP * 0.5
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(22, 1, 6)
	collision.shape = box
	body.add_child(collision)
	world.add_child(body)

func _place(at: Vector3) -> void:
	player.reset_motion()
	player.distance_since_step = 0.0
	player.global_position = at + Vector3.UP * 0.006
	await _frames(12)
	events.clear()
	capture.clear_buffer()

func _observe(at: Vector3, kind: StringName, strength: float) -> void:
	var index: int = (sound.next_player + sound.players.size() - 1) % sound.players.size()
	var voice: AudioStreamPlayer3D = sound.players[index]
	events.append({"at": at, "kind": kind, "strength": strength,
		"floor": player.is_on_floor(), "speed": player.locomotion_speed,
		"clip": voice.stream.resource_path if voice.stream != null else "",
		"playing": voice.playing and voice.bus == &"Effects" and voice.global_position == at})

func _capture(label: String) -> Dictionary:
	var count := capture.get_frames_available()
	var samples := capture.get_buffer(count) if count > 0 else PackedVector2Array()
	var peak := 0.0
	var data := PackedByteArray()
	data.resize(count * 4)
	for i in count:
		peak = maxf(peak, maxf(absf(samples[i].x), absf(samples[i].y)))
		data.encode_s16(i * 4, roundi(clampf(samples[i].x, -1, 1) * 32767))
		data.encode_s16(i * 4 + 2, roundi(clampf(samples[i].y, -1, 1) * 32767))
	var wave := AudioStreamWAV.new()
	wave.mix_rate = int(AudioServer.get_mix_rate())
	wave.stereo = true
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.data = data
	var path := "res://build/player-step-" + label + ".wav"
	return {"frames": count, "peak": peak, "saved": wave.save_to_wav(path) == OK}

func _crossing(start: Vector3, right: bool) -> Dictionary:
	await _place(start)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D if right else KEY_A
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	var previous := start
	for i in 64:
		previous = player.global_position
		await physics_frame
		if not events.is_empty():
			break
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	var row: Dictionary = events[0].duplicate() if events.size() == 1 else {}
	row.before_wet = is_finite(Rural.water_height(previous.x, previous.z))
	row.after_wet = is_finite(Rural.water_height(player.position.x, player.position.z))
	row.displacement = absf(player.position.x - start.x)
	return row

func _hashes() -> Dictionary:
	var result := {}
	for path: String in SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func _run() -> void:
	Engine.max_fps = 60
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://build")
	var before := _hashes()
	root.add_child(world)
	_floor(DRY)
	_floor(CREEK)
	world.add_child(controls)
	player.controls = controls
	player.water_height = Rural.water_height
	player.position = DRY
	world.add_child(player)
	controls.action_requested.connect(func(action: StringName):
		if action == &"jump": player.request_jump())
	# Reuse the real dispatcher without loading unrelated NPCs or starting LAN.
	world.add_child(sound)
	sound.setup(player)
	game.soundscape = sound
	player.stepped.connect(game._step)
	player.stepped.connect(_observe)
	var bus := AudioServer.get_bus_index(&"Effects")
	capture.buffer_length = 3.0
	AudioServer.add_bus_effect(bus, capture)

	await _place(DRY)
	await _run_right()
	var jump: Vector2 = controls.action_centers()[&"jump"]
	_touch(1, jump, true)
	_touch(1, jump, false)
	for i in 8:
		await physics_frame
		if not player.is_on_floor():
			break
	var span := player.global_position.x - DRY.x
	_check("actual run then jump inside the walk/run cadence gap", controls.running() and not player.is_on_floor() and player.jump_count == 1 and span > 0.93 and span < 1.30 and events.is_empty(), span)
	_touch(0, STICK, false)
	await _frames(25)
	var air := _capture("air")
	_check("releasing the stick in flight emits no unsupported step", not player.is_on_floor() and not controls.running() and events.is_empty(), events.duplicate(true))
	_check("Effects PCM stays silent in air", air.saved and air.frames > 8000 and air.peak == 0.0, air)
	await _frames(35)
	var land := _capture("land")
	_check("one real contact remains after landing", player.is_on_floor() and events.size() == 1 and events[0].floor and events[0].kind == &"ground" and events[0].strength > 0.5 and events[0].playing, events.duplicate(true))
	_check("landing still reaches Effects without clipping", land.saved and land.frames > 8000 and land.peak > 0.00001 and land.peak < 1.0, land)

	await _place(DRY)
	await _run_right()
	await _frames(2)
	var carry := player.distance_since_step
	player.reset_motion()
	await _frames(5)
	_check("motion reset cannot turn a partial run into a stationary step", carry > 0.93 and carry < 1.30 and events.is_empty() and is_zero_approx(player.distance_since_step), {"carry": carry, "events": events.duplicate(true)})

	await _place(DRY)
	await _run_right()
	await _frames(7)
	_check("genuine sprint cadence is retained", events.size() == 1 and events[0].floor and events[0].playing and is_equal_approx(events[0].strength, 0.8), events.duplicate(true))
	_touch(0, STICK, false)

	await _place(CREEK - Vector3.RIGHT * 0.5)
	await _run_right()
	await _frames(15)
	_check("full stick in shallow water uses actual wade cadence and level", controls.running() and player.in_water and not player.swimming and events.size() == 1 and events[0].speed < 1.6 and events[0].kind == &"water" and is_equal_approx(events[0].strength, 0.42) and events[0].playing and events[0].clip.ends_with("/step_water.ogg"), events.duplicate(true))
	_touch(0, STICK, false)

	# Measure a stride, then align its last solver tick with the real water edge.
	var wade := await _crossing(CREEK, true)
	var walk := await _crossing(CREEK + Vector3.RIGHT * 4, false)
	var edge := CREEK.x
	var high := CREEK.x + 3.0
	for i in 18:
		var mid := (edge + high) * 0.5
		if is_finite(Rural.water_height(mid, CREEK.z)): edge = mid
		else: high = mid
	var bank := Vector3(edge, CREEK.y, CREEK.z)
	var leaving := await _crossing(bank - Vector3.RIGHT * (wade.displacement - 0.01), true)
	var entering := await _crossing(bank + Vector3.RIGHT * (walk.displacement - 0.01), false)
	_check("first bank contact after leaving the creek plays dry foley", leaving.before_wet and not leaving.after_wet and leaving.get("kind") == &"ground" and leaving.playing and not leaving.clip.ends_with("/step_water.ogg"), leaving)
	_check("first submerged contact activates water on the same tick", not entering.before_wet and entering.after_wet and entering.get("kind") == &"water" and entering.playing and entering.clip.ends_with("/step_water.ogg"), entering)
	# The last 3D play request enters AudioServer on the next physics tick.
	# Observe the whole tail before shutting down the player pool.
	await _frames(40)
	_check("no dropped voices or PCM capture overflow", sound.dropped_effects == 0 and capture.get_discarded_frames() == 0)
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	sound.shutdown()
	for i in 100:
		if sound.playbacks_retired(): break
		await process_frame
	_check("native playbacks retired", sound.playbacks_retired())
	_check("fixture and runtime sources unchanged", before == _hashes())
	game.free()
	world.queue_free()
	await _frames(3)
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "source": before,
		"engine": Engine.get_version_info().string, "driver": AudioServer.get_driver_name(),
		"scope": "Headless native physics and Effects PCM; no listening or device claim"}
	FileAccess.open("res://build/player-step-context.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("OROM_PLAYER_STEP_CONTEXT_" + ("OK" if passed else "FAIL"))
	quit(0 if passed else 1)
