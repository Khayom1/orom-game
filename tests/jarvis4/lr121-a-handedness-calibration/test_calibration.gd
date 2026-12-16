extends SceneTree

const Layout := preload("res://safe_layout.gd")
const Gauge := preload("res://aim_calibration.gd")
var _checks := 0
var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)

func _run() -> void:
	_projection()
	_layout()
	_sweep()
	_calibration()
	check(change_scene_to_file("res://calibration_lab.tscn") == OK, "actual project scene loads")
	for attempt in range(8):
		if current_scene != null:
			break
		await process_frame
	if current_scene != null:
		await process_frame
		_native_entry(current_scene)
	else:
		check(false, "native project becomes current")
	if not _failures.is_empty():
		for message in _failures:
			printerr("FAILED: ", message)
		quit(1)
		return
	print("LR121_HANDEDNESS_TESTS PASS ", _checks)
	quit(0)

func _projection() -> void:
	var window := Rect2(-200, 80, 1000, 600)
	var content := Rect2(-150, 100, 900, 560)
	var reported := Rect2(-90, 140, 780, 460)
	var logical := Rect2(10, 20, 450, 280)
	check(Layout.project(window, content, reported, logical).is_equal_approx(Rect2(40, 40, 390, 230)), "negative-origin screen window with letterbox and logical scale")
	check(Layout.project(window, content, window, logical).is_equal_approx(logical), "whole-window safety excludes letterbox")
	var crop := Layout.project(window, content, Rect2(-200, 80, 920, 140), logical)
	check(crop.is_equal_approx(Rect2(10, 20, 435, 60)), "reported safety intersects fitted content")
	check(not Layout.project(window, content, Rect2(900, 150, 100, 200), logical).has_area(), "disjoint safety held")
	check(not Layout.project(window, Rect2(-500, 80, 800, 600), reported, logical).has_area(), "bad content mapping held")
	check(not Layout.project(window, content, Rect2(Vector2(INF, 0), Vector2(700, 500)), logical).has_area(), "nonfinite safety held")
	check(not Layout.project(window, content, reported, Rect2()).has_area(), "zero logical viewport held")
	check(not Layout.project(window, content, Rect2(-200, 80, 50, 600), logical).has_area(), "safe letterbox alone cannot receive hits")

func _layout() -> void:
	for safe in [Rect2(20, 18, 299, 608), Rect2(-21, 27, 775, 280), Rect2(3, 9, 248, 226)]:
		var normal := Layout.zones(safe, false)
		var flipped := Layout.zones(safe, true)
		check(normal.size() == 4 and flipped.size() == 4, "all pads exist for %s" % safe)
		for key in Layout.TARGETS:
			var base: Rect2 = normal.get(key, Rect2())
			var reflected: Rect2 = flipped.get(key, Rect2())
			var expected := Vector2(safe.get_center().x * 2.0 - base.get_center().x, base.get_center().y)
			check(safe.encloses(base) and safe.encloses(reflected) and base.size == reflected.size and base.size.x >= 48 and base.size.y >= 48, "bounded minimum target: %s" % key)
			check(reflected.get_center().is_equal_approx(expected) and Layout.hit(flipped, reflected.get_center()) == key, "mirrored hit identity: %s" % key)
	check(Layout.zones(Rect2(0, 0, 248, 225.9), true).is_empty(), "short safe area fails closed")
	check(Layout.zones(Rect2(0, 0, 247.9, 226), false).is_empty(), "narrow safe area fails closed")
	var boxes := Layout.zones(Rect2(15, 22, 370, 600), true)
	var box: Rect2 = boxes["move"]
	check(Layout.hit(boxes, box.position) == "move" and Layout.hit(boxes, box.end) == "", "half-open pad hits")
	check(Layout.hit(boxes, Vector2(NAN, 10)) == "" and Layout.hit(boxes, Vector2.ZERO) == "", "nonfinite/unsafe positions do not hit")

func _sweep() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 120121
	var bad := 0
	for i in range(480):
		var area := Rect2(rng.randf_range(-80, 80), rng.randf_range(-80, 80), rng.randf_range(248, 1900), rng.randf_range(226, 1400))
		var a := Layout.zones(area, false)
		var b := Layout.zones(area, true)
		if a.size() != 4 or b.size() != 4:
			bad += 1
			continue
		for key in Layout.TARGETS:
			var center: Vector2 = a[key].get_center()
			var reflected := Vector2(area.position.x + (area.end.x - center.x), center.y)
			if Layout.hit(a, center) != key or Layout.hit(b, reflected) != key:
				bad += 1
	check(bad == 0, "480 deterministic viewports preserve mirrored interior hits")

func _calibration() -> void:
	var model := Gauge.new()
	var pixels := Vector2(24, -12)
	var first := model.calibrate(Gauge.raw_packet(pixels, 0, 0))
	check(first["accepted"] and first["space"] == Gauge.CALIBRATED_SPACE and first["rotation"].is_equal_approx(Vector2(0.144, -0.072)), "default converts screen pixels once")
	check(model.calibrate(first)["reason"] == "not_raw_screen_pixels", "angular result cannot be recalibrated")
	check(model.calibrate(Gauge.raw_packet(pixels, 0, 0))["reason"] == "replayed_sample", "same raw receipt cannot mint a second angular sample")
	check(model.set_gain(2.0) and model.revision() == 1 and model.set_gain(2.0) and model.revision() == 1, "only changed gain advances revision")
	check(model.calibrate(Gauge.raw_packet(pixels, 91, 0))["reason"] == "stale_calibration", "packet from old revision rejected")
	var doubled := model.calibrate(Gauge.raw_packet(pixels, 1, 1))
	check(doubled["accepted"] and doubled["rotation"].is_equal_approx(first["rotation"] * 2.0), "2x means 2x, not squared; stale input did not consume sequence")
	check(model.calibrate(Gauge.raw_packet(pixels, 0, 1))["reason"] == "replayed_sample", "old sequence remains stale after revision")
	check(not model.set_gain(INF) and not model.set_gain(0.24) and not model.set_gain(2.51) and model.gain() == 2.0 and model.revision() == 1, "out-of-bounds gain leaves settings unchanged")
	check(model.calibrate(Gauge.raw_packet(Vector2(INF, 0), 99, 1))["reason"] == "invalid_sample" and model.calibrate(Gauge.raw_packet(Vector2(6000, 0), 100, 1))["reason"] == "invalid_sample", "invalid screen deltas rejected")
	for malformed in [null, false, {}, {"space": 1}, {"space": Gauge.RAW_SPACE, "sequence": true, "revision": 1, "delta": pixels}, {"space": Gauge.RAW_SPACE, "sequence": 2, "revision": 1, "delta": [4, 5]}]:
		check(model.calibrate(malformed)["reason"] == "invalid_packet", "malformed typed packet: %s" % var_to_str(malformed))
	check(model.calibrate(Gauge.raw_packet(pixels, 2, 1))["accepted"], "refusals leave valid sequence available")


func _screen_touch(position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = position
	event.pressed = pressed
	root.push_input(event, true)


func _screen_drag(position: Vector2, delta: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = position
	event.relative = Vector2(155, 99)
	event.screen_relative = delta
	root.push_input(event, true)


func _native_entry(lab) -> void:
	var board: Control = lab.get_node("Stack/Board")
	var tools: HFlowContainer = lab.get_node("Stack/Tools")
	var before: Dictionary = board.snapshot()
	check(before["zones"].size() == 4, "native UI initially lays out all four targets, board size: %s" % board.size)
	if before["zones"].size() != 4:
		return
	tools.get_node("Mirror").button_pressed = true
	var after: Dictionary = board.snapshot()
	var movement: Vector2 = after["zones"]["move"].get_center()
	var xform := board.get_global_transform_with_canvas()
	check(after["mirrored"] and movement.x > before["zones"]["move"].get_center().x, "native checkbutton mirrors actual hit board")
	_screen_touch(xform * movement, true)
	_screen_touch(xform * movement, false)
	check(board.snapshot()["hit"] == "move", "native viewport touch lands on mirrored movement target")
	var gain: HSlider = tools.get_node("Gain")
	gain.value = 1.5
	var aim: Vector2 = after["zones"]["aim"].get_center()
	_screen_touch(xform * aim, true)
	_screen_drag(xform * aim, Vector2(12.0, -4.0))
	_screen_touch(xform * aim, false)
	var actual: Dictionary = lab.receipt()
	check(actual["last_accepted"].has("rotation") and actual["last_accepted"]["rotation"].is_equal_approx(Vector2(0.108, -0.036)), "native drag uses screen_relative and gain once")
	tools.get_node("Sample").pressed.emit()
	var sample: Dictionary = lab.receipt()["last_accepted"]
	check(sample["rotation"].is_equal_approx(Vector2(0.216, -0.108)), "native sample button uses same single calibration")
	tools.get_node("Replay").pressed.emit()
	var replay: Dictionary = lab.receipt()
	check(replay["last_feedback"]["reason"] == "not_raw_screen_pixels" and replay["last_accepted"] == sample, "native replay preserves original receipt and refuses double application")
	var preset: OptionButton = tools.get_node("Preset")
	preset.select(3)
	preset.item_selected.emit(3)
	check(board.snapshot()["zones"].is_empty() and board.snapshot()["hit"].is_empty(), "native too-small projected area hides and clears targets")
	preset.select(2)
	preset.item_selected.emit(2)
	check(board.snapshot()["zones"].size() == 4 and board.snapshot()["mirrored"], "native restored scenario recalculates mirrored targets")
