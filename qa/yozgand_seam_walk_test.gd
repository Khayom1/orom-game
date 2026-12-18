extends SceneTree
## Use actual OROM Main, Settings visit, stock player input across the map seam.
func _initialize() -> void:
	call_deferred("_run")

func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tick(n: int) -> void:
	for _i in n:
		await physics_frame

func _run() -> void:
	var g: Node3D = (load("res://game/main.tscn") as PackedScene).instantiate()
	g.inspection = true
	root.add_child(g)
	await _tick(14)
	_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
	await _tick(4)
	var visit: CanvasLayer = g.yozgand_visit
	if not g.settings_panel.visible:
		printerr("FAIL settings")
		quit(1)
		return
	visit.start_button.pressed.emit()
	for i in 1200:
		if visit.active():
			break
		await process_frame
	if not visit.active():
		printerr("FAIL stock visit")
		quit(1)
		return
	var world: Node3D = visit.world
	var road: Node3D = world.corridor
	var actor: CharacterBody3D = visit.visitor
	var faults := 0
	if not is_instance_valid(road):
		printerr("FAIL route")
		quit(1)
		return
	var s := 1367.5
	for direction: float in [1.0, -1.0]:
		var start: Vector3 = road.point_at(s - direction*8.0)
		var forward: Vector3 = road.point_at(s + direction*8.0)-start
		world.set_visit_focus(start)
		await _tick(4)
		actor.global_position = start+Vector3.UP*.16
		actor.last_safe_position = actor.global_position
		actor.reset_motion()
		actor.yaw = atan2(-forward.x,-forward.z)
		await _tick(10)
		_key(KEY_W, true)
		await _tick(385)
		_key(KEY_W, false)
		await _tick(12)
		var end := actor.global_position
		var over := (end.z-960.0)*direction > 2.0
		var grounded: bool = actor.is_on_floor() and world.valid_visit_position(end)
		if not over or not grounded: faults += 1
		print("NATIVE_SEAM_TRACE ",direction," start=",start," end=",end," grounded=",grounded," crossed=",over)
	visit.close_visit()
	await _tick(10)
	print("NATIVE_SEAM_WALKS ",2-faults,"/2")
	quit(0 if faults == 0 else 1)
