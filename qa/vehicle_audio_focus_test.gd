extends SceneTree
## LEAD-VEHICLE-AUDIO-02: real shipped SUV/pickup streams, native 3D playback
## and actual mixed PCM. Application notifications are explicitly propagated
## through the vehicle subtree; this does not prove Android OS dispatch/listening.
## Run without --fixed-fps. Preserve each baseline/candidate tag separately.
const Vehicle = preload("res://game/vehicle.gd")
const Pickup = preload("res://game/rural_pickup.gd")
const ENGINE_SHA256 := "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
const SOURCES := ["game/vehicle.gd","game/rural_pickup.gd","game/village_vehicle.gd","game/vehicle_instruments.gd","qa/vehicle_audio_focus_test.gd"]
const BLOCK := 512
const SILENT_PEAK := 0.00002
const ACK_MS := 600
var checks:Array[Dictionary] = []
var captures:Array[Dictionary] = []
var transitions:Array[Dictionary] = []
var source_before:Dictionary = {}
var assets_before:Dictionary = {}
var engine_before := ""
var prefix := ""
var serial := 0
var started_usec := 0
var capture:AudioEffectCapture
var world:Node3D
var car:RigidBody3D
var active_kind := ""
var effects_bus := -1
var saved_bus := {}

func _initialize()->void:run.call_deferred()

func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":active_kind+": "+label if not active_kind.is_empty() else label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+str(checks.back().test)+" "+str(detail))

func wall(seconds:float)->void:
	var until:=Time.get_ticks_usec()+int(seconds*1000000.0)
	while Time.get_ticks_usec()<until:await process_frame

func sources()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func assets()->Dictionary:
	var result:Dictionary={}
	for folder:String in ["assets/vehicles/audio","assets/rural_vehicle/audio"]:
		for item:String in ["engine.ogg","tyres.ogg","horn.ogg","open.ogg","latch.ogg","manifest.json"]:
			var path:=folder+"/"+item
			result[path]=FileAccess.get_sha256("res://"+path)
	return result

func pending()->PackedVector2Array:
	var count:=capture.get_frames_available()
	return capture.get_buffer(count) if count>0 else PackedVector2Array()

func statistics(data:PackedVector2Array)->Dictionary:
	var squares:=0.0;var peak:=0.0
	for sample:Vector2 in data:
		squares+=sample.length_squared()*.5
		peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
	return {"frames":data.size(),"rms":sqrt(squares/maxi(1,data.size())),"peak":peak}

func save_pcm(label:String,data:PackedVector2Array)->Dictionary:
	serial+=1
	var result:=statistics(data)
	result.label=active_kind+"-"+label
	result.path="";result.saved=false;result.sha256=""
	if not data.is_empty():
		var raw:=PackedByteArray();raw.resize(data.size()*4)
		for i in data.size():
			raw.encode_s16(i*4,roundi(clampf(data[i].x,-1,1)*32767))
			raw.encode_s16(i*4+2,roundi(clampf(data[i].y,-1,1)*32767))
		var clip:=AudioStreamWAV.new()
		clip.format=AudioStreamWAV.FORMAT_16_BITS;clip.stereo=true
		clip.mix_rate=int(AudioServer.get_mix_rate());clip.data=raw
		result.path=prefix+"-%03d-"%serial+str(result.label)+".wav"
		result.saved=clip.save_to_wav(result.path)==OK
		if result.saved:result.sha256=FileAccess.get_sha256(result.path)
	captures.append(result)
	return result

func record(label:String,seconds:float)->Dictionary:
	var samples:=PackedVector2Array()
	var until:=Time.get_ticks_usec()+int(seconds*1000000)
	while Time.get_ticks_usec()<until:
		await process_frame
		samples.append_array(pending())
	return save_pcm(label,samples)

func silence_ack(label:String)->Dictionary:
	# Preserve the entire post-command response, including any already mixed
	# tail. Two quiet blocks acknowledge it; later silence has a separate test.
	var start:=Time.get_ticks_usec();var quiet:=0
	var samples:=PackedVector2Array();var blocks:Array[Dictionary]=[]
	while Time.get_ticks_usec()-start<ACK_MS*1000 and quiet<2:
		await process_frame
		while capture.get_frames_available()>=BLOCK:
			var part:=capture.get_buffer(BLOCK);samples.append_array(part)
			var stats:=statistics(part);stats.elapsed_usec=Time.get_ticks_usec()-start
			blocks.append(stats)
			quiet=quiet+1 if float(stats.peak)<=SILENT_PEAK else 0
			if quiet>=2:break
	var result:=save_pcm(label+"-ack",samples)
	result.acknowledged=quiet>=2;result.blocks=blocks
	result.wall_usec=Time.get_ticks_usec()-start;result.limit_ms=ACK_MS
	return result

func outputs()->Dictionary:
	return {"engine":car.engine_sound,"tyres":car.tyre_sound,"effect":car.effect_sound}

func snapshot(names:Array[String]=["engine","tyres","effect"])->Dictionary:
	var result:Dictionary={};var all:=outputs()
	for key:String in names:
		var output:AudioStreamPlayer3D=all[key]
		if output.has_stream_playback():
			result[key]={"reference":weakref(output.get_stream_playback()),"stream":output.stream,"position":output.get_playback_position(),"paused":output.stream_paused}
	return result

func identities(previous:Dictionary,paused:bool,cursor:bool)->Dictionary:
	var result:Array[Dictionary]=[];var passed:=not previous.is_empty()
	var all:=outputs()
	for key in previous:
		var output:AudioStreamPlayer3D=all[key];var old:Dictionary=previous[key]
		var same:bool=output.has_stream_playback() and old.reference.get_ref()!=null and output.get_stream_playback()==old.reference.get_ref()
		var position:float=output.get_playback_position() if output.has_stream_playback() else -1
		var drift:=absf(position-float(old.position))
		var ok:bool=same and output.stream==old.stream and (not paused or output.stream_paused) and (not cursor or drift<=2.0*BLOCK/AudioServer.get_mix_rate())
		passed=passed and ok
		result.append({"output":key,"same_native_playback":same,"paused":output.stream_paused,"position_seconds":position,"drift_seconds":drift,"passed":ok})
	return {"passed":passed,"rows":result}

func notify_vehicle(event:int)->void:
	car.propagate_notification(event)

func transition(label:String,event:int,blocked:bool,original:Dictionary)->void:
	save_pcm(label+"-pre-command",pending())
	notify_vehicle(event)
	var result:={"kind":active_kind,"label":label,"notification":event,"expected_blocked":blocked}
	if blocked:
		result.ack=await silence_ack(label)
		var settled:=snapshot(["engine"])
		result.pcm=await record(label+"-stable",.16)
		result.identity=identities(original,true,false)
		result.cursor=identities(settled,true,true)
		check("native PCM stays blocked after "+label,result.ack.acknowledged and result.pcm.frames>=BLOCK*2 and result.pcm.peak<=SILENT_PEAK,result)
		check("paused engine keeps native identity and stationary cursor after "+label,result.identity.passed and result.cursor.passed,{"identity":result.identity,"cursor":result.cursor})
	else:
		result.pcm=await record(label+"-resumed",.22)
		result.identity=identities(original,false,false)
		check("only complete lifecycle release resumes actual engine PCM after "+label,result.pcm.frames>=BLOCK*4 and result.pcm.rms>.0001 and result.identity.passed and not car.engine_sound.stream_paused,result)
	transitions.append(result)

func make_vehicle(kind:String,pause_before_tree:=false)->void:
	car=Vehicle.new() if kind=="suv" else Pickup.new()
	car.configure(func(_x:float,_z:float)->float:return 0.0)
	car.position=Vector3(0,.70,0)
	car.allow_unoccupied_input=true # Existing isolated physics-QA path, no actor teleport or audio substitute.
	car.engine_running=true
	if pause_before_tree:car.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	world.add_child(car)
	var camera:=Camera3D.new();camera.position=Vector3(-1.1,.7,-1.3)
	car.add_child(camera);camera.make_current()

func retire_vehicle(label:String)->void:
	var watched:Array[WeakRef]=[]
	for output:AudioStreamPlayer3D in outputs().values():
		if output.has_stream_playback():watched.append(weakref(output.get_stream_playback()))
	var start:=Time.get_ticks_usec()
	car.queue_free();car=null
	await process_frame
	while watched.any(func(ref:WeakRef)->bool:return ref.get_ref()!=null) and Time.get_ticks_usec()-start<2000000:await process_frame
	var alive:int=watched.filter(func(ref:WeakRef)->bool:return ref.get_ref()!=null).size()
	var ack:=await silence_ack(label)
	var silent:=await record(label+"-after-free",.16)
	check(label+" retires actual paused native resources and leaves silent mixer",not watched.is_empty() and alive==0 and ack.acknowledged and silent.frames>=BLOCK*2 and silent.peak<=SILENT_PEAK,{"watched":watched.size(),"alive":alive,"wall_usec":Time.get_ticks_usec()-start,"ack":ack,"pcm":silent})

func exercise(kind:String)->void:
	active_kind=kind
	AudioServer.set_bus_mute(effects_bus,false);AudioServer.set_bus_volume_db(effects_bus,-4.0)
	make_vehicle(kind)
	await wall(.5)
	save_pcm("initial-tail",pending())
	var idle:=await record("idle",.20)
	check("real shipped engine reaches native spatial mixer",idle.rms>.0001 and idle.peak<.99 and car.engine_sound.has_stream_playback(),idle)
	car.set_drive_input(.9,0,0)
	var deadline:=Time.get_ticks_usec()+1800000
	while absf(car.speed_mps)<2.0 and Time.get_ticks_usec()<deadline:await process_frame
	var driven:=await record("real-tyre-contact",.18)
	check("real force-driven wheel contact starts distinct tyre PCM",absf(car.speed_mps)>1.0 and car.wheel_contacts.has(true) and car.tyre_sound.has_stream_playback() and driven.rms>.0001,{"pcm":driven,"speed_mps":car.speed_mps,"contacts":car.wheel_contacts})
	car.honk();await wall(.05)
	var all_active:=snapshot()
	save_pcm("all-active-pre-pause",pending())
	notify_vehicle(Node.NOTIFICATION_APPLICATION_PAUSED)
	var ack:=await silence_ack("all-active-pause")
	var settled:=snapshot()
	var held_pcm:=await record("all-active-held",.16)
	var kept:=identities(all_active,true,false);var stationary:=identities(settled,true,true)
	check("pause covers engine tyre and horn without replacing native playbacks",all_active.size()==3 and ack.acknowledged and held_pcm.peak<=SILENT_PEAK and kept.passed and stationary.passed,{"sources":all_active.keys(),"ack":ack,"pcm":held_pcm,"identity":kept,"cursor":stationary})
	check("existing application reset still clears drive input and applies brake",car.throttle==0 and car.steering_input==0 and car.brake_input==1)
	car.honk();car._play_effect("latch")
	var rejected:=await record("background-requests",.16)
	var no_replacement:=identities(all_active,true,false)
	check("background horn and panel requests neither replace nor emit",rejected.peak<=SILENT_PEAK and no_replacement.passed,{"pcm":rejected,"identity":no_replacement})
	var engine_identity:=snapshot(["engine"])
	notify_vehicle(Node.NOTIFICATION_APPLICATION_RESUMED)
	await wall(.35)
	var resumed:=await record("first-resume",.16)
	check("resume retains existing engine after current physical braking",resumed.rms>.0001 and identities(engine_identity,false,false).passed and not car.engine_sound.stream_paused,{"pcm":resumed,"speed_mps":car.speed_mps})
	var sequences:Array=[
		{"label":"focus-before-resume","events":[Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_RESUMED],"blocked":[true,true,true,false]},
		{"label":"resume-before-focus","events":[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_FOCUS_IN],"blocked":[true,true,true,false]},
		{"label":"duplicate-pause","events":[Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_RESUMED],"blocked":[true,true,false,false]},
		{"label":"duplicate-focus","events":[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN,Node.NOTIFICATION_APPLICATION_FOCUS_IN],"blocked":[true,true,false,false]}
	]
	for sequence:Dictionary in sequences:
		for i in sequence.events.size():await transition(str(sequence.label)+"-"+str(i),int(sequence.events[i]),bool(sequence.blocked[i]),engine_identity)
	# User bus policy is independent of temporary lifecycle suppression.
	notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);notify_vehicle(Node.NOTIFICATION_APPLICATION_PAUSED)
	await silence_ack("gain-change")
	AudioServer.set_bus_volume_db(effects_bus,-18.0);AudioServer.set_bus_mute(effects_bus,true)
	notify_vehicle(Node.NOTIFICATION_APPLICATION_RESUMED);notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var muted:=await record("resume-user-mute",.18)
	check("current Effects gain and mute survive actual lifecycle release",muted.peak<=SILENT_PEAK and AudioServer.is_bus_mute(effects_bus) and is_equal_approx(AudioServer.get_bus_volume_db(effects_bus),-18.0) and car.engine_sound.has_stream_playback(),muted)
	AudioServer.set_bus_mute(effects_bus,false)
	var quiet_gain:=await record("resume-current-gain",.20)
	check("unmuting uses current user gain with actual PCM",quiet_gain.rms>.00001 and quiet_gain.rms<idle.rms*.6 and is_equal_approx(AudioServer.get_bus_volume_db(effects_bus),-18.0),{"before":idle,"current":quiet_gain})
	AudioServer.set_bus_volume_db(effects_bus,-4.0)
	# An engine-off change while blocked cannot unpause a stale motor burst.
	notify_vehicle(Node.NOTIFICATION_APPLICATION_PAUSED);await silence_ack("engine-off")
	car.engine_running=false
	save_pcm("engine-off-pre-release",pending())
	notify_vehicle(Node.NOTIFICATION_APPLICATION_RESUMED)
	var stopped:=await record("engine-off-release",.20)
	check("engine switched off while blocked never resumes stale PCM",stopped.peak<=SILENT_PEAK and not car.engine_sound.has_stream_playback() and not car.tyre_sound.has_stream_playback(),stopped)
	car.engine_running=true;await wall(.15)
	car.honk();await wall(.04)
	notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);await silence_ack("disable-all")
	car.audio_enabled=false
	notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var disabled:=await record("disabled-release",.18)
	check("audio disable during block stops loop and one-shot sources",disabled.peak<=SILENT_PEAK and outputs().values().all(func(output):return not output.has_stream_playback()),disabled)
	car.audio_enabled=true;await wall(.16)
	# A native 3D .play request registers at a subsequent physics tick.
	# No await here is intentional. Observe, rather than assume, its state.
	save_pcm("pending-pre-command",pending())
	car.honk()
	var pending_before:=snapshot(["effect"])
	notify_vehicle(Node.NOTIFICATION_APPLICATION_PAUSED)
	var pending_ack:=await silence_ack("pending-native-play")
	var pending_silence:=await record("pending-native-held",.18)
	var pending_identity:=identities(pending_before,true,false)
	check("immediately queued spatial horn cannot escape background pause",pending_ack.acknowledged and pending_silence.peak<=SILENT_PEAK and pending_identity.passed and car.effect_sound.has_stream_playback() and car.effect_sound.stream_paused,{"allocated_before_notification":not pending_before.is_empty(),"ack":pending_ack,"pcm":pending_silence,"identity":pending_identity})
	notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	all_active.clear();settled.clear();engine_identity.clear();pending_before.clear()
	await retire_vehicle("shutdown-both-blockers")
	make_vehicle(kind,true)
	var early:=await record("paused-before-allocation",.22)
	notify_vehicle(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var unrelated:=await record("early-focus-only",.16)
	check("pause before audio allocation survives unrelated focus gain",early.peak<=SILENT_PEAK and unrelated.peak<=SILENT_PEAK,{"early":early,"focus_only":unrelated})
	notify_vehicle(Node.NOTIFICATION_APPLICATION_RESUMED)
	var first_start:=await record("early-real-resume",.24)
	check("first actual resume starts otherwise eligible engine",first_start.rms>.0001 and car.engine_sound.playing and not car.engine_sound.stream_paused,first_start)
	notify_vehicle(Node.NOTIFICATION_APPLICATION_PAUSED)
	await retire_vehicle("final-paused-free")

func run()->void:
	started_usec=Time.get_ticks_usec()
	var args:=OS.get_cmdline_user_args();var tag:="candidate"
	for i in range(args.size()-1):
		if args[i]=="--vehicle-audio-focus-tag":tag=args[i+1]
	if not tag.is_valid_identifier():push_error("Use a simple unique result tag");quit(2);return
	DirAccess.make_dir_recursive_absolute("res://build")
	prefix="res://build/vehicle-audio-focus-"+tag
	if FileAccess.file_exists(prefix+".json"):push_error("Preserve existing evidence; use a new tag");quit(2);return
	engine_before=FileAccess.get_sha256(OS.get_executable_path());source_before=sources();assets_before=assets()
	check("official pinned engine and unaccelerated audio wall time",engine_before==ENGINE_SHA256 and Engine.time_scale==1.0 and not OS.get_cmdline_args().has("--fixed-fps"),{"engine":Engine.get_version_info().string,"engine_sha256":engine_before})
	if engine_before!=ENGINE_SHA256:await finish();return
	Engine.max_fps=120
	effects_bus=AudioServer.get_bus_index("Effects")
	if effects_bus<0:
		AudioServer.add_bus();effects_bus=AudioServer.get_bus_count()-1
		AudioServer.set_bus_name(effects_bus,"Effects");AudioServer.set_bus_send(effects_bus,"Master")
	saved_bus={"volume_db":AudioServer.get_bus_volume_db(effects_bus),"mute":AudioServer.is_bus_mute(effects_bus)}
	capture=AudioEffectCapture.new();capture.buffer_length=2.0
	AudioServer.add_bus_effect(0,capture)
	world=Node3D.new();root.add_child(world)
	var floor_body:=StaticBody3D.new();var floor_shape:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(200,1,200);floor_shape.shape=box;floor_shape.position.y=-.5
	floor_body.add_child(floor_shape);world.add_child(floor_body)
	await exercise("suv")
	await exercise("pickup")
	active_kind=""
	check("all actual nonempty PCM was saved without captured-frame loss",capture.get_discarded_frames()==0 and captures.all(func(row):return (row.frames==0 or row.saved) and is_finite(row.rms) and row.peak<.99),{"discarded_frames":capture.get_discarded_frames(),"captures":captures.size()})
	await finish()

func finish()->void:
	if is_instance_valid(car):car.queue_free();car=null
	if is_instance_valid(world):world.queue_free()
	await wall(.10)
	if capture!=null:
		for i in range(AudioServer.get_bus_effect_count(0)-1,-1,-1):
			if AudioServer.get_bus_effect(0,i)==capture:AudioServer.remove_bus_effect(0,i)
		capture=null
	if effects_bus>=0 and not saved_bus.is_empty():
		AudioServer.set_bus_volume_db(effects_bus,saved_bus.volume_db);AudioServer.set_bus_mute(effects_bus,saved_bus.mute)
	check("sources shipped audio and official engine stayed byte-identical",sources()==source_before and assets()==assets_before and assets_before.values().all(func(value):return str(value).length()==64) and engine_before==FileAccess.get_sha256(OS.get_executable_path()))
	var passed:bool=checks.all(func(row):return row.passed)
	var result:={"passed":passed,"source_before":source_before,"source_after":sources(),"assets_before":assets_before,"assets_after":assets(),"engine":Engine.get_version_info(),"engine_sha256_before":engine_before,"engine_sha256_after":FileAccess.get_sha256(OS.get_executable_path()),"audio_driver":AudioServer.get_driver_name(),"mix_rate":AudioServer.get_mix_rate(),"wall_seconds":float(Time.get_ticks_usec()-started_usec)/1000000.0,"max_fps":Engine.max_fps,"checks":checks,"captures":captures,"transitions":transitions,"scope":"Real AudioServer mixer of unchanged shipped SUV and pickup OGG files, full physical vehicle scenes on a disclosed flat fixture, propagated application notifications, no microphone/synthetic replacement PCM/fixed-fps. Native playback identity, sampled cursor, dual blockers, current user bus policy and resource retirement. No Android OS notification-delivery, subjective loudspeaker, physical device FPS or thermal claim."}
	FileAccess.open(prefix+".json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t")+"\n")
	print("OROM_VEHICLE_AUDIO_FOCUS_OK" if passed else "OROM_VEHICLE_AUDIO_FOCUS_FAILED")
	quit(0 if passed else 1)
