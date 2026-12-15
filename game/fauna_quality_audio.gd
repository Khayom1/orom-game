extends Node3D
## Restrained, original authored pasture cues. No recording/authenticity claim.
## This cosmetic layer never changes a goat record, save or LAN authority.
const IDS:=["pasture_01","pasture_02","pasture_03","pasture_04"]
const MAX_VOICES:=4
const CALL_RANGE:=24.0
const HOOF_RANGE:=9.0
const CALL_GAP:=6.0
const SOURCE:="res://assets/audio/fauna/"
var listener:Node3D
var enabled:=true
var players:Array[AudioStreamPlayer3D]=[]
var streams:Dictionary={}
var played_bleats:=0
var played_hooves:=0
var dropped_busy:=0
var rejected_distant:=0
var rejected_cooldown:=0
var occlusion_queries:=0
var max_live_voices:=0
var events:Array[Dictionary]=[]
var _slots:Array[Dictionary]=[]
var _next_bleat:Dictionary={}
var _next_hoof:Dictionary={}
var _counts:Dictionary={}
var _state_by_id:Dictionary={}
var _near_ids:Array=[]
var _conditions:Dictionary={"hour":12.0,"rain":0.0,"wind":.2,"shelter":false}
var _clock:=0.0
var _next_call:=0.0
var _ray_clock:=0.0
var _ray_cursor:=0
var _ray_credit:=1
var _application_paused:=false
var _application_focused:=true
var _paused:=false
var _shut_down:=false
var _retiring_playbacks:Array[WeakRef]=[]

func setup(body:Node3D,play_audio:=true)->void:
	listener=body;enabled=play_audio
	for i in IDS.size():
		# Stagger first calls. Re-entering a streamed pasture never resets them.
		_next_bleat[IDS[i]]=12.0+float(i)*7.0
		_next_hoof[IDS[i]]=0.0
		_counts[IDS[i]]=0
		_state_by_id[IDS[i]]=""

func _available()->bool:
	if not enabled or _shut_down or _paused or not is_inside_tree() or get_tree().paused:return false
	var node:Node=self
	while node!=null:
		if node.is_queued_for_deletion():return false
		node=node.get_parent()
	return true

func _ear_position()->Vector3:
	if not is_inside_tree():return Vector3.INF
	var camera:=get_viewport().get_camera_3d()
	if is_instance_valid(camera):return camera.global_position
	return listener.global_position+Vector3.UP*1.4 if is_instance_valid(listener) else Vector3.INF

func _in_range(at:Vector3,distance:float)->bool:
	var ear:=_ear_position()
	return at.is_finite() and ear.is_finite() and ear.distance_squared_to(at)<=distance*distance

func update_context(records:Array,near_ids:Array,conditions:Dictionary,_delta:float)->void:
	_near_ids.clear()
	for id in IDS:
		if near_ids.has(id):_near_ids.append(id)
	_conditions=conditions.duplicate()
	if not _available():return
	for slot:Dictionary in _slots:
		if not _near_ids.has(slot.id):slot.fading=true
	for row in records:
		if not row is Dictionary:continue
		var id:=str(row.get("id",""))
		if not IDS.has(id) or not _near_ids.has(id):continue
		var at:Variant=row.get("position")
		if not at is Vector3 or not at.is_finite():continue
		_state_by_id[id]=str(row.get("state",""))
		# Follow the same authoritative body/snapshot position while a call is
		# sounding. No new target, activity, need or identity is introduced.
		for slot:Dictionary in _slots:
			if slot.id==id and slot.kind=="bleat" and slot.output.playing:
				slot.output.global_position=at+Vector3.UP*.94
		if not _can_call(str(row.get("state",""))):continue
		if _clock<float(_next_bleat.get(id,INF)) or _clock<_next_call:continue
		bleat(id,at+Vector3.UP*.94)

func _can_call(state:String)->bool:
	var hour:=float(_conditions.get("hour",12.0))
	return state in ["walk","graze","flee"] and hour>=6.0 and hour<20.0 and not bool(_conditions.get("shelter",false)) and float(_conditions.get("rain",0.0))<.55 and float(_conditions.get("wind",.2))<.80

func bleat(id:String,at:Vector3)->bool:
	if not _available() or not IDS.has(id) or not _near_ids.has(id):return false
	if not _can_call(str(_state_by_id.get(id,""))):return false
	if _clock<_next_call or _clock<float(_next_bleat.get(id,INF)):
		rejected_cooldown+=1;return false
	if not _in_range(at,CALL_RANGE):rejected_distant+=1;return false
	var count:=int(_counts[id]);var variant:=(count+IDS.find(id))%3
	var pitch:float=1.0+[-.025,.012,.032,-.008][(count+IDS.find(id))%4]
	if not _emit(id,"bleat",at,"bleat_%d.wav"%variant,"Nature",-17.0,float(pitch),CALL_RANGE):return false
	_counts[id]=count+1;_next_call=_clock+CALL_GAP
	_next_bleat[id]=_clock+32.0+fmod(float(IDS.find(id)*17+count*13),24.0)
	played_bleats+=1;return true

func hoof_contact(id:String,at:Vector3,speed:float,surface:StringName=&"ground")->bool:
	if not _available() or not IDS.has(id) or not _near_ids.has(id) or speed<.12:return false
	if surface==&"water":return false # A dry hoof must not stand in for a splash.
	if not _in_range(at,HOOF_RANGE):rejected_distant+=1;return false
	if _clock<float(_next_hoof.get(id,0.0)):
		rejected_cooldown+=1;return false
	var variant:=(played_hooves+IDS.find(id))%3
	var hard:=surface in [&"gravel",&"wood",&"stone"]
	var sample:="hoof_%s_%d.wav"%["hard" if hard else "ground",variant]
	var gain:=lerpf(-25.0,-19.0,clampf(speed/2.2,0,1))
	if not _emit(id,"hoof",at+Vector3.UP*.045,sample,"Effects",gain,1.0+float(variant-1)*.035,HOOF_RANGE):return false
	_next_hoof[id]=_clock+.13;played_hooves+=1;return true

func _ensure_pool()->void:
	if not players.is_empty():return
	for bus_name in ["Nature","Effects"]:
		if AudioServer.get_bus_index(bus_name)<0:
			AudioServer.add_bus();AudioServer.set_bus_name(AudioServer.bus_count-1,bus_name)
	for i in MAX_VOICES:
		var output:=AudioStreamPlayer3D.new();output.name="FaunaVoice%d"%i
		output.max_polyphony=1;output.unit_size=3.5;output.max_distance=CALL_RANGE
		add_child(output);players.append(output)
		_slots.append({"output":output,"id":"","kind":"","base_db":-60.0,"weight":0.0,"blocked":false,"gain":0.0,"fading":false})

func _emit(id:String,kind:String,at:Vector3,sample:String,bus_name:String,gain_db:float,pitch:float,distance:float)->bool:
	_ensure_pool()
	var selected:=-1;var calls:=0
	for i in players.size():
		if players[i].playing and _slots[i].kind=="bleat":calls+=1
		if not players[i].playing and selected<0:selected=i
	if selected<0 or (kind=="bleat" and calls>=2):dropped_busy+=1;return false
	if not streams.has(sample):
		var loaded:=load(SOURCE+sample) as AudioStreamWAV
		if loaded==null:return false
		loaded.loop_mode=AudioStreamWAV.LOOP_DISABLED
		streams[sample]=loaded
	var output:=players[selected];var slot:Dictionary=_slots[selected]
	slot.id=id;slot.kind=kind;slot.base_db=gain_db;slot.weight=0.0
	slot.blocked=false;slot.gain=1.0 if kind=="hoof" else 0.0;slot.fading=false
	output.global_position=at;output.bus=bus_name
	output.stream=streams[sample];output.pitch_scale=pitch
	output.unit_size=4.0 if kind=="bleat" else 2.0;output.max_distance=distance
	output.attenuation_filter_cutoff_hz=5000.0;output.volume_db=-70.0
	# Reuse this tick's one shared ray credit for an onset when available.
	# Otherwise the finite round-robin sampler will evaluate the source.
	if _ray_credit>0:_sample_obstruction(slot)
	slot.weight=1.0 if slot.blocked else 0.0
	# A hoof's authored 3ms PCM ramp is its attack. Delaying it until the next
	# render-frame gain update swallowed most of this short physical transient.
	# Longer calls retain the extra gentle onset; both kinds fade on retirement.
	output.volume_db=gain_db-13.0*float(slot.weight)+linear_to_db(maxf(float(slot.gain),.0001))
	output.play()
	max_live_voices=maxi(max_live_voices,_active_count())
	events.append({"id":id,"kind":kind,"at":at,"clock":_clock,"sample":sample,"surface_bus":bus_name})
	if events.size()>16:events.pop_front()
	return true

func _active_count()->int:
	var count:=0
	for output in players:
		if output.playing:count+=1
	return count

func _sample_obstruction(slot:Dictionary)->void:
	var ear:=_ear_position()
	if not ear.is_finite() or not is_inside_tree():return
	var output:AudioStreamPlayer3D=slot.output
	var query:=PhysicsRayQueryParameters3D.create(output.global_position,ear,1|16)
	if listener is CollisionObject3D:query.exclude=[listener.get_rid()]
	slot.blocked=not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	_ray_credit=0;occlusion_queries+=1

func _physics_process(delta:float)->void:
	if not _available() or players.is_empty():return
	_ray_clock+=delta
	if _ray_clock<.12:return
	_ray_clock=fmod(_ray_clock,.12);_ray_credit=1
	for i in _slots.size():
		var slot:Dictionary=_slots[_ray_cursor];_ray_cursor=(_ray_cursor+1)%_slots.size()
		if slot.output.playing and not slot.fading:
			_sample_obstruction(slot);break

func _process(delta:float)->void:
	if _shut_down or _paused:return
	_clock+=delta
	if players.is_empty():return
	var available:=_available()
	for slot:Dictionary in _slots:
		var output:AudioStreamPlayer3D=slot.output
		if not output.playing:
			if output.stream!=null:output.stream=null
			continue
		if not available or not _in_range(output.global_position,output.max_distance):slot.fading=true
		slot.weight=lerpf(float(slot.weight),1.0 if slot.blocked else 0.0,1.0-exp(-delta*15.0))
		slot.gain=move_toward(float(slot.gain),0.0 if slot.fading else 1.0,delta*(10.0 if slot.fading else 28.0))
		output.volume_db=float(slot.base_db)-13.0*float(slot.weight)+linear_to_db(maxf(float(slot.gain),.0001))
		output.attenuation_filter_cutoff_hz=lerpf(5000.0,1450.0,float(slot.weight))
		if slot.fading and float(slot.gain)<=.001:_stop_output(output)

func retire_id(id:String)->void:
	_near_ids.erase(id)
	for slot:Dictionary in _slots:
		if slot.id==id:slot.fading=true

func _notification(what:int)->void:
	if _shut_down:return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
		NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		_:return
	# Lifecycle and focus notifications can interleave on a device. Clearing
	# one blocker must not resume a cue while the other remains active.
	var paused_now:=_application_paused or not _application_focused
	if paused_now==_paused:return
	_paused=paused_now
	for output in players:output.stream_paused=_paused

func _stop_output(output:AudioStreamPlayer3D)->void:
	if output.has_stream_playback():_retiring_playbacks.append(weakref(output.get_stream_playback()))
	output.stream_paused=false;output.stop();output.stream=null
	playbacks_retired()

func shutdown()->int:
	if _shut_down:return 0
	_shut_down=true;enabled=false
	set_process(false);set_physics_process(false)
	for output in players:
		if is_instance_valid(output):_stop_output(output)
	streams.clear();_near_ids.clear();events.clear();listener=null
	return _retiring_playbacks.size()

func playbacks_retired()->bool:
	for i in range(_retiring_playbacks.size()-1,-1,-1):
		if _retiring_playbacks[i].get_ref()==null:_retiring_playbacks.remove_at(i)
	return _retiring_playbacks.is_empty()

func diagnostics()->Dictionary:
	return {"pool":players.size(),"active":_active_count(),"peak_active":max_live_voices,"cached_streams":streams.size(),"bleats":played_bleats,"hooves":played_hooves,"dropped_busy":dropped_busy,"distant":rejected_distant,"cooldown":rejected_cooldown,"occlusion_queries":occlusion_queries,"retiring":_retiring_playbacks.size(),"paused":_paused,"application_paused":_application_paused,"application_focused":_application_focused,"shutdown":_shut_down,"source_kind":"original synthesis; subjective listening pending"}

func _exit_tree()->void:
	shutdown()
