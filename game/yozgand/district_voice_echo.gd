extends RefCounted
## VoIP speaker echo mitigation using the actual post-spatial voice mix.
## No microphones are opened here. References stay in RAM (about 0.5 s).
const BUS:=&"OromVoiceDevice"
const RATE:=16000
const RING:=8192
const MASK:=RING-1
const MAX_LAG:=4096
const MAX_COEFF:=1.35
static var _effect:AudioEffectCapture
var _ref:=PackedFloat32Array()
var _write:=0
var _reference_energy:=0.
var _phase:=0.
var _ref_prev:=0.
var _delay:=-1
var _gain:=0.
var _last_gain:=0.
var _frames:=0
var _bad:=0
var _input_gain:=1.0
var matches:=0

static func bus()->StringName:
	var idx:=AudioServer.get_bus_index(BUS)
	if idx<0:
		# Godot allows sends only to an earlier bus. Creating this below
		# voice source slots keeps all sends one-way, never back into a mic.
		AudioServer.add_bus(1)
		idx=AudioServer.get_bus_index(BUS)
		if idx<0:
			idx=1
			AudioServer.set_bus_name(idx,BUS)
		AudioServer.set_bus_send(idx,&"Master")
		var trim:=AudioEffectAmplify.new()
		trim.volume_db=-4.5
		AudioServer.add_bus_effect(idx,trim)
		var limit:=AudioEffectLimiter.new()
		limit.ceiling_db=-4.0
		limit.threshold_db=-6.0
		limit.soft_clip_db=1.0
		AudioServer.add_bus_effect(idx,limit)
		_effect=null
	if _effect==null:
		_effect=AudioEffectCapture.new()
		_effect.buffer_length=.22
		AudioServer.add_bus_effect(idx,_effect)
	return BUS

func reset()->void:
	_ref.resize(RING);_ref.fill(0.)
	_write=0;_phase=0.;_ref_prev=0.;_reference_energy=0.
	_delay=-1;_gain=0.;_last_gain=0.
	_frames=0;_bad=0;_input_gain=1.;matches=0
	if _effect!=null:_effect.clear_buffer()

func pull_mixer()->void:
	if _effect==null:return
	var n:=_effect.get_frames_available()
	if n<=0:return
	var rate:=AudioServer.get_mix_rate()
	if rate<8000:return
	var samples:=_effect.get_buffer(n)
	if samples.is_empty():return
	if _ref.is_empty():_ref.resize(RING)
	var ratio:=RATE/rate
	for v:Vector2 in samples:
		var mono:=.5*(v.x+v.y)
		var before:=_phase
		_phase+=ratio
		if _phase>=1.:
			append_sample(lerpf(_ref_prev,mono,(1.-before)/ratio))
			_phase-=1.
		_ref_prev=mono

func append_sample(x:float)->void:
	if _ref.is_empty():_ref.resize(RING)
	var i:=_write&MASK
	var old:=_ref[i]
	_reference_energy=maxf(0.,_reference_energy+x*x-old*old)
	_ref[i]=x
	_write+=1

func reference_samples()->int:return _write

func _fit(mic:PackedFloat32Array, at:int, lag:int, stride:int, mic_energy:float)->Vector2:
	var ref_energy:=0.
	var product:=0.
	var start:=at-lag
	for i in range(0,mic.size(),stride):
		var a:=_ref[(start+i)&MASK]
		ref_energy+=a*a
		product+=a*mic[i]
	if ref_energy<float(mic.size()/stride)*.000007 or mic_energy<.000002:return Vector2.ZERO
	return Vector2(absf(product)/sqrt(ref_energy*mic_energy),clampf(product/ref_energy,-MAX_COEFF,MAX_COEFF))

func condition(mic:PackedFloat32Array, backlog_frames:=0)->PackedFloat32Array:
	if mic.is_empty():return mic
	_frames+=1
	var at:=_write-mic.size()-backlog_frames
	var maximum:=mini(MAX_LAG,at-maxi(0,_write-RING))
	var fit:=Vector2.ZERO
	var selected:=_delay
	if maximum>=80 and _reference_energy>.004:
		var mic_energy:=0.
		for i in range(0,mic.size(),8):mic_energy+=mic[i]*mic[i]
		if _delay>=0 and _delay<=maximum:fit=_fit(mic,at,_delay,8,mic_energy)
		# On trustworthy, stable alignment only refine locally. Reacquire
		# after clock changes or handset movement rather than holding an old echo.
		var candidates:Array[int]=[]
		if _delay>=0 and fit.x>.56:
			for d in range(maxi(0,_delay-24),mini(maximum,_delay+24)+1,4):candidates.append(d)
		elif _delay>=0:
			for d in range(maxi(0,_delay-64),mini(maximum,_delay+64)+1,2):candidates.append(d)
			if _bad>=3 and _frames%4==1:
				for d in range(0,maximum+1,4):candidates.append(d)
		elif _frames%4==1:
			for d in range(0,maximum+1,4):candidates.append(d)
		for d in candidates:
			var candidate:=_fit(mic,at,d,8,mic_energy)
			if candidate.x>fit.x:
				fit=candidate;selected=d
		if selected>=0 and fit.x>.46:
			for d in range(maxi(0,selected-7),mini(maximum,selected+7)+1):
				var candidate:=_fit(mic,at,d,8,mic_energy)
				if candidate.x>fit.x:
					selected=d;fit=candidate
		var stable:=_delay>=0 and absi(selected-_delay)<=64
		if selected>=0 and fit.x >= (.55 if stable else .68):
			_gain=lerpf(_gain,fit.y,.30) if stable else fit.y*.74
			_delay=selected;_bad=0;matches+=1
		elif _delay>=0:
			_bad+=1
			if _bad>2:_gain*=.58
			if _bad>5:_delay=-1
	var subtract:=_delay>=0 and _delay<=maximum
	var moderated:=PackedFloat32Array()
	moderated.resize(mic.size())
	var peak:=0.
	for i in mic.size():
		var scale:=lerpf(_last_gain,_gain,float(i+1)/float(mic.size()))
		var a:=mic[i]-_ref[(at-_delay+i)&MASK]*scale if subtract else mic[i]
		moderated[i]=a
		peak=maxf(peak,absf(a))
	_last_gain=_gain if subtract else 0.
	# Attack immediately on clips; release gradually, without a level gate.
	var wanted:=minf(1.,.78/maxf(peak,.001))
	_input_gain=minf(wanted,lerpf(_input_gain,wanted,.12))
	for i in moderated.size():moderated[i]*=_input_gain
	return moderated
