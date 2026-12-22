extends "res://qa/yozgand_solo_handbrake_test.gd"
## Production Solo, real driver-door input and Opel sound. Desktop lifecycle
## notification simulation only; not a physical Android OS or speaker test.
func audio_ready(sound: Node3D) -> bool:
	if not sound._engine_live: return false
	for key: String in ["engine_idle","engine_mid","engine_load"]:
		var stream := sound._players.get(key) as AudioStreamPlayer3D
		if is_instance_valid(stream) and stream.playing and stream.volume_db > -40.0:
			return true
	return false

func run() -> void:
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK: quit(1); return
	for _i in 180:
		await process_frame
		game = current_scene
		if is_instance_valid(game) and is_instance_valid(game.find_child("SoloButton",true,false)): break
	await ticks(6)
	if not check(is_instance_valid(game) and await button("SoloButton"),"native title starts Solo by touch"): quit(1); return
	for _i in 2200:
		if mounted(): break
		await physics_frame
	if not check(mounted(),"production fleet and session mounted"): quit(1); return
	world=game.session.world; actor=game.session.visitor; fleet=game.session.fleet; hud=game.session.visit_controls; car=fleet.cars[0]
	var door: Vector3 = fleet.door_position(car,0)
	door.y=world.visit_floor_at(door.x,door.z)+.07
	actor.reset_motion();actor.global_position=door;actor.last_safe_position=door
	world.set_visit_focus(door);await ticks(20)
	if not check(await tap_control(&"context",75) and fleet.current==car and fleet.is_driver(),"driver boards stock Opel by door touch"): quit(1); return
	var sound: Node3D=fleet.car_sound
	if not check(is_instance_valid(sound),"production district car audio ready"): quit(1); return
	for _i in 120:
		if audio_ready(sound): break
		await physics_frame
	var ignition: int=int(sound._fired.get("engine_start",0))
	if not check(audio_ready(sound) and ignition==1,"engine running with original startup cue and loop"): quit(1); return
	var gas: Vector2=hud.action_centers()[&"accelerate"]
	screen(gas,70,true);await ticks(45);screen(gas,70,false)
	check(speed()>.2,"throttle uses real vehicle physics before backgrounding")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await ticks(12)
	check(not sound.is_audible() and not audio_ready(sound),"background silences the engine sound without an ignition cue")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await ticks(12)
	check(not sound.is_audible() and not audio_ready(sound),"focus alone cannot resume while the app remains paused")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	for _i in 120:
		if audio_ready(sound): break
		await physics_frame
	check(audio_ready(sound) and fleet.is_driver(),"resumed engine loop and same driver seat")
	var final: int=int(sound._fired.get("engine_start",0))
	check(final==ignition,"no fabricated engine restart after fully resuming the app")
	print("ASTRA_RESUME_LIVE ",checks-failures,"/",checks," ignition_before=",ignition," ignition_after=",final)
	game.return_to_menu();await ticks(8)
	quit(int(failures>0))
