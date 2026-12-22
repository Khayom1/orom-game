extends SceneTree
## Captures the actual new utility pickup mixer bus, not the mere presence of OGG files.
## Run without --fixed-fps: the audio backend consumes wall-clock samples.
const Vehicle = preload("res://game/rural_pickup.gd")
var checks: Array[Dictionary] = []
var recorder := AudioEffectRecord.new()
var car: RigidBody3D
var cam: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func record(label: String, seconds: float) -> Dictionary:
	recorder.set_recording_active(true)
	await create_timer(seconds).timeout
	recorder.set_recording_active(false)
	var clip := recorder.get_recording()
	if clip == null: return {"rms":0.0,"peak":0.0,"seconds":0.0,"samples":0}
	var data := clip.data
	var squares := 0.0
	var peak := 0.0
	for index in range(0,data.size()-1,2):
		var sample := float(data.decode_s16(index))/32768.0
		squares += sample*sample
		peak = maxf(peak,absf(sample))
	clip.save_to_wav("res://build/rural-pickup-audio-"+label+".wav")
	return {"rms":sqrt(squares/maxf(1.0,float(data.size())/2.0)),"peak":peak,"seconds":clip.get_length(),"samples":data.size()/2}

func _run() -> void:
	Engine.max_fps = 120
	DirAccess.make_dir_recursive_absolute("res://build")
	AudioServer.add_bus_effect(0,recorder)
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(200,1,200)
	floor_shape.shape = shape
	floor_shape.position.y = -0.5
	ground.add_child(floor_shape)
	world.add_child(ground)
	car = Vehicle.new()
	car.position = Vector3(0,0.7,0)
	world.add_child(car)
	car.allow_unoccupied_input = true
	car.engine_running = true
	cam = Camera3D.new()
	cam.position = Vector3(-1.1,1.2,-1.3)
	world.add_child(cam)
	cam.make_current()
	await create_timer(0.6).timeout
	var idle := await record("idle",0.55)
	check("actual engine mixer emits non-silent samples",idle.rms>0.001 and idle.seconds>0.45,idle)
	var idle_pitch: float = car.engine_sound.pitch_scale
	car.set_drive_input(0.9,0,0)
	await create_timer(0.7).timeout
	var moving := await record("driving",0.65)
	check("driving changes RPM pitch and emits rolling sound",car.engine_sound.pitch_scale>idle_pitch*1.2 and car.tyre_sound.playing and moving.rms>0.001,{"idle_pitch":idle_pitch,"driving_pitch":car.engine_sound.pitch_scale,"speed_mps":car.speed_mps,"mixer":moving})
	car.set_drive_input(0,0,1)
	await create_timer(0.6).timeout
	car.engine_running = false
	await create_timer(0.15).timeout
	car.honk()
	var horn := await record("horn",0.5)
	check("horn reaches the real spatial mixer",horn.rms>0.001,horn)
	car.engine_running = true
	cam.position = Vector3(80,1.5,80)
	await create_timer(0.3).timeout
	var distant := await record("out-of-range",0.4)
	check("spatial max distance actually removes engine from mix",distant.rms<idle.rms*0.02,{"near":idle.rms,"far":distant.rms})
	cam.position = car.global_position+Vector3(-1,1,-1)
	car.audio_enabled = false
	await create_timer(0.2).timeout
	var muted := await record("muted",0.4)
	check("audio disable stops engine and tyre mixer output",muted.rms<idle.rms*0.02 and not car.engine_sound.playing and not car.tyre_sound.playing,muted)
	var all_ok := true
	for item in checks: all_ok = all_ok and item.passed
	var file := FileAccess.open("res://build/rural-pickup-audio.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"audio_driver":AudioServer.get_driver_name(),"scope":"real Godot audio-bus PCM capture, no microphone; not a subjective A35 loudspeaker assessment","checks":checks,"passed":all_ok},"\t"))
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	if all_ok: print("OROM_RURAL_PICKUP_AUDIO_OK: actual mixer, RPM, tyres, horn, spatial attenuation and mute")
	quit(0 if all_ok else 1)
