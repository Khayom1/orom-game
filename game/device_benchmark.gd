extends Node
## Optional owner-operated recording of the ordinary shipping scene. Nothing
## here changes AI, audio, physics, autosave, quality, weather or player input.
signal status_changed(value:Dictionary)
signal report_saved(path:String,summary:Dictionary)
const Meter=preload("res://game/performance_meter.gd")
const MAX_FRAMES:=40000
const MAX_ACTIVE_SECONDS:=300
const MAX_WALL_SECONDS:=900
const MAX_REPORTS:=12
const MAX_REPORT_BYTES:=4*1024*1024
const MAX_STORAGE_BYTES:=32*1024*1024
const SCENARIOS := [
	{"id":"walking_running","label":"Роҳгардӣ ва давидан"},
	{"id":"swimming","label":"Шиноварӣ ва соҳил"},
	{"id":"village_drive","label":"Сафар байни деҳаҳо"},
	{"id":"residents","label":"Ҷойи серодам"},
	{"id":"interior","label":"Даруни хона"},
	{"id":"landscape","label":"Манзараи берун"},
	{"id":"weather_night","label":"Шаб ва обу ҳаво"},
	{"id":"phone","label":"Истифодаи телефон"},
	{"id":"sustained","label":"Бозии пайваста"}]
var game:Node
var meter:CanvasLayer
var recording:=false
var report_directory:="user://benchmarks"
var last_report_path:=""
var last_summary:Dictionary={}
var last_compact:Dictionary={}
var last_error:=""
var _scenario:=""
var _requested_seconds:=60
var _started_usec:=0
var _started_unix:=0.0
var _last_metrics_usec:=0
var _intervals:=PackedFloat64Array()
var _menu_flags:=PackedByteArray()
var _gameplay_count:=0
var _gameplay_ms:=0.0
var _menu_ms:=0.0
var _observations:Array[Dictionary]=[]
var _lifecycle:Array[Dictionary]=[]
var _start_state:Dictionary={}
var _last_state:Dictionary={}
var _device:Dictionary={}
var _build:Dictionary={}
var _peak_engine_bytes:=0
var _peak_video_bytes:=0
var _configuration_changed:=false
var _settings_identity:=""
var _meter_start:Dictionary={}

func setup(owner_game:Node,source:CanvasLayer)->void:
	game=owner_game;meter=source;name="DeviceBenchmark"
	meter.frame_observed.connect(_on_frame)
	meter.foreground_changed.connect(_on_foreground)
	_load_latest_report()

func start(scenario:String,duration_seconds:=60)->Error:
	if recording:return ERR_BUSY
	last_error=""
	if not SCENARIOS.any(func(row):return row.id==scenario):return ERR_INVALID_PARAMETER
	if not is_instance_valid(game) or not is_instance_valid(meter):return ERR_UNCONFIGURED
	if DisplayServer.get_name()=="headless" or not Engine.get_write_movie_path().is_empty():
		return _refuse("Санҷиш танҳо ҳангоми бозии рендершуда дастрас аст.")
	for argument in OS.get_cmdline_args():
		if str(argument).begins_with("--fixed-fps"):
			return _refuse("Сабти кадрҳо бо вақти маҷбурии санҷиш омехта намешавад.")
	if bool(game.get("inspection")) or bool(game.get("smoke_test")):
		return _refuse("Ин санҷишро аз бозии одӣ оғоз кунед.")
	_start_state=_runtime_state()
	if not bool(_start_state.shipping.audio_enabled) or not bool(_start_state.shipping.autosave_enabled):
		return _refuse("Барои санҷиши бозии одӣ садо ва нигоҳдории худкор бояд фаъол бошанд.")
	_scenario=scenario;_requested_seconds=clampi(duration_seconds,30,MAX_ACTIVE_SECONDS)
	_intervals.clear();_menu_flags.clear();_observations.clear();_lifecycle.clear()
	_gameplay_count=0;_gameplay_ms=0;_menu_ms=0;_peak_engine_bytes=0;_peak_video_bytes=0
	_configuration_changed=false;_settings_identity=JSON.stringify(_start_state.settings)
	_last_state=_start_state.duplicate(true)
	_started_usec=Time.get_ticks_usec();_started_unix=Time.get_unix_time_from_system()
	_last_metrics_usec=_started_usec;_build=_build_identity();_device=_device_identity()
	_meter_start=meter.readout()
	recording=true;meter.set_capture_enabled(true)
	_collect_metrics(_started_usec)
	status_changed.emit(status())
	return OK

func _refuse(message:String)->Error:
	last_error=message;status_changed.emit(status());return ERR_UNAVAILABLE

func stop()->Error:
	if not recording:return ERR_UNAVAILABLE
	return _finish("owner_stopped")

func _on_frame(interval_ms:float,timestamp_usec:int,_draw_index:int)->void:
	if not recording:return
	if interval_ms<=0 or not is_finite(interval_ms):return
	var in_menu:=is_instance_valid(game) and (game.get_tree().paused or (is_instance_valid(game.get("settings_panel")) and bool(game.settings_panel.visible)))
	_intervals.append(interval_ms);_menu_flags.append(1 if in_menu else 0)
	if in_menu:_menu_ms+=interval_ms
	else:_gameplay_ms+=interval_ms;_gameplay_count+=1
	if timestamp_usec-_last_metrics_usec>=1000000:
		_last_metrics_usec=timestamp_usec;_collect_metrics(timestamp_usec)
		status_changed.emit(status())
	if _intervals.size()>=MAX_FRAMES:_finish("frame_limit")
	elif _gameplay_ms>=float(_requested_seconds)*1000.0:_finish("duration_reached")
	elif timestamp_usec-_started_usec>=MAX_WALL_SECONDS*1000000:_finish("wall_limit")

func _on_foreground(active:bool)->void:
	if not recording:return
	if _lifecycle.size()<64:_lifecycle.append({"foreground":active,"wall_seconds":float(Time.get_ticks_usec()-_started_usec)/1000000.0})
	status_changed.emit(status())

func _runtime_state()->Dictionary:
	if not is_instance_valid(game):return _last_state.duplicate(true)
	var settings:Dictionary={}
	var raw:Variant=game.get("settings")
	if raw is Dictionary:
		for key in ["quality","fps","adaptive","nature_volume","effects_volume","voice_volume","music_volume","show_fps","diagnostics"]:
			if raw.has(key):settings[key]=raw[key]
	settings["effective_frame_cap"]=Engine.max_fps
	settings["render_scale"]=game.get_viewport().scaling_3d_scale
	settings["time_scale"]=Engine.time_scale
	var audio:Node=game.get("soundscape")
	var save:Node=game.get("world_save")
	var life:Node=game.get("life")
	var product:Node=game.get("products")
	var player:Node3D=game.get("player")
	var context:Dictionary={"settings_visible":is_instance_valid(game.get("settings_panel")) and bool(game.settings_panel.visible),"scene_tree_paused":game.get_tree().paused}
	if is_instance_valid(player):
		context["position"]=[player.global_position.x,player.global_position.y,player.global_position.z]
		context["speed_mps"]=player.velocity.length();context["swimming"]=bool(player.get("swimming"))
		context["indoors"]=bool(player.get("indoors"))
	if is_instance_valid(product):
		context["vehicle_seat"]=int(product.seat)
		if is_instance_valid(product.phone):
			context["phone_open"]=bool(product.phone.is_open);context["phone_focus"]=bool(product.phone.focus_mode)
			context["phone_app"]=str(product.phone.ui.current_app)
		context["lan_state"]=str(product.lan.state) if is_instance_valid(product.lan) else "offline"
	var climate:Variant=game.get("climate")
	if climate!=null and climate.get("conditions") is Dictionary:
		var conditions:Dictionary=climate.conditions
		for key in ["hour","daylight","rain","fog","wind"]:context[key]=conditions.get(key,0)
	return {"settings":settings,"context":context,"shipping":{"inspection":bool(game.get("inspection")),"audio_enabled":is_instance_valid(audio) and bool(audio.enabled),"autosave_enabled":is_instance_valid(save) and bool(save.enabled),"autosave_count":int(save.saves) if is_instance_valid(save) else 0,"autosave_error":str(save.last_error) if is_instance_valid(save) else "unavailable","autosave_remote_write_blocked":bool(save._remote) if is_instance_valid(save) else false,"beach_ai_processing":is_instance_valid(life) and life.is_processing()}}

func _collect_metrics(timestamp_usec:int)->void:
	_last_state=_runtime_state()
	_configuration_changed=_configuration_changed or JSON.stringify(_last_state.settings)!=_settings_identity
	var engine_bytes:=int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var video_bytes:=int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	_peak_engine_bytes=maxi(_peak_engine_bytes,engine_bytes);_peak_video_bytes=maxi(_peak_video_bytes,video_bytes)
	if _observations.size()<MAX_WALL_SECONDS+2:
		_observations.append({"wall_seconds":float(timestamp_usec-_started_usec)/1000000.0,"gameplay_seconds":_gameplay_ms/1000.0,"engine_static_bytes":engine_bytes,"reported_video_bytes":video_bytes,"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"state":_last_state.duplicate(true)})

func _device_identity()->Dictionary:
	return {"platform":OS.get_name(),"os_version":OS.get_version(),"model_reported_by_os":OS.get_model_name(),"architecture":Engine.get_architecture_name(),"engine":Engine.get_version_info().string,"engine_build":Engine.get_version_info().hash,"display_server":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"rendering_driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"adapter_vendor":RenderingServer.get_video_adapter_vendor(),"audio_driver":AudioServer.get_driver_name(),"viewport_resolution":[int(game.get_viewport().get_visible_rect().size.x),int(game.get_viewport().get_visible_rect().size.y)],"window_resolution":[DisplayServer.window_get_size().x,DisplayServer.window_get_size().y],"screen_refresh_hz":DisplayServer.screen_get_refresh_rate(),"physical_device_independently_verified":false}

func _build_identity()->Dictionary:
	var result:Dictionary={"source_commit":"unavailable","embedded_build_info":false,"version":str(ProjectSettings.get_setting("application/config/version","unknown"))}
	var file:=FileAccess.open("res://assets/build_info.json",FileAccess.READ)
	if file==null or file.get_length()>65536:return result
	var parsed:Variant=JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		var sha:=str(parsed.get("source_commit",""));var pattern:=RegEx.new();pattern.compile("^[a-f0-9]{40}$")
		if pattern.search(sha)!=null:
			result["source_commit"]=sha;result["embedded_build_info"]=true
			result["version"]=str(parsed.get("version",result.version));result["build_kind"]=str(parsed.get("build_kind","unknown"))
	return result

static func summarize(intervals:PackedFloat64Array,frame_cap:int)->Dictionary:
	if intervals.is_empty():return {"available":false,"sample_count":0}
	var sorted:=intervals.duplicate();sorted.sort()
	var sum:=0.0;var over50:=0;var over100:=0;var over250:=0;var over_budget:=0
	var budget:=1000.0/float(maxi(frame_cap,1))
	for value in intervals:
		sum+=value
		if value>50.0:over50+=1
		if value>100.0:over100+=1
		if value>250.0:over250+=1
		if frame_cap>0 and value>budget*1.5:over_budget+=1
	var p50:float=sorted[maxi(0,ceili(float(sorted.size())*.50)-1)]
	var p95:float=sorted[maxi(0,ceili(float(sorted.size())*.95)-1)]
	var p99:float=sorted[maxi(0,ceili(float(sorted.size())*.99)-1)]
	return {"available":sum>0,"sample_count":intervals.size(),"duration_seconds":sum/1000.0,"average_fps":float(intervals.size())*1000.0/maxf(sum,.000001),"frame_p50_ms":p50,"frame_p95_ms":p95,"frame_p99_ms":p99,"p99_equivalent_fps":1000.0/maxf(p99,.000001),"maximum_frame_ms":sorted[-1],"slow_frames_over_50_ms":over50,"slow_frames_over_100_ms":over100,"slow_frames_over_250_ms":over250,"frames_over_1_5x_initial_cap_budget":over_budget,"initial_cap_frame_budget_ms":budget if frame_cap>0 else 0.0,"quantile_method":"nearest_rank","tail_metric":"1000 / p99 frame ms; not the mean of the slowest one percent"}

func status()->Dictionary:
	return {"recording":recording,"scenario":_scenario,"scenario_label":scenario_label(_scenario),"elapsed_seconds":_gameplay_ms/1000.0,"requested_seconds":_requested_seconds,"sample_count":_gameplay_count,"foreground":bool(meter.foreground) if is_instance_valid(meter) else true,"menu_seconds":_menu_ms/1000.0,"report_path":last_report_path,"summary":last_summary,"summary_text":format_summary(last_compact),"copy_text":JSON.stringify(last_compact,"\t") if not last_compact.is_empty() else "","error":last_error}

static func compact_report(report:Dictionary)->Dictionary:
	# A deliberately small, explicit allowlist: no positions, messages, contacts,
	# unique device identifiers or raw samples are copied to the clipboard.
	var compact:Dictionary={}
	for key in ["version","kind","scenario","scenario_label","scenario_source","started_unix_utc","wall_duration_seconds","requested_gameplay_seconds","end_reason","completed_requested_duration","timing_source","presentation_frame_timing","gameplay","menus","menu_policy","device","build","configuration_changed","peak_sampled_engine_static_bytes","peak_sampled_reported_video_bytes","memory_sampling","thermal","battery"]:
		if report.has(key):compact[key]=report[key]
	for phase in ["initial_state","final_state"]:
		var state:Dictionary=report.get(phase,{})
		compact[phase]={"settings":state.get("settings",{}),"shipping":state.get("shipping",{})}
	return compact

static func format_summary(value:Dictionary)->String:
	if value.is_empty():return "Зиндагии бозиро идора кунед; кадрҳо ва ҳолати воқеӣ сабт мешаванд."
	var result:Dictionary=value.get("gameplay",{})
	var device:Dictionary=value.get("device",{})
	var build:Dictionary=value.get("build",{})
	var initial:Dictionary=value.get("initial_state",{})
	var settings:Dictionary=initial.get("settings",{})
	var memory:=float(value.get("peak_sampled_engine_static_bytes",0))/1048576.0
	var video:=float(value.get("peak_sampled_reported_video_bytes",0))/1048576.0
	var lines:PackedStringArray=[]
	lines.append(str(value.get("scenario_label","Бозии одӣ")))
	lines.append("Бозӣ %.1f с · деворӣ %.1f с · %d кадр"%[float(result.get("duration_seconds",0)),float(value.get("wall_duration_seconds",0)),int(result.get("sample_count",0))])
	lines.append("FPS миёна %.1f · p99 баробар %.1f"%[float(result.get("average_fps",0)),float(result.get("p99_equivalent_fps",0))])
	lines.append("Кадр p50 / p95 / p99: %.1f / %.1f / %.1f мс"%[float(result.get("frame_p50_ms",0)),float(result.get("frame_p95_ms",0)),float(result.get("frame_p99_ms",0))])
	lines.append("Кадрҳои >50 / >100 / >250 мс: %d / %d / %d"%[int(result.get("slow_frames_over_50_ms",0)),int(result.get("slow_frames_over_100_ms",0)),int(result.get("slow_frames_over_250_ms",0))])
	lines.append("Қуллаи намунавии хотира: муҳаррик %.1f / видео %.1f MiB"%[memory,video])
	lines.append("Дастгоҳ: %s · %s"%[str(device.get("model_reported_by_os","номаълум")),str(device.get("platform","номаълум"))])
	lines.append("%s / %s · %s"%[str(device.get("renderer","номаълум")),str(device.get("rendering_driver","номаълум")),str(device.get("adapter","номаълум"))])
	lines.append("Экран %s · сифат %s · ҳадд %s FPS"%[str(device.get("viewport_resolution",[])),str(settings.get("quality","?")),str(settings.get("effective_frame_cap","?"))])
	lines.append("Манбаъ: "+str(build.get("source_commit","дастрас нест")))
	if bool(value.get("configuration_changed",false)):lines.append("Танзимот дар вақти сабт тағйир ёфтанд; муқоиса яксон нест.")
	lines.append("p99 баробар = 1000 / p99 мс; ин ченкунии намоиши физикии экран нест.")
	lines.append("Ҳарорат дастрас нест. Натиҷа ба ҳамин сабт ва дастгоҳ тааллуқ дорад.")
	return "\n".join(lines)

func _load_latest_report()->void:
	if not DirAccess.dir_exists_absolute(report_directory):return
	var latest:="";var newest:=0
	for filename in DirAccess.get_files_at(report_directory):
		if not filename.begins_with("OROM-benchmark-") or filename.get_extension()!="json":continue
		var path:=report_directory.path_join(filename);var modified:=int(FileAccess.get_modified_time(path))
		if modified>=newest:latest=path;newest=modified
	if latest.is_empty():return
	var file:=FileAccess.open(latest,FileAccess.READ)
	if file==null or file.get_length()>MAX_REPORT_BYTES:return
	var parsed:Variant=JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary) or parsed.get("kind")!="owner_operated_shipping_playtest" or not (parsed.get("gameplay") is Dictionary):return
	for key in ["device","build","initial_state","final_state"]:
		if not (parsed.get(key) is Dictionary):return
	if not (parsed.initial_state.get("settings") is Dictionary) or not (parsed.final_state.get("settings") is Dictionary):return
	if int(parsed.gameplay.get("sample_count",0))<2:return
	var compact:=compact_report(parsed)
	if JSON.stringify(compact).to_utf8_buffer().size()>65536:return
	last_report_path=latest;last_summary=parsed.gameplay.duplicate(true);last_compact=compact

static func scenario_label(id:String)->String:
	for scenario in SCENARIOS:
		if scenario.id==id:return scenario.label
	return "Бозии одӣ"

func _finish(reason:String)->Error:
	if not recording:return ERR_UNAVAILABLE
	recording=false
	if is_instance_valid(meter):meter.set_capture_enabled(false)
	var ended:=Time.get_ticks_usec();_collect_metrics(ended)
	var gameplay:=PackedFloat64Array();var menus:=PackedFloat64Array()
	for i in _intervals.size():
		if _menu_flags[i]==0:gameplay.append(_intervals[i])
		else:menus.append(_intervals[i])
	if gameplay.size()<2:
		last_error="Кадрҳои бозӣ барои натиҷа ҳанӯз кофӣ нестанд.";status_changed.emit(status());return ERR_UNAVAILABLE
	var cap:=int(_start_state.settings.get("effective_frame_cap",30))
	last_summary=summarize(gameplay,cap)
	var report:Dictionary={"version":1,"kind":"owner_operated_shipping_playtest","scenario":_scenario,"scenario_label":scenario_label(_scenario),"scenario_source":"owner_selected_label_not_automatic_activity_verification","started_unix_utc":_started_unix,"wall_duration_seconds":float(ended-_started_usec)/1000000.0,"requested_gameplay_seconds":_requested_seconds,"end_reason":reason,"completed_requested_duration":_gameplay_ms>=float(_requested_seconds)*1000.0,"timing_source":"monotonic_rendering_server_frame_post_draw","presentation_frame_timing":{"available":false,"reason":"RenderingServer callback timing is not Android compositor/presentation timing or GPU completion timing."},"gameplay":last_summary,"menus":summarize(menus,cap),"menu_policy":"Intervals ending while Settings is visible or the SceneTree is paused are retained separately and excluded from gameplay percentiles/duration.","raw_frame_intervals_ms":Array(_intervals),"raw_settings_menu_flags":Array(_menu_flags),"device":_device,"build":_build,"initial_state":_start_state,"final_state":_last_state,"configuration_changed":_configuration_changed,"observations":_observations,"lifecycle_events":_lifecycle,"peak_sampled_engine_static_bytes":_peak_engine_bytes,"peak_sampled_reported_video_bytes":_peak_video_bytes,"memory_sampling":"At start/end and approximately once per wall second; engine/video counters, not total device RAM or process RSS.","thermal":{"available":false,"reason":"No supported thermal sensor API is used by this build."},"battery":{"available":false,"reason":"Godot 4.6.3 exposes no portable battery measurement API used by this build; no battery percentage or drain is inferred."},"meter_start":_meter_start,"meter_end":meter.readout() if is_instance_valid(meter) else {},"limits":{"maximum_intervals":MAX_FRAMES,"maximum_gameplay_seconds":MAX_ACTIVE_SECONDS,"maximum_wall_seconds":MAX_WALL_SECONDS},"notes":["Owner controls the real world; the selected scenario is a label, not proof it was performed.","The recorder does not disable audio, AI or autosave; actual enabled state and save counters are recorded.","Long active frame stalls remain in raw data. Explicit background transitions reset the meter baseline.","FPS cap and screen refresh are configuration/OS metadata, never substituted for measured FPS.","A physical Galaxy A35 acceptance result needs that device and an actual reviewed run.","Serialization occurs after capture stops; ordinary in-game autosave remains within recorded gameplay."]}
	var saved:=_save_report(report)
	if saved==OK:last_compact=compact_report(report)
	status_changed.emit(status())
	if saved==OK:report_saved.emit(last_report_path,last_summary)
	return saved

func _save_report(report:Dictionary)->Error:
	var bytes:=JSON.stringify(report,"\t").to_utf8_buffer()
	if bytes.size()>MAX_REPORT_BYTES:last_error="Ҳаҷми натиҷаи санҷиш аз ҳад гузашт.";return ERR_OUT_OF_MEMORY
	var error:=DirAccess.make_dir_recursive_absolute(report_directory)
	if error!=OK:last_error="Ҷузвдони санҷиш сохта нашуд.";return error
	var existing:Array[Dictionary]=[];var stored_bytes:=0
	for filename in DirAccess.get_files_at(report_directory):
		if not filename.begins_with("OROM-benchmark-") or filename.get_extension()!="json":continue
		var path:=report_directory.path_join(filename);var file:=FileAccess.open(path,FileAccess.READ)
		if file!=null:
			var size:=file.get_length();stored_bytes+=size
			existing.append({"path":path,"bytes":size,"time":FileAccess.get_modified_time(path)})
	existing.sort_custom(func(a,b):return a.time<b.time)
	while not existing.is_empty() and (existing.size()>=MAX_REPORTS or stored_bytes+bytes.size()>MAX_STORAGE_BYTES):
		var oldest:Dictionary=existing.pop_front()
		if DirAccess.remove_absolute(oldest.path)!=OK:last_error="Ҷой барои натиҷаи нав холӣ нашуд.";return ERR_CANT_CREATE
		stored_bytes-=int(oldest.bytes)
	var path:=report_directory.path_join("OROM-benchmark-%d-%d.json"%[int(_started_unix),_started_usec])
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:last_error="Натиҷа навишта нашуд.";return FileAccess.get_open_error()
	file.store_buffer(bytes);file.flush();error=file.get_error();file.close()
	if error==OK:error=DirAccess.rename_absolute(path+".tmp",path)
	if error!=OK:last_error="Нигоҳ доштани натиҷа муяссар нашуд.";return error
	last_report_path=path;last_error="";return OK

func _exit_tree()->void:
	if recording:_finish("scene_closed")
	if is_instance_valid(meter):
		if meter.frame_observed.is_connected(_on_frame):meter.frame_observed.disconnect(_on_frame)
		if meter.foreground_changed.is_connected(_on_foreground):meter.foreground_changed.disconnect(_on_foreground)
