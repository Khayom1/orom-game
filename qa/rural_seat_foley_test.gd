extends SceneTree
## Actual Main. Stage one authored porch seat through the stock planner;
## native walking, final capsule seating and ordinary garden release stay real.
## Other NPC capsules and unrelated Effects emitters are isolated for capture.
const Scene = preload("res://game/main.tscn")
const SIT := &"rural_seat_contact"
const RELEASE := &"rural_seat_release"
const SEAT := "bog_home_02_porch_a"
var results: Array[Dictionary] = []
var game: Node3D
var sound: Node
var capture: AudioEffectCapture

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> bool:
	results.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))
	return ok

func frames(n: int) -> void:
	for tick in n:
		await physics_frame

func emitters(kind: StringName) -> Array[AudioStreamPlayer3D]:
	var outputs: Array[AudioStreamPlayer3D] = []
	for voice: AudioStreamPlayer3D in sound.players:
		if voice.playing and voice.stream != null and voice.stream.resource_name == kind:
			outputs.append(voice)
	return outputs

func _record(label: String) -> Dictionary:
	# Dummy really mixes on the wall clock even while simulation is accelerated.
	var samples := PackedVector2Array()
	var deadline := Time.get_ticks_msec() + 430
	while Time.get_ticks_msec() < deadline:
		var available := capture.get_frames_available()
		if available > 0: samples.append_array(capture.get_buffer(available))
		OS.delay_msec(8)
		await process_frame
	var count := samples.size()
	var left := 0.0
	var right := 0.0
	var peak := 0.0
	var bytes := PackedByteArray()
	bytes.resize(count * 4)
	for i in count:
		left += samples[i].x*samples[i].x
		right += samples[i].y*samples[i].y
		peak = maxf(peak,maxf(absf(samples[i].x),absf(samples[i].y)))
		bytes.encode_s16(i*4,roundi(clampf(samples[i].x,-1,1)*32767.0))
		bytes.encode_s16(i*4+2,roundi(clampf(samples[i].y,-1,1)*32767.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = int(AudioServer.get_mix_rate())
	wave.stereo = true
	wave.data = bytes
	var file := "res://build/seat-foley-"+label+".wav"
	var saved := wave.save_to_wav(file)==OK
	return {"frames":count,"peak":peak,"rms_left":sqrt(left/maxi(count,1)),"rms_right":sqrt(right/maxi(count,1)),"saved":saved,"sha256":FileAccess.get_sha256(file) if saved else ""}

func _pose(actor: CharacterBody3D, seated: bool, max_ticks: int) -> bool:
	for tick in max_ticks:
		if actor.seated==seated and actor.is_on_floor() and (not seated or actor.arrived):
			return true
		capture.clear_buffer()
		await physics_frame
	return false

func _run() -> void:
	root.size = Vector2i(1280,720)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.set_process(false)
	game.frame_sampling_active=false
	game.player.enabled=false
	game.player.set_physics_process(false)
	Engine.max_fps=0
	var life: Node3D=game.rural_life
	life.set_process(false)
	life.apply_conditions({"hour":12.55,"day":0,"rain":0.0,"wind":0.2,"fog":0.0})
	var goal: Dictionary=life.anchors.bogiston.goals[SEAT]
	var seat: Vector3=goal.at
	game.player.position=seat+Vector3(-5,0.02,8)
	game._update_rural_observers()
	var near: Node3D
	for tick in 1400:
		if tick%12==0:
			game._update_rural_observers()
			life._update_near_sites()
		await physics_frame
		near=life.near_sites.get("bogiston")
		if near!=null and near.nav_ready and near.startup_pending.is_empty():break
	if not check("normal Main district loads real floor and near navigation",near!=null and near.nav_ready and near.startup_pending.is_empty()):
		await finish()
		return
	var gardener: CharacterBody3D=life.resident_by_id("bog_said")
	for person in near.humans:
		if person==gardener:continue
		person.set_physics_process(false)
		person.collision_layer=0
		person.collision_mask=0
		near.release_reservation(person)
	var origin:=gardener.position
	if not check("stock family planner accepts the staged real porch seat",life.choose_activity(life.live_record(gardener),near)=="family_time" and near._begin_plan(gardener,"family_time",goal) and not gardener.route.is_empty(),gardener.route.size()):
		await finish()
		return
	life.stepped.disconnect(game._guest_step)
	for row in game.rural_world.door_sound.get_connections():
		game.rural_world.door_sound.disconnect(row.callable)
	sound=game.soundscape
	sound.enabled=true
	var effects:=AudioServer.get_bus_index(&"Effects")
	sound.set_level("Effects",1.0)
	sound.set_level("Nature",0.0)
	sound.set_level("Music",0.0)
	sound.set_level("Voices",0.0)
	capture=AudioEffectCapture.new()
	capture.buffer_length=0.6
	AudioServer.add_bus_effect(effects,capture)
	var camera: Camera3D=game.player.camera
	var speaker_point:=seat+Vector3.UP*0.48
	var distant_ear: Vector3=sound._ear_position()
	# The stock SpringArm moves its direct camera child on every physics tick.
	# Leave the rig untouched and move the actual listener, not its child.
	game.player.position=seat+Vector3(-2.0,0.02,-4.7)
	await frames(3)
	var near_ear: Vector3=sound._ear_position()
	if not check("native camera follows the real player from outside to inside cue radius",root.get_camera_3d()==camera and distant_ear.distance_to(speaker_point)>8.0 and near_ear.distance_to(speaker_point)<6.0,{"far_ear_m":distant_ear.distance_to(speaker_point),"near_ear_m":near_ear.distance_to(speaker_point)}):
		await finish()
		return
	capture.clear_buffer()
	life.set_process(true)
	if not check("gardener sits after actual native walk and reservation",await _pose(gardener,true,1050) and gardener.goal_id==SEAT and gardener.daily_activity=="family_time" and gardener.position.distance_to(origin)>1.0,[gardener.goal_id,gardener.daily_activity,gardener.position,origin,gardener.reservation_id]):
		await finish()
		return
	var contact:=emitters(SIT)
	check("real sit starts one pooled Effects cue at the rural actor",contact.size()==1 and contact[0].global_position.distance_to(gardener.position+Vector3.UP*0.48)<0.025 and contact[0].bus==&"Effects" and contact[0].max_distance==8.0,contact.size())
	var seated:=await _record("contact")
	check("native Effects pressure capture is quiet, unclipped and panned",seated.saved and seated.frames>6000 and seated.peak>0.001 and seated.peak<0.16 and seated.rms_right>seated.rms_left*1.13,seated)
	await frames(110)
	capture.clear_buffer()
	var idle:=await _record("seated-idle")
	check("remaining seated does not repeat the cue",gardener.seated and emitters(SIT).is_empty() and idle.frames>6000 and idle.peak<0.00001,idle)
	life.apply_conditions({"hour":9.2,"day":0,"rain":0.0,"wind":0.2,"fog":0.0})
	# Consume the existing dwell interval with normal logical steps before
	# allowing the next real resident physics tick to pick the garden.
	for tick in 82:life._process(life.STEP)
	if not check("normal garden schedule releases the seat",await _pose(gardener,false,200) and gardener.daily_activity=="garden" and not gardener.route.is_empty() and gardener.reservation_id.is_empty(),[gardener.goal_id,gardener.daily_activity,gardener.plan_until,life.clock_seconds]):
		await finish()
		return
	var release:=emitters(RELEASE)
	check("real rise starts one different anchored Effects cue",release.size()==1 and release[0].global_position.distance_to(gardener.position+Vector3.UP*0.48)<0.055,release.size())
	var standing:=await _record("release")
	check("native release capture is distinct and lighter than contact",standing.saved and standing.frames>6000 and standing.peak>0.0005 and standing.peak<seated.peak and standing.sha256!=seated.sha256,standing)
	capture.clear_buffer()
	# Direct mixer stress controls, not claimed as player actions.
	var old: int=sound.played_effects
	sound.event(SIT,camera.global_position+Vector3(0,0,-9.1))
	var distant:=await _record("far")
	check("beyond 8 m cue is rejected and native far capture remains silent",sound.played_effects==old and distant.frames>6000 and distant.peak<0.00001,distant)
	var at:=camera.global_position+Vector3(0.5,0,-2.0)
	for i in 8:sound.event(SIT,at)
	var accepted:=emitters(SIT).size()
	var before_door: int=sound.played_effects
	sound.event(&"latch",at)
	check("burst uses only two existing slots; normal latch still plays",accepted==2 and sound.players.size()==12 and sound.played_effects==before_door+1,[accepted,sound.players.size()])
	await finish()

func finish() -> void:
	var passed:=results.filter(func(row):return row.passed).size()
	var output:=FileAccess.open("res://build/seat-foley.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"passed":passed,"total":results.size(),"checks":results},"  ")+"\n")
	output.close()
	print("OROM_RURAL_SEAT_FOLEY ",passed,"/",results.size())
	game.queue_free()
	for tick in 20:
		OS.delay_msec(15)
		await process_frame
	quit(0 if passed==results.size() else 1)
