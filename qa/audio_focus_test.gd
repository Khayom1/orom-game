extends SceneTree
## Real AudioServer samples and native playback objects. Run in wall time.
## Application notifications are explicitly injected; this is not an Android
## operating-system event-delivery or subjective loudspeaker listening test.
const ENGINE_SHA256:="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
const ORIGINAL_SHA256:="e6ff1bbd0b1142dd657789610bb106412f525724806481234f39f322ec67ebf2"
const SOURCES := ["game/audio_manager.gd", "qa/audio_focus_test.gd"]
const ASSETS := ["assets/audio/water_recorded.ogg", "assets/audio/wind_recorded.ogg", "assets/audio/reflections.ogg", "assets/audio/foley/leaves.ogg", "assets/audio/foley/rain.ogg", "assets/audio/foley/night.ogg", "assets/audio/foley/room.ogg", "assets/audio/foley/slide.ogg", "assets/audio/voices/tg/low/ask_01.ogg"]
const BLOCK:=512
const ACK_LIMIT_MS:=600
const SILENT_PEAK:=0.00002
const ORIGIN:=Vector3(0,1.5,-3)
var world:Node3D
var listener:Node3D
var sound:Node
var manager_script:Script
var capture:AudioEffectCapture
var checks:Array[Dictionary]=[]
var captures:Array[Dictionary]=[]
var transitions:Array[Dictionary]=[]
var prefix:=""
var source_before:Dictionary={}
var assets_before:Dictionary={}
var engine_before:=""
var started_usec:=0
var before_mode:=false
var serial:=0

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func wall(seconds:float)->void:
	var deadline:=Time.get_ticks_usec()+int(seconds*1000000)
	while Time.get_ticks_usec()<deadline:await process_frame
func hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	if before_mode:result["build/audio-focus-source16.gd"]=FileAccess.get_sha256("res://build/audio-focus-source16.gd")
	return result
func asset_hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in ASSETS:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func take_pending()->PackedVector2Array:
	var available:=capture.get_frames_available()
	return capture.get_buffer(available) if available>0 else PackedVector2Array()
func statistics(data:PackedVector2Array)->Dictionary:
	var energy:=0.0;var peak:=0.0
	for point:Vector2 in data:
		energy+=point.length_squared()*.5
		peak=maxf(peak,maxf(absf(point.x),absf(point.y)))
	return {"frames":data.size(),"rms":sqrt(energy/maxi(1,data.size())),"peak":peak}
func save_pcm(label:String,data:PackedVector2Array)->Dictionary:
	serial+=1
	if data.is_empty():
		var empty:={"frames":0,"rms":0.0,"peak":0.0,"path":"","saved":false,"sha256":"","label":label,"empty_observation":true}
		captures.append(empty)
		return empty
	var bytes:=PackedByteArray();bytes.resize(data.size()*4)
	for i in data.size():
		bytes.encode_s16(i*4,roundi(clampf(data[i].x,-1,1)*32767))
		bytes.encode_s16(i*4+2,roundi(clampf(data[i].y,-1,1)*32767))
	var wave:=AudioStreamWAV.new();wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.stereo=true;wave.mix_rate=int(AudioServer.get_mix_rate());wave.data=bytes
	var path:=prefix+"-%02d-"%serial+label+".wav"
	var result:=statistics(data)
	result.path=path;result.saved=wave.save_to_wav(path)==OK
	result.sha256=FileAccess.get_sha256(path) if result.saved else ""
	result.label=label;captures.append(result)
	return result
func record(label:String,duration:float)->Dictionary:
	var data:=PackedVector2Array()
	var deadline:=Time.get_ticks_usec()+int(duration*1000000)
	while Time.get_ticks_usec()<deadline:
		await process_frame
		data.append_array(take_pending())
	return save_pcm(label,data)
func silence_ack(label:String)->Dictionary:
	# Do not discard samples after the notification. Save the entire observed
	# response, including its old mixed tail, and require two silent blocks.
	var started:=Time.get_ticks_usec();var data:=PackedVector2Array()
	var blocks:Array[Dictionary]=[];var quiet:=0
	while Time.get_ticks_usec()-started<ACK_LIMIT_MS*1000 and quiet<2:
		await process_frame
		while capture.get_frames_available()>=BLOCK:
			var block:=capture.get_buffer(BLOCK);data.append_array(block)
			var measured:=statistics(block)
			measured.elapsed_usec=Time.get_ticks_usec()-started;blocks.append(measured)
			quiet=quiet+1 if float(measured.peak)<=SILENT_PEAK else 0
			if quiet>=2:break
	var result:=save_pcm(label+"-ack",data)
	result.acknowledged=quiet>=2;result.wall_usec=Time.get_ticks_usec()-started
	result.blocks=blocks;result.limit_ms=ACK_LIMIT_MS
	return result
func buses()->Dictionary:
	var result:Dictionary={}
	for name in ["Nature","Effects","Voices","Music"]:
		var index:=AudioServer.get_bus_index(name)
		result[name]={"volume_db":AudioServer.get_bus_volume_db(index),"mute":AudioServer.is_bus_mute(index)}
	return result
func output_rows()->Array:
	var rows:Array=[{"name":"nature","node":sound.nature},{"name":"wind","node":sound.wind},{"name":"music","node":sound.music},{"name":"speaker","node":sound.speaker}]
	for i in sound.players.size():rows.append({"name":"effect_%02d"%i,"node":sound.players[i]})
	for key in sound.layer_players:rows.append({"name":"layer_"+str(key),"node":sound.layer_players[key]})
	return rows
func active_snapshot()->Dictionary:
	var result:Dictionary={}
	for row:Dictionary in output_rows():
		var output:Node=row.node
		if not output.has_stream_playback():continue
		result[row.name]={"reference":weakref(output.get_stream_playback()),"position":output.get_playback_position(),"stream":output.stream,"bus":output.bus,"pitch":output.pitch_scale}
	return result
func stable_playbacks(previous:Dictionary,require_paused:bool,require_position:bool)->Dictionary:
	var rows:Array[Dictionary]=[];var passed:=not previous.is_empty()
	for row:Dictionary in output_rows():
		if not previous.has(row.name):continue
		var output:Node=row.node;var old:Dictionary=previous[row.name]
		var alive:bool=output.has_stream_playback() and old.reference.get_ref()!=null
		var same:bool=alive and output.get_stream_playback()==old.reference.get_ref()
		var paused_now:bool=alive and output.stream_paused
		var position:float=output.get_playback_position() if alive else -1.0
		# AudioServer positions are mix-block observations. Allow at most two
		#512-sample blocks; the stable-silence window itself is measured below.
		var drift:float=absf(position-float(old.position))
		var acceptable:bool=same and output.stream==old.stream and output.bus==old.bus and output.pitch_scale==old.pitch
		acceptable=acceptable and (not require_paused or paused_now) and (not require_position or drift<=2.0*BLOCK/AudioServer.get_mix_rate())
		passed=passed and acceptable
		rows.append({"name":row.name,"same_playback":same,"paused":paused_now,"position":position,"drift_seconds":drift,"passed":acceptable})
	return {"passed":passed,"rows":rows}
func loops_snapshot()->Dictionary:
	var all:=active_snapshot();var result:Dictionary={}
	for name in ["nature","music"]:
		if all.has(name):result[name]=all[name]
	return result
func describe_notification(value:int)->String:
	match value:
		Node.NOTIFICATION_APPLICATION_PAUSED:return "paused"
		Node.NOTIFICATION_APPLICATION_RESUMED:return "resumed"
		Node.NOTIFICATION_APPLICATION_FOCUS_OUT:return "focus_out"
		Node.NOTIFICATION_APPLICATION_FOCUS_IN:return "focus_in"
	return "unknown"
func observe_event(label:String,event:int,should_block:bool,identity:Dictionary)->void:
	# Preserve any queued pre-command tail separately; never erase the response.
	save_pcm(label+"-before-command",take_pending())
	sound._notification(event)
	var report:={"label":label,"event":describe_notification(event),"expected_blocked":should_block}
	if should_block:
		var acknowledgement:=await silence_ack(label)
		var positions:=loops_snapshot()
		var settled:=await record(label+"-stable-silence",.16)
		var same:=stable_playbacks(identity,true,false)
		var stationary:=stable_playbacks(positions,true,true)
		check("mixer stays paused after "+label,acknowledgement.acknowledged and settled.frames>=BLOCK*2 and settled.peak<=SILENT_PEAK,{"ack":acknowledgement,"stable":settled})
		check("pause preserves active native identity and cursor after "+label,same.passed and stationary.passed,{"identity":same,"cursor":stationary})
		report.ack=acknowledgement;report.pcm=settled;report.identity=same;report.cursor=stationary
	else:
		var resumed:=await record(label+"-resumed",.24)
		var same:=stable_playbacks(identity,false,false)
		check("complete lifecycle release resumes existing audible loops after "+label,resumed.frames>BLOCK*4 and resumed.rms>.0001 and same.passed and not sound.nature.stream_paused and not sound.music.stream_paused,{"pcm":resumed,"identity":same})
		report.pcm=resumed;report.identity=same
	transitions.append(report)
func retire(manager:Node,label:String)->bool:
	var started:=Time.get_ticks_usec();var count:int=manager.shutdown()
	while not manager.playbacks_retired() and Time.get_ticks_usec()-started<2000000:await process_frame
	var success:bool=manager.playbacks_retired()
	check(label,success,{"playbacks":count,"wall_usec":Time.get_ticks_usec()-started,"limit_ms":2000})
	return success

func run()->void:
	started_usec=Time.get_ticks_usec()
	var arguments:=OS.get_cmdline_user_args();var tag:="candidate"
	for i in range(arguments.size()-1):
		if arguments[i]=="--audio-focus-tag":tag=arguments[i+1]
	before_mode=arguments.has("--audio-focus-before")
	if not tag.is_valid_identifier():push_error("Use a simple unique audio-focus tag");quit(2);return
	DirAccess.make_dir_recursive_absolute("res://build")
	prefix="res://build/audio-focus-"+tag
	if FileAccess.file_exists(prefix+".json"):push_error("Preserve existing audio-focus result; choose another tag");quit(2);return
	var script_path:="res://build/audio-focus-source16.gd" if before_mode else "res://game/audio_manager.gd"
	if before_mode and FileAccess.get_sha256(script_path)!=ORIGINAL_SHA256:push_error("Before script is not the exact source16 AudioManager");quit(2);return
	engine_before=FileAccess.get_sha256(OS.get_executable_path());source_before=hashes();assets_before=asset_hashes()
	check("actual official pinned engine and unaccelerated wall-time mode",engine_before==ENGINE_SHA256 and Engine.time_scale==1.0 and not OS.get_cmdline_args().has("--fixed-fps"),{"engine":Engine.get_version_info().string,"engine_sha256":engine_before})
	if engine_before!=ENGINE_SHA256:await finish();return
	Engine.max_fps=120
	manager_script=load(script_path)
	world=Node3D.new();root.add_child(world)
	listener=Node3D.new();world.add_child(listener);listener.position=Vector3(0,1.5,0)
	var camera:=Camera3D.new();listener.add_child(camera);camera.make_current()
	capture=AudioEffectCapture.new();capture.buffer_length=2.0;AudioServer.add_bus_effect(0,capture)
	sound=manager_script.new();world.add_child(sound);sound.setup(listener,true)
	for pair in [["Nature",.55],["Effects",.60],["Voices",.65],["Music",.35]]:sound.set_level(pair[0],pair[1])
	var levels:=buses()
	await wall(.25)
	check("music remains opt-in before an explicit play",not sound.music.playing and sound.music.stream!=null)
	sound.music.play(1.0)
	sound.event(&"slide",ORIGIN,.6)
	sound.voice("res://assets/audio/voices/tg/low/ask_01.ogg",ORIGIN,1.0)
	await wall(.07)
	var audible:=await record("foreground",.16)
	check("foreground real shipped streams produce unclipped mixed PCM",audible.frames>BLOCK*4 and audible.rms>.0001 and audible.peak<.99 and sound.speaker.has_stream_playback() and sound.players.any(func(output):return output.has_stream_playback()),audible)
	var first_identity:=active_snapshot()
	sound._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var first_ack:=await silence_ack("all-active-pause")
	var first_settled:=active_snapshot()
	await wall(.16)
	var first_preserved:=stable_playbacks(first_identity,true,false)
	var first_cursor:=stable_playbacks(first_settled,true,true)
	check("one application pause preserves speech effects music and ambience",first_ack.acknowledged and first_preserved.passed and first_cursor.passed,{"ack":first_ack,"identity":first_preserved,"cursor":first_cursor})
	# A background request cannot replace the held speech or create a burst of
	# overdue footsteps. Existing foreground trigger behavior is checked again.
	var effects_before:int=sound.played_effects
	sound.event(&"slide",ORIGIN,.6)
	sound.voice("res://assets/audio/voices/tg/low/ask_01.ogg",ORIGIN,1.0)
	var background:=await record("blocked-trigger",.16)
	var held:=stable_playbacks(first_identity,true,false)
	check("background transient requests do not replace held playbacks or sound",background.peak<=SILENT_PEAK and sound.played_effects==effects_before and held.passed,{"pcm":background,"identity":held})
	sound._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await wall(.12)
	# Subsequent cases use the same two genuinely looping native playbacks so
	# finite speech/effect completion cannot masquerade as lifecycle failure.
	sound.speaker.stop()
	for output in sound.players:output.stop()
	var identity:=loops_snapshot()
	check("two actual loops are retained for interleaved notification proof",identity.size()==2 and sound.nature.playing and sound.music.playing)
	var cases:Array=[
		{"name":"focus_before_resume","events":[Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_RESUMED],"blocked":[true,true,true,false]},
		{"name":"resume_before_focus","events":[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_FOCUS_IN],"blocked":[true,true,true,false]},
		{"name":"duplicate_pause","events":[Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_RESUMED],"blocked":[true,true,false,false]},
		{"name":"duplicate_focus","events":[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_FOCUS_IN],"blocked":[true,true,false,false]}
	]
	for sequence:Dictionary in cases:
		for i in sequence.events.size():await observe_event(str(sequence.name)+"_"+str(i),int(sequence.events[i]),bool(sequence.blocked[i]),identity)
	check("all user category gains and mutes survive lifecycle transitions",buses()==levels,{"before":levels,"after":buses()})
	# Preserve an explicitly paused player even though other ambience resumes.
	sound.music.stream_paused=true;await wall(.10)
	var music_reference:WeakRef=weakref(sound.music.get_stream_playback())
	var user_music_position:float=sound.music.get_playback_position()
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	sound._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await silence_ack("user-pause")
	sound.set_level("Nature",.28);var changed_levels:=buses()
	sound._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await wall(.12)
	check("user music pause and changed volume survive lifecycle release",sound.music.stream_paused and sound.music.has_stream_playback() and music_reference.get_ref()==sound.music.get_stream_playback() and absf(sound.music.get_playback_position()-user_music_position)<=2.0*BLOCK/AudioServer.get_mix_rate() and buses()==changed_levels)
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	sound.music.stop();await wall(.05)
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await wall(.10)
	check("lifecycle release does not start explicitly stopped opt-in music",not sound.music.playing and not sound.music.has_stream_playback())
	# Foreground event and speech APIs remain functional after all transitions.
	var resumed_effects:int=sound.played_effects
	sound.event(&"slide",ORIGIN,.6);sound.voice("res://assets/audio/voices/tg/low/ask_01.ogg",ORIGIN,1.0)
	await wall(.08)
	check("foreground effects and Tajik voice triggers remain functional",sound.played_effects==resumed_effects+1 and sound.speaker.has_stream_playback() and not sound.speaker.stream_paused)
	# No await between a fresh spatial request and the lifecycle boundary:
	# the native3D player still has its pending physics-tick registration.
	save_pcm("pending-spatial-before-command",take_pending())
	sound.event(&"slide",ORIGIN,.6);sound.voice("res://assets/audio/voices/tg/low/ask_01.ogg",ORIGIN,1.0)
	var pending_identity:=active_snapshot()
	sound._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var pending_ack:=await silence_ack("pending-spatial-pause")
	var pending_silence:=await record("pending-spatial-stable",.16)
	var pending_preserved:=stable_playbacks(pending_identity,true,false)
	check("queued spatial playback registers then remains paused without replacement",pending_ack.acknowledged and pending_silence.frames>=BLOCK*2 and pending_silence.peak<=SILENT_PEAK and pending_preserved.passed,{"ack":pending_ack,"pcm":pending_silence,"identity":pending_preserved})
	pending_identity.clear()
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await retire(sound,"shutdown while both blockers are active retires native playbacks")
	sound._notification(Node.NOTIFICATION_APPLICATION_RESUMED);sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var after_shutdown:=await record("after-shutdown",.20)
	check("late lifecycle releases cannot revive a shut-down soundscape",after_shutdown.frames>=BLOCK*2 and after_shutdown.peak<=SILENT_PEAK and sound.streams.is_empty() and output_rows().all(func(row):return row.node.stream==null and not row.node.playing),after_shutdown)
	first_identity.clear();first_settled.clear();identity.clear();music_reference=null
	# Notification before setup is valid during scene construction. It must
	# survive player allocation and an unrelated FocusIn, then resume normally.
	sound.queue_free();await process_frame
	sound=manager_script.new();sound._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	world.add_child(sound);sound.setup(listener,true)
	save_pcm("early-setup-queued",take_pending())
	var early:=await record("paused-before-setup",.24)
	sound._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var early_focus:=await record("early-focus-only",.20)
	check("pause before setup survives allocation and unrelated focus gain",early.frames>=BLOCK*2 and early.peak<=SILENT_PEAK and early_focus.peak<=SILENT_PEAK,{"setup":early,"focus_only":early_focus})
	sound._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var early_resumed:=await record("early-final-resume",.25)
	check("setup-paused ambient policy starts only after actual resume",early_resumed.rms>.0001 and sound.nature.playing and not sound.nature.stream_paused and not sound.music.playing,early_resumed)
	await retire(sound,"final setup-paused manager retires cleanly")
	check("capture never discarded frames and every nonempty PCM was saved finite",capture.get_discarded_frames()==0 and captures.all(func(row):return (row.frames==0 or row.saved) and is_finite(row.rms) and row.peak<.99),{"discarded_frames":capture.get_discarded_frames(),"observations":captures.size()})
	await finish()

func finish()->void:
	if is_instance_valid(sound):
		sound.shutdown()
		var deadline:=Time.get_ticks_usec()+2000000
		while not sound.playbacks_retired() and Time.get_ticks_usec()<deadline:await process_frame
	if capture!=null:
		for i in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
			if AudioServer.get_bus_effect(0,i)==capture:AudioServer.remove_bus_effect(0,i)
		capture=null
	if is_instance_valid(world):world.queue_free()
	await wall(.08)
	check("candidate source shipped audio and official executable remained unchanged",source_before==hashes() and assets_before==asset_hashes() and assets_before.values().all(func(value):return str(value).length()==64) and engine_before==FileAccess.get_sha256(OS.get_executable_path()))
	var passed:bool=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"source_mode":"exact source16 AudioManager" if before_mode else "isolated lifecycle candidate","source_before":source_before,"source_after":hashes(),"assets_before":assets_before,"assets_after":asset_hashes(),"engine":Engine.get_version_info(),"engine_sha256_before":engine_before,"engine_sha256_after":FileAccess.get_sha256(OS.get_executable_path()),"audio_driver":AudioServer.get_driver_name(),"mix_rate":AudioServer.get_mix_rate(),"wall_seconds":float(Time.get_ticks_usec()-started_usec)/1000000.0,"max_fps":Engine.max_fps,"checks":checks,"transitions":transitions,"captures":captures,"scope":"Native AudioServer mixer with unchanged shipped OGG assets and actual player playbacks. Explicitly injected application/focus notifications; wall-time pause acknowledgement, identity/cursor preservation, user gain/pause/opt-in, initialization and shutdown. No Android OS dispatch, physical speaker, subjective listening or rendered-performance claim."}
	FileAccess.open(prefix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t")+"\n")
	print("OROM_AUDIO_FOCUS_OK" if passed else "OROM_AUDIO_FOCUS_FAILED")
	quit(0 if passed else 1)
