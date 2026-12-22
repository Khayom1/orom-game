extends SceneTree
## CPU-only job/finalization comparison; this is not Mobile/A35 startup or FPS.
const Current=preload("res://game/world_stream.gd")
const Previous=preload("res://qa/fixtures/world_stream_bdcf3b.gd")
const Unoptimized=preload("res://qa/fixtures/world_stream_fan_unoptimized.gd")
const Rural=preload("res://game/rural_layout.gd")
const SOURCES:=["game/world_stream.gd","qa/fixtures/world_stream_bdcf3b.gd","game/rural_layout.gd","game/shore.gd","game/village_layout.gd","shaders/rural_terrain.gdshader","qa/coast_boundary_profile.gd","qa/fixtures/world_stream_fan_unoptimized.gd"]
var samples:Array[Dictionary]=[]
var before:Dictionary={}
var errors:Array[String]=[]
func _initialize()->void:run.call_deferred()
func hashes()->Dictionary:
 var result:Dictionary={}
 for file in SOURCES:result[file]=FileAccess.get_sha256("res://"+file)
 return result
func one(label:String,round:int)->void:
 var job:={"cell":Vector2i(-1,-1),"rect":Rural.BOUNDS,"lod":3,"physics":false,"visible":true,"backdrop":true,"serial":1,"height":Rural.height}
 var worker:=Thread.new()
 var method:Callable=Previous.MeshBuilder.build
 if label=="unoptimized":method=Unoptimized.MeshBuilder.build
 elif label=="optimized":method=Current.MeshBuilder.build
 var error:=worker.start(method.bind(job))
 if error!=OK:errors.append("worker start "+str(error));return
 while worker.is_alive():await process_frame
 var data:Dictionary=worker.wait_to_finish()
 if bool(data.worker_main):errors.append("worker unexpectedly ran on main")
 var runtime:Node3D=Previous.new()
 if label=="unoptimized":runtime.free();runtime=Unoptimized.new()
 elif label=="optimized":runtime.free();runtime=Current.new()
 root.add_child(runtime);runtime.configure(null);runtime.set_process(false);runtime.set_observers([Vector3(0,1,7)])
 data.stage=0;runtime._final=data.duplicate()
 var main_stages:Array[float]=[]
 for i in 3:
  var start:=Time.get_ticks_usec();runtime._finalize_one_stage();main_stages.append((Time.get_ticks_usec()-start)/1000.0)
  await process_frame
 if runtime._backdrop==null:errors.append("native finalization missing horizon")
 var row:={"variant":label,"round":round,"worker_ms":data.worker_ms,"worker_main":data.worker_main,"main_stage_ms":main_stages,"vertices":data.vertices,"triangles":data.triangles,"array_bytes":data.bytes,"horizon_nodes":runtime._backdrop.get_child_count() if runtime._backdrop!=null else 0}
 samples.append(row);print("BOUNDARY_SAMPLE ",JSON.stringify(row))
 runtime.shutdown();runtime.queue_free()
 for i in 3:await process_frame
func stats(label:String)->Dictionary:
 var values:Array[float]=[];var stages:Array[float]=[]
 for row in samples:
  if row.variant!=label or row.round==0:continue
  values.append(row.worker_ms);stages.append(row.main_stage_ms[0])
 values.sort();stages.sort()
 return {"samples":values.size(),"worker_median_ms":values[values.size()/2],"worker_min_ms":values[0],"worker_max_ms":values[-1],"mesh_finalize_median_ms":stages[stages.size()/2],"mesh_finalize_max_ms":stages[-1]}
func run()->void:
 Engine.max_fps=240;before=hashes()
 var engine_before:=FileAccess.get_sha256(OS.get_executable_path())
 var orders:=[["baseline","unoptimized","optimized"],["optimized","baseline","unoptimized"],["unoptimized","optimized","baseline"],["baseline","optimized","unoptimized"]]
 for round in orders.size():
  for label:String in orders[round]:await one(label,round)
 var unchanged:=before==hashes()
 var rounds:={"baseline":[],"unoptimized":[],"optimized":[]}
 for row in samples:rounds[row.variant].append(row.round)
 var complete:=samples.size()==12
 for label in rounds:
  rounds[label].sort();complete=complete and rounds[label]==[0,1,2,3]
 var on_worker:=samples.all(func(row):return not row.worker_main and is_finite(row.worker_ms) and row.worker_ms>0.0)
 var real_finalization:=samples.all(func(row):return row.horizon_nodes==1 and row.main_stage_ms.size()==3 and row.main_stage_ms.all(func(ms):return is_finite(ms) and ms>=0.0))
 var engine_unchanged:=engine_before==FileAccess.get_sha256(OS.get_executable_path())
 var checks:Array[Dictionary]=[
  {"test":"all twelve real jobs finish in the declared rotated order","passed":complete,"detail":rounds},
  {"test":"every numeric mesh job runs on the real worker and records finite time","passed":on_worker},
  {"test":"all three native main-thread stages produce exactly one horizon mesh","passed":real_finalization},
  {"test":"native worker and finalization report no errors","passed":errors.is_empty(),"detail":errors},
  {"test":"all transitive mesh and finalizer source hashes remain unchanged","passed":unchanged},
  {"test":"actual engine executable hash remains unchanged","passed":engine_unchanged,"detail":engine_before}]
 var passed:=checks.all(func(row):return row.passed)
 for check in checks:print(("PASS " if check.passed else "FAIL ")+check.test)
 var result:={"passed":passed,"checks":checks,"engine_sha256":engine_before,"engine_unchanged":engine_unchanged,"timing_threshold_applied":false,"source_hashes":before,"source_unchanged":unchanged,"errors":errors,"samples":samples,"baseline":stats("baseline"),"unoptimized":stats("unoptimized"),"optimized":stats("optimized"),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),"scope":"Actual single-worker numeric HLOD build and three native main-thread finalization stages. First round is cold/warmup, three rotated rounds of all variants summarized. CPU/headless only; renderer upload fences, Android startup and Galaxy A35 are not measured."}
 FileAccess.open("res://build/coast-boundary-worker-profile.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
 print("OROM_COAST_BOUNDARY_PROFILE_OK" if result.passed else "OROM_COAST_BOUNDARY_PROFILE_FAILED");quit(0 if result.passed else 1)
