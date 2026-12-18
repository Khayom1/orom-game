extends SceneTree
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("DISTRICT_LIVE_STEP_FAIL ",what)
func ticks(n:int)->void:
	for _i in n:await physics_frame
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	await process_frame
	await process_frame
	await ticks(25)
	if current_scene==null:quit(2);return
	var s:CanvasLayer=current_scene.session
	var sound:Node=s.district_sound
	if not is_instance_valid(sound):quit(3);return
	check(sound.get_parent()==s.world and sound.get_node("InlandWind").playing,"primary world has an active inland ambience")
	var p:CharacterBody3D=s.visitor
	var start:Vector3=p.global_position
	var prior:int=sound._events
	s.visit_controls.keyboard_keys[KEY_W]=true
	await ticks(100)
	s.visit_controls.keyboard_keys.erase(KEY_W)
	await ticks(15)
	var moved:=p.global_position.distance_to(start)
	var played:int=sound._events-prior
	check(moved>1. and played>=2,"real walking emits multiple accepted contacts; distance=%.2f contacts=%d"%[moved,played])
	check(sound._last_kind in [&"earth",&"gravel",&"paving",&"grass"],"street/ground classification "+str(sound._last_kind))
	var toggle:=s.options_rows.get_node("DistrictAudio") as Button
	toggle.button_pressed=false
	check(not sound.get_node("InlandWind").playing and not sound.get_node("ShoeContact").playing,"district mute stops only active zones and steps")
	var silence:int=sound._events
	s.visit_controls.keyboard_keys[KEY_W]=true
	await ticks(70)
	s.visit_controls.keyboard_keys.erase(KEY_W)
	check(sound._events==silence,"no gameplay steps while muted")
	toggle.button_pressed=true
	check(sound.get_node("InlandWind").playing,"district sound toggles back on")
	print("YOZGAND_LIVE_STEP ",checks-failures,"/",checks," actual native contacts=",played)
	toggle.button_pressed=false
	await create_timer(.20,true,false,true).timeout
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if failures else 0)
