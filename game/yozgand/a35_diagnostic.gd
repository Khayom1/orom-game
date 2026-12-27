extends Node
## Only the isolated diagnostic APK activates this controller.
## The primary game and its saves are not changed.
const UHD:=Vector2i(3840,2160)
const REPORT_PATH:="user://a35-diagnostic.json"
const STARTUP_PATH:="user://a35-diagnostic-startup.json"
const PHASES:=["native","uhd","native_return"]
const WARM_MS:=6000
const SAMPLE_MS:=20000
const MAX_FRAMES:=5000
var game:Node
var status:Label
var start_button:Button
var copy_button:Button
var report:Dictionary={}
var phase:=-1
var state:="idle"
var phase_started:=0
var expected:=Vector2i.ZERO
var last_frame:=-1
var auto_started:=false
var frames:=PackedFloat64Array()
var gpus:=PackedFloat64Array()
var cpus:=PackedFloat64Array()
var script_times:=PackedFloat64Array()
var physics:=PackedFloat64Array()
var draws:=PackedFloat64Array()
var tris:=PackedFloat64Array()
var shadow:=PackedFloat64Array()
var video:=PackedFloat64Array()
var engine:=PackedFloat64Array()
var sample_gpu_missing:=0
var sample_cpu_missing:=0
var sample_quality_ok:=true
var sample_start_mode:=""
var begin_aa:=-1
var begin_post:=-1
var begin_lod:=0.
var sample_started_ms:=0
var lifecycle_count:=0
var last_draw_id:=-1
var skipped_draw_indices:=0
var duplicate_draw_indices:=0
var last_monitor_ms:=-1
var warm_draws:=0
var warm_pipeline_start:=0
var warm_pipeline_last:=0
var warm_quiet:=0
var sample_pipeline_start:=0
var restore_pending:=false
var startup_rows:Array=[]
var startup_since:=0

static func enabled()->bool:
 return OS.has_feature("a35_diagnostic") or ((OS.get_name()!="Android" and (OS.has_feature("editor") or OS.has_feature("debug") or DisplayServer.get_name()=="headless")) and "--a35-diagnostic" in OS.get_cmdline_user_args())
static func percentile(a:PackedFloat64Array,p:float)->float:
 if a.is_empty():return -1.
 var sorted:=a.duplicate();sorted.sort()
 return sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]
static func average(a:PackedFloat64Array)->float:
 if a.is_empty():return -1.
 var total:=0.
 for x:float in a:total+=x
 return total/a.size()
static func valid_ms(x:float)->bool:return is_finite(x) and x>0.
static func statistics(a:PackedFloat64Array)->Dictionary:
 return {"count":a.size(),"mean":average(a),"p50":percentile(a,.5),"p95":percentile(a,.95),"p99":percentile(a,.99),"max":percentile(a,1.)}
static func measured_pass(row:Dictionary)->bool:
 # Conservative local sample criterion; not a device-wide certification.
 return row.get("exact_extent_quality",false) and row.get("seconds",0.)>=19.5 and row.get("fps",0.)>=59.5 and row.get("frame_ms",{}).get("p95",INF)<=1000./60. and row.get("gpu_missing",1)==0 and row.get("skipped_draw_indices",1)==0 and row.get("duplicate_draw_indices",1)==0 and row.get("gpu_ms",{}).get("p95",INF)>0 and row.get("gpu_ms",{}).get("p95",INF)<=1000./60. and row.get("interrupted",true)==false

func setup(owner_game:Node)->void:
 game=owner_game
 process_mode=Node.PROCESS_MODE_ALWAYS
 if FileAccess.file_exists(REPORT_PATH):
  var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(REPORT_PATH))
  if saved is Dictionary:
   report=saved
   auto_started=true
   if report.get("status")=="running":
    report.status="previous_test_interrupted"
    report.note="App ended before all phases completed; no 4K/60 certification."
    _persist()
 if FileAccess.file_exists(STARTUP_PATH):
  var previous:Variant=JSON.parse_string(FileAccess.get_file_as_string(STARTUP_PATH))
  if previous is Dictionary and previous.get("stage","")!="ready":
   report.previous_startup=previous;auto_started=true
   if not report.has("status"):report.status="startup_interrupted"
 var overlay:=CanvasLayer.new();overlay.name="A35DiagnosticOverlay";overlay.layer=200;add_child(overlay)
 var panel:=HBoxContainer.new();panel.name="A35DiagnosticControls";overlay.add_child(panel)
 panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
 panel.position=Vector2(10,32)
 status=Label.new();status.name="A35DiagnosticStatus";status.text="A35 TEST";status.add_theme_font_size_override("font_size",14);status.add_theme_color_override("font_outline_color",Color.BLACK);status.add_theme_constant_override("outline_size",4)
 status.mouse_filter=Control.MOUSE_FILTER_IGNORE;panel.add_child(status)
 start_button=Button.new();start_button.name="A35Start";start_button.text="▶";start_button.tooltip_text="Оғози санҷиш";start_button.custom_minimum_size=Vector2(44,42);start_button.pressed.connect(_start);panel.add_child(start_button)
 copy_button=Button.new();copy_button.name="A35Copy";copy_button.text="📋";copy_button.tooltip_text="Нусхаи натиҷа";copy_button.custom_minimum_size=Vector2(44,42);copy_button.pressed.connect(_copy);panel.add_child(copy_button)
 RenderingServer.frame_post_draw.connect(_post_draw)
 if not report.is_empty():status.text="A35 "+("НОПУРРА" if report.get("status")!="complete" else "НАТИҶА")
func _exit_tree()->void:
 if RenderingServer.frame_post_draw.is_connected(_post_draw):RenderingServer.frame_post_draw.disconnect(_post_draw)
func pipeline_count()->int:
 return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
func stage(value:String)->void:
 if value=="title" or startup_rows.is_empty():startup_rows.clear();startup_since=Time.get_ticks_msec()
 startup_rows.append({"stage":value,"ms":Time.get_ticks_msec()-startup_since})
 _write_json(STARTUP_PATH,{"stage":value,"rows":startup_rows})
func _session()->Node:
 if not is_instance_valid(game) or not is_instance_valid(game.session):return null
 return game.session
func _eligible()->bool:
 var s:=_session()
 return is_instance_valid(s) and game.mount_stage=="ready" and not game._loading and s.lan_role.is_empty() and s.visible and not s._app_paused and s._app_focused and not s.visit_controls.menu_open and s.viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED
func _mode()->String:
 var s:=_session()
 if not is_instance_valid(s):return "none"
 if is_instance_valid(s.fleet) and s.fleet.aboard:return "vehicle"
 if is_instance_valid(s.taxi_ride) and s.taxi_ride.aboard:return "taxi_passenger"
 return "walking"
func _device()->Dictionary:
 var build:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/build_info.json")) if FileAccess.file_exists("res://assets/build_info.json") else {}
 var mem:=OS.get_memory_info()
 return {"model":OS.get_model_name(),"os":OS.get_name(),"version":OS.get_version(),"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().string,"build":build if build is Dictionary else {},"screen":[DisplayServer.window_get_size().x,DisplayServer.window_get_size().y],"refresh_hz":DisplayServer.screen_get_refresh_rate(),"fps_cap":Engine.max_fps,"ram_bytes":mem.get("physical",-1),"available_ram_bytes":mem.get("available",-1)}
func _start()->void:
 if not _eligible() or state!="idle" or DisplayServer.get_name()=="headless":return
 auto_started=true;phase=-1;lifecycle_count=0
 report={"schema":1,"status":"running","device":_device(),"startup":startup_rows.duplicate(true),"phases":[],"note":"Actual game viewport render cadence, not Android panel presentation. Native and 4K stock Ultra AA differ. GPU/CPU viewport timestamps are latest available; process and physics are 1s window maxima, not additive. No whole-game certification or telemetry upload."}
 _next()
func _next()->void:
 phase+=1
 if phase>=PHASES.size():
  _finish("complete")
  return
 var s:=_session()
 if not is_instance_valid(s):_finish("session_lost");return
 state="warm";phase_started=Time.get_ticks_msec();warm_draws=0;warm_quiet=0;warm_pipeline_start=pipeline_count();warm_pipeline_last=warm_pipeline_start
 expected=UHD if PHASES[phase]=="uhd" else game.get_window().size
 report.current_phase=PHASES[phase]
 report.requested_extent=[expected.x,expected.y]
 _persist() # crash-safe breadcrumb before attempting the larger allocation
 if not s.request_a35_extent(UHD if PHASES[phase]=="uhd" else Vector2i.ZERO):
  _finish("unsupported_render_extent");return
 RenderingServer.viewport_set_measure_render_time(s.viewport.get_viewport_rid(),true)
 status.text="A35 %d/3 %s"%[phase+1,"4K" if expected==UHD else "NATIVE"]
func _clear_samples()->void:
 frames.clear();gpus.clear();cpus.clear();script_times.clear();physics.clear();draws.clear();tris.clear();shadow.clear();video.clear();engine.clear()
 sample_gpu_missing=0;sample_cpu_missing=0;sample_quality_ok=true;last_frame=-1;last_draw_id=-1;skipped_draw_indices=0;duplicate_draw_indices=0;last_monitor_ms=-1
func _process(_delta:float)->void:
 if restore_pending and _eligible():
  var restore_session:=_session();restore_session.request_a35_extent(Vector2i.ZERO);restore_pending=false
 if start_button!=null:start_button.disabled=not _eligible() or state!="idle" or restore_pending
 if not auto_started and _eligible() and DisplayServer.get_name()!="headless":_start()
 if state=="idle":return
 if not _eligible():_finish("interrupted");return
 if state=="warm" and ((Time.get_ticks_msec()-phase_started>=WARM_MS and warm_draws>=15 and warm_quiet>=4) or Time.get_ticks_msec()-phase_started>=15000):
  var s:=_session();var v:SubViewport=s.viewport
  var aa:Viewport.MSAA=s._native_surface_samples(expected.x*expected.y)
  if v.size!=expected or Vector2i(v.get_texture().get_size())!=expected or v.scaling_3d_scale!=1. or not bool(v.get_meta(&"orom_ultra",false)) or v.msaa_3d!=aa or v.screen_space_aa!=(Viewport.SCREEN_SPACE_AA_SMAA if aa==Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED):
   _finish("extent_or_quality_not_applied");return
  _clear_samples()
  begin_aa=int(v.msaa_3d);begin_post=int(v.screen_space_aa);begin_lod=v.mesh_lod_threshold
  sample_start_mode=_mode();sample_started_ms=Time.get_ticks_msec();sample_pipeline_start=pipeline_count();last_frame=-1;last_draw_id=-1
  state="sample"
 elif state=="sample" and Time.get_ticks_msec()-sample_started_ms>=SAMPLE_MS:
  _record(false);_next()
func _post_draw()->void:
 if not _eligible():return
 if state=="warm":
  warm_draws+=1;var p:=pipeline_count();warm_quiet=warm_quiet+1 if p==warm_pipeline_last else 0;warm_pipeline_last=p
  return
 if state!="sample":return
 var now:=Time.get_ticks_usec();var index:=Engine.get_frames_drawn()
 if last_frame<0:last_frame=now;last_draw_id=index;return
 if index<=last_draw_id:duplicate_draw_indices+=1;return
 if index>last_draw_id+1:skipped_draw_indices+=index-last_draw_id-1
 last_draw_id=index
 if frames.size()>=MAX_FRAMES:return
 frames.append(float(now-last_frame)*.001);last_frame=now
 var s:=_session();var v:SubViewport=s.viewport;var rid:=v.get_viewport_rid()
 sample_quality_ok=sample_quality_ok and v.size==expected and v.scaling_3d_scale==1. and int(v.msaa_3d)==begin_aa and int(v.screen_space_aa)==begin_post and v.mesh_lod_threshold==begin_lod and bool(v.get_meta(&"orom_ultra",false))
 var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
 var cpu:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
 if valid_ms(gpu):gpus.append(gpu)
 else:sample_gpu_missing+=1
 if valid_ms(cpu):cpus.append(cpu)
 else:sample_cpu_missing+=1
 draws.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
 tris.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
 shadow.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
 # Godot 4.6.3 refreshes TIME_PROCESS and TIME_PHYSICS_PROCESS as
 # maxima over approximately one second, not per-tick CPU durations.
 if last_monitor_ms<0 or Time.get_ticks_msec()-last_monitor_ms>=1000:
  last_monitor_ms=Time.get_ticks_msec()
  var proc:=1000.*Performance.get_monitor(Performance.TIME_PROCESS)
  var phys:=1000.*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
  if valid_ms(proc):script_times.append(proc)
  if valid_ms(phys):physics.append(phys)
  var mem:=Performance.get_monitor(Performance.MEMORY_STATIC)
  var vmem:=Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
  if valid_ms(mem):engine.append(mem)
  if valid_ms(vmem):video.append(vmem)
func _record(interrupted:bool)->void:
 var elapsed:=float(Time.get_ticks_msec()-sample_started_ms)*.001
 var session:=_session()
 var actual:Vector2i=session.viewport.size if is_instance_valid(session) else Vector2i.ZERO
 var row:Dictionary={"phase":PHASES[phase],"requested_extent":[expected.x,expected.y],"extent":[actual.x,actual.y],"exact_extent_quality":actual==expected and sample_quality_ok and not frames.is_empty() and not tris.is_empty() and percentile(tris,0.)>0. and percentile(draws,0.)>0.,"start_mode":sample_start_mode,"end_mode":_mode(),"seconds":elapsed,"wall_sample_seconds":float(Time.get_ticks_msec()-sample_started_ms)*.001,"fps":float(frames.size())/elapsed if elapsed>0. else 0.,"frame_ms":statistics(frames),"skipped_draw_indices":skipped_draw_indices,"duplicate_draw_indices":duplicate_draw_indices,"warm_draws":warm_draws,"warm_pipeline_delta":warm_pipeline_last-warm_pipeline_start,"warm_quiet":warm_quiet,"sample_pipeline_delta":pipeline_count()-sample_pipeline_start,"gpu_ms":statistics(gpus),"render_cpu_ms":statistics(cpus),"process_window_max_ms":statistics(script_times),"physics_step_window_max_ms":statistics(physics),"draws":statistics(draws),"triangles":statistics(tris),"shadow_draws":statistics(shadow),"engine_bytes":statistics(engine),"video_bytes":statistics(video),"gpu_missing":sample_gpu_missing,"render_cpu_missing":sample_cpu_missing,"msaa_enum":begin_aa,"smaa":begin_post==Viewport.SCREEN_SPACE_AA_SMAA,"lod_threshold":begin_lod,"fps_cap":Engine.max_fps,"interrupted":interrupted}
 row.measured_sample_60=measured_pass(row)
 report.phases.append(row);_persist()
func _finish(result:String)->void:
 if state=="sample" and result!="complete" and phase>=0 and phase<PHASES.size():_record(true)
 var s:=_session()
 if is_instance_valid(s):
  if result=="lifecycle_interrupted":restore_pending=true
  else:s.request_a35_extent(Vector2i.ZERO)
 state="idle";report.status=result;report.lifecycle_interruptions=lifecycle_count
 report.erase("current_phase")
 var uhd_pass:=false
 for row:Dictionary in report.get("phases",[]):
  if row.get("phase")=="uhd":uhd_pass=row.get("measured_sample_60",false)
 report.uhd_60_sample_pass=result=="complete" and uhd_pass
 _persist()
 status.text="A35 "+("НАТИҶА" if result=="complete" else "НОПУРРА")
func _notification(what:int)->void:
 if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and state!="idle":
  lifecycle_count+=1;_finish("lifecycle_interrupted")
func _persist()->void:
 _write_json(REPORT_PATH,report)
func _write_json(path:String,data:Dictionary)->void:
 # Local only, write once per transition, never in hot sampling path.
 var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
 if f==null:return
 f.store_string(JSON.stringify(data,"\t"));f.close()
 var dir:=DirAccess.open("user://")
 if dir!=null:dir.rename((path+".tmp").get_file(),path.get_file())
func _copy()->void:
 if report.is_empty() or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):return
 DisplayServer.clipboard_set("ТАШХИСИ OROM A35 (МАҲАЛЛӢ)\n"+JSON.stringify(report,"  "))
 status.text="A35 НУСХА"
