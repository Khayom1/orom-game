extends "res://qa/render_budget_capture.gd"
## Local diagnostic only: original scene and transition/readiness logic without GPU ABBA.
func run()->void:
	started=Time.get_ticks_msec();source_before=hashes();root.size=SIZE
	DirAccess.make_dir_recursive_absolute("res://build")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	if not game.initialized:
		push_error("Assembled game failed initialisation");quit(2);return
	game.set_process(false);game.frame_sampling_active=false
	game.player.enabled=false;game.player.visible=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	game.settings.quality=1;game.settings.adaptive=true;game.settings.fps=0;game._apply_settings()
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=850;game.add_child(lens)
	await process_frame
	game._setting_changed(&"quality",1)
	var coast:Variant=null
	if "--cold-village" not in OS.get_cmdline_user_args():
		coast=await witness("coast-day",8.5,Vector3(64,Shore.height(64,38)+3,38),Vector3(111,Shore.height(111,64),64))
	var village:=await witness("village-fog",14.65,Vector3(-250,Rural.height(-250,760)+1.62,760),Vector3(-250,44,945))
	var stage_rows:=checks.duplicate(true)
	var same_sha:bool=source_before==hashes()
	var elapsed_ms:=Time.get_ticks_msec()-started
	Engine.time_scale=1.0
	var begin:=Time.get_ticks_msec()
	var retiring:int=game.soundscape.shutdown()
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-begin<1000:await process_frame
	var audio_retired:bool=game.soundscape.playbacks_retired()
	game.queue_free()
	for i in 12:await process_frame
	var report:={"schema":"orom-local-readiness-diagnostic-v1","source":"167c70527032f05a67f2ba44410a71ac8ea4c4cd","paired_order":[] if coast==null else ["coast-day","village-fog"],"checks":stage_rows,"coast_gate":coast,"village_gate":village,"elapsed_wall_ms":elapsed_ms,"unchanged_source":same_sha,"audio_retired":audio_retired,"retiring_playbacks":retiring,"engine":Engine.get_version_info(),"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"scope":"Official Godot hash-checked, real assembled game and original 90s ready gate and 1500ms stability. Headless Dummy readiness only. Original viewport setup, backend readback, ABBA draw counts, costs and Android/A35 not tested."}
	var file:=FileAccess.open("res://build/local-readiness.json",FileAccess.WRITE)
	if file==null:quit(3);return
	file.store_string(JSON.stringify(report,"  "));file.close()
	print("OROM_LOCAL_READINESS "+JSON.stringify({"coast":coast,"village":village,"unchanged_source":same_sha,"audio_retired":audio_retired}))
	quit(0 if (coast==null or coast) and village and same_sha and audio_retired else 1)

func witness(label:String,hour:float,eye:Vector3,target:Vector3)->bool:
	game.process_mode=Node.PROCESS_MODE_INHERIT;Engine.time_scale=1.0
	game.set_process(false);game.player.set_physics_process(false)
	game.player.global_position=eye-Vector3.UP*1.62
	lens.global_position=eye;lens.look_at(target);lens.make_current()
	game._update_rural_observers()
	print("OROM_LOCAL_READINESS_BEGIN "+label)
	if not await settle_scene(label):return false
	game.climate.elapsed_seconds=(hour-Climate.START_HOUR)*60.0
	game.clock_seconds=hour*60.0;game._update_climate(0.0)
	game.atmosphere.apply(Climate.sample(hour),eye,0.0,false)
	game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0
	for i in 4:
		game.settings.adaptive=i in [1,2];game._apply_settings()
		await process_frame
	return true

