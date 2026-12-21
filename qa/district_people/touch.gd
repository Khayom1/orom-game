extends SceneTree
## Real title -> Solo, existing walkers, no simulated resident, no manual speech calls.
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

	var bazaar:bool="--bazaar" in OS.get_cmdline_user_args()
	if "--village-clinic" in OS.get_cmdline_user_args():
		look_at_feet(director.landmarks.y_clinic[0]+Vector3.BACK*1.4);set_clock(574)
	else:
		# The current village consultation has one doctor behind a real wall.
		# Observe an actual overlapping appointment on the Panj roster instead
		# of placing a second doctor or allowing conversations through walls.
		set_clock(554 if bazaar else 638);look_at_feet(session.world.panj.approach_origin)
		for i in 550:
			await physics_frame
			if is_instance_valid(director.classroom):break
		var building:Node3D=session.world.panj.art.get("bazaar" if bazaar else "hospital")
		if not check(is_instance_valid(building),"Panj destination actually loaded"):await finish();return
		look_at_feet(building.to_global(Vector3(1.2,0,3.35) if bazaar else Vector3(3.23,0,.74)))

	var ids:Array[String]=[];var lines:Array[String]=[];var pos:Array[Vector3]=[]
	var no_button:=true;var same_actor:=false;var saw_voice:=false;var mouth_peak:=0.
	var count:int=speech.ambient_count;var old:int=speech.completed
	for i in 2000:
		await physics_frame
		no_button=no_button and c.context_action not in [&"talk",&"district_people_talk"]
		if speech.ambient_count>count:
			count=speech.ambient_count
			# Deliberately exercise physics/audio clock mismatch without turning
			# off the actual audio, staging a fake NPC or modifying the roster.
			if "--clock-drift" in OS.get_cmdline_user_args():Engine.time_scale=1.32 if ids.is_empty() else 1.
			ids.append(speech.last_speaker);lines.append(speech.caption.text);pos.append(speech.audio.global_position)
			saw_voice=saw_voice or (speech.audio.playing and speech.audio.stream!=null and speech.audio.stream.get_length()>.5)
			if not speech.pair.is_empty():
				var a:Node3D=speech._body(speech.pair[0]);var b:Node3D=speech._body(speech.pair[1])
				same_actor=same_actor or (a==b)
				print("NATURAL_TURN ",speech.last_speaker," ",speech.caption.text," ",speech.audio.stream.resource_path," site=",speech.pair[0].site)
		if director.walkers.has(speech.last_speaker):mouth_peak=maxf(mouth_peak,director.walkers[speech.last_speaker].mouth_level)
		if speech.completed>old:break
	Engine.time_scale=1.
	check(no_button,"no NPC hand-offer on the stock HUD")
	check(ids.size()==2 and ids[0]!=ids[1] and not same_actor,"two distinct existing people took turns unaided "+str(ids))
	check(pos.size()==2 and pos[0].distance_to(pos[1])>.2 and pos[0].distance_to(pos[1])<=speech.RANGE,"audio emitted from two nearby distinct bodies")
	check(lines.size()==2 and lines[0]!=lines[1] and saw_voice,"different matching text and playing native voice streams")
	check(mouth_peak>.15,"syllables drove real resident jaw")
	check(speech.audio.max_polyphony==1 and speech.completed>old,"non-overlapping exchange finished")
	var prior:int=speech.ambient_count;await frames(320)
	check(speech.ambient_count==prior,"courtesy cooldown; no chorus")
	look_at_feet(Vector3(635,0,630));await frames(95)
	check(not speech.audio.playing and not speech.caption.visible and speech.pair.is_empty(),"leaving area clears caption/voice/partner")
	var prior_kind:StringName=c.context_action;var prior_label:String=c.context_label
	speech.pause()
	check(c.context_action==prior_kind and c.context_label==prior_label,"speech shutdown leaves other controls untouched")
	print("NATURAL_TOTAL scans=",speech.scan_count," peak=",mouth_peak," pairs=",speech.completed)
	await finish()
