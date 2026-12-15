extends SceneTree
## Real native mixer/collision/lifetime proof, without subjective listening.
## The small fixture stages only cosmetic audio deadlines and cue selection to
## replay the same finite shipped sample under each gain/obstruction condition.
## It does not claim natural call frequency from an accelerated observation.
const Audio=preload("res://game/fauna_quality_audio.gd")
const OUTPUT:="res://build/fauna-quality-audio/"
const PAUSE_BLOCK_FRAMES:=512
const PAUSE_SILENT_BLOCKS:=2
const PAUSE_DEADLINE_MSEC:=500
const SILENCE_PEAK:=.00001
var world:Node3D
var sound:Node3D
var camera:Camera3D
var listener:Node3D
var capture:AudioEffectCapture
var checks:Array[Dictionary]=[]
var source_before:Dictionary={}
var rows:Array=[]
var conditions:={"hour":12.0,"rain":0.0,"wind":.2,"shelter":false}
var captures:Dictionary={}

func _initialize()->void:run.call_deferred()

func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(count:int)->void:
	for i in count:await process_frame

func seconds(duration:float)->void:await create_timer(duration).timeout

func drain()->void:
	var count:=capture.get_frames_available()
	if count>0:capture.get_buffer(count)

func record(duration:float,label:String)->Dictionary:
	var recorded:=PackedVector2Array()
	var end:=Time.get_ticks_msec()+int(duration*1000)
	while Time.get_ticks_msec()<end:
		await seconds(.025)
		var available:=capture.get_frames_available()
		if available<=0:continue
		var data:=capture.get_buffer(available);recorded.append_array(data)
	return save_capture(label,recorded)

func save_capture(label:String,recorded:PackedVector2Array)->Dictionary:
	var energy:=0.0;var peak:=0.0;var count:=recorded.size()
	for point:Vector2 in recorded:
		energy+=point.length_squared()*.5
		peak=maxf(peak,maxf(absf(point.x),absf(point.y)))
	var bytes:=PackedByteArray();bytes.resize(recorded.size()*4)
	for i in recorded.size():
		bytes.encode_s16(i*4,roundi(clampf(recorded[i].x,-1,1)*32767))
		bytes.encode_s16(i*4+2,roundi(clampf(recorded[i].y,-1,1)*32767))
	var wave:=AudioStreamWAV.new();wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.stereo=true;wave.mix_rate=int(AudioServer.get_mix_rate());wave.data=bytes
	var path:=OUTPUT+label+".wav"
	var saved:=wave.save_to_wav(path)==OK
	var result:={"rms":sqrt(energy/maxi(count,1)),"peak":peak,"frames":count,"path":path,"saved":saved,"sha256":FileAccess.get_sha256(path)}
	captures[label]=result
	return result

func record_mixer_transition(issued_usec:int,label:String,want_silence:bool)->Dictionary:
	# stream_paused is the command state, not an acknowledgement that the
	# mixing thread has consumed it. Preserve every transition block instead
	# of dropping a guessed delay. The retained failure had one audible
	# 512-frame tail after the old 80ms wait, then exact silence.
	var recorded:=PackedVector2Array()
	var blocks:Array[Dictionary]=[]
	var consecutive:=0;var acknowledged_usec:=-1
	var last_audible_frame:=-1
	var deadline:=issued_usec+PAUSE_DEADLINE_MSEC*1000
	while Time.get_ticks_usec()<deadline and acknowledged_usec<0:
		while capture.get_frames_available()>=PAUSE_BLOCK_FRAMES:
			var data:=capture.get_buffer(PAUSE_BLOCK_FRAMES)
			var received_usec:=Time.get_ticks_usec()
			var first:=recorded.size();recorded.append_array(data)
			var peak:=0.0;var energy:=0.0
			for i in data.size():
				var point:=data[i]
				var amplitude:=maxf(absf(point.x),absf(point.y))
				peak=maxf(peak,amplitude);energy+=point.length_squared()*.5
				if amplitude>SILENCE_PEAK:last_audible_frame=first+i
			var rms:=sqrt(energy/float(data.size()))
			var matches:=peak<=SILENCE_PEAK if want_silence else rms>.0002
			consecutive=consecutive+1 if matches else 0
			blocks.append({"first_frame":first,"frames":data.size(),"received_after_request_usec":received_usec-issued_usec,
				"rms":rms,"peak":peak,"consecutive_matching_blocks":consecutive})
			if consecutive>=PAUSE_SILENT_BLOCKS:
				acknowledged_usec=received_usec;break
			if Time.get_ticks_usec()>=deadline:break
		if acknowledged_usec<0:await process_frame
	var elapsed_usec:=Time.get_ticks_usec()-issued_usec
	var result:=save_capture(label,recorded)
	result.merge({"acknowledged":acknowledged_usec>=issued_usec and acknowledged_usec<=deadline,
		"request_ticks_usec":issued_usec,"acknowledged_after_request_usec":acknowledged_usec-issued_usec if acknowledged_usec>=0 else -1,
		"observation_wall_usec":elapsed_usec,"deadline_msec":PAUSE_DEADLINE_MSEC,"block_frames":PAUSE_BLOCK_FRAMES,
		"expectation":"silence" if want_silence else "audible PCM","required_matching_blocks":PAUSE_SILENT_BLOCKS,
		"silence_peak_limit":SILENCE_PEAK,"audible_block_rms_minimum":.0002,
		"last_audible_frame":last_audible_frame,"mix_rate":AudioServer.get_mix_rate(),"blocks":blocks})
	return result

func native_playback_ids()->Array[int]:
	var result:Array[int]=[]
	for output:AudioStreamPlayer3D in sound.players:
		if output.has_stream_playback():result.append(output.get_stream_playback().get_instance_id())
	result.sort()
	return result

func pause_focus_case(label:String,focus_first:bool,first_release:int,last_release:int)->void:
	# Enter both independent blockers, repeat each notification, and release
	# them in opposite orders. PCM, native identity and the frozen clock must
	# remain paused until the final blocker clears; no new cue is requested.
	await seconds(.9);drain();stage_same_scheduled_call();await seconds(.16)
	var expected_ids:=native_playback_ids()
	var refs:Array[WeakRef]=[]
	for output:AudioStreamPlayer3D in sound.players:
		if output.has_stream_playback():refs.append(weakref(output.get_stream_playback()))
	var queued:=capture.get_frames_available()
	var before:=capture.get_buffer(queued) if queued>0 else PackedVector2Array()
	var first_entry:=Node.NOTIFICATION_APPLICATION_FOCUS_OUT if focus_first else Node.NOTIFICATION_APPLICATION_PAUSED
	var last_entry:=Node.NOTIFICATION_APPLICATION_PAUSED if focus_first else Node.NOTIFICATION_APPLICATION_FOCUS_OUT
	var notification_order:="FOCUS_OUT x2, PAUSED x2, RESUMED x2, FOCUS_IN x2" if focus_first else "PAUSED x2, FOCUS_OUT x2, FOCUS_IN x2, RESUMED x2"
	var pause_issued_usec:=Time.get_ticks_usec()
	for what in [first_entry,first_entry,last_entry,last_entry]:sound._notification(what)
	var frozen:float=sound._clock
	var transition:=await record_mixer_transition(pause_issued_usec,label+"-pause-transition",true)
	var pre_pause:=save_capture(label+"-before-request",before)
	var entry_ids:=native_playback_ids()
	var entry_native:bool=sound.players.any(func(p):return p.stream_paused and p.has_stream_playback())
	check(label+" duplicate entry notifications keep the same paused native cue",
		transition.acknowledged and pre_pause.rms>.0002 and not expected_ids.is_empty() and entry_ids==expected_ids and entry_native and is_equal_approx(sound._clock,frozen),
		{"order":notification_order,"expected_playback_ids":expected_ids,"entry_playback_ids":entry_ids,"clock":frozen,"pre_request_pcm":pre_pause,"transition":transition})
	sound._notification(first_release);sound._notification(first_release)
	var held:=await record(.18,label+"-blocked-release")
	var held_ids:=native_playback_ids()
	var held_native:bool=sound.players.any(func(p):return p.stream_paused and p.has_stream_playback())
	check(label+" first release and its duplicate cannot clear the other blocker",
		held.frames>=PAUSE_BLOCK_FRAMES*PAUSE_SILENT_BLOCKS and held.rms<.00001 and held_native and held_ids==expected_ids and refs.all(func(ref):return ref.get_ref()!=null) and is_equal_approx(sound._clock,frozen),
		{"order":notification_order,"pcm":held,"expected_playback_ids":expected_ids,"held_playback_ids":held_ids,"clock_before":frozen,"clock_after":sound._clock,"native_paused":held_native})
	var resume_issued_usec:=Time.get_ticks_usec()
	sound._notification(last_release);sound._notification(last_release)
	var resumed_transition:=await record_mixer_transition(resume_issued_usec,label+"-resume-transition",false)
	var resumed_ids:=native_playback_ids()
	var same_native:bool=resumed_ids==expected_ids and not expected_ids.is_empty() and refs.all(func(ref):return ref.get_ref()!=null)
	var resumed:=await record(.32,label+"-resumed")
	check(label+" final release resumes the same cue within the bounded mixer interval",
		resumed_transition.acknowledged and same_native and resumed.rms>.0002 and sound._clock>frozen,
		{"order":notification_order,"expected_playback_ids":expected_ids,"resumed_playback_ids":resumed_ids,"clock_before":frozen,"clock_after":sound._clock,"transition":resumed_transition,"pcm":resumed})

func reset_scene_context()->void:
	for row:Dictionary in rows:row.state="rest";row.position=Vector3(0,0,-3)
	conditions={"hour":12.0,"rain":0.0,"wind":.2,"shelter":false}
	sound.update_context(rows,Audio.IDS,conditions,.2)

func stage_same_scheduled_call()->void:
	# Only the scheduler deadline/selection is staged. All acceptance samples
	# pass through production update_context -> bleat -> real spatial player.
	sound._clock+=60.0
	sound._counts["pasture_01"]=0
	sound._next_bleat["pasture_01"]=sound._clock
	rows[0].state="graze"
	sound.update_context(rows,Audio.IDS,conditions,.2)
	rows[0].state="rest"

func sample_call(label:String)->Dictionary:
	await seconds(.16);drain();stage_same_scheduled_call()
	return await record(1.0,label)

func run()->void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	for path:String in ["game/fauna_quality_audio.gd","tools/fauna_quality_audio.py","assets/audio/fauna/manifest.json","qa/fauna_quality_audio_test.gd"]:
		source_before[path]=FileAccess.get_sha256("res://"+path)
	Engine.max_fps=60
	world=Node3D.new();root.add_child(world)
	listener=Node3D.new();world.add_child(listener)
	camera=Camera3D.new();listener.add_child(camera);camera.position=Vector3(0,1.4,0);camera.make_current()
	sound=Audio.new();world.add_child(sound);sound.setup(listener,true)
	for i in 4:rows.append({"id":Audio.IDS[i],"index":i,"state":"rest","position":Vector3(i*.12,0,-3)})
	var original_rows:=var_to_bytes(rows)
	sound.update_context(rows,[],conditions,.2)
	check("far pasture allocates no voice or stream and does not change records",sound.players.is_empty() and sound.streams.is_empty() and var_to_bytes(rows)==original_rows)
	reset_scene_context();sound._clock=100
	for state in ["rest","drink","shelter"]:
		for row:Dictionary in rows:row.state=state
		sound.update_context(rows,Audio.IDS,conditions,.2)
	check("rest drink and shelter remain vocally quiet",sound.played_bleats==0)
	for row:Dictionary in rows:row.state="graze"
	conditions.hour=23.0;sound.update_context(rows,Audio.IDS,conditions,.2)
	conditions.hour=12.0;conditions.rain=.85;sound.update_context(rows,Audio.IDS,conditions,.2)
	conditions.rain=0.0;conditions.wind=.95;sound.update_context(rows,Audio.IDS,conditions,.2)
	check("night strong rain and strong wind suppress discretionary calls",sound.played_bleats==0 and sound.players.is_empty())
	reset_scene_context()
	capture=AudioEffectCapture.new();capture.buffer_length=2.0;AudioServer.add_bus_effect(0,capture)
	var clear:=await sample_call("clear")
	check("scheduled daytime cue reaches actual Master PCM",sound.played_bleats==1 and clear.frames>35000 and clear.rms>.0004,clear)
	var call_count:int=sound.played_bleats
	rows[0].state="graze";sound.update_context(rows,Audio.IDS,conditions,.2)
	for i in 5:sound.bleat("pasture_01",Vector3(0,.94,-3))
	check("same goat and herd cooldowns prevent immediate repetition",sound.played_bleats==call_count and sound.rejected_cooldown>=5)
	reset_scene_context()
	var wall:=StaticBody3D.new();world.add_child(wall);wall.position=Vector3(0,1.2,-1.5)
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(3,3,.24);shape.shape=box;wall.add_child(shape)
	await physics_frame;await physics_frame
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0,.94,-3),camera.global_position,1))
	check("occlusion fixture is a real registered physics wall",not hit.is_empty() and hit.collider==wall)
	var blocked:=await sample_call("wall")
	wall.queue_free();await physics_frame;await physics_frame
	var reopened:=await sample_call("reopened")
	check("same cue is attenuated behind the real wall and recovers",blocked.rms<clear.rms*.50 and reopened.rms>blocked.rms*2.0 and absf(reopened.rms/clear.rms-1.0)<.15,{"clear":clear.rms,"wall":blocked.rms,"reopened":reopened.rms})
	var nature:=AudioServer.get_bus_index("Nature")
	AudioServer.set_bus_volume_db(nature,linear_to_db(.25))
	var quarter:=await sample_call("nature-quarter")
	AudioServer.set_bus_mute(nature,true)
	var muted:=await sample_call("nature-muted")
	check("existing Nature quarter gain and mute govern the actual fauna mix",absf(quarter.rms/clear.rms-.25)<.035 and muted.rms<.00001,{"quarter_ratio":quarter.rms/clear.rms,"muted":muted.rms})
	AudioServer.set_bus_mute(nature,false);AudioServer.set_bus_volume_db(nature,0.0)
	rows[0].position=Vector3(0,0,-17)
	var distant:=await sample_call("distant")
	check("actual 3D distance attenuates the same audible cue",distant.rms>0.0 and distant.rms<clear.rms*.30,{"near":clear.rms,"far":distant.rms})
	reset_scene_context()
	var before:int=sound.played_bleats
	rows[0].position=Vector3(0,0,-30);stage_same_scheduled_call()
	check("out of range calls never consume a new voice",sound.played_bleats==before and sound.rejected_distant>0)
	reset_scene_context()
	var effects:=AudioServer.get_bus_index("Effects")
	drain();sound.hoof_contact("pasture_01",Vector3(0,.015,-2),.85,&"ground")
	var ground:=await record(.23,"hoof-ground")
	drain();sound.hoof_contact("pasture_01",Vector3(0,.015,-2),.85,&"gravel")
	var gravel:=await record(.23,"hoof-gravel")
	check("real contact hook produces finite distinct ground and hard hoof cues",ground.rms>.00005 and gravel.rms>.00005 and ground.sha256!=gravel.sha256,{"ground":ground,"gravel":gravel})
	AudioServer.set_bus_mute(effects,true)
	drain();sound.hoof_contact("pasture_01",Vector3(0,.015,-2),.85,&"ground")
	var hoof_muted:=await record(.23,"hoof-muted")
	check("existing Effects mute governs actual hoof PCM",hoof_muted.rms<.00001,hoof_muted)
	AudioServer.set_bus_mute(effects,false)
	var hoof_count:int=sound.played_hooves
	sound.hoof_contact("pasture_01",Vector3(0,.015,-2),0.0,&"ground")
	sound.hoof_contact("pasture_01",Vector3(0,.015,-2),.8,&"water")
	sound.hoof_contact("pasture_01",Vector3(0,.015,-20),.8,&"ground")
	check("idle water and distant events cannot become dry hoof sounds",sound.played_hooves==hoof_count)
	stage_same_scheduled_call()
	for i in range(1,4):sound.hoof_contact(Audio.IDS[i],Vector3(i*.1,.015,-2),1.1,&"ground")
	var identities:Array=[]
	for output:AudioStreamPlayer3D in sound.players:identities.append([output.stream,output.global_position])
	sound.hoof_contact("pasture_01",Vector3(0,.015,-2),1.1,&"ground")
	var unchanged:=true
	for i in sound.players.size():unchanged=unchanged and sound.players[i].stream==identities[i][0] and sound.players[i].global_position==identities[i][1]
	check("four-voice saturation drops a new event without cutting an active tail",sound.players.size()==4 and sound.max_live_voices==4 and sound.dropped_busy>0 and unchanged,sound.diagnostics())
	identities.clear();await seconds(1.0)
	drain();stage_same_scheduled_call();await seconds(.16)
	var pause_refs:Array[WeakRef]=[]
	for output:AudioStreamPlayer3D in sound.players:
		if output.playing and output.has_stream_playback():pause_refs.append(weakref(output.get_stream_playback()))
	# Separate already captured pre-command audio, retaining it as evidence.
	# Everything produced after this boundary is measured; nothing is drained
	# between the pause request, acknowledgement and stable-silence window.
	var before_pause:=PackedVector2Array()
	var pending_before_pause:=capture.get_frames_available()
	if pending_before_pause>0:before_pause=capture.get_buffer(pending_before_pause)
	var pause_issued_usec:=Time.get_ticks_usec()
	sound._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var frozen:float=sound._clock
	var transition:=await record_mixer_transition(pause_issued_usec,"pause-transition",true)
	var pre_pause:=save_capture("pause-before-request",before_pause)
	check("pause mixer acknowledges two silent blocks within a bounded wall interval",transition.acknowledged and pre_pause.rms>.0002,
		{"pre_request_pcm":pre_pause,"transition":transition})
	var paused:=await record(.18,"paused")
	var retained:=not pause_refs.is_empty() and pause_refs.all(func(ref):return ref.get_ref()!=null)
	var paused_native:bool=sound.players.any(func(p):return p.stream_paused and p.has_stream_playback())
	check("application pause suspends actual playback and its cosmetic clock",paused.frames>=PAUSE_BLOCK_FRAMES*PAUSE_SILENT_BLOCKS and paused.rms<.00001 and is_equal_approx(sound._clock,frozen) and retained and paused_native,{"pcm":paused,"clock_before":frozen,"clock_after":sound._clock,"same_playback_retained":retained,"paused_native_player":paused_native})
	sound._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	drain();var resumed:=await record(.55,"resumed")
	check("resume continues the same finite paused cue",resumed.rms>.0002 and sound._clock>frozen,resumed)
	await seconds(.3)
	await pause_focus_case("focus-before-resume",false,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_RESUMED)
	await pause_focus_case("resume-before-focus",true,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await seconds(.3)
	stage_same_scheduled_call();await seconds(.10)
	var active_before:int=sound._active_count();sound.retire_id("pasture_01")
	await seconds(.18)
	check("stream retirement fades an active cue and retains bounded cooldown state",active_before>0 and sound._active_count()==0 and sound._next_bleat.size()==4,sound.diagnostics())
	reset_scene_context();await seconds(.12)
	var query_before:int=sound.occlusion_queries
	var physics_before:=Engine.get_physics_frames()
	var tick_rate:=Engine.physics_ticks_per_second
	var burst_started_usec:=Time.get_ticks_usec()
	var ray_phase_before:float=sound._ray_clock
	var ray_credit_before:int=sound._ray_credit
	for i in 30:
		sound.hoof_contact(Audio.IDS[i%4],Vector3(0,.015,-2),1.0,&"ground")
		await seconds(.01)
	var added:int=sound.occlusion_queries-query_before
	var physics_after:=Engine.get_physics_frames()
	var physics_elapsed:=float(physics_after-physics_before)/float(tick_rate)
	# A timer wait is not a fixed physics duration. Keep the production budget:
	# at most one carried credit plus one per120ms interval crossed, allowing
	# an unknown starting phase. The retained RED observed six legal queries
	# where the old fixture assumed thirty timer waits always meant five.
	var query_budget:=1+ceili(physics_elapsed/.12)
	check("burst events retain four voices nine streams and a bounded occlusion sampler",sound.players.size()==4 and sound.streams.size()<=9 and ray_credit_before>=0 and ray_credit_before<=1 and added<=query_budget,
		{"queries_over_fixture":added,"query_budget":query_budget,"physics_frame_before":physics_before,"physics_frame_after":physics_after,"physics_ticks_per_second":tick_rate,
		"physics_elapsed_seconds":physics_elapsed,"wall_elapsed_usec":Time.get_ticks_usec()-burst_started_usec,"starting_ray_phase_seconds":ray_phase_before,"starting_ray_credit":ray_credit_before,"ending_ray_phase_seconds":sound._ray_clock,"diagnostics":sound.diagnostics()})
	var all_saved:=true;var finite_mix:=true
	for result:Dictionary in captures.values():all_saved=all_saved and result.saved;finite_mix=finite_mix and is_finite(result.rms) and result.peak<.99
	check("engine captures are finite unclipped and have no dropped capture frames",all_saved and finite_mix and capture.get_discarded_frames()==0,capture.get_discarded_frames())
	await seconds(.25);stage_same_scheduled_call();await seconds(.05)
	var retiring:int=sound.shutdown();var deadline:=Time.get_ticks_msec()+1000
	while not sound.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("explicit shutdown retires real native playbacks and releases stream cache",sound.playbacks_retired() and sound.streams.is_empty() and sound.players.all(func(p):return not p.playing and p.stream==null),{"observed_playbacks":retiring,"diagnostics":sound.diagnostics()})
	# Independently verify ordinary world queue_free without a custom shared
	# soundscape hook; preserve the existing assembled-world 18-frame window.
	var ending:=Audio.new();world.add_child(ending);ending.setup(listener,true)
	for row:Dictionary in rows:row.state="rest"
	ending.update_context(rows,Audio.IDS,conditions,.2);ending._clock=100
	rows[0].state="graze";ending.update_context(rows,Audio.IDS,conditions,.2)
	await seconds(.07)
	var playback_refs:Array[WeakRef]=[]
	for output:AudioStreamPlayer3D in ending.players:
		if output.has_stream_playback():playback_refs.append(weakref(output.get_stream_playback()))
	for i in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
		if AudioServer.get_bus_effect(0,i)==capture:AudioServer.remove_bus_effect(0,i)
	capture=null
	world.queue_free();await frames(18)
	check("ordinary world teardown retires active resident WAVs within the retained 18-frame window",not playback_refs.is_empty() and playback_refs.all(func(ref):return ref.get_ref()==null),playback_refs.size())
	var after:Dictionary={}
	for path:String in source_before:after[path]=FileAccess.get_sha256("res://"+path)
	check("audio source and asset manifest remained stable during native run",after==source_before)
	var passed:=checks.all(func(item):return item.passed)
	FileAccess.open(OUTPUT+"results.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"captures":captures,"source_before":source_before,"source_after":after,"engine":Engine.get_version_info().string,"engine_sha256":FileAccess.get_sha256(OS.get_executable_path()),"audio_driver":AudioServer.get_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"scope":"Real AudioServer mixer, physical wall, shipped original synthetic cues, mute/distance/pause/pool/retirement. Cosmetic scheduler deadlines and fixed variant are explicitly staged; no natural call-frequency, subjective listening, ARM64 or A35 acoustic claim."},"\t"))
	await frames(2)
	print("OROM_FAUNA_QUALITY_AUDIO_OK" if passed else "OROM_FAUNA_QUALITY_AUDIO_FAILED")
	quit(0 if passed else 1)
