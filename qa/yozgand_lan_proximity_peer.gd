extends SceneTree
## Launch this script in TWO Godot processes (same shared evidence directory):
## -- host DIRECTORY [private_direct_ip] [port], and -- guest DIRECTORY [ip] [port].
## Taps go through Godot's actual input dispatcher. In-world controls use native touches; mic test signals through the real mixer.
var role:String
var directory:String
var address:String
var game:Node3D
var failures:=0
var checks:=0
var probe:AudioEffectCapture
var voice:Node
var view:CanvasLayer
var friend:String
var source_installed:=false
func _initialize()->void:run.call_deferred()
func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("DISTRICT_PROXIMITY_FAIL [",role,"] ",label)
	else:print("DISTRICT_PROXIMITY_PASS [",role,"] ",label)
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
		verify(await tap("LobbyStartButton"),"host presses Start without waiting for the friend")
		var ready:=await wait(func()->bool:return is_instance_valid(game.session) and game.session.active() and not game.menu.visible,50.)
		verify(ready,"host is already in the real map before the friend joins")
		if not ready:return
		verify(not game.lan.phone_ready() and not game.proximity.capturing,"waiting host microphone does not broadcast")
		mark("host-started.json",{"at":game.lan.local_address_text()})
	else:
		var ready:=await wait(func()->bool:return has_mark("host-started.json"),60.)
		verify(ready,"friend waits until host is already playing")
		if not ready:return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"actual touch joins the host via entered private IP")
	var open:=await wait(func()->bool:return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing" and game.lan.phone_ready() and is_instance_valid(game.get("proximity")) and game.proximity.ready_for_voice(),60.)
	verify(open,"both native district scenes loaded and exchanged transforms")
	if not open:return
	view=game.session
	voice=game.proximity
	friend="guest" if role=="host" else "host"
	verify(source_installed,"test-only input was installed before proximity capture on the actual muted bus")
	verify(voice.opted_in and game._voice_allowed,"Friends action authorizes this native LAN session, without a second UI action")
	verify(game.find_child("NearbyMicToggle",true,false)==null and game.find_child("NearbyListenToggle",true,false)==null,"no extra proximity voice buttons")
	await barrier("at-natural-spawn")
	verify(await wait(func()->bool:return is_instance_valid(voice.speaker) and str(voice.speaker.bus)!="Master",5.),"natural spawns set up actual outdoor audio")
	probe=voice.test_output_probe()
	verify(is_instance_valid(probe),"test observes real nearby voice mixer")
	if not is_instance_valid(probe):return
	var startup:=Time.get_ticks_msec()
	var natural_audio:=await measure_spawn()
	print("NATURAL_VOICE_START ",role," measurement_ms=",Time.get_ticks_msec()-startup," rms=",natural_audio," state=",voice.target)
	verify(voice.sent_packets>0 and voice.received_packets>0,"no need to teleport or call before nearby audio begins")
	verify(natural_audio>.004,"other player actually audible at natural spawn over LAN")
	await barrier("natural-voice-measured")
	await outdoor("near", -151. if role=="host" else -150.)
	verify(await wait(func()->bool:return voice.capturing and voice.sent_packets>12 and voice.received_packets>12,14.),"consenting nearby peers capture and exchange real audio")
	var near:=await measure("near")
	verify(near>.025,"the other player is audible at about one metre")
	await barrier("near-measured")
	await outdoor("ten", -151. if role=="host" else -141.)
	var far:=await measure("ten")
	verify(far>.0015 and far<near*.35,"at ten metres the same voice is audible and substantially quieter")
	await barrier("ten-measured")
	await outdoor("out", -151. if role=="host" else -118.)
	verify(await wait(func()->bool:return not voice.capturing,7.),"out of proximity range stops microphone capture")
	verify(await measure("out")<.001,"out of range produces no received audio")
	await barrier("out-measured")
	var family:Node3D=view.world.get_node("TwentyEnterableFamilyHomes").houses[121]
	verify(is_instance_valid(family),"real stock authored house 121 available")
	if not is_instance_valid(family):return
	await house_pair(family,"door",0.)
	var door:=await measure("door")
	verify(voice.target.keys().size()==3 and voice.target.has("distance_m"),"voice has only distance, level and audibility")
	verify(door>.009,"other player audible at the doorway")
	var door_db:=float(voice.target.gain_db)
	var door_distance:=float(voice.target.distance_m)
	await barrier("door-measured")
	await house_pair(family,"wall",1.52)
	var wall:=await measure("wall")
	var wall_distance:=float(voice.target.distance_m)
	# Collision can move either native avatar slightly while approaching;
	# compare actual measured distance, not the nominal fixture coordinates.
	var expected_delta:=linear_to_db(sqrt(door_distance/wall_distance))
	verify(absf(float(voice.target.gain_db)-door_db-expected_delta)<.08,"closed wall adds no loss beyond actual distance")
	var expected_wall:=door*db_to_linear(expected_delta)
	verify(wall>expected_wall*.76 and wall<expected_wall*1.30,"actual output follows distance alone with and without a wall")
	await barrier("wall-measured")
	await house_pair(family,"opt-out",0.)
	if role=="guest":
		voice.set_mic_permission(false)
		verify(not voice.capturing and not voice.opted_in,"denied permission stops the microphone immediately")
		mark("guest-mic-denied",true)
		verify(await measure("receive without own mic")>.009,"denial never stops a guest hearing the consenting friend")
	else:
		verify(await wait(func()->bool:return has_mark("guest-mic-denied"),8.),"other peer denied microphone permission")
		await sleep_real(.65)
		verify(await measure("peer microphone denied")<.001,"peer stays silent after microphone denial")
	await barrier("permission-denied")
	if role=="guest":voice.set_mic_permission(true) # Simulate Android's granted callback in native regression.
	verify(await wait(func()->bool:return voice.capturing,8.),"capture resumes only with system-equivalent permission and nearby peer")
	await barrier("restored")
	if role=="host":verify(bool(game.lan.dial()),"begin ordinary phone call to the same peer")
	verify(await wait(func()->bool:return str(game.lan.call_state) in ["incoming","outgoing"],6.),"phone ringing is distinct from nearby speech")
	verify(await wait(func()->bool:return not voice.capturing,5.),"phone uses priority and stops the proximity microphone")
	verify(await measure("phone rings")<.001,"no proximity playback while phone rings")
	await barrier("ring-checked")
	if role=="host":game.lan.call_hangup()
	verify(await wait(func()->bool:return str(game.lan.call_state)=="idle",6.),"phone call cancelled without mixing the audio paths")
	verify(await wait(func()->bool:return voice.capturing and voice.heard_recently(),8.),"hands-free sound resumes automatically after the call ends")
	verify(await measure("after call")>.009,"friend again audible through its spatial bus")
	await barrier("bye")
	if role=="guest":
		game.return_to_menu()
		verify(not voice.capturing and not voice.opted_in,"the guest microphone stops immediately at the exit tap, before the checkpoint ACK")
	else:
		verify(await wait(func()->bool:return is_instance_valid(game.session) and not game.menu.visible and not game.lan.phone_ready() and not voice.capturing,10.),"disconnect releases microphone without ending host play")
		verify(voice.opted_in and not voice.capturing,"host retains room permission without transmitting after guest leaves")
		game.return_to_menu()
	verify(await wait(func()->bool:return game.session==null and game.menu.visible and not voice.opted_in and not voice.capturing,5.),"closing the local room clears proximity mic consent")

func barrier(stage:String)->void:
	mark(role+"-"+stage,true)
	verify(await wait(func()->bool:return has_mark(friend+"-"+stage),15.),"other player reached "+stage)

func outdoor(stage:String,x:float)->void:
	var spot:=Vector3(x,view.world.height_local(x,-18.)+.11,-18.)
	place(spot)
	await barrier(stage+"-position")
	await sleep_real(.95)
	print("NEARBY_PROFILE ",role," ",stage," ",voice.target)

func house_pair(house:Node3D,stage:String,x:float)->void:
	place(house.to_global(Vector3(x,.18,4.75 if role=="host" else 6.45)))
	await barrier(stage+"-position")
	await sleep_real(1.1)
	print("NEARBY_PROFILE ",role," ",stage," ",voice.target)

func place(p:Vector3)->void:
	var actor:CharacterBody3D=view.visitor
	actor.velocity=Vector3.ZERO
	actor.global_position=p
	actor.last_safe_position=p
	view.world.set_visit_focus(p)

func measure_spawn()->float:
	# Test actual mixer output (not cumulative encoded silence) without
	# moving either avatar or opening a call. Use bounded startup allowance.
	probe.clear_buffer()
	var deadline:=Time.get_ticks_msec()+1800
	var square:=0.
	var frames_read:=0
	while Time.get_ticks_msec()<deadline:
		await sleep_real(.024)
		var count:=probe.get_frames_available()
		if count<=0:continue
		for value:Vector2 in probe.get_buffer(count):
			square+=value.length_squared()*.5
			frames_read+=1
		if frames_read>=roundi(AudioServer.get_mix_rate()*.20):
			var rms:=sqrt(square/maxi(frames_read,1))
			if rms>.004:return rms
			square=0.;frames_read=0
	return 0.

func measure(label:String)->float:
	await sleep_real(.22)
	probe.clear_buffer()
	var total:=0.
	var count:=0
	var end:=Time.get_ticks_msec()+460
	while Time.get_ticks_msec()<end:
		await sleep_real(.024)
		var frames_ready:=probe.get_frames_available()
		if frames_ready<=0:continue
		for frame:Vector2 in probe.get_buffer(frames_ready):
			total+=frame.length_squared()*.5
			count+=1
	var result:=sqrt(total/maxi(1,count))
	print("NEARBY_RMS ",role," ",label," ",result," frames=",count)
	return result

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
	if args.size()<2 or args[0] not in ["host","guest"]:quit(2);return
	role=args[0];directory=args[1];address=args[2] if args.size()>2 else "127.0.0.1"
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	if game==null or not is_instance_valid(game.get("lan")):quit(3);return
	game.lan.session_port=int(args[3]) if args.size()>3 else 27868
	if role=="host":game.lan.bind_address=address
	var test_signal:=make_tone(440. if role=="host" else 660.)
	game.lan.peers_ready.connect(func()->void:
		var proximity:Node=game.get("proximity")
		if is_instance_valid(proximity) and is_instance_valid(proximity.capture_player):
			source_installed=proximity.install_test_source(test_signal),CONNECT_ONE_SHOT)
	await scenario()
	print("YOZGAND_LAN_PROXIMITY ",role," ",checks-failures,"/",checks)
	# Drain audio/server deferred destruction before quitting the headless tester.
	probe=null
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
