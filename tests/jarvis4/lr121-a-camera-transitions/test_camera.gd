extends SceneTree

const State := preload("res://camera_state.gd")
const Probe := preload("res://clearance_fixture.gd")
const ANCHOR := Vector3(0.0, 0.35, 0.0)
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _run() -> void:
	_transitions()
	_clearance()
	_cast_oracle()
	_pose()
	_malformed_probes()
	check(change_scene_to_file("res://camera_lab.tscn") == OK, "project scene loads")
	for attempt in range(8):
		if current_scene != null:
			break
		await process_frame
	if current_scene != null:
		await _native_entry(current_scene)
	else:
		check(false, "project scene becomes current")
	if not _failures.is_empty():
		for message in _failures:
			printerr("FAILED: ", message)
		quit(1)
		return
	print("LR121_CAMERA_TESTS PASS ", _checks)
	quit(0)


func _transitions() -> void:
	var state := State.new()
	check(state.mode() == State.Mode.THIRD and state.pending_serial() == -1, "default third-person")
	check(state.request(99, 99) == State.Request.INVALID and state.request(State.Mode.FIRST, -1) == State.Request.INVALID, "malformed mode/serial rejected without consuming later requests")
	check(state.request(State.Mode.FIRST, 1) == State.Request.PENDING and state.mode() == State.Mode.THIRD, "first-person request waits for actual commit")
	check(state.request(State.Mode.THIRD, 2) == State.Request.UNCHANGED and not state.commit(1), "newer no-op invalidates old ticket")
	check(state.request(State.Mode.FIRST, 2) == State.Request.STALE, "duplicate ticket rejected")
	check(state.request(State.Mode.FIRST, 3) == State.Request.PENDING, "first pending")
	check(state.request(State.Mode.PHONE, 4) == State.Request.PENDING and not state.commit(3), "latest mode supersedes pending first-person")
	check(not state.commit(1000) and state.commit(4) and not state.commit(4) and state.mode() == State.Mode.PHONE, "future and duplicate acknowledgments do not commit")
	check(state.close_phone(5) == State.Request.PENDING and state.commit(5) and state.mode() == State.Mode.THIRD, "closing phone restores the prior third-person mode")
	state.request(State.Mode.FIRST, 6)
	state.commit(6)
	state.request(State.Mode.PHONE, 7)
	state.commit(7)
	check(state.close_phone(8) == State.Request.PENDING and state.commit(8) and state.mode() == State.Mode.FIRST, "closing phone restores the prior first-person mode")
	state.request(State.Mode.PHONE, 9)
	state.set_phone_allowed(false)
	check(not state.commit(9) and state.mode() == State.Mode.FIRST, "lost access cancels pending phone entry")
	check(state.request(State.Mode.PHONE, 10) == State.Request.BLOCKED, "phone permission denied")
	state.set_phone_allowed(true)
	check(state.request(State.Mode.PHONE, 10) == State.Request.STALE, "reopening permission does not replay denied ticket")
	state.request(State.Mode.PHONE, 11)
	state.commit(11)
	state.request(State.Mode.THIRD, 12)
	state.set_phone_allowed(false)
	check(state.mode() == State.Mode.FIRST and not state.commit(12), "active phone revocation immediately returns to safe prior mode and invalidates pending command")
	state.set_phone_allowed(true)
	state.request(State.Mode.PHONE, 13)
	check(state.close_phone(14) == State.Request.UNCHANGED and not state.commit(13), "close during pending opening prevents late phone display")


func _clearance() -> void:
	var near_box := AABB(Vector3(-1.0, 0.4, 2.0), Vector3(2.0, 2.0, 0.2))
	var far_box := AABB(Vector3(-1.0, 0.4, 4.0), Vector3(2.0, 2.0, 0.2))
	var fixtures := [far_box, near_box]
	var probe := Probe.new(fixtures)
	fixtures.clear()
	var clone := probe.geometry()
	clone.clear()
	var start := Vector3(0.0, 1.4, 0.0)
	var result := probe.trace(start, start + Vector3.BACK * 6.0, 0.22)
	check(result.get("hit") and is_equal_approx(result["distance"], 1.78), "read-only snapshot selects closest expanded obstacle regardless of input order")
	check(not probe.trace(start, start + Vector3.LEFT * 4.0, 0.22)["hit"], "parallel/out-of-sweep obstacles do not block")
	var grown := near_box.grow(0.22)
	var tangent := Vector3(grown.end.x, 1.4, 0.0)
	check(probe.trace(tangent, tangent + Vector3.BACK * 4.0, 0.22)["hit"], "tangent expanded boundary counts as contact")
	check(probe.trace(start, Vector3(0.0, 1.4, 2.0), 0.0)["hit"], "exact segment endpoint counts as contact")
	check(probe.trace(Vector3(0.0, 1.4, 1.79), start, 0.22)["occupied"], "sweep origin inside expanded obstacle")
	check(probe.trace(Vector3(0.0, 1.4, grown.position.z), start, 0.22)["occupied"], "sweep origin on contact boundary also held")
	check(not Probe.new([AABB()]).trace(start, start + Vector3.BACK, 0.1)["ok"], "malformed obstacle snapshot fails closed")
	check(not probe.trace(start, start, NAN)["ok"] and not probe.trace(start, start + Vector3.BACK * 101.0, 0.0)["ok"], "invalid radius and excess probe span rejected")


func _cast_oracle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12142
	var differences := 0
	var compared := 0
	for i in range(640):
		var center := Vector3(rng.randf_range(-3, 3), rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		var size := Vector3(rng.randf_range(0.2, 2.0), rng.randf_range(0.2, 2.0), rng.randf_range(0.2, 2.0))
		var box := AABB(center, size)
		var start := Vector3(rng.randf_range(-4, 4), rng.randf_range(-4, 4), rng.randf_range(-4, 4))
		var finish := Vector3(rng.randf_range(-4, 4), rng.randf_range(-4, 4), rng.randf_range(-4, 4))
		var grown := box.grow(0.22)
		if grown.has_point(start):
			continue
		var expected: Variant = grown.intersects_segment(start, finish)
		var observed := Probe.new([box]).trace(start, finish, 0.22)
		compared += 1
		if observed["hit"] != (expected is Vector3) or (expected is Vector3 and absf(observed["distance"] - start.distance_to(expected)) > 0.0001):
			differences += 1
	check(differences == 0 and compared >= 620, "independent Godot AABB intersection oracle agrees across %d deterministic segments (%d differences)" % [compared, differences])


func _pose() -> void:
	var state := State.new()
	var open := Probe.new(Probe.scenario_boxes("open"))
	var wall := Probe.new(Probe.scenario_boxes("wall"))
	var tight := Probe.new(Probe.scenario_boxes("tight"))
	var ceiling := Probe.new(Probe.scenario_boxes("ceiling"))
	var occupied := Probe.new(Probe.scenario_boxes("occupied"))
	var third := state.solve(ANCHOR, 0.0, 0.0, open.trace)
	check(third["visible"] and third["effective"] == State.Mode.THIRD and third["position"].is_equal_approx(Vector3(0.0, 2.29, 4.1)), "open third-person boom")
	var clamped := state.solve(ANCHOR, 0.0, 0.0, wall.trace)
	var wall_box: AABB = wall.geometry()[0]
	check(clamped["visible"] and clamped["clipped"] and clamped["effective"] == State.Mode.THIRD and clamped["position"].z < wall_box.grow(State.RADIUS).position.z, "wall clamps third-person eye before the expanded face")
	var fallback := state.solve(ANCHOR, 0.0, 0.0, tight.trace)
	check(fallback["visible"] and fallback["mode"] == State.Mode.THIRD and fallback["effective"] == State.Mode.FIRST and fallback["reason"] == "third_fallback" and fallback["position"].is_equal_approx(ANCHOR + Vector3.UP * 1.56), "too-short boom falls back to the checked first-person eye without changing mode")
	var hidden := state.solve(ANCHOR, 0.0, 0.0, ceiling.trace)
	check(not hidden["visible"] and hidden["reason"] == "eye_clearance" and not hidden.has("position"), "insufficient eye clearance returns no stale pose")
	check(state.solve(ANCHOR, 0.0, 0.0, occupied.trace)["reason"] == "eye_occupied", "start inside expanded geometry blocks the view")
	check(not state.solve(ANCHOR, NAN, 0.0, open.trace)["visible"] and not state.solve(ANCHOR, 0.0, 0.0, Callable())["visible"], "nonfinite inputs and missing provider fail closed")
	var malformed := func(_a, _b, _r): return {"ok": true, "occupied": false, "hit": false, "distance": 0.2}
	check(state.solve(ANCHOR, 0.0, 0.0, malformed)["reason"] == "eye_probe_error", "provider cannot silently report short open clearance")
	malformed = func(_a, _b, _r): return {"ok": true, "occupied": false, "hit": true, "distance": INF}
	check(not state.solve(ANCHOR, 0.0, 0.0, malformed)["visible"], "unbounded provider distance denied")
	var bad_arm := func(a: Vector3, b: Vector3, _radius: float):
		return {"ok": false} if (b - a).z > 1.0 else {"ok": true, "hit": false, "occupied": false, "distance": a.distance_to(b)}
	check(state.solve(ANCHOR, 0.0, 0.0, bad_arm)["reason"] == "arm_probe_error", "invalid boom data masks rather than reusing earlier pose")
	state.request(State.Mode.FIRST, 1)
	state.commit(1)
	var first := state.solve(ANCHOR, 0.0, 6.0, open.trace)
	check(first["effective"] == State.Mode.FIRST and is_equal_approx(first["forward"].y, sin(State.MAX_PITCH)) and first["fov"] == 76.0, "first-person pitch clamped below look-at singularity")
	state.request(State.Mode.PHONE, 2)
	state.commit(2)
	var phone := state.solve(ANCHOR, 0.0, 0.0, open.trace)
	check(phone["visible"] and phone["effective"] == State.Mode.PHONE and phone["fov"] < first["fov"] and phone["position"].y < first["position"].y, "phone uses a separate isolated narrower camera pose")
	check(not state.solve(ANCHOR, 0.0, 0.0, ceiling.trace)["visible"], "phone cannot bypass head clearance")


func _malformed_probes() -> void:
	var state := State.new()
	var cases: Array = [
		null, {}, {"hit": false, "occupied": false, "distance": 1.0},
		{"ok": null, "hit": false, "occupied": false, "distance": 1.0},
		{"ok": 1, "hit": false, "occupied": false, "distance": 1.0},
		{"ok": "true", "hit": false, "occupied": false, "distance": 1.0},
		{"ok": [], "hit": false, "occupied": false, "distance": 1.0},
		{"ok": false},
		{"ok": true, "hit": 1, "occupied": false, "distance": 1.0},
		{"ok": true, "hit": false, "occupied": "false", "distance": 1.0},
	]
	for payload in cases:
		var bad_eye := func(_origin, _finish, _radius): return payload
		var bad_arm := func(origin: Vector3, finish: Vector3, _radius):
			if absf(finish.z - origin.z) > 1.0:
				return payload
			return {"ok": true, "hit": false, "occupied": false, "distance": origin.distance_to(finish)}
		for lane in [["eye", bad_eye], ["arm", bad_arm]]:
			var result := state.solve(ANCHOR, 0.0, 0.0, lane[1])
			check(result.get("visible") is bool and not result["visible"] and result.get("reason") == lane[0] + "_probe_error" and not result.has("position"), "typed malformed %s probe fails closed: %s" % [lane[0], var_to_str(payload)])


func _native_entry(lab) -> void:
	var rig: Camera3D = lab.get_node("Rig")
	var row: HFlowContainer = lab.get_node("UI/Top/Stack/ModeRow")
	var mask: ColorRect = lab.get_node("UI/Mask")
	var phone_mark: Label = lab.get_node("UI/PhoneMark")
	check(rig.is_current() and lab.snapshot()["effective"] == State.Mode.THIRD and not mask.visible, "native scene boot has its own active third-person rig")
	row.get_node("First").pressed.emit()
	row.get_node("Phone").pressed.emit()
	row.get_node("Back").pressed.emit()
	await process_frame
	await process_frame
	check(lab.state.mode() == State.Mode.THIRD and not phone_mark.visible, "native rapid mode buttons ignore both outdated deferred commits")
	row.get_node("First").pressed.emit()
	await process_frame
	await process_frame
	check(lab.state.mode() == State.Mode.FIRST and is_equal_approx(rig.fov, 76.0), "native first button commits to the local rig")
	row.get_node("Phone").pressed.emit()
	await process_frame
	await process_frame
	check(phone_mark.visible and is_equal_approx(rig.fov, 54.0) and rig.global_position.is_equal_approx(lab.snapshot()["position"]), "native phone overlay and transform follow a valid committed intent")
	row.get_node("Gate").pressed.emit()
	check(lab.state.mode() == State.Mode.FIRST and not phone_mark.visible and row.get_node("Phone").disabled, "native phone revocation restores first person")
	row.get_node("Third").pressed.emit()
	await process_frame
	await process_frame
	row.get_node("Fixture").pressed.emit()
	check(lab.snapshot().get("clipped") and rig.global_position.z < 2.03, "native wall scenario updates the rig without crossing its clearance")
	check(lab.choose_fixture("tight") and lab.snapshot()["effective"] == State.Mode.FIRST, "native tight scenario applies fallback")
	check(lab.choose_fixture("ceiling") and mask.visible and not rig.is_current(), "blocked transition shows mask and clears own camera")
	check(not lab.choose_fixture("foreign") and mask.visible, "unknown scenario leaves the safe state intact")
	check(lab.choose_fixture("open") and not mask.visible and rig.is_current() and lab.snapshot()["effective"] == State.Mode.THIRD, "open fixture restores the requested mode without reissuing an old transition")
