extends SceneTree
## Uses the production 121 house PackedScene and actual engine physics + stereo mix.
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
	ok(absf(near.gain_db+1.)<.05 and absf(ten.gain_db+21.)<.08 and absf(twenty.gain_db+27.02)<.1,"1 m → 10 m → 20 m: inverse-distance levels")
	ok(not far.audible and a.last_ray_count==0,"no physics work beyond reach")
	var inner:=Vector3(0,1.6,4.75);var outer:=Vector3(0,1.6,6.45)
	var entrance:=pair(inner,outer)
	var inside:=pair(inner,Vector3(0,1.6,3.90))
	var reverse:=pair(outer,inner)
	var wall:=pair(inner+Vector3.RIGHT*1.52,outer+Vector3.RIGHT*1.52)
	var glazed:=pair(inner+Vector3.RIGHT*3.18,outer+Vector3.RIGHT*3.18)
	var partial:=pair(inner+Vector3.RIGHT*.63,outer+Vector3.RIGHT*.63)
	print("PROX_GEOMETRY ",JSON.stringify({"near":near,"10m":ten,"20m":twenty,"inside":inside,"open":entrance,"wall":wall,"pane":glazed,"edge":partial}))
	ok(inside.listener_indoors and inside.source_indoors and inside.occlusion<.1,"fell inside actual H01 floor volume, unobstructed same room")
	ok(entrance.listener_indoors and not entrance.source_indoors and reverse.source_indoors and not reverse.listener_indoors,"two sides of actual village threshold distinguished")
	ok(entrance.occlusion<.05 and wall.occlusion>.98 and wall.cutoff_hz<1050. and entrance.cutoff_hz>6000.,"open H01 door clears sound; masonry gives low-pass")
	ok(wall.gain_db<entrance.gain_db-13. and wall.occlusion>glazed.occlusion and glazed.occlusion>0.6,"wall and authored glazing not identical")
	ok(partial.occlusion>entrance.occlusion and partial.occlusion<wall.occlusion,"door jamb yields partial occlusion, not an on/off switch")
	ok(entrance.wet>reverse.wet and inside.wet>entrance.wet,"indoor listener / outdoor listener produce different short reflections")
	var start:Dictionary=a.smooth_profile(entrance,.016)
	var step:Dictionary=a.smooth_profile(wall,.016)
	ok(step.cutoff_hz<start.cutoff_hz and step.cutoff_hz>wall.cutoff_hz and step.gain_db<start.gain_db and step.gain_db>wall.gain_db,"gain and cutoff glide at threshold")
	# Test a real movable collider in the authentic opening. The original H01
	# scene has an open portal; this test panel is not added to shipped housing.
	var door:=StaticBody3D.new();door.position=Vector3(0,1.52,5.4)
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1.29,2.65,.125);shape.shape=box;door.add_child(shape);world.add_child(door)
	for i in 3:await physics_frame
	var closed:=pair(inner,outer)
	door.queue_free()
	for i in 3:await physics_frame
	ok(closed.occlusion>.98 and pair(inner,outer).occlusion<.05,"physics reacts to a test door closed and removed at the real opening")
	speaker.stream=sound();cam.global_position=listener
	a.apply_voice(speaker,near,listener+Vector3.FORWARD)
	var bus:=AudioServer.get_bus_index(speaker.bus)
	probe=AudioEffectCapture.new();probe.buffer_length=.25
	AudioServer.add_bus_effect(bus,probe)
	speaker.play()
	var near_mix:Dictionary=await measure(listener,listener+Vector3.FORWARD)
	var ten_mix:Dictionary=await measure(listener,listener+Vector3.FORWARD*10.)
	var open_mix:Dictionary=await measure(inner,outer)
	var blocked_mix:Dictionary=await measure(inner+Vector3.RIGHT*1.52,outer+Vector3.RIGHT*1.52)
	var left:Dictionary=await measure(listener,listener+Vector3(-1.4,0,-.55))
	var right:Dictionary=await measure(listener,listener+Vector3(1.4,0,-.55))
	ok(near_mix.samples>4096 and near_mix.rms>.015 and ten_mix.rms>near_mix.rms*.075 and ten_mix.rms<near_mix.rms*.13,"actual 3D mixer at 10 m has about a tenth the 1 m amplitude")
	ok(open_mix.rms>.003 and blocked_mix.rms<open_mix.rms*.32 and blocked_mix.rms>open_mix.rms*.02,"real mixed voice muffled but not magically gone behind masonry")
	ok(open_mix.high_low>.4 and blocked_mix.high_low<open_mix.high_low*.30,"captured 3.6 kHz/400 Hz energy ratio falls behind wall")
	ok(left.left>left.right*1.35 and right.right>right.left*1.35,"actual stereo mix follows speaker on left and right")
	speaker.stop();world.queue_free()
	for i in 4:await process_frame
	print("OROM_PROXIMITY_ACOUSTICS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
