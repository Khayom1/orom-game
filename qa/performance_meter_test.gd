extends SceneTree
## Native deterministic clock/GUI/storage fixtures. Injected timestamps are
## explicitly synthetic and are never reported as device performance.
const Meter=preload("res://game/performance_meter.gd")
const Benchmark=preload("res://game/device_benchmark.gd")
const SettingsPanel=preload("res://game/settings_panel.gd")
const SOURCES := ["game/performance_meter.gd","game/device_benchmark.gd","game/settings_panel.gd","game/main.gd","qa/performance_meter_test.gd"]
var checks:Array[Dictionary]=[]
var source_hashes:Dictionary={}
var meter:CanvasLayer
var panel:Control
var now_usec:=1000000
var draw_index:=1
var changes:Array[Dictionary]=[]
var starts:Array[Dictionary]=[]
var stops:=0

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func begin_clock()->void:
	meter._reset_window();now_usec+=1000000;draw_index+=1
	meter._observe_frame(now_usec,draw_index)
func clock_frames(count:int,usec:int)->void:
	for i in count:
		now_usec+=usec;draw_index+=1;meter._observe_frame(now_usec,draw_index)
func fixture_report(summary:Dictionary)->Dictionary:
	return {"version":1,"kind":"owner_operated_shipping_playtest","fixture":"Synthetic native unit data, not device performance","scenario":"walking_running","scenario_label":"Роҳгардӣ ва давидан","scenario_source":"owner_selected_label_not_automatic_activity_verification","started_unix_utc":1700000000.0,"wall_duration_seconds":2.514,"requested_gameplay_seconds":30,"end_reason":"owner_stopped","completed_requested_duration":false,"timing_source":"synthetic_native_fixture","presentation_frame_timing":{"available":false},"gameplay":summary,"menus":{"available":false,"sample_count":0},"menu_policy":"Separate menu samples","raw_frame_intervals_ms":[16,16,16,33,33,50,100,250,2000],"device":{"model_reported_by_os":"Test fixture","platform":"Native test","renderer":"fixture","rendering_driver":"fixture","adapter":"fixture","viewport_resolution":[1280,720]},"build":{"source_commit":"unavailable"},"initial_state":{"settings":{"quality":1,"effective_frame_cap":30},"shipping":{"audio_enabled":true,"autosave_enabled":true},"context":{"position":[1,2,3]}},"final_state":{"settings":{"quality":1,"effective_frame_cap":30},"shipping":{"audio_enabled":true,"autosave_enabled":true},"context":{"position":[4,5,6]}},"observations":[{"private_fixture":"not exported"}],"configuration_changed":false,"peak_sampled_engine_static_bytes":1000000,"peak_sampled_reported_video_bytes":2000000,"memory_sampling":"Sampled engine counters","thermal":{"available":false},"battery":{"available":false}}

func run()->void:
	source_hashes=hashes();root.size=Vector2i(1280,720)
	meter=Meter.new();root.add_child(meter)
	panel=SettingsPanel.new();root.add_child(panel)
	panel.changed.connect(func(key:StringName,value:Variant):changes.append({"key":key,"value":value}))
	panel.benchmark_requested.connect(func(id:String,seconds:int):starts.append({"scenario":id,"seconds":seconds}))
	panel.benchmark_stop_requested.connect(func():stops+=1)
	check("cold FPS switch is hidden and consumes no input",not meter.enabled and not meter.label.visible and meter.label.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	meter.set_enabled(true);begin_clock()
	check("first draw displays warmup rather than a configured or fabricated rate",meter.readout().warming and meter.readout().window_intervals==0)
	Engine.max_fps=120;clock_frames(45,33333)
	check("30 actual synthetic intervals per second remain 30 under a 120 cap",absf(float(meter.readout().fps)-30.0)<.01 and not meter.readout().warming,meter.readout())
	clock_frames(1,2000000);meter._refresh_text()
	check("a two-second active stall remains a numeric half FPS, not warmup",not meter.readout().warming and meter.readout().window_intervals==1 and absf(float(meter.readout().fps)-.5)<.00001 and meter.label.text=="FPS: 0.5",meter.readout())
	begin_clock();clock_frames(60,16667);clock_frames(1,850000)
	check("an 850 ms active stall is retained in the rolling denominator",not meter.readout().warming and float(meter.readout().fps)<12.0 and float(meter.readout().window_ms)>=1000.0,meter.readout())
	var observed:int=meter.observed_intervals
	meter._observe_frame(now_usec,draw_index);meter._observe_frame(now_usec-100,draw_index+1)
	check("duplicate or non-monotonic callbacks cannot inflate FPS",meter.observed_intervals==observed and meter.duplicate_callbacks==2)
	meter.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	meter.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	meter.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check("focus alone cannot resume an application that remains paused",not meter.foreground and meter.readout().warming)
	meter.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	now_usec+=100000000;draw_index+=1;meter._observe_frame(now_usec,draw_index)
	check("resume resets the first-frame baseline and excludes background time",meter.foreground and meter.readout().window_intervals==0 and meter.readout().warming)
	clock_frames(35,8333)
	check("actual 120 Hz fixture cadence is measurable after fresh warmup",absf(float(meter.readout().fps)-120.0)<.01 and not meter.readout().warming,meter.readout())
	begin_clock();clock_frames(6000,100)
	check("bounded ring retains correct throughput even above its warmup window capacity",meter._count==Meter.WINDOW_CAPACITY and not meter.readout().warming and absf(float(meter.readout().fps)-10000.0)<.01)
	meter.set_capture_enabled(true);meter.set_enabled(false);begin_clock();clock_frames(20,16667)
	check("hidden overlay leaves explicitly requested benchmark sampling active",not meter.label.visible and meter.readout().capturing and meter.readout().window_intervals==20)
	var count:int=meter.readout().window_intervals;meter.set_enabled(true)
	check("switching visible FPS on does not clear an active benchmark window",meter.label.visible and meter.readout().window_intervals==count)
	meter.set_enabled(false);meter.set_capture_enabled(false)
	observed=meter.observed_intervals;clock_frames(5,10000)
	check("fully disabled meter does not accumulate observations",meter.observed_intervals==observed and meter.readout().window_intervals==0)
	meter.set_enabled(true);begin_clock();clock_frames(45,33333);clock_frames(1,250000)
	var displayed:Dictionary=meter.readout().displayed_measurement
	var displayed_text:String=meter.label.text
	check("visible label owns its exact measured window and observation index",displayed.observed_index==meter.observed_intervals and displayed.window_intervals==meter.readout().window_intervals and displayed.fps==meter.readout().fps)
	clock_frames(1,16667)
	check("a new frame can legitimately precede the four-Hz label refresh",meter.label.text==displayed_text and meter.readout().displayed_measurement==displayed and displayed.observed_index<meter.observed_intervals and absf(float(displayed.fps)-float(meter.readout().fps))>.001)
	clock_frames(1,240000)
	check("the next actual refresh binds the label to the latest measurement",meter.readout().displayed_measurement.observed_index==meter.observed_intervals and meter.readout().displayed_measurement.fps==meter.readout().fps)
	begin_clock();clock_frames(20,300000)
	var recent:Array=meter.readout().recent_slow_frames
	check("slow-frame evidence retains only eight actual ordered observations",recent.size()==Meter.SLOW_FRAME_CAPACITY and recent.all(func(row):return row.interval_ms==300.0) and recent[0].observed_index==meter.observed_intervals-7 and recent[-1].observed_index==meter.observed_intervals)
	clock_frames(1,16667)
	check("a later fast frame cannot erase the recorded slow-frame evidence",meter.readout().recent_slow_frames==recent and absf(float(meter.readout().last_interval_ms)-16.667)<.000001 and meter.readout().last_interval_observed_index==meter.observed_intervals)
	meter.set_foreground(false)
	check("lifecycle reset clears old interval evidence before resuming",meter.readout().recent_slow_frames.is_empty() and meter.readout().last_interval_ms==0 and meter.readout().displayed_measurement.warming)
	meter.set_foreground(true);meter.set_enabled(false)
	check("30/60/120 cap selector clamps only configuration, never measurements",[Meter.frame_cap(-1),Meter.frame_cap(0),Meter.frame_cap(1),Meter.frame_cap(2),Meter.frame_cap(99)]==[30,30,60,120,120])
	var notch:Vector2=Meter.safe_origin(Vector2(1280,720),Rect2i(0,0,2400,1080),Rect2i(120,0,2280,1080))
	check("landscape safe-area inset is converted to viewport coordinates",notch.distance_to(Vector2(76,12))<.001,notch)
	var floating:Vector2=Meter.safe_origin(Vector2(800,600),Rect2i(100,100,800,600),Rect2i(0,40,2000,1000))
	check("desktop window inside its safe screen keeps only local padding",floating==Vector2(12,12),floating)
	check("empty platform safe-area data cannot produce a negative overlay position",Meter.safe_origin(Vector2(800,600),Rect2i(0,0,800,600),Rect2i())==Vector2(12,12))
	panel.widgets[&"show_fps"].button_pressed=true
	check("Tajik FPS control emits an immediate independent setting change",changes.size()==1 and changes[0].key==&"show_fps" and changes[0].value==true and panel.widgets[&"show_fps"].text=="Нишон додани FPS")
	panel.widgets[&"fps"].select(2);panel.widgets[&"fps"].item_selected.emit(2)
	check("Settings actually offers and emits the 120 FPS option",panel.widgets[&"fps"].item_count==3 and changes.back().key==&"fps" and changes.back().value==2)
	var change_count:=changes.size();panel.sync({"show_fps":false,"fps":1,"diagnostics":true})
	check("restoring saved UI values is silent and independent of diagnostics",changes.size()==change_count and not panel.widgets[&"show_fps"].button_pressed and panel.widgets[&"fps"].selected==1 and panel.widgets[&"diagnostics"].button_pressed)
	panel.benchmark_scenario.select(2);panel.benchmark_duration.select(3);panel.benchmark_start_button.pressed.emit()
	check("benchmark begins only with an explicit selected scenario and duration",starts==[{"scenario":"village_drive","seconds":300}])
	panel.set_benchmark_status({"recording":true,"scenario_label":"Сафар","elapsed_seconds":10.0,"requested_seconds":300,"sample_count":300})
	check("active recording disables duplicate Start while retaining Stop",panel.benchmark_start_button.disabled and panel.benchmark_scenario.disabled and not panel.benchmark_stop_button.disabled)
	panel.benchmark_stop_button.pressed.emit();check("Stop is a separate explicit action",stops==1)
	var summary:Dictionary=Benchmark.summarize(PackedFloat64Array([16,16,16,33,33,50,100,250,2000]),30)
	check("percentiles use nearest rank and actual total time, including the long tail",summary.frame_p50_ms==33 and summary.frame_p95_ms==2000 and summary.frame_p99_ms==2000 and absf(float(summary.average_fps)-9000.0/2514.0)<.000001,summary)
	check("slow-frame counts and p99 equivalent do not hide stalls or claim mean 1% low",summary.slow_frames_over_50_ms==3 and summary.slow_frames_over_100_ms==2 and summary.slow_frames_over_250_ms==1 and summary.p99_equivalent_fps==.5)
	check("an empty sample never produces a numerical benchmark FPS",Benchmark.summarize(PackedFloat64Array(),30)=={"available":false,"sample_count":0})
	var report:=fixture_report(summary);var compact:Dictionary=Benchmark.compact_report(report)
	var copy_text:=JSON.stringify(compact,"\t")
	check("copyable summary preserves source/device/cap/statistics and excludes positions/raw data",compact.has("build") and compact.has("device") and compact.initial_state.settings.effective_frame_cap==30 and compact.gameplay.frame_p99_ms==2000 and not compact.has("observations") and not compact.has("raw_frame_intervals_ms") and not compact.initial_state.has("context") and copy_text.to_utf8_buffer().size()<65536)
	panel.set_benchmark_status({"recording":false,"report_path":"user://benchmarks/unit.json","summary_text":Benchmark.format_summary(compact),"copy_text":copy_text})
	check("owner sees a complete result and an explicit Copy action",not panel.benchmark_copy_button.disabled and "p50 / p95 / p99" in panel.benchmark_summary_label.text and "Манбаъ:" in panel.benchmark_summary_label.text and "MiB" in panel.benchmark_summary_label.text)
	panel.set_benchmark_status({"copy_text":"x".repeat(65537)})
	check("clipboard payload is bounded before an explicit request",panel.benchmark_copy_button.disabled)
	var writer:=Benchmark.new();root.add_child(writer)
	writer.report_directory="user://qa-performance-"+str(Time.get_ticks_usec())
	var written:=true
	for i in 13:
		writer._started_unix=1700000000+i;writer._started_usec=i+1
		written=written and writer._save_report(report)==OK
	var files:=DirAccess.get_files_at(writer.report_directory)
	check("actual atomic report writes retain at most twelve complete JSON files",written and files.size()==12 and Array(files).all(func(name):return name.ends_with(".json")),files)
	var reader:=Benchmark.new();reader.report_directory=writer.report_directory;root.add_child(reader)
	reader._load_latest_report()
	check("a fresh recorder restores the saved owner summary without starting capture",not reader.last_summary.is_empty() and reader.last_summary.frame_p99_ms==2000 and not reader.recording and not reader.status().copy_text.is_empty())
	writer.game=panel;writer.meter=meter
	check("headless synthetic fixtures cannot start a claimed rendered shipping benchmark",writer.start("walking_running",30)==ERR_UNAVAILABLE and not writer.recording and not writer.last_error.is_empty())
	for filename in files:DirAccess.remove_absolute(writer.report_directory.path_join(filename))
	DirAccess.remove_absolute(writer.report_directory)
	var unchanged:=source_hashes==hashes();check("all declared integration sources stayed unchanged",unchanged)
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/performance-meter.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":source_hashes,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"scope":"Synthetic monotonic clock sequences plus actual native Controls and bounded local file operations. No device/rendered performance claim; ordinary-main rendering and Android touch are separate gates."},"\t"))
	reader.queue_free();writer.queue_free();panel.queue_free();meter.queue_free()
	await process_frame;await process_frame
	print("OROM_PERFORMANCE_METER_OK" if passed else "OROM_PERFORMANCE_METER_FAILED")
	quit(0 if passed else 1)
