extends SceneTree
## Native dummy-audio fixture; standalone, no scene/population/persistence data.
const Foley=preload("res://game/livestock_bovine_foley.gd")
const BUS:=&"BovineFoleyFixture"
var problems:Array[String]=[]
var checks:=0
var capture:AudioEffectCapture
var world:Node3D
var pool:Node3D
var bus_index:=0
var pcm:Dictionary={}

func _initialize()->void:_run.call_deferred()

func _expect(ok:bool,detail:String)->void:
	checks+=1
	if not ok:problems.append(detail)

func _pcm_read(label:String,seconds:float)->Vector2:
	await create_timer(.075).timeout
	capture.clear_buffer()
	await create_timer(seconds).timeout
	var count:=capture.get_frames_available()
	var peak:=0.0
	var energy:=0.0
	if count>0:
		for frame:Vector2 in capture.get_buffer(count):
			peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
			energy+=frame.length_squared()
	pcm[label]={"frames":count,"peak":peak,"sum_squares":energy}
	return Vector2(count,peak)

func _clip_probe(actor:String,species:StringName,phase:StringName,ground:StringName)->void:
	# Clear prior then start explicit single contact; fixture never generates
	# anonymous cries, simulated animals, or ordinary world inputs.
	await create_timer(.09).timeout
	capture.clear_buffer()
	var outcome:String=pool.emit_contact(actor,species,phase,ground,Vector3(0,0,-2),Vector3.ZERO,0,.8)
	_expect(outcome=="played",actor+" must be admitted: "+outcome)
	await create_timer(.53).timeout
	var count:=capture.get_frames_available()
	var peak:=0.0
	var energy:=0.0
	if count>0:
		for frame:Vector2 in capture.get_buffer(count):
			peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
			energy+=frame.length_squared()
	pcm[actor]={"frames":count,"peak":peak,"sum_squares":energy}
	_expect(count>2000 and peak>.0005 and peak<.16 and energy>0.0,actor+" actual bounded PCM")

func _run()->void:
	Engine.max_fps=60
	world=Node3D.new()
	root.add_child(world)
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	bus_index=AudioServer.get_bus_count()
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus_index,BUS)
	capture=AudioEffectCapture.new()
	capture.buffer_length=1.1
	AudioServer.add_bus_effect(bus_index,capture)
	pool=Foley.new()
	pool.output_bus=BUS
	world.add_child(pool)
	var duplicate:=Foley.new()
	duplicate.output_bus=BUS
	world.add_child(duplicate)
	_expect(pool.diagnostics().voices==4 and duplicate.diagnostics().voices==0,"one bounded emitter pool")
	_expect(pool.emit_contact("far",&"cow",&"hoof",&"soil",Vector3(40,0,0),Vector3.ZERO,0,.8)=="far",
		"far contact not admitted")
	var far:=await _pcm_read("far",.20)
	_expect(far.x>1000 and far.y<.000001,"far actual PCM silent on routed bus")
	AudioServer.set_bus_mute(bus_index,true)
	_expect(pool.emit_contact("muted",&"cow",&"hoof",&"soil",Vector3(0,0,-2),Vector3.ZERO,0,.8)=="muted",
		"muted contact not admitted")
	var mute:=await _pcm_read("muted",.20)
	_expect(mute.y<.000001 and pool.diagnostics().played==0,"muted actual PCM silent or bus produces no frames")
	AudioServer.set_bus_mute(bus_index,false)
	_expect(pool.emit_contact("bad",&"wolf",&"hoof",&"soil",Vector3(0,0,-2),Vector3.ZERO,0,.8)=="invalid",
		"unknown species not substituted")
	_expect(pool.emit_contact("bad",&"cow",&"forage",&"firm",Vector3(0,0,-2),Vector3.ZERO,0,.8)=="invalid",
		"forage phase cannot consume foot data")
	for species:StringName in [&"cow",&"calf"]:
		for ground:StringName in [&"soil",&"firm"]:
			await _clip_probe(str(species)+"_"+str(ground),species,&"hoof",ground)
		await _clip_probe(str(species)+"_forage",species,&"forage",&"none")
	for i in 4:
		_expect(pool.emit_contact("layer%d"%i,&"cow",&"hoof",&"soil",Vector3(0,0,-2),Vector3.ZERO,0,.7)=="played",
			"valid fixed voice reservation")
	_expect(pool.emit_contact("layer0",&"cow",&"hoof",&"soil",Vector3(0,0,-2),Vector3.ZERO,0,.7)=="duplicate",
		"repeat progression does not double count")
	_expect(pool.emit_contact("layer5",&"cow",&"hoof",&"soil",Vector3(0,0,-2),Vector3.ZERO,0,.7)=="full",
		"saturated pool drops new footsteps")
	_expect(pool.diagnostics().peak==4 and pool.diagnostics().cache_records==6,
		"bounded actor voices and six shared samples")
	pool.set_enabled(false)
	var stopped:=await _pcm_read("stopped",.20)
	_expect(stopped.x>1000 and stopped.y<.000001 and pool.diagnostics().active==0,"local disable stops active voices")
	print("OROM_BOVINE_FOLEY ",JSON.stringify({"checks":checks,"problems":problems,"pcm":pcm,
		"pool":pool.diagnostics(),"kind":"standalone dummy audio mixer only"}))
	world.queue_free()
	await process_frame
	AudioServer.remove_bus(bus_index)
	quit(0 if problems.is_empty() else 1)
