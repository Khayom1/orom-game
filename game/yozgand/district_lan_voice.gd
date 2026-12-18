extends Node
## Local, in-memory phone audio. The microphone bus never reaches the speaker.
## Never put captures in FileAccess, logs, or scene/save data.
signal packet_ready(payload: PackedByteArray)
const RATE := 16000
const SAMPLES := 320 # 20 ms of mono PCM16 little-endian.
const BYTES := SAMPLES*2
const CAPTURE_BUS := &"OromPhoneMic"
const SILENT_BUS := &"OromPhoneSilent"
const VOICE_BUS := &"OromPhoneVoice"
const ANDROID_MIC := "android.permission.RECORD_AUDIO"
var _rx:AudioStreamPlayer
var _tx:AudioStreamPlayer
var _ring:AudioStreamPlayer
var _capture:AudioEffectCapture
var _playback:AudioStreamGeneratorPlayback
var _packets:Dictionary={}
var _next := -1
var _latest := -1
var _last_packet := -1
var _heard := false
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
	_capture.buffer_length=0.12
	AudioServer.add_bus_effect(mic,_capture)
	_find_or_add_bus(VOICE_BUS)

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
	var source:=AudioStreamGenerator.new()
	source.mix_rate=RATE
	source.buffer_length=0.18
	_rx.bus=VOICE_BUS
	_rx.stream=source
	_rx.play()
	_playback=_rx.get_stream_playback() as AudioStreamGeneratorPlayback
	set_process(true)

func stop() -> void:
	_started=false
	_mute_rx=false
	ring("")
	capture(false)
	_reset_incoming()
	if is_instance_valid(_rx):
		_rx.stop()
		_rx.stream=null
	_playback=null
	set_process(false)

func capture(enabled:bool) -> void:
	if _tx==null or not enabled or not _started:
		_capturing=false
		if is_instance_valid(_tx):
			_tx.stop()
			_tx.stream=null
		if _capture!=null:_capture.clear_buffer()
		return
	if _capturing:return
	# Android permission was checked immediately before this allocation.
	# No microphone resource exists in title, Solo, lobby or ringing state.
	_capture.clear_buffer()
	_tx.bus=CAPTURE_BUS
	_tx.stream=_source_override if _source_override!=null else AudioStreamMicrophone.new()
	_tx.play()
	_capturing=true

func receive_mute(muted:bool) -> void:
	_mute_rx=muted
	if muted:_reset_incoming()

func _reset_incoming() -> void:
	_packets.clear()
	_next=-1
	_latest=-1
	_heard=false
	_last_packet=-1
	if _playback!=null:
		# clear_buffer() requires the stream to be stopped on Godot 4.6.
		_rx.stop()
		_playback=null
		if _started:
			_rx.play()
			_playback=_rx.get_stream_playback() as AudioStreamGeneratorPlayback

func receive(seq:int,data:PackedByteArray) -> void:
	if not _started or _mute_rx or data.size()!=BYTES or seq<=_latest:return
	if _packets.size()>=7 or (_next>=0 and seq-_next>14):_reset_incoming()
	_packets[seq]=data
	_latest=seq
	_last_packet=Time.get_ticks_msec()
	if _next<0:_next=seq

func _process(_delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if not _ring_mode.is_empty() and now>=_ring_due:
		_ring.play()
		_ring_due=now+(2100 if _ring_mode=="incoming" else 2900)
	if not _started:return
	if _capturing:_send_captured()
	if _next<0 or _playback==null:return
	if now-_last_packet>240:
		_reset_incoming()
		return
	if not _heard:
		if _packets.size()<3:return
		_heard=true
	for i in 3:
		# Maintain a little synthetic sound-card queue. New packets stay
		# available as jitter slack; stale packets never burst after a stall.
		if _playback.get_frames_available()<roundi(0.13*RATE):break
		var pcm:PackedByteArray=_packets.get(_next,PackedByteArray())
		if pcm.is_empty() and _next>_latest:break
		var frames:=PackedVector2Array()
		frames.resize(SAMPLES)
		if not pcm.is_empty():
			for sample in SAMPLES:
				var a:=float(pcm.decode_s16(sample*2))*(0.8/32768.0)
				frames[sample]=Vector2(a,a)
			_packets.erase(_next)
		_playback.push_buffer(frames)
		_next+=1

func _send_captured() -> void:
	var count:=maxi(1,roundi(AudioServer.get_mix_rate()*0.02))
	var ready:=_capture.get_frames_available()
	if ready>count*4:
		_capture.get_buffer(ready-count*2) # Drop stale capture, not the last live 40 ms.
	var ratio:=float(count)/SAMPLES
	for _i in 2:
		if not _capture.can_get_buffer(count):break
		var input:=_capture.get_buffer(count)
		if input.size()!=count:break
		var data:=PackedByteArray()
		data.resize(BYTES)
		for sample in SAMPLES:
			var first:=mini(int(sample*ratio),count-1)
			var end:=mini(maxi(first+1,int((sample+1)*ratio)),count)
			var mono:=0.0
			for j in range(first,end):mono+=(input[j].x+input[j].y)*0.5
			mono/=float(end-first)
			data.encode_s16(sample*2,roundi(clampf(mono,-1.0,1.0)*32767.0))
		packet_ready.emit(data)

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
