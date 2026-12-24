extends SceneTree
## Native review of the existing recorded horn and actual DistrictSound node.
## Does not generate audio, record the microphone, or claim subjective quality.
const S=preload("res://game/yozgand/district_vehicle_sound.gd")
const HORN_PATH="res://assets/yozgand_astra_audio/horn.ogg"
class FixtureCar extends RigidBody3D:
	var model_key:="bmw_m5_cs"
	func take_vehicle_audio_hit()->Dictionary:return {}
	func get_vehicle_audio_state()->Dictionary:return {}
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("CODE37_HORN_FAIL ",why)

func run()->void:
	var car:=FixtureCar.new()
	car.freeze=true
	root.add_child(car)
	var sound:=S.new()
	car.add_child(sound)
	sound.setup(car,func(_p:Vector3)->StringName:return &"paving")
	sound.start_parked()
	var horn:=sound.get_node_or_null("HornEmitter") as AudioStreamPlayer3D
	if horn==null:
		check(false,"missing actual emitter");quit(1);return
	check(horn.stream is AudioStreamOggVorbis and horn.stream.resource_path==HORN_PATH,"bundled original recorded horn")
	check(horn.stream.get_length()>.25 and horn.stream.get_length()<.34,"original short clip remains unmodified")
	check(is_equal_approx(horn.pitch_scale,S.HORN_PITCH) and is_equal_approx(horn.volume_db,S.HORN_DB),"fixed pitch and gain")
	check(horn.doppler_tracking==AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED and horn.position==S.HORN_OFFSET,"no pitch spikes from a moved pooled emitter")
	sound.horn()
	check(sound.diagnostic().events.is_empty(),"unoccupied car cannot honk")
	sound.boarded(1,car.global_position);sound.horn()
	check(not sound.diagnostic().events.has("horn"),"passenger cannot honk")
	sound.boarded(0,car.global_position)
	sound.horn();sound.horn()
	check(sound.diagnostic().events.get("horn",0)==1,"driver sends one event, even on immediate repeat")
	var original_stream:=horn.stream
	# Exhaust the separate contact pool at different world positions. A horn
	# stays attached to its own emitter and never takes a collision stream.
	for i in 8:
		sound._play("impact_metal",Vector3(i,0.,-3.),-28.,1.1)
	check(not sound._fx.has(horn) and horn.stream==original_stream and horn.position==S.HORN_OFFSET,"contacts cannot replace or move the horn")
	car.position=Vector3(100.,4.,200.);car.rotate_y(1.23)
	check(horn.global_position.distance_to(car.to_global(S.HORN_OFFSET))<.001,"horn follows the chassis, including repositioning")
	sound.set_enabled(false)
	# Native mixer may retire a stopped Vorbis playback asynchronously.
	for _i in 30:
		if not horn.playing and not horn.has_stream_playback():break
		await physics_frame
	check(not horn.playing and not horn.has_stream_playback(),"mute stops the horn with the other vehicle streams")
	sound.horn()
	check(sound.diagnostic().events.get("horn",0)==1,"muted driver cannot emit a fresh event")
	car.queue_free()
	await process_frame
	print("CODE37_RECORDED_HORN ",checks-failures,"/",checks)
	quit(1 if failures else 0)
