extends SceneTree
## Isolated Godot mix capture of the actual OGG resources. This isn't a driving
## fixture; runtime-only state (wheel load, shift timing, door, horn) is separately
## tested in the primary district scene. Optional output directory after --.
const NAMES := ["engine_start","engine_idle","engine_mid","engine_load","tire_asphalt","tire_gravel","skid","brake","horn","door_open","door_close","impact_metal","impact_wood","impact_masonry","impact_earth"]
const LOOPS := ["engine_idle","engine_mid","engine_load","tire_asphalt","tire_gravel","skid"]
const BASE := "res://assets/yozgand_astra_audio/"
var pcm := PackedVector2Array()
var cap := AudioEffectCapture.new()
var player := AudioStreamPlayer.new()
var bus: int
var dir := ""
var out: Dictionary = {}
var bad: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func wait_for(time: float) -> void:
	var end := Time.get_ticks_msec() + roundi(time*1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		var n := cap.get_frames_available()
		if n > 0:
			pcm.append_array(cap.get_buffer(n))

func stats() -> Dictionary:
	var total := 0.
	var peak := 0.
	var prev := 0.
	var zero_cross := 0
	for frame in pcm:
		var v := (frame.x+frame.y)*.5
		total += v*v
		peak=maxf(peak,absf(v))
		if signf(v)!=signf(prev) and absf(v-prev)>.00002:zero_cross+=1
		prev=v
	return {"frames":pcm.size(),"peak":peak,"rms":sqrt(total/maxi(1,pcm.size())),"zero_cross":zero_cross}

func save() -> bool:
	if dir.is_empty(): return true
	var bytes := PackedByteArray()
	bytes.resize(pcm.size()*2)
	for i in pcm.size():
		bytes.encode_s16(i*2,roundi(clampf((pcm[i].x+pcm[i].y)*.5,-1,1)*32767.0))
	var wave := AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=roundi(AudioServer.get_mix_rate())
	wave.data=bytes
	return wave.save_to_wav(dir+"/OROM-Astra-bank-Godot.wav")==OK

func run() -> void:
	Engine.max_fps=90
	if not OS.get_cmdline_user_args().is_empty(): dir=OS.get_cmdline_user_args()[0]
	root.add_child(player)
	bus=AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus,"AstraBankQA")
	AudioServer.add_bus_effect(bus,cap)
	player.bus=&"AstraBankQA"
	player.volume_db=-2.
	await wait_for(.1)
	pcm.clear()
	var samples := PackedVector2Array()
	var clip_seam_reports := {}
	for name in NAMES:
		var stream := load(BASE+name+".ogg") as AudioStreamOggVorbis
		if stream==null:
			bad.append(name+":missing_or_invalid_stream")
			continue
		stream=stream.duplicate() as AudioStreamOggVorbis
		stream.loop=name in LOOPS
		cap.clear_buffer()
		pcm.clear()
		player.stream=stream
		player.play()
		await wait_for(.92 if stream.get_length()>.92 else stream.get_length()+.12)
		var signal_info := stats()
		out[name]=signal_info
		if signal_info.rms<.001 or signal_info.peak>.94:bad.append(name+":silent_or_clip")
		samples.append_array(pcm)
		if stream.loop:
			pcm.clear()
			cap.clear_buffer()
			player.seek(maxf(0.,stream.get_length()-.20))
			await wait_for(.43)
			var seam := stats()
			clip_seam_reports[name]=seam
			if seam.rms<.001 or not player.playing:bad.append(name+":not_audible_after_loop")
		player.stop()
		pcm.clear()
		await wait_for(.16)
		samples.append_array(pcm)
	pcm=samples
	if not save():bad.append("wav_export_failed")
	var report := {"audition":"isolated native Godot mixer, not driving or hardware capture","clips":out,"loop_wrap":clip_seam_reports,"failures":bad}
	if not dir.is_empty():
		var path := FileAccess.open(dir+"/godot-bank-qa.json",FileAccess.WRITE)
		path.store_string(JSON.stringify(report,"  "))
		path.close()
	player.stop()
	player.stream=null
	await wait_for(.08)
	player.queue_free()
	await process_frame
	AudioServer.remove_bus(bus)
	print("Astra bank: ",out.size(),"/",NAMES.size()," decoded, ",clip_seam_reports.size(),"/",LOOPS.size()," loop wraps, errors ",bad)
	quit(0 if bad.is_empty() else 1)
