extends SceneTree
## Real shipped song through the actual main-scene AudioServer mixer/settings.
## Effects/Nature isolation uses an explicitly synthetic, test-only oscillator.
## Run in wall time (no --fixed-fps); this is not a loudspeaker listening test.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var phone:Node3D
var recorder:=AudioEffectRecord.new()
var checks:Array[Dictionary]=[]
var playback_refs:Array[WeakRef]=[]
var prefix:="phone-audio"

func _initialize()->void:_run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count:int)->void:
	for i in count:await physics_frame
func settings(music:float,effects:=0.0,nature:=0.0)->void:
	game.settings.music_volume=music;game.settings.effects_volume=effects
	game.settings.nature_volume=nature;game.settings.voice_volume=0.0
	game._apply_settings()
	Engine.max_fps=120

func record(label:String,seconds:=.38)->Dictionary:
	recorder.set_recording_active(true)
	await create_timer(seconds).timeout
	recorder.set_recording_active(false)
	var clip:=recorder.get_recording()
	if clip==null:return {"rms":0.0,"samples":0,"seconds":0.0,"peak":0.0}
	var sum:=0.0;var peak:=0.0
	for index in range(0,clip.data.size()-1,2):
		var value:=float(clip.data.decode_s16(index))/32768.0
		sum+=value*value;peak=maxf(peak,absf(value))
	var path:="res://build/"+prefix+"-"+label+".wav"
	clip.save_to_wav(path)
	return {"rms":sqrt(sum/maxf(1,float(clip.data.size())/2)),"samples":clip.data.size()/2,"seconds":clip.get_length(),"peak":peak,"path":path,"sha256":FileAccess.get_sha256(path)}

func song(label:String)->Dictionary:
	# Replay the same real song interval for meaningful gain ratios; it is never
	# replaced by the oscillator used solely for the independent-category proof.
	phone.music.stream_paused=false;phone.music.play(2.0)
	await create_timer(.20).timeout
	return await record(label)

func near(value:float,expected:float,tolerance:=.10)->bool:
	return absf(value-expected)<=expected*tolerance

func tone(bus:String,frequency:float)->AudioStreamPlayer:
	var wave:=AudioStreamWAV.new();wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=44100;wave.loop_mode=AudioStreamWAV.LOOP_FORWARD;wave.loop_end=4410
	var bytes:=PackedByteArray();bytes.resize(8820)
	for i in 4410:bytes.encode_s16(i*2,int(sin(float(i)*TAU*frequency/44100.0)*8000))
	wave.data=bytes
	var source:=AudioStreamPlayer.new();source.bus=bus;source.volume_db=-12;source.stream=wave
	root.add_child(source);source.play();playback_refs.append(weakref(source.get_stream_playback()))
	return source

func board_passenger()->bool:
	var car=game.products.vehicle
	var at:Vector3=car.global_transform*Vector3(1.7,0,.1)
	at.y=game._shore_height(at.x,at.z)+.04
	game.player.global_position=at;game.player.reset_motion();game.player.first_person=true
	await frames(12)
	var direction:Vector3=car.doors[1].interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=clampf(asin(direction.normalized().y),-1.18,.68)
	await frames(15)
	game.interaction.refresh_context()
	if game.interaction.target!=car.doors[1] or game.interaction.action!=&"vehicle_enter":return false
	game.interaction.capture_context_target();game.products.handle_action(&"vehicle_enter")
	var deadline:=Time.get_ticks_msec()+5000
	while (game.products.seat!=1 or game.products.transition) and Time.get_ticks_msec()<deadline:await physics_frame
	return game.products.seat==1 and not game.products.transition and car.seat_of(game.player)==1

func _run()->void:
	if "--before" in OS.get_cmdline_user_args():prefix+="-before"
	DirAccess.make_dir_recursive_absolute("res://build")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	phone=game.products.phone
	# Inspection suppresses world ambience/foley while retaining real settings
	# and vehicle entry. No unrelated source may hide a failed music mute.
	for car in game.products.fleet:car.audio_enabled=false
	AudioServer.add_bus_effect(0,recorder)
	settings(1.0);phone.set_volume(1.0,false)
	await frames(20)
	check("music is opt-in in the real offline main scene",not phone.music.playing and not game.soundscape.music.playing and game.products.lan.state=="offline")
	check("phone playlist routes to the Music category",phone.music.bus==&"Music",phone.music.bus)
	phone.open_app("music");phone.toggle_music()
	check("explicit Play selects a shipped original offline track",phone.music.stream!=null and phone.music.playing and phone.music.stream.resource_path==phone.music_tracks[0].file,phone.music.stream.resource_path if phone.music.stream!=null else "")
	var full:=await song("full")
	check("actual Master mixer receives non-silent song samples",full.rms>.001 and full.samples>16000 and full.seconds>.30,full)
	settings(.25)
	var global_quarter:=await song("global-quarter")
	check("main Music volume scales the actual phone mix",near(global_quarter.rms/maxf(full.rms,.000001),.25),{"full":full.rms,"quarter":global_quarter.rms,"ratio":global_quarter.rms/maxf(full.rms,.000001)})
	settings(0.0)
	var muted:=await song("global-muted")
	check("main Music mute silences an actively playing phone track",muted.rms<.00002 and phone.music.playing,muted)
	settings(1.0);phone.set_volume(.25,false)
	var local_quarter:=await song("phone-quarter")
	check("phone slider independently scales its actual song mix",near(local_quarter.rms/maxf(full.rms,.000001),.25),{"full":full.rms,"quarter":local_quarter.rms,"ratio":local_quarter.rms/maxf(full.rms,.000001)})
	settings(.25)
	var combined:=await song("combined-quarter")
	check("global and phone gain compose without changing other categories",near(combined.rms/maxf(full.rms,.000001),.0625,.14),{"full":full.rms,"combined":combined.rms,"ratio":combined.rms/maxf(full.rms,.000001)})
	phone.put_away();settings(1.0);phone.set_volume(1.0,false)
	var pocket:=await song("pocket")
	check("pocketing keeps explicitly started music playing",not phone.is_open and phone.music.playing and pocket.rms>.001,pocket)
	var boarded:=await board_passenger()
	check("ordinary context action boards the actual parked passenger seat",boarded,{"seat":game.products.seat,"transition":game.products.transition})
	var seated:=await song("seated-full")
	settings(0.0)
	var seated_muted:=await song("seated-muted")
	check("shared phone playlist in the real car obeys the same Music mute",boarded and seated.rms>.001 and seated_muted.rms<.00002 and phone.music.playing,{"full":seated,"muted":seated_muted,"scope":"existing phone playlist while seated, not a separate dashboard-radio control"})
	phone.music.stream_paused=true
	settings(0.0,1.0,0.0)
	var effect:=tone("Effects",220.0)
	await create_timer(.18).timeout
	var effects_muted_music:=await record("effects-with-music-muted")
	settings(1.0,1.0,0.0)
	await create_timer(.18).timeout
	var effects_loud_music:=await record("effects-with-music-open")
	check("Music mute does not mute or scale the Effects category",effects_muted_music.rms>.002 and near(effects_loud_music.rms/maxf(effects_muted_music.rms,.000001),1.0,.025),{"music_muted":effects_muted_music,"music_open":effects_loud_music})
	effect.stop();effect.stream=null;effect.queue_free()
	settings(0.0,0.0,1.0)
	var nature:=tone("Nature",330.0)
	await create_timer(.18).timeout
	var nature_muted_music:=await record("nature-with-music-muted")
	settings(1.0,0.0,1.0)
	await create_timer(.18).timeout
	var nature_loud_music:=await record("nature-with-music-open")
	check("Music mute does not mute or scale the Nature category",nature_muted_music.rms>.002 and near(nature_loud_music.rms/maxf(nature_muted_music.rms,.000001),1.0,.025),{"music_muted":nature_muted_music,"music_open":nature_loud_music})
	nature.stop();nature.stream=null;nature.queue_free()
	if phone.music.has_stream_playback():playback_refs.append(weakref(phone.music.get_stream_playback()))
	phone.music.stream_paused=false;phone.music.stop();phone.music.stream=null
	game.soundscape.shutdown()
	for i in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
		if AudioServer.get_bus_effect(0,i)==recorder:AudioServer.remove_bus_effect(0,i)
	var deadline:=Time.get_ticks_msec()+1000
	while Time.get_ticks_msec()<deadline:
		if playback_refs.all(func(ref):return ref.get_ref()==null) and game.soundscape.playbacks_retired():break
		await process_frame
	check("stopped test and song playbacks retire without live resource leaks",playback_refs.all(func(ref):return ref.get_ref()==null) and game.soundscape.playbacks_retired())
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/"+prefix+".json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"audio_driver":AudioServer.get_driver_name(),"phone_source_sha256":FileAccess.get_sha256("res://game/phone.gd"),"scope":"Actual Master mixer PCM from the shipped phone song and real main-scene settings/passenger state. Effects/Nature alone use declared test oscillators. No subjective listening or physical Android speaker claim; no separate dashboard-radio UI claim."},"\t"))
	game.queue_free();await process_frame;await process_frame
	print("OROM_PHONE_AUDIO_OK" if passed else "OROM_PHONE_AUDIO_FAILED");quit(0 if passed else 1)
