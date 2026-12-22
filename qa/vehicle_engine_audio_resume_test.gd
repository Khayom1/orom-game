extends SceneTree
const Sound = preload("res://game/yozgand/district_vehicle_sound.gd")
class Car extends RigidBody3D:
	var running = true
	var solo_ceramic_contacts = false
	func take_vehicle_audio_hit() -> Dictionary: return {}
	func get_vehicle_audio_state() -> Dictionary: return {"engine": running, "rpm": 1600.0}
func _initialize() -> void:
	test.call_deferred()
func test() -> void:
	var car := Car.new()
	root.add_child(car)
	var audio := Sound.new()
	car.add_child(audio)
	audio.setup(car, Callable())
	audio.boarded(0, Vector3.ZERO)
	audio.set_process(false)
	audio._process(.016)
	var checks := [audio._fired.get("engine_start", 0) == 1]
	audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	audio._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	audio._process(.016)
	checks.append(audio._fired.get("engine_start", 0) == 1 and audio._engine_live)
	audio.set_enabled(false)
	audio.set_enabled(true)
	audio.set_process(false)
	audio._process(.016)
	checks.append(audio._fired.get("engine_start", 0) == 1)
	car.running = false
	audio._process(.016)
	car.running = true
	audio._process(.016)
	checks.append(audio._fired.get("engine_start", 0) == 2)
	print("ENGINE_IGNITION ", checks, " starts=", audio._fired.get("engine_start", 0))
	car.queue_free()
	await process_frame
	quit(1 if checks.has(false) else 0)
