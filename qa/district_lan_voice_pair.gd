extends SceneTree
## Run host/guest in separate Godot processes in one local namespace, with
## the same proof directory. This tests production audio buses and LAN packets
## using deterministic generated sound, never a physical microphone.
const Lan:=preload("res://game/yozgand/district_lan.gd")
class Walker extends CharacterBody3D:
	var sitting:=false
	var in_water:=false
	var seated_facing:=0.0
	var yaw:=0.0
	var first_person:=false
var network:Node
var proof:String
var host:bool
var side:String
var other:String
var probe:AudioEffectCapture
var master_probe:AudioEffectCapture
var errors:=0
var checks:=0
var call_notice:=""

func _initialize()->void:run.call_deferred()

func _tone(hz:float)->AudioStreamWAV:
	var a:=AudioStreamWAV.new()
	a.format=AudioStreamWAV.FORMAT_16_BITS
	a.mix_rate=16000
	a.loop_mode=AudioStreamWAV.LOOP_FORWARD
	a.loop_begin=0
	a.loop_end=16000
	var data:=PackedByteArray()
	data.resize(32000)
	for i in 16000:data.encode_s16(i*2,roundi(sin(TAU*hz*i/16000.0)*13000.0))
	a.data=data
	return a

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:errors+=1;printerr("PHONE_FAIL ",side," ",label)
	else:print("PHONE_PASS ",side," ",label)

func wait_for(pred:Callable,ms:int)->bool:
	var end:=Time.get_ticks_msec()+ms
	while not pred.call() and Time.get_ticks_msec()<end:
		await create_timer(0.02,true,false,true).timeout
	return bool(pred.call())

func barrier(name:String)->bool:
	FileAccess.open(proof.path_join(side+"-"+name),FileAccess.WRITE).store_string("ready")
	return await wait_for(func()->bool:return FileAccess.file_exists(proof.path_join(other+"-"+name)),10000)

func controlled_play()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var actor:=Walker.new()
	stage.add_child(actor)
	network.mount_world(stage,actor)

func sample_audio(seconds:float,monitor:AudioEffectCapture=null)->Vector2:
	if monitor==null:monitor=probe
	var samples:=0
	var crossings:=0
	var energy:=0.0
	var last:=0.0
	var onset:=0
	var end:=Time.get_ticks_msec()+roundi(seconds*1000.0)
	monitor.clear_buffer()
	while Time.get_ticks_msec()<end:
		await create_timer(0.016,true,false,true).timeout
		var n:=monitor.get_frames_available()
		if n<=0:continue
		for p in monitor.get_buffer(n):
			var v:float=p.x
			if absf(v)>0.015:onset+=1
			if last<0.0 and v>=0.0 and absf(v-last)>0.002:crossings+=1
			energy+=v*v
			last=v
		samples+=n
	return Vector2(sqrt(energy/maxi(1,samples)),float(crossings)*AudioServer.get_mix_rate()/maxi(1,onset))

func audio_proof(seconds:float,expected_hz:float)->bool:
	var stats:=await sample_audio(seconds)
	print("PHONE_PCM ",side," rms=",stats.x," estimated_active_frequency=",stats.y," actual_packets=",network.voice_received_packets)
	# Gaps and AudioStreamGenerator mixing can bias a zero-crossing estimate.
	# Different test tones are deliberately over an octave apart.
	return stats.x>0.05 and absf(stats.y-expected_hz)<expected_hz*0.35

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:quit(2);return
	side=args[0];other=("guest" if side=="host" else "host");host=side=="host";proof=args[1]
	DirAccess.make_dir_recursive_absolute(proof)
	network=Lan.new();network.name="DistrictLAN"
	root.add_child(network)
	network.call_status_changed.connect(func(message:String):call_notice=message)
	# This wire/mixer fixture mounts no player phone. The real district peer
	# test verifies the local screen permission through projected touches.
	network.set_handset_answer_gate(func()->bool:return true)
	network.bind_address="127.0.0.1"
	network.session_port=27866
	network.lobby_ready.connect(func(start:bool):if start:network.start_game.call_deferred())
	network.game_requested.connect(controlled_play)
	check(network.voice.install_test_input(_tone(360.0 if host else 920.0)),"headless-only test source installed")
	probe=network.voice.test_output_probe()
	master_probe=AudioEffectCapture.new();master_probe.buffer_length=.22
	AudioServer.add_bus_effect(0,master_probe)
	if not host:
		await wait_for(func()->bool:return FileAccess.file_exists(proof.path_join("bound")),5000)
	var result:int=(network.host() if host else network.join("127.0.0.1"))
	check(result==OK,"native ENet connection started")
	if host:FileAccess.open(proof.path_join("bound"),FileAccess.WRITE).store_string("ready")
	check(await wait_for(func()->bool:return network.phone_ready() and network.phone_ping_ms()>=0,9000),"echo measured ping and peer entered playable state")
	print("PHONE_RTT ",side," ",network.phone_ping_ms(),"ms")
	check(await barrier("before-offer"),"both peers playable before inviting")
	if host:check(network.dial(),"host invited other peer")
	else:check(await wait_for(func()->bool:return network.call_state=="incoming",4500),"guest received incoming ring")
	check(not network.voice._capturing and network.voice_sent_packets==0,"no input access or packets while ringing")
	check((await sample_audio(0.22)).x<0.001,"incoming voice mixer has no audio while ringing")
	check((await sample_audio(0.6,master_probe)).x>0.004,"actual ring reaches Master audio output")
	check(await barrier("ring-audible"),"both verified ring before rejection")
	if not host:check(network.call_answer(false),"guest rejected")
	check(await wait_for(func()->bool:return network.call_state=="idle",3500),"both returned to idle after reject")
	check(call_notice==("Дӯст зангро рад кард." if host else "Шумо зангро рад кардед."),"explicit rejection status emitted on this peer")
	check(not network.voice._ring.playing and not network.voice._capturing,"decline stops ringing without opening the microphone")
	check(await barrier("rejected"),"both peers completed rejection before retry")
	await create_timer(1.25,true,false,true).timeout
	if host:check(network.dial(),"host invited again")
	else:
		check(await wait_for(func()->bool:return network.call_state=="incoming",4500),"guest received second call")
		check(network.call_answer(true),"guest accepted")
	check(await wait_for(func()->bool:return network.call_state=="active" and network.voice._capturing,4500),"active phone captured only with both sides opted in")
	check(await audio_proof(0.95,920.0 if host else 360.0),"measured far-end audio, not same local signal")
	var heard:=await sample_audio(.65,master_probe)
	var target:=920.0 if host else 360.0
	check(heard.x>0.04 and absf(heard.y-target)<target*0.35,"Master outputs friend's tone, never plays own microphone locally")
	check(await barrier("received-audio"),"both received audio before muting")
	if host:network.call_set_muted(true)
	if host:
		check(not network.voice._capturing,"mute stopped own capture")
		check(await audio_proof(0.7,920.0),"mute did not stop receiving")
	else:
		await create_timer(0.35,true,false,true).timeout
		check((await sample_audio(0.32)).x<0.005,"host mute removed sound from guest speaker")
	check(await barrier("muted"),"both observed settled mute")
	if host:network.call_set_muted(false)
	check(await audio_proof(0.75,920.0 if host else 360.0),"both directions returned after unmute")
	check(await barrier("unmuted"),"both received before call ends")
	if not host:network.call_hangup()
	check(await wait_for(func()->bool:return network.call_state=="idle",4500),"ended on both peers")
	check(not network.voice._capturing,"hangup stopped capture")
	check(await barrier("ended"),"both peers completed hangup")
	if not host:network.leave()
	check(await wait_for(func()->bool:return not network.phone_ready() and network.phone_ping_ms()==-1,5000),"disconnect cleared phone readiness and ping")
	print("PHONE_RESULT ",side," ",checks-errors,"/",checks)
	quit(0 if errors==0 else 1)
