extends Node
## Proximity chat is ephemeral, private to the active LAN peer and opt-in to send.
## A phone call owns the microphone before ringing and until it ends.
const UI=preload("res://game/yozgand/district_proximity_controls.gd")
const AC_PATH:="res://game/yozgand/district_proximity_acoustics.gd"
const PERMISSION:="android.permission.RECORD_AUDIO"
const RATE:=16000
const SAMPLES:=320
const BYTES:=640
const MIC_BUS:=&"OromNearbyMic"
const SINK_BUS:=&"OromNearbySilent"
const MAX_REACH:=28.0
const GEO_PERIOD:=0.16
var opted_in:=false
var listening:=true
var capturing:=false
var notice:=""
var sent_packets:=0
var received_packets:=0
var target:Dictionary={}
var filtered:Dictionary={}
var session:CanvasLayer
var lan:Node
var ui:Node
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
var _pending:Dictionary={}
var _next:=-1
var _started_playback:=false
var _time_since_geo:=0.
var _ui_time:=0.
var _last_tx:=-10000
var _last_rx:=-10000
var _quota:=8.
var _quota_ms:=0
var _warm:=false
var _auth_wait:=0
var _ready_once:=false
var _last_geo_ms:=-10000
var _was_receiver:=false
var _level_frames:=0
var _test_stop:=-1

func _ready()->void:
	lan=get_parent()
	set_physics_process(false);set_process(false)
	lan.call_state_changed.connect(_on_call)
	get_tree().on_request_permissions_result.connect(_permission_result)

func mount_session(s:CanvasLayer)->void:
	reset_session()
	if s==null or not is_instance_valid(s.world) or str(lan.role).is_empty():return
	session=s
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
	ui=UI.new();s.layer_ui.add_child(ui);ui.mount(s,self)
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
	_auth_wait=0;notice="";_ui_time=0.;_time_since_geo=GEO_PERIOD
	_last_tx=-10000;_last_rx=-10000;_last_geo_ms=-10000;_level_frames=0
	sent_packets=0;received_packets=0;_quota=8.;_quota_ms=Time.get_ticks_msec()
	target={};filtered={}
	if is_instance_valid(ui):ui.queue_free()
	ui=null;session=null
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
	return ready_for_voice() and _warm and opted_in and _auth_wait==0 and _peer_listens and str(lan.call_state)=="idle" and _near() and bool(target.get("audible",false))

func _can_receive()->bool:
	return _receiver_ok() and _near() and bool(target.get("audible",false))

func set_mic_enabled(yes:bool)->void:
	if not ready_for_voice():return
	if not yes:
		opted_in=false;_auth_wait=0;notice="";_stop_mic();_refresh();return
	if OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():
		if _auth_wait!=0:return
		_auth_wait=Time.get_ticks_msec()+20000;notice="Барои суҳбати наздикӣ ба микрофон иҷозат деҳ."
		if OS.request_permission(PERMISSION):_permission_result(PERMISSION,true)
		_refresh();return
	opted_in=true;notice="";_refresh_gate();_refresh()

func _permission_result(permission:String, granted:bool)->void:
	if permission!=PERMISSION or _auth_wait==0 or not ready_for_voice():return
	_auth_wait=0
	opted_in=granted and PERMISSION in OS.get_granted_permissions()
	notice="" if opted_in else "Микрофон иҷозат надорад; овози дӯстатро шунида метавонӣ."
	_refresh_gate();_refresh()

func set_listening(yes:bool)->void:
	if not ready_for_voice():return
	listening=yes;notice=""
	if not yes:_stop_output()
	_notify_mode();_refresh()

func _on_call(state:String)->void:
	if not is_instance_valid(session):return
	if state!="idle":_stop_mic();_stop_output()
	_notify_mode();_refresh()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_PAUSED:
		# Runtime permission may temporarily pause Android; allow permission return
		# but require foreground and a fresh gate before accessing the microphone.
		_warm=false
		if _auth_wait==0:opted_in=false
		_stop_mic();_stop_output();_notify_mode();_refresh()
	elif what==NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(session):
		_warm=true;_notify_mode();_refresh()

func _physics_process(delta:float)->void:
	if not ready_for_voice():return
	if not _ready_once:
		_ready_once=true;_warm=true;_notify_mode();_refresh()
	_time_since_geo+=delta
	var acoustic_work:=target.is_empty() or opted_in or _peer_talking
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
		_ui_time=0.;_refresh()
		if _auth_wait>0 and Time.get_ticks_msec()>=_auth_wait:_permission_result(PERMISSION,false)

func _refresh_gate()->void:
	var enable:=_can_send()
	if enable and not capturing:_start_mic()
	elif not enable and capturing:_stop_mic()

func _start_mic()->void:
	if not _can_send() or capture_player==null:return
	if OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():
		opted_in=false;notice="Иҷозати микрофон қатъ шуд.";_refresh();return
	if capture_effect==null:
		AudioServer.add_bus();var idx:=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,SINK_BUS);AudioServer.set_bus_mute(idx,true)
		AudioServer.add_bus();idx=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,MIC_BUS);AudioServer.set_bus_send(idx,SINK_BUS)
		capture_effect=AudioEffectCapture.new();capture_effect.buffer_length=.14
		AudioServer.add_bus_effect(idx,capture_effect)
	capture_effect.clear_buffer();capture_player.bus=MIC_BUS
	capture_player.stream=_test_source if _test_source!=null else AudioStreamMicrophone.new()
	capture_player.play();capturing=true;_level_frames=0;_notify_mode();_refresh()

func _stop_mic(send_mode:=true)->void:
	var was:=capturing;capturing=false;_level_frames=0
	if is_instance_valid(capture_player):capture_player.stop();capture_player.stream=null
	if capture_effect!=null:capture_effect.clear_buffer()
	if was and send_mode:_notify_mode()

func _notify_mode()->void:
	if not ready_for_voice():return
	_epoch+=1
	_nearby_mode.rpc_id(int(lan._friend),_epoch,_receiver_ok(),capturing and _can_send())

@rpc("any_peer","call_remote","reliable",0)
func _nearby_mode(epoch:int, hears:bool, talking:bool)->void:
	if not ready_for_voice() or multiplayer.get_remote_sender_id()!=int(lan._friend) or epoch<=_peer_epoch:return
	_peer_epoch=epoch;_peer_listens=hears;_peer_talking=talking
	_stop_output()
	_refresh_gate()

func _process(_delta:float)->void:
	if not ready_for_voice():return
	if capturing and _can_send():_send_captured()
	if not _can_receive() or _pending.is_empty():return
	if _next<0 or _last_rx<0:return
	if Time.get_ticks_msec()-_last_rx>220:_stop_output();return
	if playback==null:
		if _pending.size()<3:return
		var g:=AudioStreamGenerator.new();g.mix_rate=RATE;g.buffer_length=.17
		speaker.stream=g;speaker.play()
		playback=speaker.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback==null:return
	for n in 4:
		if playback.get_frames_available()<roundi(RATE*.115) or _next>_last_seq:break
		var pcm:PackedByteArray=_pending.get(_next,PackedByteArray())
		var frames:=PackedVector2Array();frames.resize(SAMPLES)
		if not pcm.is_empty():
			for k in SAMPLES:
				var a:=float(pcm.decode_s16(k*2))/32768.
				frames[k]=Vector2(a,a)
		_pending.erase(_next);_next+=1;playback.push_buffer(frames)

func _send_captured()->void:
	var n:=maxi(1,roundi(AudioServer.get_mix_rate()*.02))
	var available:=capture_effect.get_frames_available()
	if available>n*5:capture_effect.get_buffer(available-n*3)
	for _i in 4:
		if not capture_effect.can_get_buffer(n):break
		var src:=capture_effect.get_buffer(n)
		var pcm:=PackedByteArray();pcm.resize(BYTES)
		var peak:=0.
		for i in SAMPLES:
			var a0:=mini(int(float(i)*n/SAMPLES),n-1)
			var a1:=mini(n,maxi(a0+1,int(float(i+1)*n/SAMPLES)))
			var level:=0.
			for j in range(a0,a1):level+=(src[j].x+src[j].y)*.5
			level/=a1-a0;peak=maxf(peak,absf(level))
			pcm.encode_s16(i*2,roundi(clampf(level,-1.,1.)*32767.))
		# Do not send dead air continuously. Hangover avoids chopping soft word endings.
		if peak>.002:_level_frames=14
		if _level_frames<=0:continue
		_level_frames-=1;_seq+=1
		_nearby_pcm.rpc_id(int(lan._friend),_epoch,_seq,pcm)
		sent_packets+=1;_last_tx=Time.get_ticks_msec()

@rpc("any_peer","call_remote","unreliable_ordered",5)
func _nearby_pcm(epoch:int,seq:int,data:PackedByteArray)->void:
	if not _can_receive() or not _peer_talking or epoch!=_peer_epoch or multiplayer.get_remote_sender_id()!=int(lan._friend) or seq<=_last_seq or seq<=0 or data.size()!=BYTES:return
	var now:=Time.get_ticks_msec()
	_quota=minf(8.0,_quota+clampf((now-_quota_ms)*.061,0.,8.))
	_quota_ms=now
	if _quota<1.:return
	_quota-=1.
	if _pending.size()>=9 or (_next>=0 and seq-_next>12) or now-_last_rx>220:_stop_output()
	_pending[seq]=data;_last_seq=seq
	if _next<0:_next=seq
	_last_rx=now;received_packets+=1

func _stop_output()->void:
	_pending.clear();_next=-1
	if is_instance_valid(speaker) and speaker.playing:speaker.stop()
	if is_instance_valid(speaker):speaker.stream=null
	playback=null

func heard_recently()->bool:return _can_receive() and Time.get_ticks_msec()-_last_rx<220
func speaking()->bool:return capturing and Time.get_ticks_msec()-_last_tx<240

func state_label()->String:
	if not notice.is_empty():return notice
	if not ready_for_voice():return ""
	if str(lan.call_state)!="idle" and opted_in:return "Наздикӣ таваққуф кард: занги телефон"
	if speaking():return "●  Наздикӣ: ту мегӯӣ"
	if heard_recently():return "◖  Садои дӯст аз наздик"
	if capturing:return "●  Микрофони наздикӣ фаъол"
	if opted_in and not _near():return "Микрофон дар интизори дӯсти наздик"
	if opted_in and not _peer_listens:return "Дӯст шунидани атрофро хомӯш кард"
	return "Микрофони наздикӣ хомӯш"

func _refresh()->void:
	if is_instance_valid(ui):ui.update_view()

func install_test_source(source:AudioStream)->bool:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android" or capturing:return false
	_test_source=source;return true

func test_output_probe()->AudioEffectCapture:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android" or not is_instance_valid(speaker) or str(speaker.bus)=="Master":return null
	if _probe==null:
		_probe=AudioEffectCapture.new();_probe.buffer_length=.3
		AudioServer.add_bus_effect(AudioServer.get_bus_index(speaker.bus),_probe)
	return _probe
