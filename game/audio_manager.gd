extends Node
## Offline spatial mix; recorded ambience is preferred when shipped by the pipeline.
var nature: AudioStreamPlayer
var wind: AudioStreamPlayer
var music: AudioStreamPlayer
var players: Array[AudioStreamPlayer3D]=[]
var speaker: AudioStreamPlayer3D
var next_player:=0
var listener: Node3D
var enabled:=true
var _rng:=RandomNumberGenerator.new()
var footsteps:=0
var layer_players := {}
var streams := {}
var indoor := false
var speech_capture: AudioEffectCapture
var speech_energy := 0.0
var weather := {"daylight":1.0, "wind":0.22, "rain":0.0, "fog":0.0}
var _shut_down := false
var _retiring_playbacks: Array[WeakRef] = []
var _application_paused := false
var _application_focused := true
var _lifecycle_pause_restore: Dictionary = {}
const SPEECH_BUS:=&"NPCSpeech"
const MAX_EFFECTS:=12
const INTERACTION_RESERVE:=2
const RuralSeatFoley=preload("res://game/rural_seat_foley.gd")
const RURAL_SEAT_DISTANCE:=8.0
const MAX_RURAL_SEAT_VOICES:=2
var _rural_seat_foley:=RuralSeatFoley.new()
var dropped_effects:=0
var distant_effects:=0
var played_effects:=0
var occlusion_queries:=0
var _occlusion_cursor:=0
var _occlusion_clock:=0.0
var _spatial:Dictionary={}

func setup(body:Node3D,play_audio:bool=true) -> void:
	listener=body
	add_to_group("orom_seat_foley_mixer")
	enabled=play_audio
	_rng.seed=1720
	for bus_name in ["Nature","Effects","Voices","Music"]:
		if AudioServer.get_bus_index(bus_name)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus_name)
	if AudioServer.get_bus_index(SPEECH_BUS)<0:
		AudioServer.add_bus();AudioServer.set_bus_name(AudioServer.bus_count-1,SPEECH_BUS)
	AudioServer.set_bus_send(AudioServer.get_bus_index(SPEECH_BUS),&"Voices")
	nature=AudioStreamPlayer.new()
	nature.bus="Nature"
	var source:="res://assets/audio/water_recorded.ogg" if ResourceLoader.exists("res://assets/audio/water_recorded.ogg") else "res://assets/audio/lake.ogg"
	nature.stream=load(source)
	if nature.stream is AudioStreamOggVorbis: nature.stream.loop=true
	nature.volume_db=-8
	add_child(nature)
	if enabled and not _lifecycle_blocked(): nature.play()
	wind=AudioStreamPlayer.new()
	wind.bus="Nature"
	if ResourceLoader.exists("res://assets/audio/wind_recorded.ogg"):
		wind.stream=load("res://assets/audio/wind_recorded.ogg")
		wind.stream.loop=true
	wind.volume_db=-19
	add_child(wind)
	if enabled and wind.stream!=null and not _lifecycle_blocked(): wind.play()
	music=AudioStreamPlayer.new()
	music.bus="Music"
	if ResourceLoader.exists("res://assets/audio/reflections.ogg"):
		music.stream=load("res://assets/audio/reflections.ogg")
		music.stream.loop=true
	music.volume_db=-15
	add_child(music)
	# Music starts only from an explicit phone/radio Play action.
	for layer in ["leaves","rain","night","room"]:
		var output := AudioStreamPlayer.new()
		output.bus = "Nature"
		output.stream = load("res://assets/audio/foley/%s.ogg" % layer)
		output.stream.loop = true
		output.volume_db = -70.0
		add_child(output)
		layer_players[layer] = output
	for i in range(MAX_EFFECTS):
		var voice:=AudioStreamPlayer3D.new()
		voice.bus="Effects"
		voice.unit_size=3.5
		voice.max_distance=32.0
		add_child(voice)
		players.append(voice)
	# Capture only this NPC/player line, before the shared user Voices gain.
	# LAN calls also use Voices; capturing that parent made a remote caller
	# animate the last local NPC's mouth after their own line had finished.
	speech_capture = AudioEffectCapture.new()
	speech_capture.buffer_length = 0.16
	AudioServer.add_bus_effect(AudioServer.get_bus_index(SPEECH_BUS),speech_capture)
	# Footsteps and surf must never steal an active line from the speech bus.
	speaker=AudioStreamPlayer3D.new()
	speaker.bus=SPEECH_BUS
	speaker.unit_size=4.8
	speaker.max_distance=20.0
	add_child(speaker)

func set_level(bus_name:String,value:float) -> void:
	var index:=AudioServer.get_bus_index(bus_name)
	if index>=0:
		AudioServer.set_bus_mute(index,value<0.005)
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(value,0.0001)))

func event(kind:StringName,at:Vector3,intensity:float=0.5,variant: int=-1) -> void:
	if not enabled or _lifecycle_blocked() or players.is_empty() or not at.is_finite(): return
	var ear:=_ear_position()
	var rural_seat:=kind==RuralSeatFoley.CONTACT or kind==RuralSeatFoley.RELEASE
	var radius:=RURAL_SEAT_DISTANCE if rural_seat else 32.0
	if rural_seat and not ear.is_finite():return
	if ear.is_finite() and at.distance_squared_to(ear)>radius*radius:
		distant_effects+=1;return
	var name:="ripple.ogg"
	var bus:="Effects"
	match kind:
		&"ground", &"gravel", &"wood", &"sand":
			footsteps=(footsteps+_rng.randi_range(1,2))%3
			name="step_%d.ogg"%footsteps if kind==&"ground" else "foley/%s_%d.ogg"%[kind,footsteps]
		&"slide", &"latch": name="foley/%s.ogg"%kind
		&"water": name="step_water.ogg"
		&"bird":
			var selection := _rng.randi_range(0,2) if variant<0 else variant%3
			name=(["bird_recorded.ogg","bird_recorded_1.ogg","bird_recorded_2.ogg"][selection] if ResourceLoader.exists("res://assets/audio/bird_recorded.ogg") else "bird.ogg")
			bus="Nature"
		&"impact": name="stone.ogg"
	var path:="res://assets/audio/"+name
	if not rural_seat and not ResourceLoader.exists(path): return
	# Reuse an actually idle voice rather than hard-stopping the ring cursor.
	# Two slots stay available for door/impact actions during crowded steps.
	# At the hard limit a new masked event is dropped; existing tails finish.
	var urgent:=kind in [&"slide",&"latch",&"impact",&"splash"]
	var available:=0
	var active_seats:=0
	for output:AudioStreamPlayer3D in players:
		if not output.playing:available+=1
		elif rural_seat and bool(_spatial.get(output.get_instance_id(),{}).get("rural_seat",false)):
			active_seats+=1
	if rural_seat and active_seats>=MAX_RURAL_SEAT_VOICES:return
	if available==0 or (not urgent and available<=INTERACTION_RESERVE):
		dropped_effects+=1;return
	var selected:=-1
	for offset in players.size():
		var index:=(next_player+offset)%players.size()
		if not players[index].playing:selected=index;break
	if selected<0:dropped_effects+=1;return
	var voice:=players[selected]
	next_player=(selected+1)%players.size()
	voice.global_position=at
	if voice.max_distance!=radius:voice.max_distance=radius
	voice.bus=bus
	if rural_seat:
		voice.stream=_rural_seat_foley.stream_for(kind)
		# One-shot gain drops smoothly toward the cutoff; the existing bounded
		# spatial occlusion still supplies its own gain and filter slew.
		var weight:=1.0-smoothstep(2.5,RURAL_SEAT_DISTANCE,at.distance_to(ear))
		voice.volume_db=(-21.0 if kind==RuralSeatFoley.CONTACT else -24.0)+linear_to_db(maxf(0.001,weight))
		voice.pitch_scale=1.0
	else:
		if not streams.has(path): streams[path] = load(path)
		voice.stream=streams[path]
		voice.volume_db=lerpf(-25,-11,clampf(intensity,0.0,1.0))
		voice.pitch_scale=_rng.randf_range(0.94,1.06)
	_spatial[voice.get_instance_id()]={"base_db":voice.volume_db,"blocked":false,"weight":0.0,"rural_seat":rural_seat}
	voice.play()
	played_effects+=1

func voice(path:String,at:Vector3,pitch:float=1.0) -> void:
	if not enabled or _lifecycle_blocked() or not path.begins_with("res://assets/audio/voices/tg/") or not ResourceLoader.exists(path): return
	speaker.stop()
	speaker.global_position=at
	speaker.stream=load(path)
	speaker.pitch_scale=clampf(pitch,0.85,1.15)
	speaker.volume_db=-3.0
	_spatial[speaker.get_instance_id()]={"base_db":speaker.volume_db,"blocked":false,"weight":0.0}
	speaker.play()

func _ear_position()->Vector3:
	var camera:=get_viewport().get_camera_3d()
	if is_instance_valid(camera):return camera.global_position
	return listener.global_position+Vector3.UP*1.4 if is_instance_valid(listener) else Vector3(INF,INF,INF)

func _physics_process(delta:float)->void:
	if not enabled or _shut_down or _lifecycle_blocked():return
	_occlusion_clock+=delta
	if _occlusion_clock<.12:return
	_occlusion_clock=fmod(_occlusion_clock,.12)
	var camera:=get_viewport().get_camera_3d()
	if not is_instance_valid(camera):return
	var ear:=camera.global_position
	var budget:=2
	# Bounded round-robin: at most two physical rays each120ms, independent of
	# distant population and event bursts. Only currently sounding sources.
	for offset in players.size()+1:
		var index:=_occlusion_cursor
		_occlusion_cursor=(_occlusion_cursor+1)%(players.size()+1)
		var output:AudioStreamPlayer3D=speaker if index==players.size() else players[index]
		if not is_instance_valid(output) or not output.playing or not _spatial.has(output.get_instance_id()):continue
		var row:Dictionary=_spatial[output.get_instance_id()]
		var query:=PhysicsRayQueryParameters3D.create(output.global_position+Vector3.UP*.035,ear,1|16)
		if listener is CollisionObject3D:query.exclude=[listener.get_rid()]
		row.blocked=not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
		occlusion_queries+=1;budget-=1
		if budget==0:break

func _update_spatial(delta:float)->void:
	for index in players.size()+1:
		var output:AudioStreamPlayer3D=speaker if index==players.size() else players[index]
		if not is_instance_valid(output) or not output.playing:continue
		var id:=output.get_instance_id()
		if not _spatial.has(id):continue
		var row:Dictionary=_spatial[id]
		row.weight=lerpf(float(row.weight),1.0 if row.blocked else 0.0,1.0-exp(-delta*10.0))
		# Fade the physical obstruction so a door crossing does not step gain.
		output.volume_db=float(row.base_db)-12.0*float(row.weight)
		output.attenuation_filter_cutoff_hz=lerpf(5000.0,1600.0,float(row.weight))

func update_environment(conditions: Dictionary, sheltered: bool) -> void:
	weather = conditions
	indoor = sheltered

func _mix(output: AudioStreamPlayer, target: float, delta: float) -> void:
	if target > -58.0 and not output.playing:
		output.play()
	output.volume_db = lerpf(output.volume_db, target, 1.0-exp(-2.6*delta))
	if target <= -58.0 and output.volume_db < -56.0 and output.playing:
		output.stop()

func _process(delta:float) -> void:
	if _shut_down:return
	if _lifecycle_blocked():
		# A 3D play requested immediately before the notification is registered
		# with AudioServer on its next physics tick. Cover that pending playback
		# without restarting it or advancing ambient fades while backgrounded.
		_apply_lifecycle_pause()
		return
	if not enabled:return
	_update_spatial(delta)
	var amplitude := 0.0
	if speech_capture != null:
		var frames := speech_capture.get_frames_available()
		if frames>0:
			var samples := speech_capture.get_buffer(frames)
			for sample in samples: amplitude += sample.length_squared()*0.5
			amplitude = sqrt(amplitude/maxf(float(samples.size()),1.0))
	speech_energy = lerpf(speech_energy,clampf(amplitude*5.5,0.0,1.0),1.0-exp(-delta*18.0))
	if nature!=null and listener!=null:
		var target:=lerpf(-6.0,-17.0,clampf((listener.global_position.z-1.0)/22.0,0.0,1.0))
		# Preserve the established beach mix, then let actual inland distance
		# reduce surf. The village should hear wind/trees, not nearby shoreline.
		var inland:=maxf(0.0,listener.global_position.z-25.0)
		target-=minf(24.0,20.0*log(1.0+inland/25.0)/log(10.0))
		var attenuation: float = (13.0 if indoor else 0.0) + weather.fog * 4.0
		_mix(nature,target-attenuation,delta)
		_mix(wind,-28.0 + 20.0*weather.wind - attenuation,delta)
		_mix(layer_players.leaves,-36.0 + weather.wind*20.0 - attenuation,delta)
		_mix(layer_players.rain,-70.0 if weather.rain<0.004 else -9.0+linear_to_db(weather.rain)-attenuation*0.6,delta)
		var crickets: float = (1.0-weather.daylight)*(1.0-weather.rain)
		_mix(layer_players.night,-70.0 if crickets<0.02 else -17.0+linear_to_db(crickets)-attenuation,delta)
		_mix(layer_players.room,-17.5 if indoor else -70.0,delta)

func _lifecycle_blocked() -> bool:
	return _application_paused or not _application_focused

func _apply_lifecycle_pause() -> void:
	var blocked:=_lifecycle_blocked()
	var outputs:Array=[nature,wind,music,speaker]
	outputs.append_array(players)
	outputs.append_array(layer_players.values())
	for output in outputs:
		if not is_instance_valid(output) or not output.has_stream_playback():continue
		var id:int=output.get_instance_id()
		if blocked:
			# Duplicate or overlapping lifecycle events must not replace the
			# original user pause intent with our own temporary pause.
			if not _lifecycle_pause_restore.has(id):
				_lifecycle_pause_restore[id]=bool(output.stream_paused)
			output.stream_paused=true
		elif _lifecycle_pause_restore.has(id):
			output.stream_paused=bool(_lifecycle_pause_restore[id])
	if not blocked:_lifecycle_pause_restore.clear()

func _notification(what:int) -> void:
	if _shut_down:return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
		NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		_:return
	# Keep the two independent blockers even when setup has not created players.
	_apply_lifecycle_pause()

func shutdown() -> int:
	if _shut_down: return 0
	_shut_down=true
	enabled=false
	set_process(false)
	set_physics_process(false)
	# AudioServer retires stopped Vorbis playbacks on its mixing thread. Drop
	# every player/cache reference now; keep only weak observations so callers
	# closing a whole engine can verify retirement rather than guess a delay.
	var outputs: Array=[nature,wind,music,speaker]
	outputs.append_array(players)
	outputs.append_array(layer_players.values())
	for output in outputs:
		if not is_instance_valid(output): continue
		if output.has_stream_playback():
			_retiring_playbacks.append(weakref(output.get_stream_playback()))
		output.stream_paused=false
		output.stop()
		output.stream=null
	streams.clear()
	_spatial.clear()
	_lifecycle_pause_restore.clear()
	listener=null
	var bus := AudioServer.get_bus_index(SPEECH_BUS)
	if bus>=0 and speech_capture != null:
		for i in range(AudioServer.get_bus_effect_count(bus)-1,-1,-1):
			if AudioServer.get_bus_effect(bus,i)==speech_capture: AudioServer.remove_bus_effect(bus,i)
	speech_capture=null
	return _retiring_playbacks.size()

func playbacks_retired() -> bool:
	for index in range(_retiring_playbacks.size()-1,-1,-1):
		if _retiring_playbacks[index].get_ref()==null: _retiring_playbacks.remove_at(index)
	return _retiring_playbacks.is_empty()

func _exit_tree() -> void:
	shutdown()
