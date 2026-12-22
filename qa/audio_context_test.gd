extends SceneTree
## Actual AudioServer mix and real collision; no microphone or subjective claim.
const Sound=preload("res://game/audio_manager.gd")
var world:Node3D
var sound:Node
var checks:Array[Dictionary]=[]
var capture:AudioEffectCapture
var source:=Vector3(0,1.5,-3)
var source_before:Dictionary={}
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func seconds(duration:float)->void:await create_timer(duration).timeout
func stop_effects()->void:
	for output:AudioStreamPlayer3D in sound.players:output.stop()
func drain()->void:
	var count:=capture.get_frames_available()
	if count>0:capture.get_buffer(count)
func record(duration:float,label:String)->Dictionary:
	drain()
	var energy:=0.0;var peak:=0.0;var count:=0
	var recorded:=PackedVector2Array()
	var end:=Time.get_ticks_msec()+int(duration*1000)
	while Time.get_ticks_msec()<end:
		await seconds(.025)
		var available:=capture.get_frames_available()
		if available<=0:continue
		var data:=capture.get_buffer(available)
		recorded.append_array(data)
		for point:Vector2 in data:
			energy+=point.length_squared()*.5;peak=maxf(peak,maxf(absf(point.x),absf(point.y)));count+=1
	var bytes:=PackedByteArray();bytes.resize(recorded.size()*4)
	for i in recorded.size():
		bytes.encode_s16(i*4,roundi(clampf(recorded[i].x,-1,1)*32767))
		bytes.encode_s16(i*4+2,roundi(clampf(recorded[i].y,-1,1)*32767))
	var wave:=AudioStreamWAV.new();wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.stereo=true;wave.mix_rate=int(AudioServer.get_mix_rate());wave.data=bytes
	var path:="res://build/audio-context-"+label+".wav"
	var saved:=wave.save_to_wav(path)==OK
	return {"rms":sqrt(energy/maxi(count,1)),"peak":peak,"frames":count,"path":path,"saved":saved}
func bird_sample(label:String)->Dictionary:
	stop_effects();sound._rng.seed=1720
	sound.event(&"bird",source,.7,1)
	await seconds(.55)
	return await record(.40,label)
func run()->void:
	for path:String in ["game/audio_manager.gd","qa/audio_context_test.gd"]:source_before[path]=FileAccess.get_sha256("res://"+path)
	Engine.max_fps=60
	world=Node3D.new();root.add_child(world)
	var listener:=Node3D.new();world.add_child(listener);listener.position=Vector3(0,1.5,0)
	var camera:=Camera3D.new();listener.add_child(camera);camera.make_current()
	sound=Sound.new();world.add_child(sound);sound.setup(listener,true)
	sound.set_level("Nature",0);sound.set_level("Music",0)
	# Fill the finite pool with real non-looping door samples, then free one
	# off-cursor slot. A ring overwrite used to cut a different active sound.
	for i in 12:sound.event(&"slide",source+Vector3(i*.01,0,0),.6)
	var original:AudioStream=sound.players[0].stream
	var original_at:Vector3=sound.players[0].global_position
	sound.players[7].stop();sound.next_player=0
	sound.event(&"latch",source+Vector3.RIGHT,.6)
	check("idle pool slot is reused without cutting an active sound",sound.players[0].stream==original and sound.players[0].global_position==original_at and sound.players[7].playing and sound.players[7].global_position.distance_to(source+Vector3.RIGHT)<.001)
	var before:Array=[]
	for output:AudioStreamPlayer3D in sound.players:before.append([output.stream,output.global_position])
	sound.event(&"water",source+Vector3.RIGHT*2,.3)
	var unchanged:=true
	for i in sound.players.size():unchanged=unchanged and sound.players[i].stream==before[i][0] and sound.players[i].global_position==before[i][1]
	check("saturated finite pool does not hard-cut existing tails",unchanged and sound.players.size()==12)
	stop_effects();await seconds(.1)
	# Unrelated live call audio must not animate the last NPC speaker's mouth.
	var call:=AudioStreamPlayer.new();call.bus="Voices";world.add_child(call)
	var tone:=AudioStreamWAV.new();tone.format=AudioStreamWAV.FORMAT_16_BITS;tone.mix_rate=22050
	var data:=PackedByteArray();data.resize(22050*2)
	for i in 22050:data.encode_s16(i*2,int(sin(TAU*440*i/22050.0)*6000))
	tone.data=data;call.stream=tone;call.play()
	var call_energy:=0.0
	for i in 20:await seconds(.025);call_energy=maxf(call_energy,sound.speech_energy)
	check("actual unrelated Voices PCM never drives NPC lip energy",call.playing and call_energy<.001,call_energy)
	call.stop();call.stream=null;await seconds(.2)
	sound.voice("res://assets/audio/voices/tg/low/ask_01.ogg",source,1.0)
	var npc_energy:=0.0
	for i in 24:await seconds(.025);npc_energy=maxf(npc_energy,sound.speech_energy)
	check("the actual shipped Tajik line still drives its own lip energy",sound.speaker.playing and npc_energy>.005,npc_energy)
	var speech_bus:=AudioServer.get_bus_index(sound.speaker.bus)
	check("isolated NPC speech retains the user Voices gain route",sound.speaker.bus!="Voices" and speech_bus>=0 and AudioServer.get_bus_send(speech_bus)=="Voices")
	sound.speaker.stop();await seconds(.1)
	# Real spatial source, real physical wall and identical recorded bird call.
	sound.set_level("Nature",1)
	sound.nature.stop();sound.wind.stop()
	for output:AudioStreamPlayer in sound.layer_players.values():output.stop()
	# Keep spatial mixer updates; suppress only fixture ambient restart.
	sound.listener=null
	capture=AudioEffectCapture.new();capture.buffer_length=1.0
	AudioServer.add_bus_effect(0,capture)
	var clear:=await bird_sample("clear")
	var wall:=StaticBody3D.new();world.add_child(wall);wall.position=Vector3(0,1.5,-1.5)
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(3,3,.24);shape.shape=box;wall.add_child(shape)
	await physics_frame;await physics_frame
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(source,camera.global_position,1))
	check("occlusion fixture contains a registered real wall",not hit.is_empty() and hit.collider==wall)
	var blocked:=await bird_sample("wall")
	wall.queue_free();await physics_frame;await physics_frame
	var reopened:=await bird_sample("reopened")
	check("actual wall attenuates the genuine spatial call smoothly",clear.frames>10000 and clear.rms>.0001 and blocked.rms<clear.rms*.42,{"clear":clear,"blocked":blocked})
	check("removing the wall restores the same audible source",reopened.rms>blocked.rms*2.2 and reopened.rms>clear.rms*.7 and reopened.rms<clear.rms*1.3,reopened)
	check("actual mixed WAVs are saved without clipping or dropped capture frames",clear.saved and blocked.saved and reopened.saved and clear.peak<.99 and blocked.peak<.99 and reopened.peak<.99 and capture.get_discarded_frames()==0)
	before.clear();original=null;tone=null
	stop_effects();AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1);capture=null
	var ok:bool=checks.all(func(row):return row.passed)
	var source_after:Dictionary={}
	for path:String in source_before:source_after[path]=FileAccess.get_sha256("res://"+path)
	ok=ok and source_before==source_after
	FileAccess.open("res://build/audio-context.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"engine":Engine.get_version_info().string,"audio_driver":AudioServer.get_driver_name(),"source_before":source_before,"source_after":source_after,"source_stable":source_before==source_after,"scope":"Actual AudioServer PCM and real wall collision; labeled oscillator is a test call source, shipped bird/Tajik files are real game assets. Technical routing/continuity/attenuation proof; no subjective listening or hardware acoustic claim."},"\t"))
	sound.shutdown();while not sound.playbacks_retired():await process_frame
	world.queue_free();await process_frame;await process_frame;await seconds(.15)
	print("OROM_AUDIO_CONTEXT_OK" if ok else "OROM_AUDIO_CONTEXT_FAILED");quit(0 if ok else 1)
