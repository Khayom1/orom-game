extends SceneTree
## Real stock interaction with qualified touch release. No manual calls to play speech.
const S:=preload("res://game/people/district_schedule.gd")
var pass_count:=0
var fail_count:=0
var game:Node3D
var session:CanvasLayer
var director:Node3D
var market:Node3D
func _initialize()->void:run.call_deferred()
func check(ok:bool,message:String)->bool:
	if ok:pass_count+=1
	else:fail_count+=1;printerr("PEOPLE_FAIL ",message)
	return ok
func frames(n:int)->void:
	for i in n:await physics_frame
func finish()->void:
	print("PEOPLE_NATIVE ",pass_count,"/",pass_count+fail_count)
	if is_instance_valid(game):game.queue_free()
	await process_frame
	quit(1 if fail_count else 0)
func set_clock(m:int)->void:market.clock.elapsed=float(m-476)
func look_at_feet(v:Vector3)->void:
	var p:=Vector3(v.x,session.world.visit_floor_at(v.x,v.z)+.15,v.z)
	session.visitor.reset_motion();session.visitor.global_position=p;session.visitor.last_safe_position=p;session.world.set_visit_focus(p)
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame;game=current_scene
	var btn:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(btn) and btn.is_visible_in_tree(),"title button"):await finish();return
	var pt:=root.get_final_transform()*btn.get_global_rect().get_center()
	for press:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pt;e.pressed=press;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for i in 1800:
		await process_frame;session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"go through native Solo"):await finish();return
	market=session.world.get_node_or_null("DistrictMarketLife")
	director=market.get_node_or_null("DistrictResidents") if market else null
	if not check(director!=null,"new canonical people director under stock market"):await finish();return
	var c:Control=session.visit_controls;var speech:Node=director.speech
	speech.mute_for_qa=true;speech.snooze=1e6
	look_at_feet(director.landmarks.y_clinic[0]+Vector3.BACK*1.4);set_clock(574);await frames(170)
	var found:=""
	for id:String in director.walkers:
		var a:CharacterBody3D=director.walkers[id]
		if a.site!="y_clinic":continue
		for v:Vector3 in [Vector3.BACK, Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
			look_at_feet(a.global_position+v*1.1);await frames(24)
			if c.context_action==speech.ACTION and not speech.current_id.is_empty() and c.action_centers().has(&"context"):
				found=speech.current_id;break
		if found!="":break
	if not check(found!="","clinic visitor naturally offers native conversation icon; current="+str(c.context_action)):await finish();return
	var at:Vector2=root.get_final_transform()*c.action_centers()[&"context"]
	var old:int=speech.tap_count
	check(c.get_meta(&"qualified_context_identity","")=="person:"+found,"identity bound to the real offered conversation")
	touch(at,true);await process_frame
	check(speech.tap_count==old,"down never speaks")
	touch(at,false);await process_frame
	check(speech.tap_count==old+1 and speech.last_speaker==found and speech.audio.stream!=null,"one full release speaks with the right canonical voice")
	check(speech.caption.visible and String(director.rows[found].name) in speech.caption.text and speech.last_line in speech.caption.text,"matching named Tajik caption")
	var speaking_actor:CharacterBody3D=director.walkers[found];var peak:=0.;var silent:=0
	for i in 55:
		await physics_frame;peak=maxf(peak,speaking_actor.mouth_level)
		if speaking_actor.mouth_level<.2:silent+=1
	check(peak>.48 and silent>0,"the visible speaking actor uses real clip-specific mouth envelope, not a looping sine")
	speech.audio.stop();speech._end_pose()
	check(is_zero_approx(speaking_actor.mouth_level),"interrupted voice closes original jaw")
	old=speech.tap_count;touch(at,true);await process_frame
	touch(at,false,true);await process_frame
	check(speech.tap_count==old,"Android cancelled touch is silent")
	touch(at,true);await process_frame;drag(at+Vector2(-120,-114));await process_frame;touch(at,false);await process_frame
	check(speech.tap_count==old,"drag-out then release on icon is silent")
	touch(at,true);await process_frame
	# Move to the second real resident in this same clinic, preserving unchanged hand and caption.
	var swapped:=""
	for id:String in director.walkers:
		var a:CharacterBody3D=director.walkers[id]
		if a.site!="y_clinic" or id==found:continue
		for v:Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
			look_at_feet(a.global_position+v*.80);await frames(21)
			if c.context_action==speech.ACTION and not speech.current_id.is_empty() and speech.current_id!=found:
				swapped=speech.current_id;break
		if swapped!="":break
	check(swapped!="" and c.context_label=="Суҳбат","real clinic provider changed while same hand held; from="+found+" to="+swapped)
	touch(at,false);await process_frame
	check(speech.tap_count==old,"changing a person under same icon+caption cannot commit")
	touch(at,true);await process_frame;c.hud_visible=false;touch(at,false);await process_frame;c.hud_visible=true
	check(speech.tap_count==old,"hidden control does not speak")
	# Verify relinquishing this controller never clears another subsystem's lease.
	c.context_action=&"solo_shared_taxi_board";c.set_meta(&"qualified_context_identity","taxi:876543")
	speech._release()
	check(c.context_action==&"solo_shared_taxi_board" and c.get_meta(&"qualified_context_identity","")=="taxi:876543","audio cannot steal taxi lease")
	print("PEOPLE_TOUCH id=",found," other=",swapped," explicit=",speech.tap_count," rendered_caption=",speech.last_line)
	await finish()
func touch(at:Vector2,down:bool,cancel:bool=false)->void:
	var e:=InputEventScreenTouch.new();e.index=2;e.position=at;e.pressed=down;e.canceled=cancel
	Input.parse_input_event(e);Input.flush_buffered_events()
func drag(at:Vector2)->void:
	var e:=InputEventScreenDrag.new();e.index=2;e.position=at;e.relative=Vector2(-120,-114)
	Input.parse_input_event(e);Input.flush_buffered_events()
