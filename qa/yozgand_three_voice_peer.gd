extends SceneTree
## Launch host, guest1, guest2 simultaneously on one LAN namespace.
## -- host DIRECTORY [private_direct_ip] [port], and -- guest DIRECTORY [ip] [port].
## Taps go through Godot's actual input dispatcher. No remote-avatar mocks.
var three:Node
var role:String
var directory:String
var address:String
var game:Node3D
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("THREE_VOICE_FAIL [",role,"] ",label)
	else:print("THREE_VOICE_PASS [",role,"] ",label)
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

func joined()->bool:
	return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing"
func mark_position(name:String,p:Vector3)->void:
	mark(name,[p.x,p.y,p.z])
func get_position(name:String)->Vector3:
	var a:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(name)))
	return Vector3(a[0],a[1],a[2]) if a is Array and a.size()==3 else Vector3.INF
func enter_address()->bool:
	if not await tap("FriendButton"):return false
	var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
	input.text=address
	return await tap("JoinButton")
func scenario()->void:
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"host starts actual LAN lobby through touch")
		mark("host-listening",true)
		if not await wait(func()->bool:return game.lan.guest_count()==2,28.):verify(false,"two real guests admitted");return
		verify(await tap("LobbyStartButton"),"host starts three-player world")
	elif role=="guest1":
		if not await wait(func()->bool:return has_mark("host-listening"),16.):verify(false,"host appears");return
		verify(await enter_address(),"first guest opens and joins native lobby")
		verify(await wait(func()->bool:return game.lan.phase=="lobby" or joined(),15.),"first guest was admitted")
		mark("first-in-lobby",true)
	elif role=="guest2":
		if not await wait(func()->bool:return has_mark("first-in-lobby"),18.):verify(false,"first joins before second");return
		verify(await enter_address(),"second guest opens and joins same native lobby")

	var ready:=await wait(func()->bool:return joined() and game.lan.room_player_count()==3 and game.lan._avatars.size()==2,55.)
	verify(ready,"three real native gameplay worlds active")
	if not ready:return
	var s:CanvasLayer=game.session
	var id:int=game.lan.local_slot
	verify(id>=0 and id<=2 and not game.lan.phone_ready(),"different stable matching slots; not an ambiguous phone call")
	verify(three.session==s,"normal world mount attached the shipped voice code")
	verify(three.install_test_source(make_tone([440.,620.,780.][id])),"test audio enters the shared mic path before capture")
	await at_xz("open",Vector2(-151.+id,-18.))
	var peer_slots:Array[int]=[]
	for slot in [0,1,2]:
		if slot!=id:peer_slots.append(slot)
	verify(await wait(func()->bool:return three.capturing and three.encoded_packets>=12 and count(peer_slots[0])>=10 and count(peer_slots[1])>=10,13.),"one capture and two validated independent streams")
	verify(not game.proximity.capturing and not game.lan.voice._capturing,"existing paths do not open microphone in the trio")
	if "focus-lifecycle" in OS.get_cmdline_user_args():
		mark(role+"-voice-ready",true)
		for who:String in ["host","guest1","guest2"]:
			verify(await wait(func()->bool:return has_mark(who+"-voice-ready"),15.),"all contributors recording synthetic input before focus test")
		if role=="host":
			three.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			verify(not three.capturing,"focus loss alone relinquishes proximity microphone")
			var quiet_from:int=three.encoded_packets
			await sleep_real(.42)
			verify(not three.capturing and three.encoded_packets==quiet_from,"no sending while notification shade retains focus")
			three.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			three.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			await sleep_real(.1)
			verify(not three.capturing,"focus-in before resumed cannot restart microphone")
			three.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			three.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
			await sleep_real(.1)
			verify(not three.capturing,"resume before focus-in cannot restart microphone")
			quiet_from=three.encoded_packets
			three.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			verify(await wait(func()->bool:return three.capturing and three.encoded_packets>quiet_from+3,9.),"eligible foreground peer resumes normal proximity speech")
			mark("voice-focus-done",true)
		else:
			verify(await wait(func()->bool:return has_mark("voice-focus-done"),20.),"host completed normal app transitions")
		return
	var one:AudioEffectCapture=three.test_output_probe(peer_slots[0])
	var two:AudioEffectCapture=three.test_output_probe(peer_slots[1])
	verify(one!=null and two!=null and one!=two,"separate post-acoustics mixers for each remote voice")
	if one==null or two==null:return
	for data in [[peer_slots[0],one],[peer_slots[1],two]]:
		var remote:int=data[0]
		var tone:float=[440.,620.,780.][remote]
		var score:=await rms(data[1],tone)
		print("THREE_VOICE_AUDIO ",id," source=",remote," rms_and_tone=",score)
		verify(score.x>.015 and score.y>.018,"can hear distinct peer %d after real transport and 3D audio"%(remote+1))
	await barrier("compared")
	# Player 3 turns off their own microphone without blocking listening.
	if id==2:three.set_mic_permission(false)
	await barrier("quieter")
	if id==2:
		var old:=int(three.encoded_packets)
		verify(not three.capturing and await wait(func()->bool:return count(0)>20 and count(1)>20,5.),"denied mic still hears both others")
		verify(three.encoded_packets==old,"no capture after denying permission")
	else:
		await sleep_real(.42)
		var p:AudioEffectCapture=two
		verify((await rms(p,780.)).x<.0015,"third peer's permission denial silences only that speaker")
		verify((await rms(one,[440.,620.][1-id])).x>.013,"remaining peer is still audible")
	await barrier("permission-checked")
	if id==2:three.set_mic_permission(true)
	await at_xz("leave-range",Vector2(-110. if id==2 else -151.+id,-18.))
	if id==2:
		verify(await wait(func()->bool:return not three.capturing,5.),"isolated distant third stops mic")
	else:
		verify(await wait(func()->bool:return three.capturing,5.),"remaining pair keep proximity in three-person room")
		verify((await rms(two,780.)).x<.0015,"distant third cannot be heard while other nearby peer remains present")
	await barrier("range-checked")
	if id==2:
		game.return_to_menu()
		await wait(func()->bool:return not is_instance_valid(game.session),8.)
		verify(not three.capturing and not three.active(),"trio microphone closes with third departure")
		mark("guest-settle",true)
	else:
		verify(await wait(func()->bool:return game.lan.room_player_count()==2 and game.lan.phone_ready() and not three.capturing,10.),"two-player legacy phone availability returns immediately following roster change")
		mark(role+"-settled",true)
	await wait(func()->bool:return has_mark("host-settled") and has_mark("guest1-settled") and has_mark("guest-settle"),8.)

func at_xz(label:String,p:Vector2)->void:
	var s:CanvasLayer=game.session
	var at:=Vector3(p.x,s.world.height_local(p.x,p.y)+.11,p.y)
	var actor:CharacterBody3D=s.visitor
	actor.global_position=at;actor.last_safe_position=at;actor.velocity=Vector3.ZERO
	s.world.set_visit_focus(at)
	await barrier(label)
	await sleep_real(.45)

func count(slot:int)->int:return int(three.output_packets_by_peer.get(slot,0))

func barrier(label:String)->void:
	mark(role+"-"+label,true)
	verify(await wait(func()->bool:return has_mark("host-"+label) and has_mark("guest1-"+label) and has_mark("guest2-"+label),12.),"all roles at "+label)

func rms(probe:AudioEffectCapture,frequency:float)->Vector2:
	probe.clear_buffer()
	var sum:=0.
	var cnt:=0
	var mix:=Vector2.ZERO
	var window:=0
	var bands:=0
	var bins_sq:=0.
	var rate:=AudioServer.get_mix_rate()
	var width:=int(rate*.022)
	var end:=Time.get_ticks_msec()+520
	while Time.get_ticks_msec()<end:
		await sleep_real(.025)
		var n:=probe.get_frames_available()
		if n<=0:continue
		for v:Vector2 in probe.get_buffer(n):
			var a:float=(v.x+v.y)*.5
			sum+=a*a;cnt+=1
			var phase:=TAU*float(window)*frequency/rate
			mix+=Vector2(cos(phase),sin(phase))*a
			window+=1
			if window>=width:
				bins_sq+=mix.length_squared()/float(width*width);bands+=1
				window=0;mix=Vector2.ZERO
	return Vector2(sqrt(sum/maxi(1,cnt)),sqrt(bins_sq/maxi(1,bands)))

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

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest1","guest2"]:quit(2);return
	role=args[0];directory=args[1];address=args[2] if args.size()>2 else "127.0.0.1"
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	if game==null or not is_instance_valid(game.get("lan")):quit(3);return
	game.lan.session_port=int(args[3]) if args.size()>3 else 27847
	if role=="host":game.lan.bind_address=address
	three=game.get("three_proximity")
	if not is_instance_valid(three) or three.get_parent()!=game.lan:quit(4);return
	await scenario()
	print("OROM_THREE_VOICE_NATIVE ",role," ",checks-failures,"/",checks)
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
