extends Node
## Three-person spatial voice. Attach at a stable shared child under DistrictLAN.
## It never owns the microphone in the existing two-person call/proximity mode.
const PCM=preload("res://game/yozgand/district_voice_pcm.gd")
const Acoustics=preload("res://game/yozgand/district_proximity_acoustics.gd")
const PERMISSION:="android.permission.RECORD_AUDIO"
const MIC:=&"OromTrioMic"
const SINK:=&"OromTrioSilent"
const REACH_SQ:=28.0*28.0
const POSE_TTL:=1250
var session:CanvasLayer
var lan:Node
var encoder:=PCM.new()
var _capture:AudioEffectCapture
var _source:AudioStreamPlayer
var _qa_source:AudioStream
var _inputs:Dictionary={}
var _modes:Dictionary={}
var _quota:Dictionary={}
var _probe_refs:Dictionary={}
var _opted:=false
var _foreground:=true
var _app_focus:=true
var _app_paused:=false
var listening:=true
var capturing:=false
var _last_mask:=0
var _last_listening:=false
var _epoch:=0
var _seq:=0
var _heartbeat:=0
var _geo_clock:=0.
var encoded_packets:=0
var output_packets_by_peer:Dictionary={}
var rejected_packets:=0

func _ready()->void:
	lan=get_parent()
	set_physics_process(false)
	set_process(false)
	lan.peer_presence_changed.connect(_presence)
	lan.call_state_changed.connect(_phone_changed)

func mount_session(s:CanvasLayer,allowed:bool)->void:
	reset_session()
	session=s
	_opted=allowed
	if not is_instance_valid(session) or not is_instance_valid(s.world):return
	session.world.tree_exiting.connect(_world_exiting.bind(session.world.get_instance_id()),CONNECT_ONE_SHOT)
	_source=AudioStreamPlayer.new()
	_source.name="NearbyThreeInput"
	add_child(_source)
	set_physics_process(true)
	set_process(true)

func set_mic_permission(allowed:bool)->void:
	_opted=allowed
	if not allowed:_stop_capture()

func set_listening(value:bool)->void:
	listening=value
	if not value:
		for slot:int in _inputs.keys():_stop_speaker(_inputs[slot])
	_publish_mode(_send_mask())

func reset_session()->void:
	_stop_capture()
	_drop_all_inputs()
	_modes.clear();_quota.clear();_probe_refs.clear();output_packets_by_peer.clear()
	encoded_packets=0;rejected_packets=0;_epoch=0;_seq=0;_heartbeat=0;_last_mask=0;_last_listening=false
	session=null
	_opted=false;listening=true
	if is_instance_valid(_source):_source.queue_free()
	_source=null
	_capture=null
	_qa_source=null
	for name in [MIC,SINK]:
		var idx:=AudioServer.get_bus_index(name)
		if idx>0:AudioServer.remove_bus(idx)
	set_physics_process(false)
	set_process(false)

func _world_exiting(world_id:int)->void:
	if is_instance_valid(session) and is_instance_valid(session.world) and session.world.get_instance_id()==world_id:reset_session()

func _exit_tree()->void:reset_session()

func _presence(_present:bool)->void:
	if not is_instance_valid(session):return
	if not _has_trio():_pause_trio()

func _phone_changed(state:String)->void:
	if state!="idle":_pause_trio()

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
	if not usable:_pause_trio()
	else:_heartbeat=0

func _has_trio()->bool:
	return is_instance_valid(session) and is_instance_valid(session.world) and is_instance_valid(session.visitor) and is_instance_valid(lan) and lan.phase=="playing" and lan.local_slot in [0,1,2] and lan.room_player_count()==3

func active()->bool:return _foreground and _has_trio() and lan.call_state=="idle"

func _pause_trio()->void:
	_stop_capture()
	for lane:Dictionary in _inputs.values():_stop_speaker(lane)
	if _has_trio() and _epoch>0 and (_last_mask!=0 or _last_listening):_publish_mode(0)
	_heartbeat=0

func _send_mask()->int:
	if not active() or not _opted or _source==null:return 0
	if OS.get_name()=="Android" and PERMISSION not in OS.get_granted_permissions():return 0
	var mask:=0
	for slot:int in _inputs:
		if not _locally_close(slot):continue
		var lane:Dictionary=_inputs[slot]
		var mode:Dictionary=_modes.get(slot,{})
		if int(mode.get("generation",0))==lane.generation and bool(mode.get("listen",false)) and bool(lane.profile.get("audible",false)):mask|=1<<slot
	return mask

func _lane_gen(slot:int)->int:return int(lan._groups.get(slot,0))

func _locally_close(slot:int)->bool:
	if not active() or not lan.player_ready(slot) or not lan._avatars.has(slot):return false
	var row:Dictionary=lan._avatars[slot]
	if not is_instance_valid(row.actor) or not row.actor.visible or row.ms<0 or Time.get_ticks_msec()-int(row.ms)>POSE_TTL:return false
	var dest:Vector3=row.goal
	var here:Vector3=session.visitor.global_position
	return dest.is_finite() and here.is_finite() and here.distance_squared_to(dest)<REACH_SQ

func _host_position(slot:int)->Vector3:
	if slot==0 and is_instance_valid(session):return session.visitor.global_position
	var row:Dictionary=lan._avatars.get(slot,{})
	if row.is_empty() or row.ms<0 or Time.get_ticks_msec()-int(row.ms)>POSE_TTL:return Vector3.INF
	return row.goal

func _new_lane(slot:int)->Dictionary:
	var model:=Acoustics.new();model.name="TrioAcoustics%d"%slot
	session.world.add_child(model)
	var speaker:=AudioStreamPlayer3D.new()
	speaker.name="NearbySpeakerSlot%d"%slot
	speaker.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
	speaker.area_mask=0
	speaker.volume_db=-80.
	session.world.add_child(speaker)
	var pcm:=PCM.new();pcm.rendered_gain=.87
	return {"gen":pcm,"acoustics":model,"speaker":speaker,"playback":null,"generation":_lane_gen(slot),"profile":{},"last_seq":-1,"last_rx":-10000,"quota":8.0,"time":Time.get_ticks_msec()}

func _sync_lanes()->void:
	for slot:int in _inputs.keys():
		if not lan.player_ready(slot) or _lane_gen(slot)!=int(_inputs[slot].generation):
			_free_lane(slot)
	for slot in [0,1,2]:
		if lan.player_ready(slot) and not _inputs.has(slot):_inputs[slot]=_new_lane(slot)

func _free_lane(slot:int)->void:
	var lane:Dictionary=_inputs[slot]
	_stop_speaker(lane)
	_probe_refs.erase(slot)
	if is_instance_valid(lane.speaker):lane.speaker.queue_free()
	if is_instance_valid(lane.acoustics):lane.acoustics.queue_free()
	_inputs.erase(slot)

func _drop_all_inputs()->void:
	for slot:int in _inputs.keys():_free_lane(slot)

func _physics_process(delta:float)->void:
	if not active():
		_pause_trio()
		_drop_all_inputs()
		return
	_sync_lanes()
	_geo_clock+=delta
	var sample:=_geo_clock>=.15
	if sample:_geo_clock=0.
	var here:Vector3=session.visitor.global_position+Vector3.UP*1.55
	for slot:int in _inputs:
		var lane:Dictionary=_inputs[slot]
		if not _locally_close(slot):
			lane.profile={}
			if lane.playback!=null:_stop_speaker(lane)
			continue
		var there:Vector3=lan._avatars[slot].actor.global_position+Vector3.UP*1.53
		if sample or lane.profile.is_empty():
			lane.profile=lane.acoustics.sample(session.world,here,there,[session.visitor.get_rid()])
		if not lane.profile.is_empty():
			lane.acoustics.apply_voice(lane.speaker,lane.acoustics.smooth_profile(lane.profile,delta),there)
	var mask:=_send_mask()
	if mask!=0 and not capturing:_launch_capture()
	elif mask==0 and capturing:_stop_capture()
	if mask!=_last_mask or listening!=_last_listening or Time.get_ticks_msec()>=_heartbeat:_publish_mode(mask)

func _launch_capture()->void:
	if _capture==null:
		AudioServer.add_bus()
		var idx:=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,SINK);AudioServer.set_bus_mute(idx,true)
		AudioServer.add_bus();idx=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,MIC);AudioServer.set_bus_send(idx,SINK)
		_capture=AudioEffectCapture.new();_capture.buffer_length=.20
		AudioServer.add_bus_effect(idx,_capture)
	capturing=true
	if _qa_source!=null or not encoder.start_device():_start_capture_bus()

func _start_capture_bus()->void:
	encoder.reset_filter()
	_capture.clear_buffer()
	_source.bus=MIC
	_source.stream=_qa_source if _qa_source!=null else AudioStreamMicrophone.new()
	_source.play()

func _stop_capture()->void:
	if not capturing:return
	capturing=false
	encoder.stop_device()
	if is_instance_valid(_source):_source.stop();_source.stream=null
	if _capture!=null:_capture.clear_buffer()

func _stop_speaker(lane:Dictionary)->void:
	lane.gen.clear_receiver()
	if is_instance_valid(lane.speaker):
		lane.speaker.stop();lane.speaker.stream=null
	lane.playback=null

func _publish_mode(dest:int)->void:
	if not _has_trio():return
	var hears:=active() and listening
	if _epoch==0 or _last_mask!=dest or _last_listening!=hears:
		_epoch+=1;_last_mask=dest;_last_listening=hears
	_heartbeat=Time.get_ticks_msec()+850
	if lan.role=="host":_distribute_mode(0,_epoch,hears,dest!=0)
	else:_member_mode.rpc_id(1,_epoch,hears,dest!=0)

func _distribute_mode(slot:int,epoch:int,hears:bool,talks:bool)->void:
	_accept_mode(slot,epoch,hears,talks)
	for target in [1,2]:
		var id:int=lan._link_for(target)
		if target!=slot and id>0 and lan.player_ready(target):_host_mode.rpc_id(id,slot,_lane_gen(slot),epoch,hears,talks)

@rpc("any_peer","call_remote","reliable",0)
func _member_mode(epoch:int,hears:bool,talks:bool)->void:
	if not _has_trio() or lan.role!="host" or epoch<=0 or epoch>2000000000:return
	var slot:int=lan._active_source(multiplayer.get_remote_sender_id())
	if slot>=1:_distribute_mode(slot,epoch,hears,talks)

@rpc("authority","call_remote","reliable",0)
func _host_mode(slot:int,generation:int,epoch:int,hears:bool,talks:bool)->void:
	if _has_trio() and lan.role=="guest" and slot>=0 and slot<=2 and lan.player_ready(slot) and generation==_lane_gen(slot):_accept_mode(slot,epoch,hears,talks)

func _accept_mode(slot:int,epoch:int,hears:bool,talks:bool)->void:
	var current:Dictionary=_modes.get(slot,{})
	var generation:=_lane_gen(slot)
	var prior:int=current.get("epoch",0) if int(current.get("generation",0))==generation else 0
	if epoch<=prior:return
	_modes[slot]={"generation":generation,"epoch":epoch,"listen":hears,"talk":talks}
	if _inputs.has(slot):_stop_speaker(_inputs[slot])

func _process(delta:float)->void:
	if not active():return
	for lane:Dictionary in _inputs.values():
		if lane.playback!=null:lane.gen.pump(lane.playback,delta)
	if not capturing:return
	var dest:=_send_mask()
	if dest==0:_stop_capture();_publish_mode(0);return
	for data in encoder.captured_packets(_capture):
		_seq+=1;encoded_packets+=1
		if lan.role=="host":_forward_voice(0,_epoch,_seq,dest,data)
		elif lan.realtime_channel_ready(1,5):_member_voice.rpc_id(1,_epoch,_seq,dest,data)
	if encoder.fallback_needed():_start_capture_bus()

func _quota_allows(slot:int)->bool:
	var now:=Time.get_ticks_msec()
	var q:Vector2=_quota.get(slot,Vector2(8.,now))
	q.x=minf(8.,q.x+clampf((now-q.y)*.061,0.,8.));q.y=now
	if q.x<1.:_quota[slot]=q;return false
	q.x-=1.;_quota[slot]=q;return true

@rpc("any_peer","call_remote","unreliable",5)
func _member_voice(epoch:int,seq:int,mask:int,data:PackedByteArray)->void:
	if not _has_trio() or lan.role!="host":return
	var slot:int=lan._active_source(multiplayer.get_remote_sender_id())
	if slot<1:return
	_forward_voice(slot,epoch,seq,mask,data)

func _forward_voice(slot:int,epoch:int,seq:int,mask:int,data:PackedByteArray)->void:
	var mode:Dictionary=_modes.get(slot,{})
	if mask<=0 or mask>=8 or seq<=0 or data.size()!=PCM.BYTES or int(mode.get("generation",0))!=_lane_gen(slot) or not bool(mode.get("talk",false)) or int(mode.get("epoch",0))!=epoch or not _quota_allows(slot):return
	var p:=_host_position(slot)
	if not p.is_finite():return
	for target in [0,1,2]:
		if target==slot or (mask&(1<<target))==0:continue
		var dest:Dictionary=_modes.get(target,{})
		if int(dest.get("generation",0))!=_lane_gen(target) or not bool(dest.get("listen",false)):continue
		var q:=_host_position(target)
		if not q.is_finite() or p.distance_squared_to(q)>=REACH_SQ:continue
		if target==0:_receive_voice(slot,_lane_gen(slot),epoch,seq,data)
		else:
			var id:int=lan._link_for(target)
			if id>0 and lan.player_ready(target) and lan.realtime_channel_ready(id,5):_host_voice.rpc_id(id,slot,_lane_gen(slot),epoch,seq,data)

@rpc("authority","call_remote","unreliable",5)
func _host_voice(slot:int,generation:int,epoch:int,seq:int,data:PackedByteArray)->void:
	if lan.role=="guest":_receive_voice(slot,generation,epoch,seq,data)

func _receive_voice(slot:int,generation:int,epoch:int,seq:int,data:PackedByteArray)->void:
	if not listening or not _inputs.has(slot) or not _locally_close(slot) or generation!=_lane_gen(slot) or seq<=0 or data.size()!=PCM.BYTES:
		rejected_packets+=1;return
	var lane:Dictionary=_inputs[slot]
	var mode:Dictionary=_modes.get(slot,{})
	if int(mode.get("generation",0))!=generation or int(mode.get("epoch",0))!=epoch or not bool(mode.get("talk",false)) or not bool(lane.profile.get("audible",false)) or seq<int(lane.last_seq)-8:return
	if lane.playback==null:
		lane.speaker.stream=PCM.generator()
		lane.speaker.play()
		var play:AudioStreamGeneratorPlayback=lane.speaker.get_stream_playback()
		lane.playback=play
		if play!=null:lane.gen.start_receiver(play)
	if not lane.gen.queue_packet(seq,data):return
	lane.last_seq=maxi(lane.last_seq,seq);lane.last_rx=Time.get_ticks_msec()
	output_packets_by_peer[slot]=int(output_packets_by_peer.get(slot,0))+1

func install_test_source(stream:AudioStream)->bool:
	if OS.get_name()=="Android" or DisplayServer.get_name()!="headless" or capturing:return false
	_qa_source=stream
	return true

func test_output_probe(slot:int)->AudioEffectCapture:
	if OS.get_name()=="Android" or DisplayServer.get_name()!="headless" or not _inputs.has(slot):return null
	var bus:=AudioServer.get_bus_index(_inputs[slot].speaker.bus)
	if bus<=0:return null
	if not _probe_refs.has(slot):
		var probe:=AudioEffectCapture.new();probe.buffer_length=.30
		AudioServer.add_bus_effect(bus,probe);_probe_refs[slot]=probe
	return _probe_refs[slot]
