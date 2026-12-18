extends SceneTree
## Exact distance-only voice through the stock house mesh, engine and mixer.
const Model = preload("res://game/yozgand/district_proximity_acoustics.gd")
const House = preload("res://assets/panj_housing/H01/house.tscn")
var checks:=0
var failures:=0
var world:Node3D
var cam:Camera3D
var speaker:AudioStreamPlayer3D
var a:Node
var probe:AudioEffectCapture
func _initialize()->void:test.call_deferred()
func ok(value:bool,label:String)->void:
	checks+=1
	if not value:failures+=1;printerr("PROX_FAIL ",label)
	else:print("PROX_PASS ",label)
func time(s:float)->void:await create_timer(s,true,false,true).timeout
func pair(from:Vector3,to:Vector3)->Dictionary:return a.sample(world,from,to,[])
func sound()->AudioStreamWAV:
	var w:=AudioStreamWAV.new();w.mix_rate=16000;w.format=AudioStreamWAV.FORMAT_16_BITS
	w.loop_mode=AudioStreamWAV.LOOP_FORWARD;w.loop_end=16000
	var bytes:=PackedByteArray();bytes.resize(32000)
	for i in 16000:
		var t:=float(i)/16000.
		bytes.encode_s16(i*2,roundi(8000.*(sin(TAU*400*t)+sin(TAU*3600*t))))
	w.data=bytes
	return w
func measure(from:Vector3,to:Vector3)->Dictionary:
	var p:=pair(from,to)
	cam.global_position=from
	a.apply_voice(speaker,p,to)
	await time(.32)
	probe.clear_buffer()
	var left:=0.;var right:=0.;var low:=0.;var high:=0.;var total:=0
	var end:=Time.get_ticks_msec()+440
	var rate:=AudioServer.get_mix_rate()
	while Time.get_ticks_msec()<end:
		await time(.025)
		var n:=probe.get_frames_available()
		if n<=0:continue
		var buf:=probe.get_buffer(n)
		var f1:=Vector2.ZERO;var f2:=Vector2.ZERO
		for i in buf.size():
			var frame:=buf[i];var v:float=(frame.x+frame.y)*.5
			left+=frame.x*frame.x;right+=frame.y*frame.y
			var t:float=float(i)/rate
			f1+=Vector2(cos(TAU*400*t),sin(TAU*400*t))*v
			f2+=Vector2(cos(TAU*3600*t),sin(TAU*3600*t))*v
		low+=f1.length();high+=f2.length();total+=buf.size()
	var result:={"rms":sqrt((left+right)/maxi(2,total*2)),"left":left,"right":right,"high_low":high/maxf(.0001,low),"samples":total}
	print("PROX_MIX ",JSON.stringify(result))
	return result
func test()->void:
	world=House.instantiate()
	root.add_child(world)
	cam=Camera3D.new();world.add_child(cam);cam.current=true
	root.audio_listener_enable_3d=true
	a=Model.new();world.add_child(a)
	speaker=AudioStreamPlayer3D.new();world.add_child(speaker)
	for i in 7:await physics_frame
	var listener:=Vector3(45,1.60,45)
	var near:=pair(listener,listener+Vector3.FORWARD)
	var ten:=pair(listener,listener+Vector3.FORWARD*10)
	var twenty:=pair(listener,listener+Vector3.FORWARD*20)
	var far:=pair(listener,listener+Vector3.FORWARD*29)
	ok(absf(near.gain_db+1.)<.05 and absf(ten.gain_db+11.)<.08 and absf(twenty.gain_db+14.01)<.1,"one plain distance gain, no other dimensions")
	ok(not far.audible and far.gain_db<=-79.,"silence beyond the configured range")
	ok(not Model.distance_profile(INF).audible and not Model.distance_profile(NAN).audible,"invalid coordinates never enable voice")
	var inner:=Vector3(0,1.6,4.75);var outer:=Vector3(0,1.6,6.45)
	var entrance:=pair(inner,outer)
	var wall:=pair(inner+Vector3.RIGHT*1.52,outer+Vector3.RIGHT*1.52)
	var outside:=pair(listener,listener+Vector3.RIGHT*1.7)
	ok(entrance.keys().size()==3 and wall.keys().size()==3,"profile contains no acoustic-effect parameters")
	ok(absf(entrance.gain_db-wall.gain_db)<.001 and absf(outside.gain_db-wall.gain_db)<.001,"wall, doorway and outdoors have identical gain at equal distance")
	var fake_car:=StaticBody3D.new()
	fake_car.position=Vector3(0,1.6,5.4)
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(2.0,1.6,2.5)
	shape.shape=box;fake_car.add_child(shape);world.add_child(fake_car)
	for i in 3:await physics_frame
	ok(pair(inner,outer)==entrance,"an intervening car collider does not affect voice")
	fake_car.queue_free()
	for i in 3:await physics_frame
	var start:Dictionary=a.smooth_profile(near,.02)
	var step:Dictionary=a.smooth_profile(ten,.016)
	ok(step.gain_db<start.gain_db and step.gain_db>ten.gain_db,"short level glide only")
	speaker.stream=sound();a.apply_voice(speaker,near,listener+Vector3.FORWARD)
	var bus:=AudioServer.get_bus_index(speaker.bus)
	ok(AudioServer.get_bus_effect_count(bus)==0,"no filter or reverb on the nearby track")
	ok(speaker.panning_strength==0. and speaker.doppler_tracking==AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED and speaker.area_mask==0,"no direction/Doppler/Area3D coloring")
	var safety:=AudioServer.get_bus_index(AudioServer.get_bus_send(bus))
	ok(safety>0 and AudioServer.get_bus_effect_count(safety)>=2,"common echo reference and output ceiling retained")
	probe=AudioEffectCapture.new();probe.buffer_length=.25
	AudioServer.add_bus_effect(bus,probe)
	speaker.play()
	var near_mix:=await measure(listener,listener+Vector3.FORWARD)
	var ten_mix:=await measure(listener,listener+Vector3.FORWARD*10.)
	var open_mix:=await measure(inner,outer)
	var wall_mix:=await measure(inner+Vector3.RIGHT*1.52,outer+Vector3.RIGHT*1.52)
	var outside_mix:=await measure(listener,listener+Vector3.RIGHT*1.7)
	ok(near_mix.rms>.02 and ten_mix.rms>.002 and ten_mix.rms<near_mix.rms*.37,"audible close and gently fades by distance")
	ok(absf(wall_mix.rms/maxf(open_mix.rms,.0001)-1.)<.12 and absf(outside_mix.rms/maxf(open_mix.rms,.0001)-1.)<.12,"comparable actual level at equal distances despite geometry")
	ok(absf(wall_mix.high_low-open_mix.high_low)<.08 and absf(outside_mix.high_low-open_mix.high_low)<.08,"two-tone spectrum unchanged by wall or building")
	ok(near_mix.samples>4000 and absf(near_mix.left/near_mix.right-1.)<.03,"actual mixer is balanced and unpanned")
	world.queue_free()
	for i in 12:await process_frame
	print("OROM_PLAIN_NEARBY ",checks-failures,"/",checks)
	quit(int(failures>0))
