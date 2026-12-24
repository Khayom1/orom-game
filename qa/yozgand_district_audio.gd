extends SceneTree
## Native engine audio fixture. Argument after -- is an optional output directory.
## Events in isolated material stems use the real player signal at staged locations.
const Scene=preload("res://game/yozgand/yozgand_real.tscn")
const Player=preload("res://game/player.gd")
const Sound=preload("res://game/yozgand/district_sound.gd")
class Pad extends Control:
	var direction:=Vector2.ZERO
	var fast:=false
	func movement()->Vector2:return direction
	func running()->bool:return fast
	func travel_speed(walk:float,run_speed:float)->float:return run_speed if fast else walk*minf(direction.length(),1.)
	func consume_look()->Vector2:return Vector2.ZERO
	func reset_input()->void:direction=Vector2.ZERO
var errors:Array=[]
var results:Dictionary={}
var evidence:=""
var capture:=AudioEffectCapture.new()
var pcm:=PackedVector2Array()
var native_count:=0
func _initialize()->void:call_deferred("run")
func check(key:String,ok:bool,detail:Variant="")->void:
	results[key]={"ok":ok,"value":detail}
	if not ok:errors.append(key)
func wait_for(seconds:float)->void:
	var end:=Time.get_ticks_msec()+roundi(seconds*1000)
	while Time.get_ticks_msec()<end:
		await process_frame
		var n:=capture.get_frames_available()
		if n>0:pcm.append_array(capture.get_buffer(n))
func save_capture(file:String)->Dictionary:
	var data:=PackedByteArray();data.resize(pcm.size()*2)
	var peak:=0.;var energy:=0.
	for i in pcm.size():
		var a:=float((pcm[i].x+pcm[i].y)*.5)
		peak=maxf(peak,absf(a));energy+=a*a
		data.encode_s16(i*2,roundi(clampf(a,-1.,1.)*32767.))
	var stream:=AudioStreamWAV.new();stream.stereo=false;stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=roundi(AudioServer.get_mix_rate());stream.data=data
	var res:=stream.save_to_wav(evidence+"/"+file) if evidence!="" else OK
	var item:={"frames":pcm.size(),"peak":peak,"rms":sqrt(energy/maxi(1,pcm.size())),"save_ok":res==OK};pcm.clear();return item
func run()->void:
	Engine.max_fps=60
	if not OS.get_cmdline_user_args().is_empty():evidence=OS.get_cmdline_user_args()[0]
	var land:Node3D=Scene.instantiate();root.add_child(land)
	var actor:=Player.new();var pad:=Pad.new();root.add_child(pad);actor.controls=pad
	actor.position=land.arrival_marker()
	actor.water_height=func(_x:float,_z:float)->float:return -INF
	actor.playable_position=Callable(land,"valid_visit_position"); actor.playable_floor=Callable(land,"visit_floor_at")
	root.add_child(actor);land.set_visit_focus(actor.position)
	var snd:=Sound.new();land.add_child(snd);snd.setup(land,actor)
	var bus:=AudioServer.bus_count
	AudioServer.add_bus(bus);AudioServer.set_bus_name(bus,"DistrictQA")
	capture.buffer_length=.75;AudioServer.add_bus_effect(bus,capture)
	snd._foot.bus=&"DistrictQA"
	await wait_for(.5)
	var contact_start:=snd._events
	pad.direction=Vector2(.82,0.);await wait_for(1.5)
	var walking:int=snd._events-contact_start
	pad.fast=true;pad.direction=Vector2(1.,0.);await wait_for(1.45)
	var run_count:int=snd._events-contact_start-walking;pad.direction=Vector2.ZERO
	check("actual grounded walking contacts",walking>=2,walking)
	check("actual grounded sprint contacts",run_count>=3,run_count)
	var motion:=save_capture("01-native-player-walk-run.wav")
	check("native motion produced PCM",motion.rms>.001 and motion.peak<1.,motion)
	await wait_for(.35)
	var last:=snd._events;await wait_for(.46)
	check("stationary player does not emit extra steps",last==snd._events)
	actor.set_physics_process(false)
	var h:Node3D=land.family_layer.houses[121]
	var test_points:={}
	test_points.boards=h.get_node("Anchors/Hall").global_position
	test_points.tile=h.get_node("Anchors/Kitchen").global_position
	test_points.rug=land.get_node("CivicDestinations/mosque/PrayerHall").global_position
	test_points.clinic=land.get_node("CivicDestinations/clinic/Anchors/Waiting").global_position
	test_points.gravel=Vector3(-286.66,land.visit_floor_at(-286.66,-15.81),-15.81)
	test_points.paving=land.corridor.point_at(4200.)
	test_points.panj=land.panj.to_global(Vector3(0,0,-10))
	test_points.earth=Vector3(-721.,land.visit_floor_at(-721.,-691.),-691.)
	test_points.grass=Vector3(380.,land.visit_floor_at(380.,200.),200.)
	var expected:={"boards":"boards","tile":"paving","rug":"rug","clinic":"paving","gravel":"gravel","paving":"paving","panj":"paving","earth":"earth","grass":"grass"}
	for key in test_points:
		var kind:=snd.material_at(test_points[key])
		check("map "+key,str(kind)==expected[key],kind)
	# Isolated contacts in order, same mixer and signal as gameplay. No looping/overlay.
	var stems:={}
	for key in ["paving","gravel","earth","grass","boards","rug"]:
		last=snd._events;pcm.clear();capture.clear_buffer()
		var prev:AudioStream
		for i in 6:
			actor.stepped.emit(test_points[key],&"ground",.42 if i<3 else .8)
			if i>0 and i!=3:check("no immediate repeat "+key+str(i),prev!=snd._foot.stream)
			prev=snd._foot.stream
			await wait_for(.43 if i<3 else .275)
		stems[key]=save_capture("step-"+key+".wav")
		check("audible single contacts "+key,snd._events==last+6 and stems[key].rms>.001 and stems[key].peak<.98,stems[key])
	snd.set_enabled(false);pcm.clear();capture.clear_buffer();await wait_for(.20);pcm.clear()
	last=snd._events;actor.stepped.emit(test_points.gravel,&"ground",.8);await wait_for(.20)
	var muted:=save_capture("muted.wav")
	check("mute stops all district players and mixer",snd._events==last and not snd._foot.playing and not snd._wind.playing and not snd._bird.playing and muted.peak<.0001,muted)
	snd.set_enabled(true);await wait_for(.12);last=snd._events
	actor.enabled=false;actor.stepped.emit(test_points.boards,&"ground",.8);actor.enabled=true
	actor.sitting=true;actor.stepped.emit(test_points.boards,&"ground",.8);actor.sitting=false
	check("seat and disabled car occupant reject dry contacts",snd._events==last)
	actor.stepped.emit(test_points.boards,&"water",.34)
	if is_instance_valid(snd._wet):
		check("wet signal plays the actual authorized recording, never a dry take",snd._last_kind==&"water" and snd._foot.stream==snd._wet and snd._events==last+1)
	else:
		check("missing optional wet recording is silent, never a dry take",snd._last_kind==&"water" and snd._foot.stream==null and not snd._foot.playing and snd._events==last)
	actor.position=test_points.boards;await wait_for(.35)
	check("indoor wind attenuates and sparrow stays off",snd._room and snd._wind_target<=-40.0 and not snd._bird.playing)
	actor.position=land.arrival_marker();snd.set_period_source(func()->int:return 2)
	await wait_for(.38);check("night disables diurnal birds",not snd._room and not snd._bird.playing and snd._wind_target<-30.)
	snd._wind.bus=&"DistrictQA";snd._bird.bus=&"DistrictQA"
	snd.set_period_source(func()->int:return 0);snd._bird_wait=.36
	pcm.clear();capture.clear_buffer();await wait_for(3.0)
	var ambience:=save_capture("07-native-day-wind-sparrow.wav")
	check("inland outdoor mix is audible",ambience.rms>.00008 and ambience.peak<.95,ambience)
	var signal_before:=actor.get_signal_connection_list("stepped").size()
	snd.queue_free();await process_frame;await process_frame
	check("signal released on teardown",actor.get_signal_connection_list("stepped").size()==signal_before-1)
	AudioServer.remove_bus(bus)
	if evidence:
		var out:=FileAccess.open(evidence+"/qa.json",FileAccess.WRITE);out.store_string(JSON.stringify({"checks":results,"failures":errors}, "  "));out.close()
	print("District audio native checks ",results.size()-errors.size(),"/",results.size()," failed: ",errors," strokes ",walking,"/",run_count)
	root.remove_child(land);land.free();actor.free();pad.free()
	quit(0 if errors.is_empty() else 1)
