extends SceneTree
## Decode every checked-in voice in the actual engine, then run a conversation.
var game
var history: Array = []
var subtitles: Array = []
var failed := false

func _initialize() -> void: _run.call_deferred()
func frames(n: int) -> void:
	for i in n: await physics_frame
func check(label: String, good: bool, detail: Variant="") -> void:
	failed = failed or not good
	print(("PASS " if good else "FAIL ") + label + " " + str(detail))

func _run() -> void:
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/speech.json"))
	var durations:=0.0
	var least_peak := 1.0
	var decodes:=0
	for key: String in manifest.clips:
		var stream: AudioStreamOggVorbis=load("res://assets/audio/voices/tg/"+key)
		if stream==null or stream.get_length()<0.55 or stream.loop: continue
		var playback=stream.instantiate_playback()
		playback.start(0.0)
		var peak:=0.0
		while playback.is_playing():
			var samples: PackedVector2Array=playback.mix_audio(1.0,1024)
			if samples.is_empty(): break
			for sample in samples:
				peak=maxf(peak,absf(sample.x))
		playback.stop()
		least_peak=minf(least_peak,peak)
		durations+=stream.get_length()
		decodes+=1
	check("every imported speech clip has decodable samples",decodes==manifest.clips.size() and decodes>100 and least_peak>0.05,[decodes,durations,least_peak])
	game = preload("res://game/main.tscn").instantiate()
	game.inspection=true
	root.add_child(game)
	game.set_process(false)
	game.soundscape.enabled=true
	var life=game.life
	life.voice_requested.connect(func(path,at,pitch): history.append([path,at,pitch]))
	life.subtitle_requested.connect(func(text,speaker,duration): subtitles.append([text,speaker,duration]))
	await frames(5)
	var guest=life.humans[0]
	game.player.position=guest.position+Vector3.BACK*1.6
	await frames(2)
	var reply:Dictionary=life.interact(guest,&"talk")
	check("player speech starts on a dedicated channel under user Voices gain",reply.get("ok",false) and history.size()==1 and "/low/ask_" in history[0][0] and game.soundscape.speaker.playing and game.soundscape.speaker.bus=="NPCSpeech" and AudioServer.get_bus_send(AudioServer.get_bus_index("NPCSpeech"))=="Voices",history)
	for i in 18: game.soundscape.event(&"sand",game.player.position)
	check("footsteps cannot steal the speaking channel",game.soundscape.speaker.playing and "/low/ask_" in game.soundscape.speaker.stream.resource_path)
	await frames(162)
	check("reply follows player with correct speaker, clip and subtitle",history.size()==2 and subtitles.size()==2 and history[1][0]==reply.voice_path and history[1][2]==reply.pitch and subtitles[1][0]==reply.text and subtitles[1][1]==guest.display_name,subtitles)
	check("speaker is localized at guest",history.size()==2 and history[1][1].distance_to(guest.position+Vector3.UP*1.4)<0.2)
	var prior=game.soundscape.speaker.stream
	game.soundscape.voice("user://external.ogg",Vector3.ZERO)
	check("outside paths rejected",prior==game.soundscape.speaker.stream)
	game.soundscape.speaker.stop()
	for slot in game.soundscape.players: slot.stop()
	for layer in game.soundscape.layer_players.values(): layer.stop()
	game.soundscape.enabled=false
	game.queue_free()
	await frames(18)
	print("OROM_VOICES_FAILED" if failed else "OROM_VOICES_OK")
	quit(1 if failed else 0)
