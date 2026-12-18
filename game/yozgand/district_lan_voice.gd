extends Node
## Local, in-memory phone audio. The microphone bus never reaches the speaker.
## Never put captures in FileAccess, logs, or scene/save data.
signal packet_ready(payload: PackedByteArray)
const PCM=preload("res://game/yozgand/district_voice_pcm.gd")
const RATE := PCM.RATE
const BYTES := PCM.BYTES
var pcm:=PCM.new()
const CAPTURE_BUS := &"OromPhoneMic"
const SILENT_BUS := &"OromPhoneSilent"
const VOICE_BUS := &"OromPhoneVoice"
const Echo=preload("res://game/yozgand/district_voice_echo.gd")
const ANDROID_MIC := "android.permission.RECORD_AUDIO"
var _rx:AudioStreamPlayer
var _tx:AudioStreamPlayer
var _ring:AudioStreamPlayer
var _capture:AudioEffectCapture
var _playback:AudioStreamGeneratorPlayback
var _mute_rx := false
var _ring_mode := ""
var _ring_due := 0
var _source_override:AudioStream
var _probe:AudioEffectCapture
var _started := false
var _capturing := false

func _ready() -> void:
	_rx=AudioStreamPlayer.new()
	_rx.name="IncomingVoice"
	add_child(_rx)
	_tx=AudioStreamPlayer.new()
	_tx.name="OptInMicrophone"
	add_child(_tx)
	_ring=AudioStreamPlayer.new()
	_ring.name="PhoneApplicationRing"
	_ring.volume_db=-17.0
	add_child(_ring)
	_ring.stream=_tone()
	set_process(false)

func _exit_tree() -> void:
	stop()
	for bus in [CAPTURE_BUS,VOICE_BUS,SILENT_BUS]:
		var i:=AudioServer.get_bus_index(bus)
		if i>0:AudioServer.remove_bus(i)

func _find_or_add_bus(bus:StringName,send:=&"Master") -> int:
	var i:=AudioServer.get_bus_index(bus)
	if i>=0:return i
	AudioServer.add_bus()
	i=AudioServer.bus_count-1
	AudioServer.set_bus_name(i,bus)
	AudioServer.set_bus_send(i,send)
	return i

func _ensure_buses() -> void:
	if _capture!=null:return
	# A muted terminal bus (after the capture effect) ensures no accidental mic
	# leak even with headphones off. The phone speaker never feeds this route.
	# Godot bus sends can only target an earlier index.
	var silent:=_find_or_add_bus(SILENT_BUS)
	AudioServer.set_bus_mute(silent,true)
	var mic:=_find_or_add_bus(CAPTURE_BUS,SILENT_BUS)
	AudioServer.set_bus_send(mic,SILENT_BUS)
	_capture=AudioEffectCapture.new()
	_capture.buffer_length=0.20
	AudioServer.add_bus_effect(mic,_capture)
	var speakers:=Echo.bus()
	_find_or_add_bus(VOICE_BUS,speakers)

func ring(mode:String) -> void:
	if _ring==null:return
	_ring_mode=mode
	_ring_due=0
	_ring.stop()
	set_process(_started or not mode.is_empty())

func _tone() -> AudioStreamWAV:
	var wave:=AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=RATE
	var n:=int(RATE*0.66)
	var pcm:=PackedByteArray()
	pcm.resize(n*2)
	for i in n:
		var t:=float(i)/RATE
		var b:=t if t<0.24 else t-0.33
		var env:=clampf(minf(b,0.23-b)*50.0,0.0,1.0)
		var a:=(sin(TAU*494.0*t)+0.45*sin(TAU*659.0*t))*env
		pcm.encode_s16(i*2,roundi(a*7700.0))
	wave.data=pcm
	return wave

func start() -> void:
	if _started:return
	ring("")
	_ensure_buses()
	_started=true
	_rx.bus=VOICE_BUS
	_restart_output()
	set_process(true)

func _restart_output()->void:
	_rx.stop()
	_playback=null
	pcm.clear_receiver()
	if not _started:
		_rx.stream=null
		return
	_rx.stream=PCM.generator()
	_rx.play()
	_playback=_rx.get_stream_playback() as AudioStreamGeneratorPlayback
	if _playback!=null:pcm.start_receiver(_playback)

func stop() -> void:
	_started=false
	_mute_rx=false
	ring("")
	capture(false)
	if is_instance_valid(_rx):_restart_output()
	set_process(false)

func capture(enabled:bool) -> void:
	if _tx==null or not enabled or not _started:
		_capturing=false
		pcm.stop_device()
		if is_instance_valid(_tx):
			_tx.stop()
			_tx.stream=null
		if _capture!=null:_capture.clear_buffer()
		return
	if _capturing:return
	# Android permission is checked by the LAN controller before capture.
	_capturing=true
	if _source_override!=null or not pcm.start_device():_start_bus_capture()

func _start_bus_capture()->void:
	pcm.reset_filter()
	_capture.clear_buffer()
	_tx.bus=CAPTURE_BUS
	_tx.stream=_source_override if _source_override!=null else AudioStreamMicrophone.new()
	_tx.play()

func receive_mute(muted:bool) -> void:
	_mute_rx=muted
	if muted and _started:_restart_output()

func receive(seq:int,data:PackedByteArray) -> bool:
	return _started and not _mute_rx and pcm.queue_packet(seq,data)

func _process(delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if not _ring_mode.is_empty() and now>=_ring_due:
		_ring.play()
		_ring_due=now+(2100 if _ring_mode=="incoming" else 2900)
	if not _started:return
	if _capturing:
		for data in pcm.captured_packets(_capture):packet_ready.emit(data)
		if pcm.fallback_needed():_start_bus_capture()
	pcm.pump(_playback,delta)

## Not wired to menus, RPCs, settings, logs, or saved state. This enables a
## headless test to feed a distinct oscillator through the production capture
## bus and measure the far end after playback. Android always uses physical mic.
func install_test_input(stream:AudioStream) -> bool:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android" or _started:return false
	_source_override=stream
	return true

func test_output_probe() -> AudioEffectCapture:
	if DisplayServer.get_name()!="headless" or OS.get_name()=="Android":return null
	_ensure_buses()
	if _probe==null:
		_probe=AudioEffectCapture.new()
		_probe.buffer_length=0.22
		AudioServer.add_bus_effect(AudioServer.get_bus_index(VOICE_BUS),_probe)
	return _probe
