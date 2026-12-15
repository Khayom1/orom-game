extends SceneTree
## Forced stalls verify the clock contract; they are not a performance benchmark.
const MainScene = preload("res://game/main.tscn")
var checks: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))

func _run() -> void:
	var game = MainScene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.set_process(false)
	# The real scene initializes normally. Disable persistence for lifecycle checks.
	game.smoke_test = true
	if game.life != null:
		game.life.save_enabled = false
	# Timing is independent of sound. Release looping playback before forcing
	# main-thread stalls, and let the dummy mixer drain during the startup frames.
	if game.soundscape != null:
		game.soundscape.enabled = false
		for output in game.soundscape.find_children("*", "AudioStreamPlayer", true, false):
			output.stop()
			output.stream = null
	if not game.initialized or not game.has_method("_record_frame_interval") or not game.has_method("_reset_frame_sampling"):
		check("actual scene exposes timing contract", false)
		await _finish(game)
		return
	await physics_frame
	await process_frame
	game._reset_frame_sampling(true)
	var first: float = game._record_frame_interval()
	check("first foreground frame primes without a fabricated interval", first == 0.0 and game.frame_sample_time_usec > 0 and game.frame_samples.is_empty())

	OS.delay_msec(850)
	var stalled_seconds: float = game._record_frame_interval()
	var info: Dictionary = game.diagnostics()
	check("850ms foreground stall survives the simulation delta cap", stalled_seconds >= 0.8 and game.frame_samples.size() == 1 and float(info.frame_p95_ms) >= 800.0 and info.get("frame_timing_source") == "monotonic_process_interval" and int(info.get("frame_sample_count", 0)) == 1, {"observed_interval_ms": stalled_seconds * 1000.0, "p95_ms": info.frame_p95_ms})

	game.diagnostics_clock = 0.4
	game.sample_clock = 4.0
	game.notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	OS.delay_msec(80)
	var inactive_seconds: float = game._record_frame_interval()
	check("pause clears samples and cadence while ignoring background time", inactive_seconds == 0.0 and not game.frame_sampling_active and game.frame_sample_time_usec == 0 and game.frame_samples.is_empty() and game.diagnostics_clock == 0.0 and game.sample_clock == 0.0)

	OS.delay_msec(80)
	game.notification(MainLoop.NOTIFICATION_APPLICATION_RESUMED)
	var resumed_first: float = game._record_frame_interval()
	check("resume primes a new window without importing the pause gap", resumed_first == 0.0 and game.frame_sampling_active and game.frame_sample_time_usec > 0 and game.frame_samples.is_empty())

	var resumed_at: int = game.frame_sample_time_usec
	OS.delay_msec(35)
	var resumed_seconds: float = game._record_frame_interval()
	var expected_ms := float(game.frame_sample_time_usec - resumed_at) / 1000.0
	info = game.diagnostics()
	check("next resumed frame records only its actual monotonic interval", resumed_seconds >= 0.02 and game.frame_samples.size() == 1 and absf(resumed_seconds * 1000.0 - expected_ms) < 0.001 and absf(float(info.frame_p95_ms) - expected_ms) < 0.001, {"observed_interval_ms": resumed_seconds * 1000.0, "p95_ms": info.frame_p95_ms})
	# The two OS blockers can arrive/release in either order. Keep the original
	# five timing assertions above; a partial release is still background time.
	var sequences:Array=[
		[MainLoop.NOTIFICATION_APPLICATION_PAUSED,MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT,MainLoop.NOTIFICATION_APPLICATION_RESUMED,MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN],
		[MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT,MainLoop.NOTIFICATION_APPLICATION_PAUSED,MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN,MainLoop.NOTIFICATION_APPLICATION_RESUMED]]
	for index in sequences.size():
		var sequence:Array=sequences[index]
		for event:int in sequence.slice(0,3):game.notification(event)
		OS.delay_msec(35)
		check("partial lifecycle release still excludes background time "+str(index),not game.frame_sampling_active and game._record_frame_interval()==0.0 and game.frame_sample_time_usec==0 and game.frame_samples.is_empty())
		game.notification(int(sequence[3]))
		check("both lifecycle states release to a fresh foreground window "+str(index),game.frame_sampling_active and game._record_frame_interval()==0.0 and game.frame_sample_time_usec>0)
		var primed:int=game.frame_sample_time_usec
		game.notification(int(sequence[3]))
		OS.delay_msec(20)
		var repeated:float=game._record_frame_interval()
		check("duplicate release does not discard a real foreground interval "+str(index),repeated>=.015 and game.frame_samples.size()==1 and game.frame_sample_time_usec>primed)
	await _finish(game)

func _finish(game: Node) -> void:
	var passed := true
	for entry in checks:
		passed = passed and bool(entry.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var report := FileAccess.open("res://build/frame-timing.json", FileAccess.WRITE)
	if report == null:
		push_error("Cannot write frame timing regression report")
		passed = false
	else:
		report.store_string(JSON.stringify({"passed": passed, "checks": checks, "engine": Engine.get_version_info().string, "scope": "Real monotonic clock and production Main scene; intentional OS stalls and lifecycle notifications", "physical_device_performance_verified": false, "performance_benchmark": false}, "\t"))
		report.close()
	if passed:
		print("OROM_FRAME_TIMING_OK: monotonic foreground intervals, stalls retained, pause gaps excluded")
	game.queue_free()
	await process_frame
	quit(0 if passed else 1)
