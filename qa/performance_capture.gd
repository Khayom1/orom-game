extends SceneTree
## Ordinary shipping scene, native GUI events and real render wall time. The
## deliberate350ms delay tests honesty of the meter, not device performance.
const Scene=preload("res://game/main.tscn")
const Bench=preload("res://game/device_benchmark.gd")
const SOURCES := ["game/main.gd","game/performance_meter.gd","game/device_benchmark.gd","game/settings_panel.gd","game/touch_controls.gd","game/audio_manager.gd","game/world_save.gd","game/product_world.gd","qa/performance_capture.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var views:Array[Dictionary]=[]
var source_hashes:Dictionary={}
var retiring:Array[WeakRef]=[]
var intervals_observed:=0
var last_interval:=0.0
var maximum_interval:=0.0
var saved_reports:Array[Dictionary]=[]
var pointer_position:=Vector2.ZERO

func _initialize()->void:run.call_deferred()
func check(title:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func hashes()->Dictionary:
	var values:Dictionary={}
	for path in SOURCES:values[path]=FileAccess.get_sha256("res://"+path)
	return values
func draw(count:=1)->void:
	for i in count:await RenderingServer.frame_post_draw
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func press(code:Key)->void:key(code,true);key(code,false)
func click(at:Vector2,target:Viewport=null)->void:
	var destination:Viewport=root if target==null else target
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at
	motion.relative=at-pointer_position;motion.velocity=motion.relative*60.0
	destination.push_input(motion,true);pointer_position=at
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.position=at;event.global_position=at
		event.button_index=MOUSE_BUTTON_LEFT;event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;event.pressed=down
		destination.push_input(event,true)
func observe(interval:float,_time:int,_index:int)->void:
	intervals_observed+=1;last_interval=interval;maximum_interval=maxf(maximum_interval,interval)
func displayed_measurement_matches()->bool:
	var current:Dictionary=game.performance_meter.readout()
	var shown:Dictionary=current.displayed_measurement
	if shown.is_empty() or shown.warming or shown.window_intervals<1 or shown.window_ms<=0:return false
	var expected:float=float(shown.window_intervals)*1000.0/float(shown.window_ms)
	var text:String=game.performance_meter.label.text
	if not text.begins_with("FPS: ") or "…" in text:return false
	return absf(expected-float(shown.fps))<.000001 and shown.observed_index>0 and shown.observed_index<=current.observed_intervals and absf(text.substr(5).to_float()-float(shown.fps))<=(.051 if shown.fps<10.0 else .501)
func wait_for(predicate:Callable,seconds:=15.0)->bool:
	var deadline:=Time.get_ticks_usec()+int(seconds*1000000)
	while not predicate.call() and Time.get_ticks_usec()<deadline:await draw()
	return bool(predicate.call())
func settings(open:bool)->bool:
	if game.settings_panel.visible!=open:
		press(KEY_ESCAPE)
		# Newly visible containers finish their real layout before pointer input.
		await draw()
	return await wait_for(func():return game.settings_panel.visible==open)
func choose(option:OptionButton,index:int)->bool:
	click(option.get_global_rect().get_center());await draw()
	var popup:=option.get_popup()
	if not popup.visible:return false
	# Route through the real root window. Pushing directly into PopupMenu's
	# Viewport bypasses its Window::_input_from_window selection handler.
	# The production project embeds these windows, including on Android.
	if not popup.is_embedded():return false
	var point:=Vector2(float(popup.size.x)*.5,float(popup.size.y)*(float(index)+.5)/float(popup.item_count))
	click(Vector2(popup.position)+point)
	await draw()
	return await wait_for(func():return not popup.visible and option.selected==index)
func scroll_to(control:Control)->bool:
	var scroll:ScrollContainer=game.settings_panel.rows.get_parent()
	for step in 20:
		var area:=scroll.get_global_rect();var bounds:=control.get_global_rect()
		if area.encloses(bounds):
			await draw()
			return true
		for i in 8:
			var event:=InputEventMouseButton.new();event.position=area.get_center();event.global_position=event.position
			event.button_index=MOUSE_BUTTON_WHEEL_DOWN if bounds.position.y>area.position.y else MOUSE_BUTTON_WHEEL_UP
			event.pressed=true;root.push_input(event,true)
			var release:InputEventMouseButton=event.duplicate();release.pressed=false;root.push_input(release,true)
		await draw()
	return false
func picture(label:String)->void:
	await draw()
	var image:=root.get_texture().get_image()
	var path:="res://build/performance-"+label+".png"
	var saved:=image!=null and not image.is_empty() and image.save_png(path)==OK
	views.append({"label":label,"path":path,"saved":saved,"sha256":FileAccess.get_sha256(path) if saved else "","meter":game.performance_meter.readout(),"label_text":game.performance_meter.label.text,"label_visible":game.performance_meter.label.visible,"frame_cap":Engine.max_fps})
func save_observation(path:String,_summary:Dictionary)->void:
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		var destination:="res://build/performance-owner-report-%d.json"%saved_reports.size()
		FileAccess.open(destination,FileAccess.WRITE).store_string(JSON.stringify(data,"\t"))
		saved_reports.append({"path":destination,"sha256":FileAccess.get_sha256(destination),"data":data})
func retire_audio()->void:
	for node in game.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer") or node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer2D"):
			if node.has_stream_playback():retiring.append(weakref(node.get_stream_playback()))
			node.stream_paused=false;node.stop();node.stream=null
	game.soundscape.shutdown()
func audio_retired()->bool:
	return retiring.all(func(value):return value.get_ref()==null) and game.soundscape.playbacks_retired()

func run()->void:
	var isolation:=OS.get_environment("OROM_PERFORMANCE_QA_USERDATA")
	if isolation.is_empty() or not OS.get_user_data_dir().begins_with(isolation):push_error("Real performance capture requires isolated normal user data.");quit(2);return
	if DisplayServer.get_name()=="headless" or not Engine.get_write_movie_path().is_empty() or OS.get_cmdline_args().has("--fixed-fps"):
		push_error("Performance capture requires ordinary rendered wall time.");quit(2);return
	DirAccess.make_dir_recursive_absolute("res://build")
	source_hashes=hashes();root.size=Vector2i(1280,720)
	game=Scene.instantiate();root.add_child(game)
	game.performance_meter.frame_observed.connect(observe)
	game.device_benchmark.report_saved.connect(save_observation)
	await draw(3)
	check("actual main retains shipping audio, AI and autosave",not game.inspection and not game.smoke_test and not game.android_test and game.soundscape.enabled and game.world_save.enabled and game.life.is_processing())
	check("default FPS display is off and no benchmark starts implicitly",not game.performance_meter.label.visible and not game.device_benchmark.recording and game.products.lan.state=="offline")
	var opened:=await settings(true)
	click(game.settings_panel.widgets[&"show_fps"].get_global_rect().get_center())
	var live:=await wait_for(func():return game.performance_meter.label.visible and not game.performance_meter.readout().warming and not game.performance_meter.readout().displayed_measurement.warming)
	check("real settings pointer activates independent rendered FPS",opened and live and not game.diagnostic_label.visible,game.performance_meter.readout())
	check("actual visible FPS text matches its own measured display snapshot",displayed_measurement_matches(),game.performance_meter.readout().displayed_measurement)
	await picture("fps-on")
	for index in [1,2,0]:
		var selected:=await choose(game.settings_panel.widgets[&"fps"],index)
		check("real dropdown input selects cap "+str([30,60,120][index]),selected and Engine.max_fps==[30,60,120][index],{"cap":Engine.max_fps,"readout":game.performance_meter.readout()})
	var stamp:=intervals_observed
	print("PERFORMANCE_QA_INTENTIONAL_ACTIVE_STALL_MS=350")
	OS.delay_msec(350)
	await draw()
	check("actual active stall appears in render cadence instead of a fake cap",intervals_observed>stamp and last_interval>=349.0 and not game.performance_meter.readout().warming and float(game.performance_meter.readout().fps)>0 and float(game.performance_meter.readout().fps)<30.0,{"last_interval_ms":last_interval,"readout":game.performance_meter.readout()})
	check("the actual delayed render is retained with a new bounded observation index",game.performance_meter.readout().recent_slow_frames.any(func(row):return row.observed_index>stamp and row.interval_ms>=349.0) and game.performance_meter.readout().recent_slow_frames.size()<=8 and displayed_measurement_matches(),game.performance_meter.readout().recent_slow_frames)
	await picture("fps-stall")
	click(game.settings_panel.widgets[&"show_fps"].get_global_rect().get_center());await draw()
	check("real OFF input removes only the FPS label",not game.performance_meter.enabled and not game.performance_meter.label.visible and not game.diagnostic_label.visible)
	await picture("fps-off")
	# The recorder stays independent: leave the overlay OFF for this run.
	var visible:=await scroll_to(game.settings_panel.benchmark_duration)
	var duration_selected:=await choose(game.settings_panel.benchmark_duration,0)
	visible=visible and await scroll_to(game.settings_panel.benchmark_start_button)
	click(game.settings_panel.benchmark_start_button.get_global_rect().get_center())
	var active:=await wait_for(func():return game.device_benchmark.recording and not game.settings_panel.visible)
	check("explicit ordinary-game Start records while FPS overlay remains off",visible and duration_selected and active and game.performance_meter.capture_enabled and not game.performance_meter.label.visible)
	var start:Vector3=game.player.global_position
	key(KEY_D,true);await draw(5);key(KEY_D,false)
	check("normal player input remains active during recording",game.player.global_position.distance_to(start)>.25,{"distance_m":game.player.global_position.distance_to(start)})
	await settings(true);await draw(2)
	var stop_visible:=await scroll_to(game.settings_panel.benchmark_stop_button)
	click(game.settings_panel.benchmark_stop_button.get_global_rect().get_center())
	var stopped:=await wait_for(func():return not game.device_benchmark.recording)
	check("explicit Stop produces a real partial report and separately counted Settings frames",stop_visible and stopped and saved_reports.size()==1 and saved_reports[0].data.end_reason=="owner_stopped" and saved_reports[0].data.gameplay.sample_count>=2 and saved_reports[0].data.menus.sample_count>=1)
	await picture("benchmark-summary")
	check("owner summary exposes device/source/configuration and real measured timing",not game.settings_panel.benchmark_copy_button.disabled and "p50 / p95 / p99" in game.settings_panel.benchmark_summary_label.text and saved_reports.size()==1 and saved_reports[0].data.timing_source=="monotonic_rendering_server_frame_post_draw" and not saved_reports[0].data.presentation_frame_timing.available)
	var begin_visible:=await scroll_to(game.settings_panel.benchmark_start_button)
	click(game.settings_panel.benchmark_start_button.get_global_rect().get_center())
	active=await wait_for(func():return game.device_benchmark.recording and not game.settings_panel.visible)
	var completed:=await wait_for(func():return not game.device_benchmark.recording,45.0)
	check("selected30-second recording actually ends at measured gameplay duration",begin_visible and active and completed and saved_reports.size()==2 and saved_reports[1].data.end_reason=="duration_reached" and saved_reports[1].data.gameplay.duration_seconds>=30.0 and saved_reports[1].data.gameplay.duration_seconds<45.0)
	if saved_reports.size()==2:
		var report:Dictionary=saved_reports[1].data
		var raw:=PackedFloat64Array(report.raw_frame_intervals_ms)
		var independently:=Bench.summarize(raw,int(report.initial_state.settings.effective_frame_cap))
		check("saved raw render intervals reproduce the report with no synthetic frame data",raw.size()==report.gameplay.sample_count and absf(float(independently.average_fps)-float(report.gameplay.average_fps))<.000001 and report.gameplay.frame_p99_ms>0 and report.device.renderer==RenderingServer.get_current_rendering_method(),report.gameplay)
		check("shipping audio/autosave and AI remain enabled throughout the real recording",report.initial_state.shipping.audio_enabled and report.final_state.shipping.audio_enabled and report.initial_state.shipping.autosave_enabled and report.final_state.shipping.autosave_enabled and report.final_state.shipping.beach_ai_processing and not report.initial_state.shipping.inspection and report.observations.all(func(row):return row.state.shipping.audio_enabled and row.state.shipping.autosave_enabled and row.state.shipping.beach_ai_processing))
		# Adaptive scale belongs to ordinary shipping behavior. A real change
		# must be disclosed, not disabled to manufacture a fixed-setting result.
		var changed:bool=report.initial_state.settings!=report.final_state.settings
		for row in report.observations:changed=changed or row.state.settings!=report.initial_state.settings
		check("actual configuration changes are disclosed while the chosen cap and quality remain intact",bool(report.configuration_changed)==changed and report.initial_state.settings.quality==report.final_state.settings.quality and report.initial_state.settings.fps==report.final_state.settings.fps,{"configuration_changed":report.configuration_changed,"initial_scale":report.initial_state.settings.render_scale,"final_scale":report.final_state.settings.render_scale})
		check("unsupported battery and thermal readings remain explicitly unavailable",not report.thermal.available and not report.battery.available and not report.device.physical_device_independently_verified)
	else:check("second actual report exists",false)
	retire_audio();var deadline:=Time.get_ticks_msec()+1000
	while not audio_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("all observed native audio retires after the measured session",audio_retired())
	var unchanged:=source_hashes==hashes();check("declared shipping sources remain unchanged",unchanged)
	check("four actual root-viewport captures were saved",views.size()==4 and views.all(func(view):return view.saved))
	var passed:=checks.all(func(row):return row.passed)
	var outputs:Array[Dictionary]=[]
	for report in saved_reports:outputs.append({"path":report.path,"sha256":report.sha256})
	FileAccess.open("res://build/performance-render.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"views":views,"owner_reports":outputs,"source_hashes":source_hashes,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"rendered_intervals_observed":intervals_observed,"maximum_observed_frame_ms":maximum_interval,"scope":"Actual ordinary-main render callbacks, GUI pointer input, one deliberate350ms stall, owner-style partial and30second recordings with shipping services enabled. Software-rendered instrumentation proof, not GalaxyA35 or physical presentation timing."},"\t"))
	game.queue_free();await draw(4)
	print("OROM_PERFORMANCE_RENDER_OK" if passed else "OROM_PERFORMANCE_RENDER_FAILED")
	quit(0 if passed else 1)
