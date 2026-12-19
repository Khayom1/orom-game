extends SceneTree
## Launch this script in TWO Godot processes (same shared evidence directory):
## -- host DIRECTORY [private_direct_ip] [port], and -- guest DIRECTORY [ip] [port].
## Taps go through Godot's actual input dispatcher. Both handsets go through projected touches; no voice packet mocks.
var role:String
var directory:String
var address:String
var game:Node3D
var failures:=0
var checks:=0
var probe:AudioEffectCapture
var own_tone:=0.
var other_tone:=0.
func _initialize()->void:run.call_deferred()
func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("DISTRICT_CALL_FAIL [",role,"] ",label)
	else:print("DISTRICT_CALL_PASS [",role,"] ",label)
func frames(n:int)->void:
	for _i in n:await process_frame
func sleep_real(s:float)->void:await create_timer(s,true,false,true).timeout
func wait(condition:Callable,max_s:float)->bool:
	var end:=Time.get_ticks_msec()+roundi(max_s*1000.)
	while not bool(condition.call()) and Time.get_ticks_msec()<end:await sleep_real(.04)
	return bool(condition.call())
func button(name:String)->Button:
	return game.menu.find_child(name,true,false) as Button
func touch_at(p:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=p;e.index=0;e.pressed=down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)
func tap(name:String)->bool:
	await frames(2)
	var b:=button(name)
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var p:=b.get_global_rect().get_center()
	if not game.menu.get_viewport_rect().has_point(p):return false
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=p;e.index=0;e.pressed=down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)
	return true
func mark(name:String,payload:Variant)->void:
	var f:=FileAccess.open(directory.path_join(name+".tmp"),FileAccess.WRITE)
	f.store_string(JSON.stringify(payload))
	f.close()
	DirAccess.rename_absolute(directory.path_join(name+".tmp"),directory.path_join(name))
func has_mark(name:String)->bool:return FileAccess.file_exists(directory.path_join(name))
func scenario()->void:
	if "agent-gates" in OS.get_cmdline_user_args():
		mark(role+"-await-input.json",true)
		if not await wait(func()->bool:return has_mark(role+"-go"),90.):
			verify(false,"role input authorized by test operator");return
	verify(await tap("FriendButton"),"actual touch opens friends screen")
	if role=="host":
		verify(await tap("HostButton"),"actual touch creates LAN host")
		verify(game.lan.role=="host" and game.lan.phase=="lobby","host waits on title rather than auto-start")
		verify(is_instance_valid(button("LobbyStartButton")) and not button("LobbyStartButton").disabled,"host can start without waiting for a friend")
		mark("host-bound.json",{"at":game.lan.local_address_text()})
		var ready:=await wait(func()->bool:
			var b:=button("LobbyStartButton")
			return is_instance_valid(b) and not b.disabled and b.text=="Якҷоя оғоз кардан",40.)
		verify(ready,"second real process confirms the existing start-together path")
		if not ready:return
		verify(await tap("LobbyStartButton"),"host presses the real Start button")
	else:
		var ready:=await wait(func()->bool:return has_mark("host-bound.json"),30.)
		verify(ready,"host's real LAN lobby prepared")
		if not ready:return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"actual touch joins the host via entered private IP")
	var open:=await wait(func()->bool:return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing" and game.lan.phone_ready(),60.)
	verify(open,"both native district scenes loaded and exchanged transforms")
	if not open:return
	var s:CanvasLayer=game.session
	own_tone=440. if role=="host" else 660.
	other_tone=660. if role=="host" else 440.
	game.lan.voice.install_test_input(make_tone(own_tone))
	probe=game.lan.voice.test_output_probe()
	verify(is_instance_valid(probe),"attached a non-Android probe to the actual receiving audio bus")
	if not is_instance_valid(probe):return
	verify(not game.lan.voice._capturing and game.lan.voice_sent_packets==0,"no microphone capture before a call")
	verify(await wait(func()->bool:return int(game.lan.phone_ping_ms())>=0,10.),"measured round-trip ping")
	print("PHONE_MEASURED_RTT_MS ",role," ",game.lan.phone_ping_ms())
	if role=="host":
		verify(await handset_out(s),"opened the world handset from gameplay")
		verify(await tap_handset(s,"DistrictPhoneHomeApp"),"opened the Phone app on the 3D touchscreen")
		verify(await wait(func()->bool:return handset_button(s,"DistrictPhoneDial")!=null,5.),"Phone lists the connected friend")
		var ping:=s.handset.phone.ui.find_child("DistrictPhonePing",true,false) as Label
		verify(is_instance_valid(ping) and str(ping.text).contains("ms") or is_instance_valid(ping) and str(ping.text).contains("мс"), "phone renders the measured ping")
		verify(await tap_handset(s,"DistrictPhoneDial"),"tapped the friend's contact to ring")
		verify(await state_is("outgoing"),"caller waiting for the recipient")
		verify(not game.lan.voice._capturing and game.lan.voice_sent_packets==0,"ringing never captures or transmits audio")
		mark("host-dialed",true)
		verify(await wait(func()->bool:return has_mark("guest-rejected"),12.),"recipient declined first call")
		verify(await state_is("idle"),"decline clears the caller's connection")
		verify(not game.lan.voice._ring.playing and not s.handset.phone.call_to_ear,"caller ring stops on reject without any ear pose")
		await sleep_real(1.25) # allow the explicit network redial interval
		verify(await tap_handset(s,"DistrictPhoneDial"),"dialed again after decline")
		verify(await state_is("active"),"recipient answered")
	else:
		verify(await state_is("incoming"),"ring reached the recipient with handset pocketed")
		verify(not s.handset.is_out() and not game.lan.call_answer(true),"pocketed accept blocked by the runtime")
		verify(game.find_child("DistrictCallAnswer",true,false)==null,"no accept shortcut on the gameplay HUD")
		verify(await wait(func()->bool:return game.lan.voice._ring.playing,3.5),"recipient ringtone is playing while phone is pocketed")
		verify(await wait(func()->bool:return has_mark("host-dialed"),5.),"caller verified microphone still off while ringing")
		verify(not game.lan.voice._capturing and game.lan.voice_sent_packets==0,"recipient microphone off before answering")
		verify(await handset_out(s),"took the ringing handset out from gameplay")
		verify(await wait(func()->bool:return handset_button(s,"DistrictPhoneReject")!=null,5.),"incoming call appears on physical handset")
		verify(await tap_handset(s,"DistrictPhoneReject"),"declined using the real handset touchscreen")
		verify(await state_is("idle"),"reject clears receiver")
		verify(not game.lan.voice._ring.playing and not s.handset.phone.call_to_ear,"receiver goes silent on reject; no ear pose")
		var centers:Dictionary=s.visit_controls.action_centers()
		if s.handset.is_out() and centers.has(&"phone"):await touch_at(centers[&"phone"])
		mark("guest-rejected",true)
		verify(await state_is("incoming"),"another call can ring after decline")
		verify(not s.handset.is_out() and not game.lan.call_answer(true),"second ringing call cannot be accepted while pocketed")
		verify(await handset_out(s),"took the handset out again")
		verify(await wait(func()->bool:return handset_button(s,"DistrictPhoneAnswer")!=null,5.),"visual Accept available inside the phone only")
		verify(await tap_handset(s,"DistrictPhoneAnswer"),"answered using a projected touch on the phone glass")
		verify(await state_is("active"),"incoming answered")
	verify(await wait(func()->bool:
		return is_instance_valid(s.handset.phone) and s.handset.phone.model.visible and not s.handset.phone.focus_mode and s.handset.is_out(),6.),"in-world phone remains visible after accept, focus camera released")
	verify(await wait(func()->bool:return is_instance_valid(s.handset.phone) and s.handset.phone.call_to_ear and s.handset.phone.call_ear_weight>=.99,5.),"accepted call raised the handset to the ear")
	var ear:Vector3=s.visitor.avatar.phone_head_frame()*Vector3(.094,-.029,-.115)
	var speaker:Vector3=s.handset.phone.model.to_global(Vector3(0.,.0776,.0041))
	verify(ear.distance_to(speaker)<.012,"local earpiece follows the actual head bone within 12mm")
	verify(await wait(func()->bool:
		return is_instance_valid(game.lan.remote_ear_phone) and game.lan.remote_ear_phone.visible and game.lan._remote_ear_mix>=.99,5.),"friend's avatar visibly holds their own phone at the ear")
	if is_instance_valid(game.lan.remote_ear_phone):
		var friend_ear:Vector3=game.lan.remote_visual.phone_head_frame()*Vector3(.094,-.029,-.115)
		var friend_speaker:Vector3=game.lan.remote_ear_phone.to_global(Vector3(0.,.0776,.0041))
		verify(friend_speaker.distance_to(friend_ear)<.02,"remote phone follows the animated head pose")
	await audio_and_teardown(s)

func handset_button(s:CanvasLayer,name:String)->BaseButton:
	if not is_instance_valid(s.handset.phone):return null
	return s.handset.phone.ui.find_child(name,true,false) as BaseButton

func handset_out(s:CanvasLayer)->bool:
	var centers:Dictionary=s.visit_controls.action_centers()
	if not centers.has(&"phone"):return false
	await touch_at(centers[&"phone"])
	if not s.visit_controls.action_centers().has(&"camera"):return false
	await touch_at(s.visit_controls.action_centers()[&"camera"])
	return await wait(func()->bool:return is_instance_valid(s.handset.phone) and s.handset.phone.focus_mode,8.)

func tap_handset(s:CanvasLayer,name:String)->bool:
	await frames(3)
	var b:=handset_button(s,name)
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var ph:Node3D=s.handset.phone
	var target:=b.get_global_rect().get_center()
	var point:Vector2=ph.focus_camera.unproject_position(ph.screen_to_global(target))
	if point.distance_to(Vector2(-1,-1))<1. or target.distance_to(ph.screen_coordinates(point))>4.:return false
	await touch_at(point)
	return true

func tap_overlay(name:String)->bool:
	var b:=game.find_child(name,true,false) as Button
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	await touch_at(b.get_global_rect().get_center())
	return true

func state_is(state:String)->bool:
	return await wait(func()->bool:return str(game.lan.call_state)==state,9.)

func make_tone(frequency:float)->AudioStreamWAV:
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=16000
	clip.stereo=false
	clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
	clip.loop_end=16000
	var pcm:=PackedByteArray()
	pcm.resize(32000)
	for i:int in 16000:
		pcm.encode_s16(i*2,roundi(sin(TAU*frequency*float(i)/16000.)*11000.))
	clip.data=pcm
	return clip

func read_sound(seconds:float)->Vector3:
	var count:=0
	var b1:=Vector2.ZERO
	var b2:=Vector2.ZERO
	var peak:=0.
	var peer_energy:=0.
	var local_energy:=0.
	var windows:=0
	probe.clear_buffer()
	var end:=Time.get_ticks_msec()+roundi(seconds*1000.)
	var rate:=AudioServer.get_mix_rate()
	var window:=roundi(rate*.025)
	while Time.get_ticks_msec()<end:
		await sleep_real(.025)
		var available:=probe.get_frames_available()
		if available<=0:continue
		var samples:=probe.get_buffer(available)
		for frame:Vector2 in samples:
			var a:=0.5*(frame.x+frame.y)
			var t:=float(count%window)/rate
			b1+=Vector2(cos(TAU*other_tone*t),sin(TAU*other_tone*t))*a
			b2+=Vector2(cos(TAU*own_tone*t),sin(TAU*own_tone*t))*a
			peak=maxf(peak,absf(a))
			count+=1
			if count%window==0:
				peer_energy+=pow(b1.length()/window,2.)
				local_energy+=pow(b2.length()/window,2.)
				windows+=1
				b1=Vector2.ZERO
				b2=Vector2.ZERO
	var result:=Vector3(peak,sqrt(peer_energy/maxi(1,windows)),sqrt(local_energy/maxi(1,windows)))
	print("PHONE_MIXER_AUDIO ",role," frames=",count," peak_peer_self=",result)
	return result

# Count real mixer gaps in a continuous known signal, rather than passing on
# a peak from one surviving packet. This is not a physical mic or latency claim.
func continuity(seconds:float)->Vector2:
	probe.clear_buffer()
	var total:=0
	var biggest:=0
	var silent:=0
	var rate:=AudioServer.get_mix_rate()
	var end:=Time.get_ticks_msec()+roundi(seconds*1000.)
	while Time.get_ticks_msec()<end:
		await process_frame
		var available:=probe.get_frames_available()
		if available<=0:continue
		for frame in probe.get_buffer(available):
			var level:=maxf(absf(frame.x),absf(frame.y))
			if level<.003:
				silent+=1
				biggest=maxi(biggest,silent)
			else:silent=0
			total+=1
	var result:=Vector2(float(total)/rate,1000.*float(biggest)/rate)
	print("PHONE_MIXER_CONTINUITY ",role," fed_seconds/gap_ms=",result)
	return result

func audio_and_teardown(_s:CanvasLayer)->void:
	verify(await wait(func()->bool:return game.lan.voice_received_packets>=12 and game.lan.voice_sent_packets>=12,12.),"actual encoded audio packets in both directions")
	var sound:=await read_sound(.55)
	verify(sound.x>.06 and sound.y>.012 and sound.y>sound.z*3.,"decoded friend's signal audible, no local mic loopback")
	var friend:="guest" if role=="host" else "host"
	var normal_fps:=Engine.max_fps
	Engine.max_fps=25
	mark(role+"-limited",true)
	verify(await wait(func()->bool:return has_mark(friend+"-limited"),8.),"both render loops capped at 25 FPS")
	await sleep_real(1.)
	var stable:=await continuity(3.)
	verify(stable.x>=2.8 and stable.y<=25., "continuous mixer speech at 25 FPS with no >25 ms gap")
	Engine.max_fps=normal_fps
	mark(role+"-audio-ok",true)
	verify(await wait(func()->bool:return has_mark(friend+"-audio-ok"),8.),"both independently heard received audio")
	if role=="host":
		verify(await tap_overlay("DistrictCallMute"),"tapped the call HUD mute without lowering the handset")
		await sleep_real(.35)
		verify(not game.lan.voice._capturing,"mute stops microphone capture")
		var sent:=int(game.lan.voice_sent_packets)
		mark("host-muted",true)
		verify(await wait(func()->bool:return has_mark("guest-silence"),8.),"recipient verified mute")
		verify(game.lan.voice_sent_packets==sent,"mute stops voice packet transmission")
		verify(await tap_overlay("DistrictCallMute"),"unmuted using active call control")
		verify(await wait(func()->bool:return has_mark("guest-unmuted"),8.),"recipient again detected audio")
		verify(await state_is("idle"),"remote hangup ended and cleared active call")
		verify(not game.lan.voice._capturing,"microphone stopped after hangup")
		verify(await wait(func()->bool:return is_instance_valid(game.session) and not game.menu.visible and not game.lan.phone_ready() and not game.lan.voice._capturing,10.),"friend disconnects without ending host play or leaving the microphone running")
	else:
		verify(await wait(func()->bool:return has_mark("host-muted"),8.),"friend muted")
		await sleep_real(.55)
		sound=await read_sound(.45)
		verify(sound.x<.025,"received mixer returns to silence when friend mutes")
		mark("guest-silence",true)
		await sleep_real(.55)
		sound=await read_sound(.58)
		verify(sound.x>.06 and sound.y>.012,"friend's signal returns when unmuted")
		mark("guest-unmuted",true)
		verify(await tap_overlay("DistrictCallHangup"),"tapped hangup in the visible call interface")
		verify(await state_is("idle"),"hangup cleared the call")
		verify(not game.lan.voice._capturing,"recipient microphone stopped after hangup")
		verify(await wait(func()->bool:return not _s.handset.is_out() and _s.handset.phone.call_ear_weight<=.001,5.),"hangup lowers and pockets the handset")
		await sleep_real(1.0)
		game.return_to_menu()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest"]:quit(2);return
	role=args[0];directory=args[1];address=args[2] if args.size()>2 else "127.0.0.1"
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	if game==null or not is_instance_valid(game.get("lan")):quit(3);return
	game.lan.session_port=int(args[3]) if args.size()>3 else 27861
	if role=="host":game.lan.bind_address=address
	await scenario()
	print("YOZGAND_LAN_PHONE ",role," ",checks-failures,"/",checks)
	# Drain audio/server deferred destruction before quitting the headless tester.
	probe=null
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
