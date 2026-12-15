extends SceneTree
## Bounded ordinary main-loop observation. No FPS or GPU claim in headless mode.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var target:="res://build/mobile-quality-turns.jsonl"
var rows:Array[Dictionary]=[]
func _initialize() -> void:_run.call_deferred()
func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mq-turn-output="):target=arg.trim_prefix("--mq-turn-output=")
	var file:=FileAccess.open(target,FileAccess.WRITE)
	if file==null:push_error("Cannot preserve ordinary-turn evidence");quit(9);return
	var boot:=Time.get_ticks_usec()
	game=Scene.instantiate();root.add_child(game)
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.player.position=Vector3(4,game._walk_height(4,114)+.06,114)
	game.player.reset_motion();game.player.yaw=PI
	game.climate.elapsed_seconds=(14.4-8.2)*60;game._update_climate(0)
	game._update_rural_observers()
	file.store_line(JSON.stringify({"header":true,"renderer":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),"engine":Engine.get_version_info(),"ordinary_inspection_false":not game.inspection,"audio_enabled":game.soundscape.enabled,"save_enabled":game.world_save.enabled,"max_fps":Engine.max_fps,"time_scale":Engine.time_scale,"physics_hz":Engine.physics_ticks_per_second,"initialization_ms":float(Time.get_ticks_usec()-boot)/1000,"scope":"20 actual ordinary process turns, source16 gameplay unchanged; native script debugger profiling adds overhead; headless provides no render/presentation/GPU timing"}));file.flush()
	var prior:=Time.get_ticks_usec();var last_physics:=Engine.get_physics_frames();var last_process:=Engine.get_process_frames()
	var deadline:=prior+90000000
	for index in 20:
		await process_frame
		var now:=Time.get_ticks_usec();var physics:=Engine.get_physics_frames();var process:=Engine.get_process_frames()
		var actors:Array[Dictionary]=[]
		for person in game.life.humans+game.village.humans:
			actors.append({"id":person.name,"state":person.get("state"),"position":str(person.global_position),"physics_enabled":person.is_physics_processing()})
		var row:Dictionary={"turn":index,"at_usec":now,"wall_since_previous_ms":float(now-prior)/1000,"physics_frame":physics,"physics_steps_since_previous":physics-last_physics,"process_frame":process,"process_steps_since_previous":process-last_process,"process_monitor_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000,"physics_monitor_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,"static_memory_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"physics_active_objects":Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),"physics_collision_pairs":Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),"stream":game.world_stream.diagnostics(),"actors":actors,"village_navigation_ready":game.village.nav_ready,"sampling_cost_us":0}
		row.sampling_cost_us=Time.get_ticks_usec()-now
		rows.append(row);file.store_line(JSON.stringify(row));file.flush()
		print("OROM_MOBILE_QUALITY_TURN ",index," wall_ms=",row.wall_since_previous_ms," physics_steps=",row.physics_steps_since_previous," process_ms=",row.process_monitor_ms," physics_ms=",row.physics_monitor_ms)
		prior=now;last_physics=physics;last_process=process
		if now>deadline:break
	var audio:Node=game.soundscape;audio.shutdown()
	var until:=Time.get_ticks_msec()+2000
	while not audio.playbacks_retired() and Time.get_ticks_msec()<until:
		OS.delay_msec(10);await process_frame
	var okay:bool=rows.size()==20 and audio.playbacks_retired()
	file.store_line(JSON.stringify({"complete":true,"passed":okay,"turns":rows.size(),"audio_retired":audio.playbacks_retired()}));file.close()
	game.queue_free()
	for i in 8:await process_frame
	print("OROM_MOBILE_QUALITY_TURNS_"+("OK" if okay else "FAIL"));quit(0 if okay else 1)
