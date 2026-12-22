extends SceneTree
## Uses the playable scene and its own display path. Jump the clock to selected
## hours so screenshots do not imply a real-time wait or phone performance.
const Scene = preload("res://game/main.tscn")
var game
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.set_process(false)
	game.life.save_enabled = false
	game.controls.hud_visible = false
	await physics_frame
	game.player.yaw = -0.41
	game.player.pitch = -0.108
	game.player.position = Vector3(0,0.86,7.7)
	await create_timer(0.79).timeout
	var placement_ok := true
	for patch in game.nature._patches:
		if not str(patch.name).begins_with("Meadow"): continue
		var batch: MultiMesh = patch.multimesh
		for i in batch.visible_instance_count:
			var at: Vector3 = patch.global_transform * batch.get_instance_transform(i).origin
			placement_ok = placement_ok and at.z > game.Shore.waterline(at.x) + 6.90
	# This time-of-day illustration stages one physically projected mark. Real
	# walk/run/sole contact is exercised by footprints_test/capture separately.
	var stamp_index:int=game.beach.cursor
	placement_ok=placement_ok and game.beach.stamp(Vector3(0,0.42,4.6),0,1)
	placement_ok = placement_ok and game.beach.prints.get_instance_transform(stamp_index).origin.distance_to(game.beach.last_tread.origin)<0.01
	if not placement_ok:
		push_error("Actual MultiMesh buffers disagree with beach placements")
		failures+=1
	for sample in [["dawn",5.98],["sunny",8.5],["front",10.45],["rain",12.54],["after-rain",14.62],["evening",18.27],["night",22.6],["fog",53.68]]:
		game.climate.elapsed_seconds = (sample[1]-game.Climate.START_HOUR)*60.0
		game.clock_seconds = sample[1]*60.0
		game.water_material.set_shader_parameter("clock_seconds",game.clock_seconds)
		game._update_climate(0.0)
		await process_frame
		await process_frame
		await game._capture(sample[0])
		print("OROM_SKY ",sample[0]," ",game.climate.conditions.description)
	game.queue_free()
	await process_frame
	if failures==0: print("OROM_WEATHER_RENDER_OK")
	quit(failures)
