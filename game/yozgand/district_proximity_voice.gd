extends Node
## Proximity chat is ephemeral, private to the active LAN peer and opt-in to send.
## A phone call owns the microphone before ringing and until it ends.
const AC_PATH:="res://game/yozgand/district_proximity_acoustics.gd"
const PERMISSION:="android.permission.RECORD_AUDIO"
const PCM=preload("res://game/yozgand/district_voice_pcm.gd")
const BYTES:=PCM.BYTES
var pcm:=PCM.new()
const MIC_BUS:=&"OromNearbyMic"
const SINK_BUS:=&"OromNearbySilent"
const MAX_REACH:=28.0
const GEO_PERIOD:=0.16
var opted_in:=false
var listening:=true
var capturing:=false
var sent_packets:=0
var received_packets:=0
var target:Dictionary={}
var filtered:Dictionary={}
var session:CanvasLayer
var lan:Node
var acoustics:Node
var speaker:AudioStreamPlayer3D
var capture_player:AudioStreamPlayer
var capture_effect:AudioEffectCapture
var playback:AudioStreamGeneratorPlayback
var _test_source:AudioStream
var _probe:AudioEffectCapture
var _peer_listens:=false
var _peer_talking:=false
var _epoch:=0
var _peer_epoch:=-1
var _seq:=0
var _last_seq:=-1
var _mode_hears:=false
var _mode_talk:=false
var _mode_due:=0
var _time_since_geo:=0.
var _ui_time:=0.
var _last_tx:=-10000
var _last_rx:=-10000
var _quota:=8.
var _quota_ms:=0
var _warm:=false
var _foreground:=true
var _app_focus:=true
var _app_paused:=false
var _ready_once:=false
var _last_geo_ms:=-10000
var _was_receiver:=false


func _ready()->void:
	lan=get_parent()
	set_physics_process(false);set_process(false)
	lan.call_state_changed.connect(_on_call)
	lan.peer_presence_changed.connect(_on_peer_presence)

func mount_session(s:CanvasLayer, mic_allowed:bool=false)->void:
	reset_session()
	if s==null or not is_instance_valid(s.world) or str(lan.role).is_empty():return
	session=s
	set_mic_permission(mic_allowed)
	var acoustic_script:=load(AC_PATH) as Script if ResourceLoader.exists(AC_PATH) else null
	if acoustic_script==null:return
	acoustics=acoustic_script.new();acoustics.name="ProximityAcoustics";s.world.add_child(acoustics)
	speaker=AudioStreamPlayer3D.new();speaker.name="NearbyFriendVoice"
	speaker.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	speaker.area_mask=0
	speaker.max_distance=0
	speaker.volume_db=-80
	s.world.add_child(speaker)
	capture_player=AudioStreamPlayer.new();capture_player.name="OptInNearbyMic";add_child(capture_player)
	s.world.tree_exiting.connect(_world_exit.bind(s.world.get_instance_id()),CONNECT_ONE_SHOT)
	set_physics_process(true);set_process(true)

func _world_exit(world_id:int)->void:
	if is_instance_valid(session) and is_instance_valid(session.world) and session.world.get_instance_id()==world_id:reset_session()

func reset_session()->void:
	_stop_mic(false)
	_stop_output()
	_ready_once=false;_was_receiver=false;_warm=false
	opted_in=false; listening=true; _peer_listens=false; _peer_talking=false
	_epoch=0;_peer_epoch=-1;_seq=0;_last_seq=-1
	_mode_hears=false;_mode_talk=false;_mode_due=0
	_ui_time=0.;_time_since_geo=GEO_PERIOD
	_last_tx=-10000;_last_rx=-10000;_last_geo_ms=-10000
	sent_packets=0;received_packets=0;_quota=8.;_quota_ms=Time.get_ticks_msec()
	target={};filtered={}
	session=null
	if is_instance_valid(speaker):speaker.queue_free()
	if is_instance_valid(acoustics):acoustics.queue_free()
	if is_instance_valid(capture_player):capture_player.queue_free()
	speaker=null;acoustics=null;capture_player=null
	_test_source=null;_probe=null
	for bus in [MIC_BUS,SINK_BUS]:
		var idx:=AudioServer.get_bus_index(bus)
		if idx>0:AudioServer.remove_bus(idx)
	capture_effect=null
	set_physics_process(false);set_process(false)

func _exit_tree()->void:reset_session()

func ready_for_voice()->bool:
	return is_instance_valid(session) and is_instance_valid(lan) and bool(lan.phone_ready()) and is_instance_valid(session.visitor) and is_instance_valid(lan.remote_actor)

func _receiver_ok()->bool:
	return ready_for_voice() and _warm and listening and str(lan.call_state)=="idle"

func _near()->bool:
	if not ready_for_voice() or not bool(lan.remote_actor.visible):return false
	# If avatar updates stop, do not continue broadcasting to a stale position.
	if Time.get_ticks_msec()-int(lan._rx_time)>1250:return false
	var p:Vector3=session.visitor.global_position;var q:Vector3=lan._goal
	return p.is_finite() and q.is_finite() and p.distance_squared_to(q)<MAX_REACH*MAX_REACH

func _can_send()->bool:
	return ready_for_voice() and _warm and opted_in and _peer_listens and str(lan.call_state)=="idle" and _near() and bool(target.get("audible",false))

func _can_receive()->bool:
	return _receiver_ok() and _near() and bool(target.get("audible",false))

func set_mic_permission(allowed:bool)->void:
	if not is_instance_valid(session):return
	opted_in=allowed and (OS.get_name()!="Android" or PERMISSION in OS.get_granted_permissions())
	_refresh_gate()

func _on_peer_presence(present:bool)->void:
	if present:return
	# A rejoining peer starts a fresh voice epoch in the same running world.
	# Clear peer-provided listening flags and packets, retain local opt-in.
	_stop_mic(false);_stop_output()
	_ready_once=false;_was_receiver=false;_warm=false
	_peer_listens=false;_peer_talking=false
	_epoch=0;_peer_epoch=-1;_seq=0;_last_seq=-1
	_mode_hears=false;_mode_talk=false;_mode_due=0
	_last_tx=-10000;_last_rx=-10000;_last_geo_ms=-10000
	_time_since_geo=GEO_PERIOD;_quota=8.;_quota_ms=Time.get_ticks_msec()
	sent_packets=0;received_packets=0
	target={};filtered={}

func _on_call(state:String)->void:
	if not is_instance_valid(session):return
	if state!="idle":_stop_mic();_stop_output()
	_notify_mode()

func _notification(what:int)->void:
	# Android may lose window focus without pausing, or resume before focus-in.
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:_app_focus=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_app_focus=true
		NOTIFICATION_APPLICATION_PAUSED:_app_paused=true
		NOTIFICATION_APPLICATION_RESUMED:_app_paused=false
		_:return
	var usable:=_app_focus and not _app_paused
	if usable==_foreground:return
	_foreground=usable
	if not usable:
		_warm=false
		_stop_mic();_stop_output();_notify_mode()
	elif is_instance_valid(session):
		if opted_in and OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():set_mic_permission(false)
		_warm=true
		_notify_mode()

func _physics_process(delta:float)->void:
	if not ready_for_voice():return
	if not _ready_once:
		_ready_once=true;_warm=_foreground;_notify_mode()
	_time_since_geo+=delta
	var acoustic_work:=target.is_empty() or opted_in or _peer_talking or _near()
	if acoustic_work and _time_since_geo>=GEO_PERIOD and is_instance_valid(acoustics) and lan.remote_actor.visible:
		_time_since_geo=0.
		var listener:Vector3=session.visitor.global_position+Vector3.UP*1.55
		var source:Vector3=lan.remote_actor.global_position+Vector3.UP*1.53
		var excluded:Array[RID]=[session.visitor.get_rid()]
		target=acoustics.sample(session.world,listener,source,excluded)
		_last_geo_ms=Time.get_ticks_msec()
	if acoustic_work and not target.is_empty() and is_instance_valid(acoustics):
		filtered=acoustics.smooth_profile(target,delta)
		var source:Vector3=lan.remote_actor.global_position+Vector3.UP*1.53
		acoustics.apply_voice(speaker,filtered,source)
	_refresh_gate()
	var can_listen:=_can_receive()
	if not can_listen and _was_receiver:_stop_output()
	_was_receiver=can_listen
	_ui_time+=delta
	if _ui_time>.25:
		_ui_time=0.
		if opted_in and OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():set_mic_permission(false)

func _refresh_gate()->void:
	var enable:=_can_send()
	if enable and not capturing:_start_mic()
	elif not enable and capturing:_stop_mic()

func _start_mic()->void:
	if not _can_send() or capture_player==null:return
	if OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():
		opted_in=false;return
	if capture_effect==null:
		AudioServer.add_bus();var idx:=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,SINK_BUS);AudioServer.set_bus_mute(idx,true)
		AudioServer.add_bus();idx=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,MIC_BUS);AudioServer.set_bus_send(idx,SINK_BUS)
		capture_effect=AudioEffectCapture.new();capture_effect.buffer_length=.20
		AudioServer.add_bus_effect(idx,capture_effect)
	capturing=true
	if _test_source!=null or not pcm.start_device():_start_bus_capture()
	_notify_mode()

func _start_bus_capture()->void:
	pcm.reset_filter()
	capture_effect.clear_buffer()
	capture_player.bus=MIC_BUS
	capture_player.stream=_test_source if _test_source!=null else AudioStreamMicrophone.new()
	capture_player.play()

func _stop_mic(send_mode:=true)->void:
	var was:=capturing;capturing=false
	pcm.stop_device()
	if is_instance_valid(capture_player):capture_player.stop();capture_player.stream=null
	if capture_effect!=null:capture_effect.clear_buffer()
	if was and send_mode:_notify_mode()

func _notify_mode()->void:
	if not ready_for_voice():return
	var hears:=_receiver_ok()
	var talking:=capturing and _can_send()
	if _epoch<=0 or _mode_hears!=hears or _mode_talk!=talking:
		_epoch+=1
		_mode_hears=hears;_mode_talk=talking
	_nearby_mode.rpc_id(int(lan._friend),_epoch,_mode_hears,_mode_talk)
	_mode_due=Time.get_ticks_msec()+850

@rpc("any_peer","call_remote","reliable",0)
func _nearby_mode(epoch:int,hears:bool,talking:bool)->void:
	if not ready_for_voice() or multiplayer.get_remote_sender_id()!=int(lan._friend) or epoch<=_peer_epoch:return
	_peer_epoch=epoch;_peer_listens=hears;_peer_talking=talking
	_stop_output()
	_refresh_gate()

func _process(delta:float)->void:
	if not ready_for_voice():return
	if Time.get_ticks_msec()>=_mode_due:_notify_mode()
	if capturing and _can_send():_send_captured()
	if playback!=null and _can_receive():pcm.pump(playback,delta)

func _send_captured()->void:
	if not lan.realtime_channel_ready(int(lan._friend),5):return
	for data in pcm.captured_packets(capture_effect):
		_seq+=1
		# Transmit quiet speech as well as loud speech. Peak is only used
		# for local UI, never as a gate silencing a low-gain real mic.
		_nearby_pcm.rpc_id(int(lan._friend),_epoch,_seq,data)
		sent_packets+=1
		if PCM.peak(data)>48:_last_tx=Time.get_ticks_msec()
	if pcm.fallback_needed():_start_bus_capture()

@rpc("any_peer","call_remote","unreliable",5)
func _nearby_pcm(epoch:int,seq:int,data:PackedByteArray)->void:
	if not _can_receive() or not _peer_talking or epoch!=_peer_epoch or multiplayer.get_remote_sender_id()!=int(lan._friend) or seq<=0 or seq<_last_seq-8 or data.size()!=BYTES:return
	var now:=Time.get_ticks_msec()
	_quota=minf(8.0,_quota+clampf((now-_quota_ms)*.061,0.,8.))
	_quota_ms=now
	if _quota<1.:return
	_quota-=1.
	if playback==null:
		speaker.stream=PCM.generator();speaker.play()
		playback=speaker.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback!=null:
			pcm.rendered_gain=1.
			pcm.start_receiver(playback)
	if not pcm.queue_packet(seq,data):return
	_last_seq=maxi(_last_seq,seq)
	_last_rx=now;received_packets+=1

func _stop_output()->void:
	pcm.clear_receiver()
	if is_instance_valid(speaker) and speaker.playing:speaker.stop()
	if is_instance_valid(speaker):speaker.stream=null
	playback=null

func heard_recently()->bool:return _can_receive() and Time.get_ticks_msec()-_last_rx<220
func speaking()->bool:return capturing and Time.get_ticks_msec()-_last_tx<240

func install_test_source(source:AudioStream)->bool:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android":return false
	if capturing:_stop_mic()
	_test_source=source
	_refresh_gate()
	return true

func test_output_probe()->AudioEffectCapture:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android" or not is_instance_valid(speaker) or str(speaker.bus)=="Master":return null
	if _probe==null:
		_probe=AudioEffectCapture.new();_probe.buffer_length=.3
		AudioServer.add_bus_effect(AudioServer.get_bus_index(speaker.bus),_probe)
	return _probe
