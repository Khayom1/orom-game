extends Node
## Offline spatial mix; recorded ambience is preferred when shipped by the pipeline.
var nature: AudioStreamPlayer
var wind: AudioStreamPlayer
var music: AudioStreamPlayer
var players: Array[AudioStreamPlayer3D]=[]
var next_player:=0
var listener: Node3D
var enabled:=true
var _rng:=RandomNumberGenerator.new()
var footsteps:=0

func setup(body:Node3D,play_audio:bool=true) -> void:
	listener=body
	enabled=play_audio
	_rng.seed=1720
	for bus_name in ["Nature","Effects","Voices","Music"]:
		if AudioServer.get_bus_index(bus_name)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus_name)
	nature=AudioStreamPlayer.new()
	nature.bus="Nature"
	var source:="res://assets/audio/water_recorded.ogg" if ResourceLoader.exists("res://assets/audio/water_recorded.ogg") else "res://assets/audio/lake.ogg"
	nature.stream=load(source)
	if nature.stream is AudioStreamOggVorbis: nature.stream.loop=true
	nature.volume_db=-8
	add_child(nature)
	if enabled: nature.play()
	wind=AudioStreamPlayer.new()
	wind.bus="Nature"
	if ResourceLoader.exists("res://assets/audio/wind_recorded.ogg"):
		wind.stream=load("res://assets/audio/wind_recorded.ogg")
		wind.stream.loop=true
	wind.volume_db=-19
	add_child(wind)
	if enabled and wind.stream!=null: wind.play()
	music=AudioStreamPlayer.new()
	music.bus="Music"
	if ResourceLoader.exists("res://assets/audio/reflections.ogg"):
		music.stream=load("res://assets/audio/reflections.ogg")
		music.stream.loop=true
	music.volume_db=-15
	add_child(music)
	if enabled and music.stream!=null: music.play()
	for i in range(12):
		var voice:=AudioStreamPlayer3D.new()
		voice.bus="Effects"
		voice.unit_size=3.5
		voice.max_distance=32.0
		add_child(voice)
		players.append(voice)

func set_level(bus_name:String,value:float) -> void:
	var index:=AudioServer.get_bus_index(bus_name)
	if index>=0:
		AudioServer.set_bus_mute(index,value<0.005)
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(value,0.0001)))

func event(kind:StringName,at:Vector3,intensity:float=0.5) -> void:
	if not enabled or players.is_empty(): return
	var name:="ripple.ogg"
	var bus:="Effects"
	match kind:
		&"ground",&"gravel",&"wood",&"sand":
			footsteps=(footsteps+1)%3
			name="step_%d.ogg"%footsteps
		&"water": name="step_water.ogg"
		&"bird":
			name=(["bird_recorded.ogg","bird_recorded_1.ogg","bird_recorded_2.ogg"][_rng.randi_range(0,2)] if ResourceLoader.exists("res://assets/audio/bird_recorded.ogg") else "bird.ogg")
			bus="Nature"
		&"impact": name="stone.ogg"
	var path:="res://assets/audio/"+name
	if not ResourceLoader.exists(path): return
	var voice:=players[next_player]
	next_player=(next_player+1)%players.size()
	voice.stop()
	voice.global_position=at
	voice.bus=bus
	voice.stream=load(path)
	voice.volume_db=lerpf(-25,-11,clampf(intensity,0.0,1.0))
	voice.pitch_scale=_rng.randf_range(0.94,1.06)
	voice.play()

func voice(path:String,at:Vector3) -> void:
	if not enabled or not path.begins_with("res://assets/audio/voices/tg/") or not ResourceLoader.exists(path): return
	var output:=players[next_player]
	next_player=(next_player+1)%players.size()
	output.stop()
	output.global_position=at
	output.bus="Voices"
	output.stream=load(path)
	output.pitch_scale=1.0
	output.volume_db=-6
	output.play()

func _process(delta:float) -> void:
	if nature!=null and listener!=null:
		var target:=lerpf(-6.0,-17.0,clampf((listener.global_position.z-1.0)/22.0,0.0,1.0))
		nature.volume_db=lerpf(nature.volume_db,target,minf(delta*1.2,1.0))

func _notification(what:int) -> void:
	if nature==null: return
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		nature.stream_paused=true
		music.stream_paused=true
		wind.stream_paused=true
		for output in players: output.stream_paused=true
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]:
		nature.stream_paused=false
		music.stream_paused=false
		wind.stream_paused=false
		for output in players: output.stream_paused=false
