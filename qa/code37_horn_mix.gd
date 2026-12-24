extends SceneTree
## Actual AudioServer mixer capture of the existing horn clip; no microphone.
const S=preload("res://game/yozgand/district_vehicle_sound.gd")
class FixtureCar extends RigidBody3D:
	var model_key:="bmw_m5_cs"
	func take_vehicle_audio_hit()->Dictionary:return {}
	func get_vehicle_audio_state()->Dictionary:return {}
var sound:S
var horn:AudioStreamPlayer3D
var cap:=AudioEffectCapture.new()
var pcm:=PackedVector2Array()
func _initialize()->void:run.call_deferred()
func wait_for(seconds:float,capture:bool=false)->void:
	var end:=Time.get_ticks_usec()+roundi(seconds*1000000.)
	while Time.get_ticks_usec()<end:
		await process_frame
		var n:=cap.get_frames_available()
		if n>0:
			var b:=cap.get_buffer(n)
			if capture:pcm.append_array(b)
func stats()->Dictionary:
	var sum:=0.
	var peak:=0.
	var first:=-1
	var last:=-1
	for i in pcm.size():
		var f:Vector2=pcm[i]
		var q:=maxf(absf(f.x),absf(f.y))
		peak=maxf(peak,q)
		sum+=(f.x*f.x+f.y*f.y)*.5
		if q>.0003:
			if first<0:first=i
			last=i
	return {"frames":pcm.size(),"peak":peak,"rms":sqrt(sum/maxi(pcm.size(),1)),"audible_frames":0 if first<0 else last-first+1,"first":first,"last":last}
func run()->void:
	Engine.max_fps=120
	var car:=FixtureCar.new();car.freeze=true;root.add_child(car)
	sound=S.new();car.add_child(sound)
	sound.setup(car,func(_p:Vector3)->StringName:return &"paving")
	horn=sound.get_node("HornEmitter")
	var listener:=Camera3D.new();root.add_child(listener)
	listener.position=Vector3(0.,.40,1.5);listener.make_current()
	root.audio_listener_enable_3d=true
	var idx:=AudioServer.bus_count
	AudioServer.add_bus(idx);AudioServer.set_bus_name(idx,"RecordedHornQA")
	AudioServer.add_bus_effect(idx,cap)
	horn.bus=&"RecordedHornQA"
	sound.boarded(0,car.global_position)
	await wait_for(.15)
	var result:=[]
	for storm:bool in [false,true]:
		pcm.clear();cap.clear_buffer()
		sound.horn();sound.horn()
		await wait_for(.09,true)
		var playback:=horn.get_stream_playback() if horn.has_stream_playback() else null
		if storm:
			for i in 15:
				sound._play("impact_metal",Vector3(i,0.,-3.),-28.,1.1)
		var intact:bool=playback!=null and horn.has_stream_playback() and horn.get_stream_playback()==playback
		await wait_for(.45,true)
		var report:=stats()
		report["native_playback_intact"]=intact
		report["completed"]=not horn.playing
		result.append(report)
		await wait_for(.2)
	var base:Dictionary=result[0]
	var stress:Dictionary=result[1]
	var pass_ok:bool=true
	for r:Dictionary in result:
		pass_ok=pass_ok and r.peak>.02 and r.peak<.8 and r.rms>.005 and r.audible_frames>AudioServer.get_mix_rate()*.20 and r.audible_frames<AudioServer.get_mix_rate()*.39 and r.native_playback_intact and r.completed
	pass_ok=pass_ok and absf(base.peak-stress.peak)<.001 and absi(base.audible_frames-stress.audible_frames)<AudioServer.get_mix_rate()*.015 and sound.diagnostic().events.get("horn",0)==2
	print("CODE37_HORN_ACTUAL_MIX ",JSON.stringify({"mix_rate":AudioServer.get_mix_rate(),"driver":AudioServer.get_driver_name(),"base":base,"contact_storm":stress,"passed":pass_ok}))
	sound.set_enabled(false);car.queue_free();await process_frame
	AudioServer.remove_bus(idx);listener.queue_free();await process_frame
	quit(0 if pass_ok else 1)
