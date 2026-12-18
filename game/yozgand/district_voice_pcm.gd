extends RefCounted
## Short fixed-rate PCM packets, bounded capture/backlog and one shared
## playout clock for phone and positional voice. No audio is stored to disk.
const RATE:=16000
const SAMPLES:=320
const BYTES:=SAMPLES*2
const MAX_QUEUE:=8
const MAX_CAPTURE_PACKETS:=5
const MAX_AGE_MS:=145
const AUDIO_BUFFER_SEC:=.160
var _direct:=false
var _first_input_ms:=0
var _input_expiry:=false
var _dc_in:=0.
var _dc_out:=0.
var _low:=0.
var _room:Dictionary={}
var _next:=-1
var _highest:=-1
var _since:=-1
var _last_ms:=-1
var _started:=false
var _ring_capacity:=0
var _last_sample:=Vector2.ZERO
var _last_good:=PackedVector2Array()
var _last_pump_us:=0
var _lost:=0
var _frame_sec:=.0167
var _slow:=false
var _queued_at_tick:=0
var _mix_burst:=0.
var max_buffered_frames:=0
var latest_delay_msec:=0
var accepted_frames:=0
var rendered_gain:=.8

func start_device()->bool:
	_first_input_ms=Time.get_ticks_msec()
	_input_expiry=false
	reset_filter()
	_direct=OS.get_name()=="Android" and AudioServer.set_input_device_active(true)==OK
	if _direct:
		var old:=AudioServer.get_input_frames_available()
		if old>0:AudioServer.get_input_frames(old)
	return _direct

func reset_filter()->void:
	_dc_in=0.;_dc_out=0.;_low=0.

func stop_device()->void:
	if _direct:AudioServer.set_input_device_active(false)
	_direct=false;_input_expiry=false

func fallback_needed()->bool:
	if not _direct or not _input_expiry:return false
	AudioServer.set_input_device_active(false)
	_direct=false;_input_expiry=false
	return true

func _available(effect:AudioEffectCapture)->int:
	return AudioServer.get_input_frames_available() if _direct else effect.get_frames_available() if effect!=null else 0

func _read(effect:AudioEffectCapture,n:int)->PackedVector2Array:
	return AudioServer.get_input_frames(n) if _direct else effect.get_buffer(n) if effect!=null else PackedVector2Array()

func captured_packets(effect:AudioEffectCapture)->Array[PackedByteArray]:
	var out:Array[PackedByteArray]=[]
	var rate:=AudioServer.get_input_mix_rate() if _direct else AudioServer.get_mix_rate()
	if rate<8000 or not is_finite(rate):return out
	var count:=roundi(rate*.02)
	var ready:=_available(effect)
	# Quiet samples are not input failure. Fallback only if Android's
	# direct path never delivers frames, or stalls for a full second.
	if _direct:
		if ready>0:_first_input_ms=Time.get_ticks_msec()
		elif Time.get_ticks_msec()-_first_input_ms>1100:_input_expiry=true
	# Preserve speech at 20–60 FPS. Following a genuine long stall,
	# discard only oldest capture instead of replaying old conversation.
	if ready>count*7:
		var discard:=(floori(float(ready)/count)-MAX_CAPTURE_PACKETS)*count
		_read(effect,discard)
		ready-=discard
	for _i in mini(MAX_CAPTURE_PACKETS,floori(float(ready)/count)):
		var frames:=_read(effect,count)
		if frames.size()!=count:break
		out.append(_encode(frames,rate))
	return out

func _encode(frames:PackedVector2Array,rate:float)->PackedByteArray:
	var data:=PackedByteArray();data.resize(BYTES)
	var ratio:=float(frames.size())/SAMPLES
	var alpha_hp:=exp(-TAU*74.0/rate)
	var alpha_lp:=1.0-exp(-TAU*6200.0/rate)
	for i in SAMPLES:
		var first:=mini(floori(i*ratio),frames.size()-1)
		var end:=mini(maxi(first+1,floori((i+1)*ratio)),frames.size())
		var sum:=0.
		for j in range(first,end):
			var v:=frames[j]
			var mono:float=(v.x+v.y)*.5
			# Avoid cancelling speech from wired inputs with opposite polarity.
			if v.x*v.y<0. and absf(mono)<absf(v.x-v.y)*.12:mono=v.x
			_dc_out=mono-_dc_in+alpha_hp*_dc_out;_dc_in=mono
			_low+=alpha_lp*(_dc_out-_low)
			sum+=_low
		data.encode_s16(i*2,roundi(clampf(sum/(end-first),-1.0,1.0)*32767.0))
	return data

static func generator()->AudioStreamGenerator:
	var g:=AudioStreamGenerator.new()
	g.mix_rate_mode=AudioStreamGenerator.MIX_RATE_CUSTOM
	g.mix_rate=RATE
	g.buffer_length=AUDIO_BUFFER_SEC
	return g

func start_receiver(play:AudioStreamGeneratorPlayback)->void:
	_ring_capacity=play.get_frames_available()
	max_buffered_frames=0;latest_delay_msec=0;accepted_frames=0
	clear_receiver()

func clear_receiver()->void:
	_room.clear();_next=-1;_highest=-1;_last_ms=-1;_since=-1
	_started=false;_lost=0;_last_sample=Vector2.ZERO;_last_good.clear()
	_queued_at_tick=0
	_mix_burst=0.

func queue_packet(seq:int,data:PackedByteArray)->bool:
	if seq<=0 or data.size()!=BYTES or _room.has(seq):return false
	var now:=Time.get_ticks_msec()
	# Large jumps move to live edge instead of playing long stale speech.
	if _last_ms>=0 and (now-_last_ms>MAX_AGE_MS or seq>_highest+MAX_QUEUE):clear_receiver()
	if _started and seq<_next:return false
	if _room.size()>=MAX_QUEUE:
		var oldest:=int(_room.keys().min())
		if seq<=oldest:return false
		_room.erase(oldest)
		_next=maxi(oldest+1,_next)
	if _next<0 or (not _started and seq<_next):
		_next=seq
		_since=now
	_room[seq]=[data,now]
	_highest=maxi(_highest,seq)
	_last_ms=now
	return true

func pump(play:AudioStreamGeneratorPlayback, delta:float)->void:
	if play==null:return
	var now_us:=Time.get_ticks_usec()
	var wall_frame:=float(now_us-_last_pump_us)/1000000. if _last_pump_us>0 else delta
	_last_pump_us=now_us
	_frame_sec=lerpf(_frame_sec,clampf(maxf(delta,wall_frame),.006,.065),.22)
	if _next<0:return
	var now:=Time.get_ticks_msec()
	if now-_last_ms>MAX_AGE_MS:clear_receiver();return
	while _next<=_highest and _room.has(_next) and now-int(_room[_next][1])>MAX_AGE_MS:
		_room.erase(_next);_next+=1
	var prebuffer:=2
	var slow_clock:=_frame_sec>.033 if not _slow else _frame_sec>.028
	if slow_clock!=_slow:
		_slow=slow_clock
		if _slow:
			# Give the network queue a one-time chance to build headroom when
			# the renderer changes from fast to sustained slow frames.
			_started=false;_since=now
	if _slow:prebuffer=6
	if not _started:
		if _room.is_empty() or (_room.size()<prebuffer and now-_since<(126 if _slow else 36)):return
		_started=true
	var free_before:=play.get_frames_available()
	var before:=maxi(0,_ring_capacity-free_before)
	_mix_burst=maxf(_mix_burst*.91,float(maxi(0,_queued_at_tick-before)))
	# Real or dummy audio drivers can consume several mix blocks in one
	# render tick. Account for observed drain, never nominal ring "free".
	var floor_frames:=1760 if _slow else 640
	var cap_frames:=2400 if _slow else 1280
	var clock_need:=RATE*(_frame_sec*1.28+.023)
	var target:=clampi(roundi(maxf(clock_need,_mix_burst+240.)),floor_frames,cap_frames)
	for _k in (7 if _slow else 5):
		var free:=play.get_frames_available()
		var buffered:=maxi(0,_ring_capacity-free)
		if free<SAMPLES or buffered>=target:break
		var packet:Array=_room.get(_next,[])
		if packet.is_empty():
			if buffered>=target-SAMPLES or _last_good.is_empty() or _lost>=2 or now-_last_ms>105:break
		else:
			latest_delay_msec=now-int(packet[1])
		var frames:=_decode(packet[0] as PackedByteArray) if not packet.is_empty() else _conceal()
		if not play.push_buffer(frames):break
		if not packet.is_empty():accepted_frames+=SAMPLES
		_room.erase(_next)
		# Speculative concealment beyond the latest network sequence
		# does not consume an incoming packet that can still arrive.
		if _next<=_highest:_next+=1
		max_buffered_frames=maxi(max_buffered_frames,buffered+SAMPLES)
	_queued_at_tick=maxi(0,_ring_capacity-play.get_frames_available())

func _decode(data:PackedByteArray)->PackedVector2Array:
	var frames:=PackedVector2Array();frames.resize(SAMPLES)
	for i in SAMPLES:
		var a:=float(data.decode_s16(i*2))*(rendered_gain/32768.0)
		var value:=Vector2(a,a)
		if _lost>0 and i<24:value=_last_sample.lerp(value,(i+1)/24.0)
		frames[i]=value
	_lost=0;_last_sample=frames[-1];_last_good=frames
	return frames

func _conceal()->PackedVector2Array:
	var frames:=PackedVector2Array();frames.resize(SAMPLES)
	var from_gain:=.92 if _lost==0 else .53
	var to_gain:=.53 if _lost==0 else .22
	for i in SAMPLES:
		var value:=_last_good[i]*lerpf(from_gain,to_gain,float(i)/SAMPLES)
		frames[i]=_last_sample.lerp(value,(i+1)/32.0) if i<32 else value
	_lost+=1;_last_sample=frames[-1]
	return frames

static func peak(data:PackedByteArray)->int:
	var result:=0
	for i in range(0,data.size(),2):result=maxi(result,absi(data.decode_s16(i)))
	return result
