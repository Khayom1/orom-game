extends SceneTree
## Isolated engine replay only, after authority and a confirmed exclusive lease.
## It does not instantiate Main, touch a checkpoint, start LAN or represent physical handset acceptance.
const Gate = preload("res://game/lr102_startup_input_gate.gd")
const Touch = preload("res://game/touch_controls.gd")
const SLOT := "user://OROM-world-v2-slot-02.save"
const SHA := "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, name: String) -> void:
	if not value:
		failures.append(name)

func run() -> void:
	var touch := Touch.new()
	touch.enabled = false
	root.add_child(touch)
	# Stock _ready enables input itself. The Main patch re-closes processing after attachment.
	check(touch.is_processing_input(), "stock touch _ready reasserts engine input")
	var old_touch_process := touch.is_processing()
	var old_touch_input := touch.is_processing_input()
	touch.set_process_input(false)
	touch.set_process(false)
	var before := touch.max_touch_count
	var touch_input := InputEventScreenTouch.new()
	touch_input.pressed = true
	touch_input.index = 0
	touch_input.position = Vector2(80,300)
	Input.parse_input_event(touch_input)
	await process_frame
	check(touch.max_touch_count == before and not touch.is_processing_input() and not touch.is_processing(),
		"processing hold defers no stale touch ownership")
	var gate := Gate.new()
	check(gate.arm("new",37,SLOT,SHA,193), "New staged with exact local capability")
	check(not gate.admit(36,SLOT,SHA,193,"offline","held","place_once",true,true,true), "stale ticket")
	check(not gate.admit(37,SLOT,SHA,193,"offline","restored","checkpoint_restored",true,true,true), "cross-intent refusal")
	check(not gate.admit(37,SLOT,SHA,193,"offline","held","place_once",true,true,false), "write admission refused")
	check(gate.admit(37,SLOT,SHA,193,"offline","held","place_once",true,true,true), "exact read-only input outcome")
	touch.reset_input()
	touch.enabled = true
	touch.set_process_input(old_touch_input)
	touch.set_process(old_touch_process)
	check(touch.is_processing_input() and touch.is_processing(), "capture restores exactly prior processing flags")
	check(not gate.continued_binding("hosting","held",true,true), "network role cannot reuse local authority")
	gate.invalidate()
	check(not gate.continued_binding("offline","held",true,true), "offline return cannot reopen consumed permission")
	var lan := Gate.new()
	check(lan.arm("lan_guest",39,"","",912), "lobby-only registration")
	check(not lan.admit(39,"","",912,"offline","held","place_once",true,true,true), "LAN cannot use solo output")
	var restore := Gate.new()
	check(restore.arm("continue",42,SLOT,SHA,901), "explicit selected Continue")
	check(not restore.admit(42,SLOT,SHA,901,"offline","blocked","checkpoint_restored",true,true,true),
		"failed restore cannot open local input")
	check(restore.admit(42,SLOT,SHA,901,"offline","restored","checkpoint_restored",true,true,true),
		"Continue independently needs exact restored receiver")
	print(JSON.stringify({"scope":"isolated policy and stock touch process only; no Main, device or save", "failures":failures}))
	quit(0 if failures.is_empty() else 1)
