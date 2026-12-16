extends SceneTree

const Gate := preload("res://click_gate.gd")
const Lab := preload("res://handset_lab.tscn")
const WINDOW := Rect2(0, 0, 260, 100)
const BOX := Rect2(20, 22, 220, 56)
const INSIDE := Vector2(120, 49)
const OUTSIDE := Vector2(-1, -1)
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error("FAIL: " + label)

func run() -> void:
	model()
	await native()
	if failures == 0:
		print("HANDSET_GATE_PASS ", checks)
	quit(1 if failures else 0)

func model() -> void:
	var g := Gate.new()
	check(g.begin(1, INSIDE) == null, "starts closed")
	g.configure(true, WINDOW, BOX)
	for wrong in [OUTSIDE, BOX.end, Vector2(NAN, 0), Vector2(60, INF)]:
		check(g.begin(1, wrong) == null, "bad projected position")
	check(g.begin(-1, INSIDE) == null and g.begin(1, INSIDE, true) == null, "bad/canceled down")
	var p := g.begin(1, INSIDE)
	check(p != null and g.begin(1, INSIDE) == null and g.begin(2, INSIDE) == null, "exclusive lease")
	check(not g.finish(null, 1, INSIDE) and not g.finish(Gate.Permit.new(), 1, INSIDE)
		and not g.finish(p, 2, INSIDE), "unmatched or forged terminal")
	check(g.move(p, 1, INSIDE) and g.finish(p, 1, INSIDE) and not g.finish(p, 1, INSIDE), "one-shot valid")
	g.configure(true, WINDOW, BOX)
	p = g.begin(1, INSIDE)
	check(not g.move(p, 1, OUTSIDE) and not g.move(p, 1, INSIDE) and not g.finish(p, 1, INSIDE),
		"leaving target latches cancellation")
	p = g.begin(1, INSIDE)
	check(not g.finish(p, 1, INSIDE, true) and not g.finish(p, 1, INSIDE), "canceled release cannot retry")
	p = g.begin(1, INSIDE)
	g.configure(false, WINDOW, BOX)
	check(g.begin(2, INSIDE) == null, "focus closed")
	g.configure(true, WINDOW, BOX)
	var newer := g.begin(1, INSIDE)
	check(newer != p and not g.finish(p, 1, INSIDE) and g.finish(newer, 1, INSIDE), "same index reused after reopening")
	p = g.begin(1, INSIDE)
	g.configure(true, WINDOW, BOX)
	check(g.finish(p, 1, INSIDE), "unchanged geometry preserves a pending valid tap")
	p = g.begin(1, INSIDE)
	g.configure(true, WINDOW, BOX.grow(-5))
	check(not g.finish(p, 1, INSIDE), "layout change retires old permit")
	p = g.begin(1, INSIDE)
	g.invalidate()
	check(not g.finish(p, 1, INSIDE), "same geometry replacement retires old permit")
	g.configure(true, Rect2(0, 0, 80, 95), BOX)
	check(g.begin(1, INSIDE) == null and g.begin(1, Vector2(79, 60)) != null, "effective target clipped to viewport")
	g.configure(true, Rect2(0, 0, 0, 95), BOX)
	check(g.begin(1, Vector2(45, 60)) == null, "invalid geometry fails closed")

func native() -> void:
	var lab = Lab.instantiate()
	root.add_child(lab)
	await process_frame
	var target: Button = lab.target
	var witness := {"down": 0, "up": 0}
	target.button_down.connect(func(): witness.down += 1)
	target.button_up.connect(func(): witness.up += 1)
	var at := target.get_global_rect().get_center()
	var cold: Gate.Permit = lab.begin(4, at)
	check(lab.finish(cold, 4, at) and lab.clicks == 1 and witness.down == 1 and witness.up == 1,
		"cold subviewport generates one native click without hover warmup")
	# Minimal historical risk witness, not a stock runtime test:
	# Correctly classified canceled touch, converted to regular mouse-up without its bit.
	var canceled_touch := InputEventScreenTouch.new()
	canceled_touch.position = at
	canceled_touch.canceled = true
	canceled_touch.pressed = false
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	lab.surface.push_input(hover, true)
	check(lab.surface.gui_get_hovered_control() == target, "isolated hit reaches the native target")
	lab.surface.push_input(lab._mouse(at, true), true)
	lab.surface.push_input(lab._mouse(canceled_touch.position, canceled_touch.pressed), true)
	check(canceled_touch.canceled and lab.clicks == 2, "unmarked mouse-up reproduces canceled-touch conversion risk")
	var start: int = lab.clicks
	var observed: int = witness.down
	var p: Gate.Permit = lab.begin(7, at)
	check(p != null and witness.down == observed and not target.button_pressed, "preflight delivers no raw down")
	check(not lab.finish(p, 7, at, true) and lab.clicks == start, "canceled tap reaches no native callback")
	p = lab.begin(7, at)
	check(not lab.finish(p, 7, OUTSIDE) and lab.clicks == start, "outside tap reaches no callback")
	p = lab.begin(7, at)
	check(not lab.move(p, 7, OUTSIDE) and not lab.finish(p, 7, at) and lab.clicks == start, "early leave never rearms")
	p = lab.begin(7, at)
	lab.set_route_available(false)
	lab.set_route_available(true)
	check(not lab.finish(p, 7, at) and lab.clicks == start, "reopened route cannot receive old tap")
	p = lab.begin(7, at)
	lab.replace_route()
	check(not lab.finish(p, 7, at) and lab.clicks == start, "replacement invalidates even if coordinate unchanged")
	p = lab.begin(7, at)
	lab.hide()
	lab.show()
	check(not lab.finish(p, 7, at) and lab.clicks == start, "hidden/reopened scene cannot receive old tap")
	p = lab.begin(7, at)
	target.hide()
	target.show()
	check(not lab.finish(p, 7, at) and lab.clicks == start, "hidden/replaced target cannot receive old tap")
	p = lab.begin(7, at)
	target.position += Vector2(1, 0)
	check(not lab.finish(p, 7, at) and lab.clicks == start, "layout invalidates old tap")
	p = lab.begin(7, at)
	lab.set_target_enabled(false)
	check(not lab.finish(p, 7, at) and lab.clicks == start, "when disabled can never commit")
	lab.set_target_enabled(true)
	lab.set_target_action_mode(BaseButton.ACTION_MODE_BUTTON_PRESS)
	check(lab.begin(7, at) == null, "non-release native target not supported")
	lab.set_target_action_mode(BaseButton.ACTION_MODE_BUTTON_RELEASE)
	check(witness.down == observed and not target.button_pressed, "no virtual pointer held after any aborted sequence")
	p = lab.begin(7, at)
	check(lab.finish(p, 7, at) and not lab.finish(p, 7, at), "commit exactly once")
	check(lab.clicks == start + 1 and witness.down == observed + 1 and witness.up == witness.down and not target.button_pressed,
		"valid committed native down/up pair")
	await _target_lifecycle_regressions(lab, at)
	var after_target_lifecycle: int = lab.clicks
	p = lab.begin(7, at)
	root.remove_child(lab)
	check(not lab.finish(p, 7, at) and lab.clicks == after_target_lifecycle, "detached caller cannot click")
	root.add_child(lab)
	await process_frame
	var returned: Gate.Permit = lab.begin(7, at)
	check(returned != p and not lab.finish(p, 7, at) and lab.finish(returned, 7, at)
		and lab.clicks == after_target_lifecycle + 1, "reattached viewport allows a fresh exact click")
	p = lab.begin(7, at)
	target.queue_free()
	check(p != null and not lab.finish(p, 7, at) and lab.clicks == after_target_lifecycle + 1,
		"target queued for deletion cannot click even before frame ends")
	await process_frame
	check(lab.begin(7, at) == null, "freed target fails closed")
	lab.queue_free()
	await process_frame


func _target_lifecycle_regressions(lab, at: Vector2) -> void:
	var target: Button = lab.target
	var unchanged: int = lab.clicks
	var p: Gate.Permit = lab.begin(11, at)
	lab.set_target_enabled(false)
	lab.set_target_enabled(true)
	check(p != null and not lab.finish(p, 11, at) and lab.clicks == unchanged,
		"disable/re-enable between samples retires old permit")
	unchanged = lab.clicks
	p = lab.begin(11, at)
	lab.set_target_action_mode(BaseButton.ACTION_MODE_BUTTON_PRESS)
	lab.set_target_action_mode(BaseButton.ACTION_MODE_BUTTON_RELEASE)
	check(p != null and not lab.finish(p, 11, at) and lab.clicks == unchanged,
		"action-mode change and reset between samples retire old permit")
	unchanged = lab.clicks
	p = lab.begin(11, at)
	lab.surface.remove_child(target)
	lab.surface.add_child(target)
	check(p != null and not lab.finish(p, 11, at) and lab.clicks == unchanged,
		"same target detach/re-add between samples retires old permit")
	var fresh: Gate.Permit = lab.begin(11, at)
	lab.set_target_enabled(true)
	lab.set_target_action_mode(BaseButton.ACTION_MODE_BUTTON_RELEASE)
	check(fresh != p and not lab.finish(p, 11, at) and lab.finish(fresh, 11, at),
		"same-index stale never consumes fresh; no-op policy setters leave fresh valid")
	check(lab.clicks == unchanged + 1, "only new permit dispatches after target lifecycle transitions")
	await process_frame
