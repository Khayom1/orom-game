extends Node3D
## One persistent title/network shell; the district only mounts after the
## real menu selection. The archive and its saves remain untouched.
const DISTRICT_PATH := "res://game/yozgand/yozgand_real.tscn"
const Session = preload("res://game/yozgand/visit.gd")
const StartMenu = preload("res://game/yozgand/district_start_menu.gd")
const PerfReport:=preload("res://game/yozgand/district_perf_report.gd")
const A35Diagnostic:=preload("res://game/yozgand/a35_diagnostic.gd")
var a35_diagnostic:Node
const SpawnPreparation:=preload("res://game/yozgand/solo_spawn_preparation.gd")
var last_spawn_preparation:Dictionary={}
const SoloCheckpoint:=preload("res://game/yozgand/district_solo_checkpoint.gd")
const SOLO_SAVE_INTERVAL_MS:=6000
var _solo_mounted:=false
var _solo_district:=&"panj"
var _solo_due_ms:=0
var _solo_save_warned:=false
const ANDROID_MIC := "android.permission.RECORD_AUDIO"
const LAN_PATH := "res://game/yozgand/district_lan.gd"
var session: CanvasLayer
var menu:Control
var lan:Node
var proximity:Node
var three_proximity:Node
var quality:=2
var ultra_smaa:=false
var mobile_startup_profile:=false
var mount_stage:=""
var _mount_sequence:=0
const STARTUP_JOURNAL := "user://orom-startup-stage.txt"
const STAGE_LABELS := {
	"title":"Омодасозии бозӣ", "resources":"Кушодани файлҳои харита", "world":"Сохтани ноҳия",
	"terrain":"Омодасозии замин", "route":"Омодасозии роҳ то Панҷ", "homes":"Омодасозии хонаҳо",
	"public_sites":"Омодасозии биноҳои ҷамъиятӣ", "exteriors":"Омодасозии кӯчаҳо ва биноҳо",
	"foliage":"Омодасозии дарахтон", "courtyards":"Омодасозии ҳавлӣ",
	"valley":"Омодасозии водӣ", "streets":"Омодасозии роҳҳо", "approaches":"Пайваст кардани даромадгоҳҳо",
	"undergrowth":"Омодасозии сабзазор", "village_details":"Омодасозии маҳалла", "orchard":"Омодасозии боғҳо", "world_built":"Мавқеи оғоз муайян мешавад",
	"spawn_area":"Биноҳо ва сабзазори назди шумо бор мешаванд", "spawn_life":"Омодасозии мошинҳо ва рафтуомад",
	"spawn_light":"Омодасозии рӯшноӣ ва инъикос", "spawn_view":"Омодасозии тасвири аввал ва сояҳо",
	"view":"Омодасозии тасвир", "ready":"Бозӣ омода аст",
}
var handset_directory:="user://yozgand-panj/phone"
var _lobby_can_start:=false
var _closing:=false
var _loading:=false
var _mic_requested:=false
var _voice_allowed:=false
var _last_code_room:=false

func _ready()->void:
	mobile_startup_profile=OS.get_name()=="Android" or ((OS.has_feature("editor") or OS.has_feature("debug") or DisplayServer.get_name()=="headless") and "--android-safe-profile" in OS.get_cmdline_user_args())
	if mobile_startup_profile:get_tree().quit_on_go_back=false
	if OS.get_name()=="Android":Engine.max_fps=60
	var recovered_from:=_previous_startup_stage() if mobile_startup_profile else ""
	# One stable absolute RPC node path on both peers. LAN is never created or
	# bound on its own: buttons explicitly allocate it or leave it offline.
	lan=_make_network_node()
	if lan!=null:
		lan.name="DistrictLAN"
		add_child(lan)
		proximity=preload("res://game/yozgand/district_proximity_voice.gd").new()
		proximity.name="NearbyVoice"
		lan.add_child(proximity)
		three_proximity=preload("res://game/yozgand/district_three_voice.gd").new()
		three_proximity.name="ThreeNearbyVoice"
		lan.add_child(three_proximity)
		lan.lobby_ready.connect(_lobby_ready)
		lan.status_changed.connect(_network_status)
		lan.session_ended.connect(_network_ended)
		lan.game_requested.connect(_network_game)
		lan.guest_departure_ready.connect(_exit_to_title)
		lan.code_room_created.connect(menu_code_ready)
	var overlay:=CanvasLayer.new()
	overlay.name="DistrictTitleLayer"
	overlay.layer=125
	add_child(overlay)
	menu=StartMenu.new()
	menu.name="DistrictStartMenu"
	menu.mobile_startup_profile=mobile_startup_profile
	menu.diagnostic_mode=A35Diagnostic.enabled()
	menu.recovering_startup=not recovered_from.is_empty()
	menu.solo_requested.connect(_solo)
	if menu.has_signal("continue_requested"):menu.connect("continue_requested",_continue_solo)
	menu.friends_requested.connect(_friends_selected)
	get_tree().on_request_permissions_result.connect(_mic_result)
	menu.host_requested.connect(_host)
	menu.join_requested.connect(_join)
	menu.code_host_requested.connect(_host_code_room)
	menu.code_join_requested.connect(_join_code_room)
	menu.back_requested.connect(_cancel_lobby)
	menu.lobby_start_requested.connect(_host_start_game)
	menu.settings_changed.connect(_settings_changed)
	overlay.add_child(menu)
	if A35Diagnostic.enabled():menu.set_settings({"quality":3,"ultra_smaa":false})
	_settings_changed(menu.get_settings())
	menu.show_home()
	if A35Diagnostic.enabled():
		a35_diagnostic=A35Diagnostic.new()
		a35_diagnostic.name="A35Diagnostic"
		add_child(a35_diagnostic)
		a35_diagnostic.setup(self)
	_refresh_solo_continue()
	if not recovered_from.is_empty():menu.show_status("Оғози пешина қатъ шуд (%s). Танзимоти графикаат нигоҳ дошта шуд."%recovered_from)

# Last three seconds of real playable frames only. No network or persistent ID.
var _sample_start:=-1
var _sample_frames:=0
var _sample_largest_gap:=0
var _sample_last:=-1
# Abnormally long wall-clock gaps do not describe active frame cadence.
# Preserve them separately rather than silently making a real stall disappear.
var _sample_interruption_count:=0
var _sample_interruption_max_usec:=0
var _sample_intervals:=PackedFloat32Array()
var _fps_last_update:=-1
var _perf_view:RID
var _build_identity:=""
func _reset_perf_window()->void:
	_sample_start=-1
	_sample_last=-1
	_sample_frames=0
	_sample_largest_gap=0
	_sample_intervals.clear()
func _start_or_interrupt_perf_window(now:int)->bool:
	# Android may suspend between ticks without a delivered focus event.
	# This is not proof of a 112-second rendered frame: report that gap as
	# an interruption, discard the incomplete window, and start a fresh one.
	if _sample_last>=0 and PerfReport.is_long_interruption(now-_sample_last):
		_sample_interruption_count+=1
		_sample_interruption_max_usec=maxi(_sample_interruption_max_usec,now-_sample_last)
		_reset_perf_window()
	if _sample_start<0:
		_sample_start=now
		_sample_last=now
		_sample_frames=0
		_sample_largest_gap=0
		_sample_intervals.clear()
		return true
	return false
func _process(_delta:float)->void:
	if _solo_mounted and not A35Diagnostic.enabled() and is_instance_valid(session) and Time.get_ticks_msec()>=_solo_due_ms and not session._app_paused and session._app_focused:
		_save_solo()
	if mount_stage!="ready" or _loading or not is_instance_valid(session) or not session.visible or session._app_paused or not session._app_focused or session.visit_controls.menu_open:
		_reset_perf_window()
		return
	var now:=Time.get_ticks_usec()
	var rid:RID=session.viewport.get_viewport_rid()
	if _perf_view!=rid:
		_perf_view=rid;menu.last_perf_sample="";_reset_perf_window();_fps_last_update=-1
		_sample_interruption_count=0;_sample_interruption_max_usec=0
		if DisplayServer.get_name()!="headless":RenderingServer.viewport_set_measure_render_time(rid,true)
	if _fps_last_update<0 or now-_fps_last_update>=500_000:
		_fps_last_update=now
		session.set_live_fps(Engine.get_frames_per_second())
	if _start_or_interrupt_perf_window(now):return
	_sample_frames+=1
	_sample_intervals.append(float(now-_sample_last)*.001)
	_sample_largest_gap=maxi(_sample_largest_gap,now-_sample_last)
	_sample_last=now
	var elapsed:=now-_sample_start
	if elapsed<3_000_000:return
	var size_px:Vector2i=session.viewport.size
	var calls:int=session.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var triangles:int=session.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var shadow_calls:int=session.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_sample_intervals.sort()
	var p95:=_sample_intervals[clampi(ceili(float(_sample_intervals.size())*.95)-1,0,_sample_intervals.size()-1)]
	var memory:=OS.get_memory_info()
	if _build_identity.is_empty() and FileAccess.file_exists("res://assets/build_info.json"):
		var identity:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/build_info.json"))
		if identity is Dictionary:_build_identity=str(identity.get("version",""))+" / "+str(identity.get("source_commit","")).left(12)
	var mode:="якнафара" if session.lan_role.is_empty() else "бо дӯст"
	if is_instance_valid(session.fleet) and session.fleet.aboard:mode+="; мошин"
	elif is_instance_valid(session.taxi_ride) and session.taxi_ride.aboard:mode+="; мусофири таксӣ"
	else:mode+="; пиёда"
	var gpu:=0.;var render_cpu:=0.
	if DisplayServer.get_name()!="headless":
		gpu=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		render_cpu=RenderingServer.viewport_get_measured_render_time_cpu(rid)
	menu.last_perf_sample=PerfReport.format_report({
		"model":OS.get_model_name(),"platform":OS.get_name(),"os":OS.get_version(),
		"cpu":OS.get_processor_name(),"cores":OS.get_processor_count(),"adapter":RenderingServer.get_video_adapter_name(),
		"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"engine":Engine.get_version_info().string,"build":_build_identity if not _build_identity.is_empty() else str(ProjectSettings.get_setting("application/config/version","номаълум")),
		"mode":mode,"quality":quality,"resolution":size_px,"scale":session.viewport.scaling_3d_scale,
		"refresh":DisplayServer.screen_get_refresh_rate(),"cap":Engine.max_fps,
		"msaa":["хомӯш","2×","4×","8×"][clampi(int(session.viewport.msaa_3d),0,3)],
		"smaa":session.viewport.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA,
		"shadow_atlas":"4096×4096 (Ultra)" if quality==3 else str(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size")),
		"seconds":float(elapsed)/1e6,"frames":_sample_frames,"fps":1e6*_sample_frames/elapsed,
		"mean_ms":.001*elapsed/_sample_frames,"p95_ms":p95,"max_ms":.001*_sample_largest_gap,
		"interruption_count":_sample_interruption_count,"interruption_max_ms":.001*_sample_interruption_max_usec,
		"draws":calls,"triangles":triangles,"shadow_draws":shadow_calls,
		"process_ms":1000.*Performance.get_monitor(Performance.TIME_PROCESS),
		"physics_ms":1000.*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),"render_cpu_ms":render_cpu,"gpu_ms":gpu,
		"engine_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"ram_total":float(memory.get("physical",0)),"ram_available":float(memory.get("available",0))})
	_sample_intervals.clear()
	_sample_start=now
	_sample_frames=0
	_sample_largest_gap=0

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_IN]:
		_reset_perf_window()
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST]:_save_solo()
	if what!=NOTIFICATION_WM_GO_BACK_REQUEST or not mobile_startup_profile or not is_instance_valid(menu):return
	# WM_GO_BACK_REQUEST is not a key event on Android. Back through the
	# current layer, never terminate a live world/lobby from an incidental tap.
	if _loading:
		_exit_to_title()
	elif is_instance_valid(session):
		session.handle_system_back()
	elif menu.page!="home":
		menu._back()
	else:
		get_tree().quit()

func _make_network_node()->Node:
	if A35Diagnostic.enabled():return null
	var script:=load(LAN_PATH) as Script if ResourceLoader.exists(LAN_PATH,"Script") else null
	return script.new() if script!=null else null

func _settings_changed(values:Dictionary)->void:
	quality=clampi(int(values.get("quality",2)),0,3 if mobile_startup_profile else 2)
	ultra_smaa=values.get("ultra_smaa",false)==true
	if A35Diagnostic.enabled():
		quality=3
		ultra_smaa=false
	get_viewport().scaling_3d_scale = 1.0

func _has_mic_permission()->bool:
	return OS.get_name()!="Android" or ANDROID_MIC in OS.get_granted_permissions()

func _friends_selected()->void:
	if A35Diagnostic.enabled():return
	# One system prompt, only after the real Friends button was tapped.
	# No input stream exists in this menu or while a lobby is waiting.
	_voice_allowed=_has_mic_permission()
	if not _voice_allowed:
		if not _mic_requested:
			_mic_requested=true
			OS.request_permission(ANDROID_MIC)
		else:
			menu.show_status("Бе иҷозати микрофон ҳам бозӣ кардан мумкин аст.")

func _mic_result(permission:String,granted:bool)->void:
	if permission!=ANDROID_MIC or not _mic_requested:return
	_voice_allowed=granted and _has_mic_permission()
	if is_instance_valid(proximity):proximity.set_mic_permission(_voice_allowed)
	if is_instance_valid(three_proximity):three_proximity.set_mic_permission(_voice_allowed)
	if not _voice_allowed and is_instance_valid(menu) and menu.visible:
		menu.show_status("Микрофон иҷозат надорад. Метавонӣ бе фиристодани овоз бозӣ кунӣ.")

func _solo()->void:
	if _loading or is_instance_valid(session):return
	# Called after New Game confirmation, never by Continue.
	var preserved:=OK if A35Diagnostic.enabled() else SoloCheckpoint.preserve_previous()
	if preserved!=OK:
		menu.show_status("Захираи пешина нигоҳ дошта нашуд. Бозии нав оғоз нашуд.",true)
		return
	_cancel_lobby()
	_solo_district=menu.solo_start
	_mount(false)

func _continue_solo()->void:
	if A35Diagnostic.enabled():return
	if _loading or is_instance_valid(session):return
	var checkpoint:=SoloCheckpoint.read_save()
	if checkpoint.is_empty():
		_refresh_solo_continue()
		menu.show_status("Захираи бозии якнафара дастрас нест.",true)
		return
	_cancel_lobby()
	_solo_district=StringName(checkpoint.district)
	menu.solo_start=_solo_district
	_mount(false,checkpoint)

func _refresh_solo_continue()->void:
	if is_instance_valid(menu) and menu.has_method("set_continue_available"):
		menu.set_continue_available(false if A35Diagnostic.enabled() else SoloCheckpoint.valid_save())

func _save_solo()->void:
	if A35Diagnostic.enabled():return
	if not _solo_mounted or _loading or not is_instance_valid(session):return
	_solo_due_ms=Time.get_ticks_msec()+SOLO_SAVE_INTERVAL_MS
	var value:Dictionary=session.capture_solo_checkpoint(_solo_district)
	# Refuse an unsafe transient state instead of overwriting a valid save.
	if value.is_empty():return
	var result:=SoloCheckpoint.save(value)
	if result!=OK and not _solo_save_warned:
		_solo_save_warned=true
		push_warning("Could not save the Solo session: "+error_string(result))

func _host()->void:
	if _loading or is_instance_valid(session):return
	_last_code_room=false
	if not is_instance_valid(lan):
		menu.show_status("Пайвасти маҳаллӣ дастрас нест.",true)
		return
	_lobby_can_start=false
	var result:Error=lan.host()
	if result!=OK:
		menu.set_connecting(false)
		menu.show_status("Wi-Fi ё нуқтаи дастрасиро фаъол кунед, баъд боз кӯшиш кунед." if result==ERR_UNAVAILABLE else "Сохтани бозии маҳаллӣ муяссар нашуд (%s)."%error_string(result),true)
		return
	menu.show_lobby(lan.local_address_text())
	menu.set_lobby_start_available(true)
	if menu.has_method("set_lobby_peer_present"):menu.set_lobby_peer_present(false)

func _join(address:String)->void:
	if _loading or is_instance_valid(session):return
	_last_code_room=false
	if not is_instance_valid(lan):
		menu.show_status("Пайвасти маҳаллӣ дастрас нест.",true)
		return
	menu.set_connecting(true)
	var result:Error=lan.join(address)
	if result!=OK:
		menu.set_connecting(false)
		menu.show_status("Пайваст шудан муяссар нашуд (%s)."%error_string(result),true)

func _host_code_room()->void:
	if _loading or is_instance_valid(session) or not is_instance_valid(lan):return
	_last_code_room=true
	if lan.host_room()!=OK:
		menu.set_connecting(false)
		menu.show_status("Пайвасти интернетии бозӣ дар ин версия дастрас нест.",true)

func _join_code_room(code:String)->void:
	if _loading or is_instance_valid(session) or not is_instance_valid(lan):return
	_last_code_room=true
	if lan.join_room(code)!=OK:
		menu.set_connecting(false)
		menu.show_status("Рамз ё дастрасии сервери бозиро санҷ.",true)

func menu_code_ready(code:String,capacity:int)->void:
	if is_instance_valid(menu) and not is_instance_valid(session):
		menu.show_code_lobby(code,capacity)
		menu.set_lobby_start_available(true)

func _lobby_ready(can_start:bool)->void:
	_lobby_can_start=can_start
	if not is_instance_valid(menu) or is_instance_valid(session):return
	if lan.role=="host":
		menu.set_lobby_start_available(true)
		if menu.has_method("set_lobby_peer_present"):menu.set_lobby_peer_present(can_start)
		if can_start:menu.show_status("Меҳмонон: %d аз %d. «Якҷоя оғоз кардан»-ро зер кунед."%[lan.guest_count(),lan.room_capacity()])
	else:
		menu.set_connecting(true)
		menu.show_status("Пайваст шудед. Оғози бозиро интизор шавед.")

func _network_status(message:String)->void:
	if is_instance_valid(menu) and not is_instance_valid(session) and not _loading:
		menu.show_status(message)

func _host_start_game()->void:
	if not is_instance_valid(lan) or not lan.start_game():
		menu.show_status("Ҳуҷраи маҳаллӣ ҳоло омода нест.",true)

func _network_game()->void:
	if _loading or is_instance_valid(session) or not is_instance_valid(lan):return
	_mount(true)

func _mount(networked:bool,solo_checkpoint:Dictionary={})->void:
	last_spawn_preparation={}
	_loading=true
	_mount_sequence+=1
	var ticket:=_mount_sequence
	menu.show_loading()
	record_mount_stage("title")
	# Yield long enough for the real title to present before any world work.
	await get_tree().process_frame
	await get_tree().process_frame
	if ticket!=_mount_sequence or not _loading:return
	# Stop an in-flight title preview from claiming the same native GLTF load.
	if menu.has_method("finish_showcase_io"):await menu.call("finish_showcase_io")
	if ticket!=_mount_sequence or not _loading:return
	record_mount_stage("resources")
	var source:PackedScene
	if DisplayServer.get_name()=="headless":
		# Dummy backend avoids concurrent renderer resource creation in QA.
		source=load(DISTRICT_PATH) as PackedScene
	else:
		var result:=ResourceLoader.load_threaded_request(DISTRICT_PATH,"PackedScene")
		if result==OK or result==ERR_BUSY:
			while ResourceLoader.load_threaded_get_status(DISTRICT_PATH)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
				if ticket!=_mount_sequence or not _loading:return
			if ResourceLoader.load_threaded_get_status(DISTRICT_PATH)==ResourceLoader.THREAD_LOAD_LOADED:
				source=ResourceLoader.load_threaded_get(DISTRICT_PATH) as PackedScene
	if source==null:
		return_to_menu("Файлҳои ноҳияи Ёзғанд–Панҷ кушода нашуданд.")
		return
	record_mount_stage("world")
	var scene:CanvasLayer=Session.new()
	scene.name="DistrictSession"
	session=scene
	if networked:
		scene.lan_role=lan.role
		scene.lan_car_slot=lan.local_slot
	add_child(scene)
	await scene.open_primary(self,source)
	if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
	if not scene.active():
		return_to_menu("Кушодани ноҳияи Ёзғанд–Панҷ муяссар нашуд.")
		return
	if not networked:
		if not solo_checkpoint.is_empty():
			var resumed:bool=await scene.restore_solo_checkpoint(solo_checkpoint)
			if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
			if not resumed:
				_exit_to_title()
				menu.show_status("Мавқеи захирашуда ҳоло бехатар нест. Захираи шумо тағйир наёфт.",true)
				return
		var fence:=SpawnPreparation.new()
		var prepared:bool=await fence.run(self,scene,ticket)
		if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
		last_spawn_preparation=fence.report
		if not prepared:
			push_warning("Solo spawn was not ready: "+fence.error)
			_exit_to_title()
			menu.show_status("Маҳалли оғоз пурра бор нашуд. Аз нав кӯшиш кунед.",true)
			return
		if scene.solo_resume_recovered and SoloCheckpoint.preserve_previous()!=OK:
			_exit_to_title()
			menu.show_status("Захираи аслӣ нигоҳ дошта нашуд. Маълумот тағйир наёфт.",true)
			return
	if networked:
		var resume:Array=lan.take_resume_checkpoint()
		var condition:PackedByteArray=lan.take_resume_condition()
		if not resume.is_empty():await scene.restore_guest_checkpoint(resume,condition)
		if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
		lan.mount_world(scene.world,scene.visitor)
		if lan.has_method("mount_fleet"):lan.mount_fleet(scene.fleet)
		# The Android permission dialog can complete while the guest loads.
		# Re-read at the actual LAN mount instead of trusting a stale result.
		_voice_allowed=_has_mic_permission()
		proximity.mount_session(scene,_voice_allowed)
		three_proximity.mount_session(scene,_voice_allowed)
	record_mount_stage("view")
	scene.viewport.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	await get_tree().process_frame
	if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
	if menu.has_method("fade_menu_music_for_world"):await menu.fade_menu_music_for_world()
	if ticket!=_mount_sequence or not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
	if not networked:scene.release_spawn_input()
	menu.set_loading_stage("ready", STAGE_LABELS["ready"])
	menu.hide()
	_loading=false
	mount_stage="ready"
	if is_instance_valid(a35_diagnostic):a35_diagnostic.stage("ready")
	_solo_mounted=not networked
	_solo_save_warned=false
	_save_solo()
	if not networked and scene.solo_resume_recovered:
		scene.fleet._message("Бозӣ аз ҷои бехатар идома ёфт. Захираи пешина нигоҳ дошта шуд.")
	print("OROM_STARTUP ready")
	if mobile_startup_profile:_clear_after_presented(ticket)

func record_mount_stage(stage:String)->void:
	# A built district is not a presentable local view yet.
	if _loading and stage=="ready":stage="world_built"
	mount_stage=stage
	if is_instance_valid(a35_diagnostic):a35_diagnostic.stage(stage)
	print("OROM_STARTUP ",stage)
	if is_instance_valid(menu) and menu.page=="loading":
		menu.set_loading_stage(stage,str(STAGE_LABELS.get(stage,"Омодасозии манзара"))+"…")
	if mobile_startup_profile:
		var mark:=FileAccess.open(STARTUP_JOURNAL,FileAccess.WRITE)
		if mark!=null:mark.store_line(stage)

func _previous_startup_stage()->String:
	if not FileAccess.file_exists(STARTUP_JOURNAL):return ""
	var value:=FileAccess.get_file_as_string(STARTUP_JOURNAL).strip_edges()
	return value.left(32) if value.is_valid_identifier() else "startup"

func _clear_after_presented(ticket:int)->void:
	# Keep a small local breadcrumb if the process dies during the first
	# seconds of presentation. No personal data, network, or claim of FPS.
	var started:=Time.get_ticks_msec()
	var frames:=0
	while frames<30 or Time.get_ticks_msec()-started<3000:
		await get_tree().process_frame
		if ticket!=_mount_sequence or not is_instance_valid(session):return
		frames+=1
	_clear_startup_journal()

func _clear_startup_journal()->void:
	if mobile_startup_profile and FileAccess.file_exists(STARTUP_JOURNAL):DirAccess.remove_absolute(STARTUP_JOURNAL)

func _cancel_lobby()->void:
	if is_instance_valid(proximity):proximity.reset_session()
	if is_instance_valid(three_proximity):three_proximity.reset_session()
	if not is_instance_valid(lan) or lan.role.is_empty():return
	_closing=true
	lan.leave()
	_closing=false
	_lobby_can_start=false

func _network_ended(reason:String)->void:
	if _closing:return
	_lobby_can_start=false
	return_to_menu(reason)

func return_to_menu(reason:String="")->void:
	if reason.is_empty() and is_instance_valid(lan) and lan.finish_guest_departure():
		# The final position receipt may take a fraction of a second. The
		# user's microphone and call end at the exit tap, not at the ACK.
		lan.call_hangup()
		if is_instance_valid(proximity):proximity.reset_session()
		if is_instance_valid(three_proximity):three_proximity.reset_session()
		return
	_exit_to_title(reason)

func _exit_to_title(reason:String="")->void:
	_save_solo()
	_solo_mounted=false
	_mount_sequence+=1
	_clear_startup_journal()
	mount_stage=""
	_perf_view=RID();_reset_perf_window();_sample_interruption_count=0;_sample_interruption_max_usec=0
	_cancel_lobby()
	if is_instance_valid(session):
		session.hide()
		session.process_mode=Node.PROCESS_MODE_DISABLED
		session.queue_free()
		session=null
	_loading=false
	menu.show()
	if reason.is_empty():
		menu.show_home()
		_refresh_solo_continue()
	else:
		if _last_code_room:menu.show_code_room()
		else:menu.show_friends()
		menu.set_connecting(false)
		menu.show_status(reason,true)

func reset_district()->void:
	return_to_menu()
