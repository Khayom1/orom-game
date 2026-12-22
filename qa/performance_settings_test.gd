extends SceneTree
## Three independent ordinary-main processes use the actual settings signals
## and persistence path. The wrapper supplies a fresh private XDG data root.
const Scene=preload("res://game/main.tscn")
const SOURCES := ["game/main.gd","game/performance_meter.gd","game/device_benchmark.gd","game/settings_panel.gd","game/touch_controls.gd","game/audio_manager.gd","game/world_save.gd","game/product_world.gd","qa/performance_settings_test.gd"]
var game:Node3D
var phase:=""
var checks:Array[Dictionary]=[]
var source_hashes:Dictionary={}
var retiring:Array[WeakRef]=[]

func _initialize()->void:run.call_deferred()
func check(title:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func hashes()->Dictionary:
	var values:Dictionary={}
	for path in SOURCES:values[path]=FileAccess.get_sha256("res://"+path)
	return values
func ticks(count:int)->void:
	for i in count:await physics_frame;await process_frame
func escape()->void:
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=KEY_ESCAPE;event.physical_keycode=KEY_ESCAPE;event.pressed=pressed
		Input.parse_input_event(event);Input.flush_buffered_events()
func read_config()->Dictionary:
	var config:=ConfigFile.new()
	if config.load("user://orom.cfg")!=OK:return {}
	return {"show_fps":config.get_value("settings","show_fps",null),"fps":config.get_value("settings","fps",null),"diagnostics":config.get_value("settings","diagnostics",null)}
func settle_save()->bool:
	var deadline:=Time.get_ticks_msec()+3000
	while game.save_clock>=0 and Time.get_ticks_msec()<deadline:await ticks(1)
	return game.save_clock<0
func retire_audio()->void:
	# Gather every actually allocated playback before stop, without retaining a
	# RefCounted temporary in a coroutine. Teardown is outside the observation.
	for node in game.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer") or node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer2D"):
			if node.has_stream_playback():retiring.append(weakref(node.get_stream_playback()))
			node.stream_paused=false;node.stop();node.stream=null
	game.soundscape.shutdown()
func audio_retired()->bool:
	return retiring.all(func(value):return value.get_ref()==null) and game.soundscape.playbacks_retired()

func run()->void:
	var isolation:=OS.get_environment("OROM_PERFORMANCE_QA_USERDATA")
	if isolation.is_empty() or not OS.get_user_data_dir().begins_with(isolation):
		push_error("Performance settings QA requires its own isolated user-data root.");quit(2);return
	if OS.get_cmdline_user_args().is_empty():quit(2);return
	phase=OS.get_cmdline_user_args()[0]
	if phase not in ["write","read","off"]:quit(2);return
	source_hashes=hashes();root.size=Vector2i(1280,720)
	game=Scene.instantiate();root.add_child(game)
	await ticks(3)
	check("ordinary main retains shipping audio, AI and autosave in "+phase,not game.inspection and not game.smoke_test and not game.android_test and game.soundscape.enabled and game.world_save.enabled and game.life.is_processing())
	var meter:CanvasLayer=game.performance_meter
	var panel:Control=game.settings_panel
	var persisted:=read_config()
	if phase=="write":
		check("fresh ordinary settings start at30 with both optional displays off",game.settings.fps==0 and Engine.max_fps==30 and not game.settings.show_fps and not meter.label.visible and not game.diagnostic_label.visible)
		escape();await ticks(1)
		check("one real Escape event opens Settings exactly once",panel.visible and not game.controls.enabled and not game.player.enabled)
		escape();await ticks(1)
		check("the next real Escape event closes Settings and restores input",not panel.visible and game.controls.enabled and game.player.enabled and not game.controls.keyboard_keys.values().has(true) and game.controls.movement()==Vector2.ZERO,{"visible":panel.visible,"controls_enabled":game.controls.enabled,"player_enabled":game.player.enabled,"keys":game.controls.keyboard_keys.duplicate(),"movement":game.controls.movement()})
		game.adaptive_scale=.73;game.get_viewport().scaling_3d_scale=.73
		panel.widgets[&"show_fps"].button_pressed=true
		persisted=read_config()
		check("actual FPS switch immediately changes only its own display and saves",game.settings.show_fps and meter.label.visible and not game.diagnostic_label.visible and persisted.get("show_fps")==true and absf(game.adaptive_scale-.73)<.00001 and absf(game.get_viewport().scaling_3d_scale-.73)<.00001,persisted)
		panel.widgets[&"fps"].select(2);panel.widgets[&"fps"].item_selected.emit(2)
		var saved:=await settle_save();persisted=read_config()
		check("actual120choice persists through the existing delayed settings save",saved and Engine.max_fps==120 and game.settings.fps==2 and persisted.get("fps")==2 and persisted.get("show_fps")==true,persisted)
	elif phase=="read":
		check("a cold process restores ON and120 before gameplay",game.settings.show_fps and meter.label.visible and Engine.max_fps==120 and panel.widgets[&"show_fps"].button_pressed and panel.widgets[&"fps"].selected==2 and not game.diagnostic_label.visible,persisted)
		panel.widgets[&"show_fps"].button_pressed=false;persisted=read_config()
		check("actual OFF switch immediately hides and persists independently",not meter.enabled and not meter.label.visible and persisted.get("show_fps")==false and Engine.max_fps==120,persisted)
		panel.widgets[&"fps"].select(0);panel.widgets[&"fps"].item_selected.emit(0)
		var saved:=await settle_save();persisted=read_config()
		check("returning to30 is saved without re-enabling the overlay",saved and Engine.max_fps==30 and persisted.get("fps")==0 and persisted.get("show_fps")==false,persisted)
	else:
		check("a third cold process preserves OFF and30",not game.settings.show_fps and not meter.enabled and not meter.label.visible and Engine.max_fps==30 and panel.widgets[&"fps"].selected==0 and not panel.widgets[&"show_fps"].button_pressed,persisted)
	check("restoration never starts a benchmark or an external session",not game.device_benchmark.recording and not meter.capture_enabled and game.products.lan.state=="offline" and not game.products.lan.microphone_enabled)
	retire_audio();var deadline:=Time.get_ticks_msec()+1000
	while not audio_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("normal-mode native audio retires before process shutdown",audio_retired(),{"observed_playbacks":retiring.size()})
	var unchanged:=source_hashes==hashes();check("declared ordinary-main sources remain unchanged",unchanged)
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/performance-settings-"+phase+".json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"phase":phase,"checks":checks,"saved_settings":persisted,"source_hashes":source_hashes,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"scope":"Actual ordinary main scene and setting signals across cold native processes; isolated real config persistence. No headless FPS, physical Android touch or device performance claim."},"\t"))
	game.queue_free();await ticks(4)
	print("OROM_PERFORMANCE_SETTINGS_PHASE_OK" if passed else "OROM_PERFORMANCE_SETTINGS_PHASE_FAILED")
	quit(0 if passed else 1)
