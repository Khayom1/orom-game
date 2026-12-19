extends SceneTree
## Launch this script in TWO Godot processes (same shared evidence directory):
## -- host DIRECTORY [private_direct_ip] [port], and -- guest DIRECTORY [ip] [port].
## Taps go through Godot's actual input dispatcher. No remote-avatar mocks.
var role:String
var directory:String
var address:String
var game:Node3D
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("DISTRICT_LAN_FAIL [",role,"] ",label)
	else:print("DISTRICT_LAN_PASS [",role,"] ",label)
func frames(n:int)->void:
	for _i in n:await process_frame
func sleep_real(s:float)->void:await create_timer(s,true,false,true).timeout
func wait(condition:Callable,max_s:float)->bool:
	var end:=Time.get_ticks_msec()+roundi(max_s*1000.)
	while not bool(condition.call()) and Time.get_ticks_msec()<end:await sleep_real(.04)
	return bool(condition.call())
func button(name:String)->Button:
	return game.menu.find_child(name,true,false) as Button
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
		verify(ready,"second real process enables host Start")
		if not ready:return
		verify(await tap("LobbyStartButton"),"host presses the real Start button")
	else:
		var ready:=await wait(func()->bool:return has_mark("host-bound.json"),30.)
		verify(ready,"host's real LAN lobby prepared")
		if not ready:return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"actual touch joins the host via entered private IP")
	var open:=await wait(func()->bool:return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing" and game.lan.received_snapshots>0,60.)
	verify(open,"both native district scenes loaded and exchanged transforms")
	if not open:return
	var svc:Node=game.proximity
	var s:CanvasLayer=game.session
	# Use a known open location before comparing a minimum RMS. Starting spawn
	# can be obstructed and should not be forced to sound as loud as open air.
	var x:float=-151.0 if role=="host" else -150.0
	var spot:=Vector3(x,s.world.height_local(x,-18.)+.11,-18.)
	s.visitor.velocity=Vector3.ZERO
	s.visitor.global_position=spot;s.visitor.last_safe_position=spot;s.world.set_visit_focus(spot)
	mark(role+"-initial-placement",true)
	await wait(func()->bool:return has_mark(("guest" if role=="host" else "host")+"-initial-placement"),8.)
	await sleep_real(.65)
	verify(await wait(func()->bool:return svc.ready_for_voice() and not svc.target.is_empty(),8.),"nearby voice mounted only inside actual LAN world")
	verify(svc.opted_in and game._voice_allowed,"Friends menu allows this native microphone without an extra action")
	verify(svc.install_test_source(make_tone(490. if role=="host" else 730.)),"test oscillator through production input pipeline")
	var probe:AudioEffectCapture=svc.test_output_probe()
	verify(probe!=null,"isolated world audio mixer probe")
	verify(await tap_ui("VisitMenu"),"opened playable settings")
	verify(game.find_child("NearbyMicToggle",true,false)==null and game.find_child("NearbyListenToggle",true,false)==null,"microphone adds no extra buttons")
	verify(await tap_ui("ResumeVisit"),"returned to world")
	verify(await wait(func()->bool:return svc.capturing and svc.sent_packets>=12 and svc.received_packets>=12,12.),"captured authorized and received nearby peer PCM")
	var amp:=await rms(probe)
	verify(amp>.006,"actual spatial playback heard")
	mark(role+"-heard",amp)
	var friend:="guest" if role=="host" else "host"
	verify(await wait(func()->bool:return has_mark(friend+"-heard"),8.),"independent other person heard audio")
	if "focus-lifecycle" in OS.get_cmdline_user_args():
		mark(role+"-voice-ready",true)
		for who:String in ["host","guest"]:
			verify(await wait(func()->bool:return has_mark(who+"-voice-ready"),15.),"all contributors recording synthetic input before focus test")
		if role=="host":
			svc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			verify(not svc.capturing,"focus loss alone relinquishes proximity microphone")
			var quiet_from:int=svc.sent_packets
			await sleep_real(.42)
			verify(not svc.capturing and svc.sent_packets==quiet_from,"no sending while notification shade retains focus")
			svc.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			svc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			await sleep_real(.1)
			verify(not svc.capturing,"focus-in before resumed cannot restart microphone")
			svc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			svc.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
			await sleep_real(.1)
			verify(not svc.capturing,"resume before focus-in cannot restart microphone")
			quiet_from=svc.sent_packets
			svc.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			verify(await wait(func()->bool:return svc.capturing and svc.sent_packets>quiet_from+3,9.),"eligible foreground peer resumes normal proximity speech")
			mark("voice-focus-done",true)
		else:
			verify(await wait(func()->bool:return has_mark("voice-focus-done"),20.),"host completed normal app transitions")
		return
	if role=="host":
		svc.set_mic_permission(false)
		verify(not svc.opted_in and not svc.capturing,"denial prevents transmitting without adding a settings control")
		verify(await wait(func()->bool:return svc.heard_recently(),5.),"denying microphone still permits hearing the peer")
		mark("host-mic-denied",true)
		verify(await wait(func()->bool:return has_mark("guest-no-host-audio"),8.),"other peer detected silence")
		svc.set_mic_permission(true)
	else:
		verify(await wait(func()->bool:return has_mark("host-mic-denied") and not svc.heard_recently(),8.),"remote denial stops audio")
		verify(svc.opted_in and svc.capturing,"other peer's mic unchanged")
		mark("guest-no-host-audio",true)
	verify(await wait(func()->bool:return svc.capturing and svc.heard_recently(),8.),"nearby speech restores after system-equivalent grant")
	mark(role+"-restored",true)
	verify(await wait(func()->bool:return has_mark(friend+"-restored"),8.),"both sessions ready before distance test")
	if role=="guest":
		var visitor:CharacterBody3D=s.visitor
		var before:=visitor.global_position
		var away:=before+Vector3(39.,0.,0.)
		away.y=s.world.visit_floor_at(away.x,away.z)+.1
		visitor.global_position=away;visitor.last_safe_position=away
		verify(await wait(func()->bool:return not svc.capturing and float(svc.target.get("distance_m",0.))>=28.,8.),"range gate stops outgoing input on moving peer")
		mark("far",true)
		verify(await wait(func()->bool:return has_mark("host-far"),8.),"host observed off-range stop")
		visitor.global_position=before;visitor.last_safe_position=before
	else:
		verify(await wait(func()->bool:return has_mark("far") and not svc.capturing and not svc.heard_recently(),8.),"distant player cannot hear or receive new nearby samples")
		mark("host-far",true)
	verify(await wait(func()->bool:return svc.capturing and svc.heard_recently(),8.),"on approaching, near speech resumes")
	mark(role+"-back",true)
	verify(await wait(func()->bool:return has_mark(friend+"-back"),8.),"both approached")
	if role=="host":
		verify(game.lan.dial(),"phone call starts")
		verify(not svc.capturing and not svc.heard_recently(),"nearby mic stopped at outgoing ring")
		verify(await wait(func()->bool:return has_mark("guest-answered"),8.),"peer accepted")
		verify(await wait(func()->bool:return game.lan.call_state=="active",8.),"active call owns mic")
		game.lan.call_hangup()
	else:
		verify(await wait(func()->bool:return game.lan.call_state=="incoming",8.),"incoming phone")
		verify(not svc.capturing and not svc.heard_recently(),"incoming call never doubles proximity")
		verify(not game.lan.call_answer(true),"pocketed accept is denied")
		verify(await answer_on_phone(s),"answered from the physical handset")
		mark("guest-answered",true)
	verify(await wait(func()->bool:return game.lan.call_state=="idle" and svc.capturing,10.),"nearby resumes only after phone hangup")
	if role=="guest":
		svc.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		verify(not svc.capturing and svc.opted_in,"background physically stops microphone without re-prompting")
		svc.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await sleep_real(.35)
		verify(await wait(func()->bool:return svc.capturing,5.),"resume restores the granted nearby microphone when a friend is still near")
		game.return_to_menu()
		verify(not svc.capturing and not svc.opted_in and svc.listening,"session reset")
	else:
		verify(await wait(func()->bool:return not is_instance_valid(game.session) and game.menu.visible,10.),"disconnect resets real partner to title")
		verify(not svc.opted_in and not svc.capturing,"microphone not retained after disconnect")

func rms(probe:AudioEffectCapture)->float:
	if probe==null:return 0.
	probe.clear_buffer()
	var count:=0
	var power:=0.
	var end:=Time.get_ticks_msec()+800
	while Time.get_ticks_msec()<end:
		await sleep_real(.035)
		var n:=probe.get_frames_available()
		if n<=0:continue
		for f:Vector2 in probe.get_buffer(n):
			power+=f.length_squared()*.5
			count+=1
	return sqrt(power/maxi(1,count))

func tap_ui(key:String)->bool:
	await frames(2)
	var b:=game.find_child(key,true,false) as BaseButton
	if not await wait(func()->bool:return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,2.):
		print("PROX_UI unavailable ",key," button ",b," disabled ",b.disabled if b else true);return false
	var pos:=b.get_global_rect().get_center()
	if not game.get_viewport().get_visible_rect().has_point(pos):return false
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pos;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await frames(2)
	return true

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

func answer_on_phone(s:CanvasLayer)->bool:
	var centers:Dictionary=s.visit_controls.action_centers()
	if not centers.has(&"phone"):return false
	var point:Vector2=centers[&"phone"]
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=point;e.index=0;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await frames(2)
	if not await wait(func()->bool:return s.handset.focused_call_recipient(),6.):return false
	var ph:Node3D=s.handset.phone
	var b:=ph.ui.find_child("DistrictPhoneAnswer",true,false) as BaseButton
	if b==null or b.disabled:return false
	point=ph.focus_camera.unproject_position(ph.screen_to_global(b.get_global_rect().get_center()))
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=point;e.index=0;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await frames(2)
	return await wait(func()->bool:return game.lan.call_state=="active",3.)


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
	game.lan.session_port=int(args[3]) if args.size()>3 else 27900
	if role=="host":game.lan.bind_address=address
	await scenario()
	if is_instance_valid(game):game.queue_free()
	await frames(35) # Drain queued GUI/audio frees before headless test exits.
	game=null
	print("YOZGAND_PROXIMITY ",role," ",checks-failures,"/",checks)
	quit(1 if failures else 0)
