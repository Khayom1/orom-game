extends SceneTree
## Synthetic acoustic path. This is not a handset acoustics measurement.
const Echo=preload("res://game/yozgand/district_voice_echo.gd")
const PCM=preload("res://game/yozgand/district_voice_pcm.gd")
var bad:=0
var total:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	total+=1
	if not ok:bad+=1;printerr("OROM_ECHO_FAIL ",label)
func rms(a:PackedFloat32Array,b:PackedFloat32Array)->float:
	var sum:=0.
	for k in a.size():sum+=pow(a[k]-b[k],2.)
	return sqrt(sum/maxi(1,a.size()))
func random_voice(frames:int,seed_id:int)->PackedFloat32Array:
	var rng:=RandomNumberGenerator.new();rng.seed=seed_id
	var low:=0.
	var a:=PackedFloat32Array();a.resize(frames)
	for i in frames:
		low+=.36*(rng.randf_range(-1.,1.)-low)
		var env:=.45+.55*pow(.5+.5*sin(TAU*3.2*i/16000.),2.)
		a[i]=low*env*.67
	return a
func simulate(rate_case:int,talk:bool)->Dictionary:
	var length:=25000
	var far:=random_voice(length,4331)
	var local:=random_voice(length,51347)
	var dsp:=Echo.new();dsp.reset()
	var expected_lag:=792 if rate_case==0 else 1568
	var raw_energy:=0.;var clean_energy:=0.;var desired_n:=0
	for offset in range(0,length-320,320):
		var in_frame:=PackedFloat32Array();in_frame.resize(320)
		var desired:=PackedFloat32Array();desired.resize(320)
		var lag:=expected_lag+(28 if rate_case==1 and offset>=11000 else 0)
		for k in 320:
			var i:=offset+k
			dsp.append_sample(far[i])
			if talk and offset>=9600:desired[k]=local[i]*.60
			in_frame[k]=(far[i-lag]*.66 if i>=lag else 0.)+desired[k]
			if rate_case==1 and i>=lag+48:in_frame[k]+=far[i-lag-48]*.08
		var out:=dsp.condition(in_frame)
		if offset>=14000:
			raw_energy+=pow(rms(in_frame,desired),2.)
			clean_energy+=pow(rms(out,desired),2.)
			desired_n+=1
	var attenuation:=10.*log(raw_energy/maxf(1.e-9,clean_energy))/log(10.)
	return {"echo_db_removed":attenuation,"matches":dsp.matches,"n":desired_n}
func _run()->void:
	for index in [0,1]:
		for double_talk:bool in [false,true]:
			var met:=simulate(index,double_talk)
			print("OROM_ECHO_SYNTH path=",index," double_talk=",double_talk," ",met)
			check(met.echo_db_removed>10.0 and met.matches>=24,"speaker echo reduced while preserving independent talk")
	var blank:=Echo.new();blank.reset()
	var voice:=random_voice(320,41)
	check(rms(blank.condition(voice),voice)<.000001,"no output reference means no unrelated speech suppression")
	var saturated:=PackedFloat32Array();saturated.resize(320);saturated.fill(1.0)
	var limited:=blank.condition(saturated)
	check(limited[120]<=.781 and limited[120]>=.77,"outgoing headroom prevents hard clipping")
	var combined:=Echo.bus()
	var idx:=AudioServer.get_bus_index(combined)
	check(idx>0 and AudioServer.get_bus_send(idx)==&"Master" and AudioServer.get_bus_effect_count(idx)==3,"single lawful reference path with headroom, limiter and PCM tap")
	check(Echo.bus()==combined and AudioServer.get_bus_effect_count(idx)==3,"opening another voice source cannot create duplicate tap")
	var pcm:=PCM.new()
	var raw:=PackedByteArray();raw.resize(PCM.BYTES)
	check(pcm.queue_packet(11,raw) and not pcm.queue_packet(11,raw),"voice packet accepted once")
	pcm.clear_receiver(false)
	check(not pcm.queue_packet(11,raw) and pcm.queue_packet(12,raw),"same datagram ignored across sleep/idle queue reprime")
	pcm.clear_receiver()
	check(pcm.queue_packet(1,raw),"fresh call or permission epoch uses a fresh sequence space")
	pcm._last_good.resize(320);pcm._last_good.fill(Vector2(.6,.6));pcm._last_sample=Vector2(.6,.6)
	var bridge:=pcm._fade_gap(96,80)
	check(bridge.size()==96 and bridge[-1]==Vector2.ZERO and bridge[79]==Vector2.ZERO,"render-starved continuity bridge is at most 6ms and doesn't replay a full word fragment")
	print("OROM_ECHO_NATIVE ",total-bad,"/",total)
	quit(1 if bad else 0)
