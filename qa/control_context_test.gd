extends SceneTree
## Real viewport touch events exercise the mode changes used by Android.
const Controls=preload("res://game/touch_controls.gd")
var controls: Control
var actions: Array[StringName]=[]
var checks: Array[Dictionary]=[]
var captures:=0

func _initialize() -> void: _run.call_deferred()

func check(title: String, passed: bool, detail: Variant="") -> void:
	checks.append({"test":title,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+title+" "+str(detail))

func touch(id: int, at: Vector2, pressed: bool, canceled:=false) -> void:
	var e:=InputEventScreenTouch.new()
	e.index=id;e.position=at;e.pressed=pressed;e.canceled=canceled
	Input.parse_input_event(e);Input.flush_buffered_events()

func drag(id: int, at: Vector2) -> void:
	var e:=InputEventScreenDrag.new();e.index=id;e.position=at
	Input.parse_input_event(e);Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	Engine.max_fps=60
	root.size=Vector2i(1280,720)
	controls=Controls.new();root.add_child(controls)
	controls.action_requested.connect(func(action: StringName): actions.append(action))
	controls.context_pressed.connect(func(): captures+=1)
	await frames(3)
	controls.context_action=&"vehicle_enter"
	var button: Vector2=controls.action_centers()[&"context"]
	touch(1,button,true)
	await create_timer(0.10).timeout
	check("door touch-down captures target but does not enter",actions.is_empty() and captures==1)
	touch(1,button,false)
	check("short release enters exactly once",actions==[&"vehicle_enter"])
	actions.clear()
	touch(2,button,true)
	await create_timer(0.64).timeout
	check("holding opens door once before release",actions==[&"vehicle_hold"])
	await create_timer(0.30).timeout
	touch(2,button,false)
	check("held release never emits short entry",actions==[&"vehicle_hold"] and controls.deferred_presses.is_empty())
	actions.clear()
	touch(3,button,true);await frames(2);touch(3,button,false,true)
	check("Android canceled pointer performs no action",actions.is_empty())
	touch(4,button,true);await frames(2)
	controls.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	touch(4,button,false)
	check("backgrounding cancels pending entry",actions.is_empty() and controls.deferred_presses.is_empty())
	touch(5,button,true);touch(6,button,true)
	await create_timer(0.60).timeout
	touch(6,button,false);touch(5,button,false)
	check("two context fingers cannot double-activate",actions==[&"vehicle_hold"])
	actions.clear();controls.reset_input()
	controls.context_action=&"pickup"
	touch(7,button,true)
	check("ordinary context actions remain immediate",actions==[&"pickup"])
	touch(7,button,false);controls.reset_input()
	for at in [Vector2(100,100),Vector2(900,600),Vector2(900,100)]:
		touch(8,at,true)
		check("joystick excluded outside lower-left quarter "+str(at),controls.movement_finger==-1)
		touch(8,at,false)
	var origin:=Vector2(250,560)
	touch(10,origin,true);drag(10,origin+Vector2(70,-50))
	touch(11,Vector2(850,350),true);drag(11,Vector2(920,390))
	check("independent movement and camera owners",controls.movement_finger==10 and controls.look_finger==11 and controls.movement().length()>0.7 and controls.consume_look().length()>60)
	controls.reset_input();actions.clear()
	controls.vehicle_mode=true;controls.driver_controls=true
	var gas: Vector2=controls.action_centers()[&"accelerate"]
	var brake: Vector2=controls.action_centers()[&"brake"]
	touch(12,gas,true);touch(13,origin,true);drag(13,origin+Vector2.RIGHT*72)
	check("driver can steer while pressing accelerator",controls.drive_input().x==1 and controls.drive_input().y>0.75)
	touch(14,brake,true)
	check("third finger applies independent brake",controls.drive_input().z==1)
	touch(12,gas,false);touch(14,brake,false)
	check("pedal releases clear acceleration and braking",controls.drive_input().x==0 and controls.drive_input().z==0)
	var reverse: Vector2=controls.action_centers()[&"reverse"]
	touch(15,reverse,true);touch(15,reverse,false);touch(12,gas,true)
	check("reverse selector changes actual drive command",controls.drive_input().x==-1)
	controls.phone_focus=true
	check("phone focus suppresses vehicle input",controls.drive_input()==Vector3.ZERO and not controls.action_centers().has(&"accelerate"))
	controls.reset_input();touch(16,origin,true);drag(16,origin+Vector2(40,-30))
	check("phone focus cannot capture movement finger",controls.movement_finger==-1 and controls.look_finger==-1)
	controls.phone_focus=false;controls.driver_controls=false
	check("passenger has exit but no driving controls",controls.drive_input()==Vector3.ZERO and controls.action_centers().has(&"exit_vehicle") and not controls.action_centers().has(&"accelerate"))
	controls.vehicle_mode=false;controls.reset_input()
	check("on-foot HUD restored without Store map or run buttons",controls.action_centers().has(&"jump") and controls.action_centers().has(&"phone") and not controls.action_centers().has(&"store") and not controls.action_centers().has(&"map") and not controls.action_centers().has(&"sprint"))
	var jump_at:Vector2=controls.action_centers()[&"jump"]
	touch(20,origin,true);drag(20,origin+Vector2(0,-80))
	touch(21,Vector2(850,350),true);touch(22,jump_at,true)
	check("ordinary shore jump owns its independent action finger",controls.action_fingers.get(22)==&"jump" and actions.back()==&"jump")
	actions.clear();controls.set_swimming_mode(true)
	check("deep-water HUD exposes camera but no unusable jump or phone",not controls.action_centers().has(&"jump") and not controls.action_centers().has(&"phone") and controls.action_centers().has(&"camera"))
	check("water transition retires only hidden action owners",not controls.action_fingers.has(22) and controls.movement_finger==20 and controls.look_finger==21 and controls.movement().length()>.9)
	for code:Key in [KEY_SPACE,KEY_P]:
		var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=true
		Input.parse_input_event(event);Input.flush_buffered_events()
		event=InputEventKey.new();event.physical_keycode=code;event.pressed=false
		Input.parse_input_event(event);Input.flush_buffered_events()
	touch(22,jump_at,false)
	check("hidden swim actions reject key presses and stale touch release",actions.is_empty())
	controls.set_swimming_mode(false)
	check("shore restores actions without reviving the old action owner",controls.action_centers().has(&"jump") and controls.action_centers().has(&"phone") and not controls.action_fingers.has(22) and controls.movement_finger==20 and controls.look_finger==21)
	touch(23,jump_at,true);touch(23,jump_at,false)
	check("a fresh shore touch activates jump once",actions==[&"jump"])
	controls.reset_input()
	var passed:=true
	for result in checks: passed=passed and result.passed
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/control-context.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"source":"Real Godot viewport touch events; not physical Android input"},"\t"));file.close()
	if passed: print("OROM_CONTROL_CONTEXT_OK: ",checks.size()," input lifecycle checks")
	quit(0 if passed else 1)
