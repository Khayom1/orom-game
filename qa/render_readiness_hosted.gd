extends "res://qa/render_budget_capture.gd"
## Diagnostic-only observer. Original 90-second readiness and 1500-ms stable
## contract are inherited. No ABBA timings/photos or gameplay FPS are collected.
const READINESS_REPORT="res://build/render-readiness-native.json"
var gates:Array[Dictionary]=[]

func run()->void:
	started=Time.get_ticks_msec();source_before=hashes();root.size=SIZE
	DirAccess.make_dir_recursive_absolute("res://build")
	var graphics:bool=RenderingServer.get_current_rendering_method()=="mobile" and RenderingServer.get_current_rendering_driver_name()=="vulkan" and DisplayServer.get_name()!="headless"
	if not check("real Mobile/Vulkan display",graphics):await finish_readiness();return
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	if not check("assembled main scene initialized",game.initialized):await finish_readiness();return
	game.set_process(false);game.frame_sampling_active=false
	game.player.enabled=false;game.player.visible=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	game.settings.quality=1;game.settings.adaptive=true;game.settings.fps=0;game._apply_settings()
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=850;game.add_child(lens)
	await draw()
	var output:=observe_output("initial")
	if not check("real rendered output is2340x1080",root.size==SIZE and output.readback==[SIZE.x,SIZE.y] and game._render_surface_size()==SIZE,output):await finish_readiness();return
	await retire_setup_targets()
	game._setting_changed(&"quality",1)
	if not await witness("coast-day",8.5,Vector3(64,Shore.height(64,38)+3,38),Vector3(111,Shore.height(111,64),64)):await finish_readiness();return
	await witness("village-fog",14.65,Vector3(-250,Rural.height(-250,760)+1.62,760),Vector3(-250,44,945))
	await finish_readiness()

func witness(label:String,hour:float,eye:Vector3,target:Vector3)->bool:
	game.process_mode=Node.PROCESS_MODE_INHERIT;Engine.time_scale=1.0
	game.set_process(false);game.player.set_physics_process(false)
	game.player.global_position=eye-Vector3.UP*1.62
	lens.global_position=eye;lens.look_at(target);lens.make_current()
	game._update_rural_observers()
	progress("waiting for real content: "+label)
	var ready:bool=await settle_scene(label)
	gates.append({"scenario":label,"passed":ready,"detail":checks.back().detail})
	if not ready:return false
	game.climate.elapsed_seconds=(hour-Climate.START_HOUR)*60.0
	game.clock_seconds=hour*60.0;game._update_climate(0.0)
	game.atmosphere.apply(Climate.sample(hour),eye,0.0,false)
	game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0
	# Keep the preset order and real draws, not the ABBA measurements. The
	# shortened coast lead-in is disclosed; success here cannot close ABBA.
	for i in 4:
		game.settings.adaptive=i in [1,2];game._apply_settings()
		await retire_setup_targets()
	return true

func finish_readiness()->void:
	Engine.time_scale=1.0
	RenderingServer.set_render_loop_enabled(true)
	if is_instance_valid(game) and is_instance_valid(game.soundscape):
		var begin:=Time.get_ticks_msec()
		var retiring:int=game.soundscape.shutdown()
		while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-begin<1000:await draw()
		check("audio retires before scene teardown",game.soundscape.playbacks_retired(),retiring)
	check("both original readiness scenarios observed",gates.size()==2)
	check("declared source unchanged",source_before==hashes())
	var passed:=checks.all(func(row):return row.passed)
	var report:={"schema":"orom-mobile-readiness-diagnostic-v1","passed":passed,"gates":gates,"checks":checks,"source_before":source_before,"source_after":hashes(),"output_observations":output_observations,"display":DisplayServer.get_name(),"method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info(),"elapsed_ms":Time.get_ticks_msec()-started,"scope":"Original coast and Bogiston readiness, real Mobile/Vulkan 2340x1080 setup, shortened warm draws only. No ABBA, full original coast history, Android, APK, or device FPS acceptance."}
	var file:=FileAccess.open(READINESS_REPORT,FileAccess.WRITE)
	if file==null:quit(3);return
	file.store_string(JSON.stringify(report,"  "));file.close()
	if is_instance_valid(game):game.queue_free()
	for i in 12:await process_frame
	print("OROM_MOBILE_READINESS_DIAGNOSTIC_OK" if passed else "OROM_MOBILE_READINESS_DIAGNOSTIC_FAILED")
	quit(0 if passed else 1)
