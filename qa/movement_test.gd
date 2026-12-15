extends SceneTree
## Sends actual Input events through the viewport, then observes physics movement.
const Player = preload("res://game/player.gd")
const Controls = preload("res://game/touch_controls.gd")
var checks: Array[Dictionary] = []
var player: CharacterBody3D
var controls: Control
var world: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func touch(index: int, at: Vector2, pressed: bool, double_tap: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	event.double_tap = double_tap
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var resource := BoxShape3D.new()
	resource.size = size
	shape.shape = resource
	body.add_child(shape)
	world.add_child(body)
	return body

func _run() -> void:
	Engine.max_fps = 60
	root.size = Vector2i(1280, 720)
	world = Node3D.new()
	root.add_child(world)
	box(Vector3(0,-0.5,0),Vector3(60,1,60))
	box(Vector3(0,1,-7),Vector3(8,2,0.4))
	controls = Controls.new()
	root.add_child(controls)
	player = Player.new()
	player.position = Vector3(0,0.1,0)
	player.controls = controls
	world.add_child(player)
	controls.action_requested.connect(func(action: StringName):
		if action == &"jump": player.request_jump()
		if action == &"camera": player.toggle_camera())
	await frames(20)
	check("ground collision", player.is_on_floor(), player.position)
	var floating := Vector2(370, 472)
	touch(3, floating, true)
	touch(6, Vector2(51, 530), true)
	check("joystick spawns at finger and ignores spare movement-side touches", controls.stick_origin == floating and controls.movement_finger == 3 and controls.look_finger == -1)
	touch(6, Vector2(51, 530), false)
	check("no dedicated run button", not controls.action_centers().has(&"sprint"))
	var measured: Array[float] = []
	for radius in [0.06, 0.3, 0.7, 0.84, 1.0, 1.45]:
		drag(3, floating + Vector2.RIGHT * controls.STICK_RADIUS * radius * controls.control_scale())
		await frames(18)
		measured.append(player.locomotion_speed)
	check("dead zone, slow walk, brisk walk, run and capped over-travel",
		measured[0] < 0.01 and measured[1] > 0.32 and measured[1] < 1.1 and measured[2] > 2.1 and measured[2] < 2.5 and measured[3] > measured[2] + 0.5 and measured[4] > 4.5 and absf(measured[4] - measured[5]) < 0.05 and controls.running(), measured)
	touch(3, floating, false)
	await frames(24)
	check("release clears analog running", controls.movement_finger == -1 and not controls.running() and player.locomotion_speed < 0.05)
	controls.left_handed = true
	var mirrored := Vector2(931, 518)
	touch(4, mirrored, true)
	check("legacy layout cannot move strict lower-left-quarter joystick", controls.movement_finger == -1 and controls.look_finger == 4)
	touch(4, mirrored, false)
	controls.left_handed = false
	player.position = Vector3(0, 0.1, 2.0)
	await frames(8)
	var origin: Vector2 = controls.stick_rest()
	var start := player.position
	touch(2, origin, true)
	drag(2, origin + Vector2(0,-76) * controls.control_scale())
	await frames(50)
	var moved := start.distance_to(player.position)
	check("Android finger moves 3D body", moved > 1.5, moved)
	var before_yaw: float = player.yaw
	var before := player.position
	touch(7, Vector2(800,300),true)
	drag(7, Vector2(920,300))
	await frames(20)
	check("simultaneous independent camera finger", absf(player.yaw-before_yaw)>0.15 and before.distance_to(player.position)>0.4, {"yaw":player.yaw,"distance":before.distance_to(player.position)})
	touch(7,Vector2(920,300),false)
	await frames(10)
	check("camera release preserves joystick", controls.movement_finger==2 and controls.movement().length()>0.8)
	var jump_at: Vector2 = controls.action_centers()[&"jump"]
	touch(9,jump_at,true)
	await frames(8)
	check("third finger jumps while moving",player.position.y>0.35,player.position.y)
	touch(9,jump_at,false)
	touch(2,origin,false)
	await frames(55)
	check("released touch stops body",Vector2(player.velocity.x,player.velocity.z).length()<0.02)
	player.position=Vector3(0,0.1,-4)
	player.yaw=0.0
	key(KEY_W,true)
	await frames(120)
	check("solid wall blocks walking",player.position.z > -6.55 and player.position.z < -6.1,player.position.z)
	key(KEY_W,false)
	player.position=Vector3(10,0.1,5)
	await frames(8)
	var walk_start:=player.position
	key(KEY_W,true)
	await frames(40)
	var walking:=walk_start.distance_to(player.position)
	key(KEY_SHIFT,true)
	var run_start:=player.position
	await frames(40)
	var running:=run_start.distance_to(player.position)
	check("running faster than walking",running>walking*1.5,{"walking":walking,"running":running})
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(25)
	check("focus loss clears stuck input",controls.movement()==Vector2.ZERO and not controls.running() and player.velocity.length()<0.05)
	player.toggle_camera()
	await frames(50)
	check("first person reaches head",player.spring_arm.spring_length<0.02)
	player.toggle_camera()
	await frames(40)
	check("third person restores orbit",player.spring_arm.spring_length>3.3)
	player.sit_at(player.position,0.0)
	await frames(4)
	check("sit is stationary",player.sitting and player.velocity.length()<0.05)
	key(KEY_W,true)
	await frames(12)
	check("intentional movement stands up",not player.sitting)
	controls.reset_input()
	# A walkable incline exercises real collision normals and floor snap.
	var slope := box(Vector3(-10,0.9,0),Vector3(4,0.5,8))
	slope.rotation.x = deg_to_rad(12)
	player.position=Vector3(-10,1,3)
	player.yaw=0
	await frames(40)
	var slope_y:=player.position.y
	key(KEY_W,true)
	await frames(70)
	check("walkable slope changes elevation",player.position.y>slope_y+0.25 and player.is_on_floor(),{"start_y":slope_y,"end_y":player.position.y})
	key(KEY_W,false)
	var uphill_y:=player.position.y
	key(KEY_S,true)
	await frames(55)
	check("floor snap follows downhill slope",player.position.y<uphill_y-0.25 and player.is_on_floor(),player.position.y)
	controls.reset_input()
	# Photo mode must have neither drawn controls nor invisible active buttons.
	# Use the same photo signal response as main, driven by real screen events.
	var photo_actions:Array[StringName]=[]
	controls.action_requested.connect(func(action:StringName):
		photo_actions.append(action)
		if action==&"photo":
			controls.hud_visible=not controls.hud_visible
			controls.queue_redraw())
	controls.hud_visible=false
	var settings_at:Vector2=controls.action_centers()[&"settings"]
	touch(14,settings_at,true)
	await frames(2)
	check("HUD-free photo mode has no invisible settings button",photo_actions.is_empty() and controls.look_finger==14 and controls.movement_finger==-1)
	touch(14,settings_at,false)
	touch(15,Vector2(640,360),true,true)
	await frames(2)
	check("Android double tap restores photo HUD without stuck touch",photo_actions==[&"photo"] and controls.hud_visible and controls.movement_finger==-1 and controls.look_finger==-1 and controls.movement()==Vector2.ZERO)
	touch(15,Vector2(640,360),false)
	var glyphs:Dictionary={}
	var complete_font:=true
	for letter in ["ғ","ӣ","қ","ӯ","ҳ","ҷ"]:
		var supported:bool=ThemeDB.fallback_font.has_char(letter.unicode_at(0))
		glyphs[letter]=supported
		complete_font=complete_font and supported
	check("fallback font includes all six Tajik-specific letters",complete_font,glyphs)
	var passed:=true
	for result in checks:
		passed = passed and result.passed
	DirAccess.make_dir_recursive_absolute("res://build")
	var report:=FileAccess.open("res://build/movement.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"renderer":"headless physics; not device performance","checks":checks,"passed":passed},"\t"))
	if passed: print("OROM_MOVEMENT_OK: actual touch, multi-touch, physics, jump, slope, camera, lifecycle")
	quit(0 if passed else 1)
