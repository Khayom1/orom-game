extends Node3D
## Shared importer for original baked envelopes. One asynchronous façade page
## at a time, physical shells independent of detail residency. Each layer
## binds the live game's own road/house materials including day/rain changes.
const ENTER_M:=165.0
const LEAVE_M:=220.0
const FAR_SKIN_M:=1500.0
# Resource-only lookahead: never mount outside original ENTER_M, and never
# read a speculative page on a stationary initial spawn. Tiny visit-local
# caps keep Android memory bounded while eliminating repeated U-turn IO.
const HOT_LIMIT:=2
const WARM_LIMIT:=1
const PREFETCH_M:=210.0
const PREDICT_M:=43.0
var envelope:Node3D
var pages:Array=[]
var boxes:Array[Rect2]=[]
var active:Dictionary={}
var queued:Array[int]=[]
var read_index:=-1
var failed:Dictionary={}
var last:=Vector2.INF
var skin:Material
var loads:=0
var drops:=0
var ignored:=0
var peak_pages:=0

var directory:String
var retiring:=false
var serial_reads:=false
var hot:Dictionary={}
var warm:Dictionary={}
var ahead:Array[int]=[]
var reading_ahead:=false
var preload_failed:Dictionary={}
var read_count:=0
var reused:=0
var prefetch_reads:=0
var prefetch_hits:=0
var discarded_prefetch:=0
var peak_cached:=0

# Leave the actual base and all collision at once when leaving its region.
# Keep only this tiny detached loader alive until its one outstanding async
# request is consumed; abandoning it leaks an engine request on world teardown.
func retire()->void:
 retiring=true;queued.clear();ahead.clear();last=Vector2(INF,INF)
 _clear_cache()
 visible=false
 if envelope:
  envelope.queue_free();envelope=null
 for k in active:
  var page:Node3D=active[k];page.queue_free()
 active.clear()
 if read_index<0:queue_free()
 else:set_process(true)
func _exit_tree()->void:
 _clear_cache()
 # Only used on whole-session destruction. During ordinary travel retire()
 # drains asynchronously, so fast travel never waits for the disk.
 if read_index>=0:
  var path:=_path(read_index);read_index=-1
  if ResourceLoader.load_threaded_get_status(path)!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
   ResourceLoader.load_threaded_get(path)


func configure(base:PackedScene,manifest:Array,folder:String,shell_material:Material,street_material:Material)->void:
 serial_reads=DisplayServer.get_name()=="headless"
 directory=folder
 skin=shell_material
 envelope=base.instantiate()
 for node:Node in envelope.get_children():
  if node is MeshInstance3D:
   node.material_override=street_material if String(node.name).begins_with("Lane_") else skin
   if String(node.name).begins_with("Lane_"):preload("res://game/people/shoe_support.gd").install(node)
   node.visibility_range_end=FAR_SKIN_M
 add_child(envelope)
 pages=manifest
 for page:Dictionary in pages:
  var b:Array=page.bounds;boxes.append(Rect2(float(b[0]),float(b[1]),float(b[2]),float(b[3])))
 set_process(false)

func _dist2(i:int,p:Vector2)->float:
 var b:=boxes[i];return p.distance_squared_to(p.clamp(b.position,b.end))
func _path(i:int)->String:return directory+String(pages[i].file)

func _clear_cache()->void:
 for n:Node3D in hot.values():
  if is_instance_valid(n):n.free()
 hot.clear();warm.clear()

func _hot_store(i:int,page:Node3D)->void:
 remove_child(page)
 hot[i]=page
 while hot.size()>HOT_LIMIT:
  var oldest:int=hot.keys()[0]
  var old:Node3D=hot[oldest]
  hot.erase(oldest);old.free()
 peak_cached=maxi(peak_cached,hot.size()+warm.size())

func _warm_store(i:int,res:PackedScene)->void:
 warm[i]=res
 while warm.size()>WARM_LIMIT:warm.erase(warm.keys()[0])
 peak_cached=maxi(peak_cached,hot.size()+warm.size())

func required_pending_count()->int:
 # Speculative read-ahead is not a prerequisite for releasing controls.
 # A read becoming required as the player approaches *is* counted.
 return queued.size()+int(read_index>=0 and (not reading_ahead or _dist2(read_index,last)<=ENTER_M*ENTER_M))

func update_focus(at:Vector3)->void:
 if retiring or not at.is_finite():return
 var p:=Vector2(at.x,at.z)
 if last==p:return
 var delta:=p-last if last.is_finite() else Vector2.ZERO
 var moving:=delta.length_squared()>=16. and delta.length_squared()<160.*160.
 last=p;queued.clear();ahead.clear()
 for i:int in pages.size():
  var d:=_dist2(i,p)
  if active.has(i):
   if d>LEAVE_M*LEAVE_M:
    var page:Node3D=active[i];active.erase(i);_hot_store(i,page);drops+=1
  elif i!=read_index and not failed.has(i):
   if d<=ENTER_M*ENTER_M:
    queued.append(i)
   elif moving and d<=PREFETCH_M*PREFETCH_M and not hot.has(i) and not warm.has(i) and not preload_failed.has(i):
    if _dist2(i,p+delta.normalized()*PREDICT_M)<=ENTER_M*ENTER_M:ahead.append(i)
 queued.sort_custom(func(a:int,b:int)->bool:return _dist2(a,p)<_dist2(b,p))
 ahead.sort_custom(func(a:int,b:int)->bool:return _dist2(a,p)<_dist2(b,p))
 set_process(read_index>=0 or not queued.is_empty() or not ahead.is_empty())

func _process(_delta:float)->void:
 # At most one pending read and one scene realization per idle frame.
 var realized:=false
 if read_index>=0:
  var i:=read_index;var path:=_path(i)
  var status:=ResourceLoader.load_threaded_get_status(path)
  if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
  var speculative:=reading_ahead
  read_index=-1;reading_ahead=false
  if status!=ResourceLoader.THREAD_LOAD_LOADED:
   if speculative and _dist2(i,last)>ENTER_M*ENTER_M:preload_failed[i]=true
   else:failed[i]=true;push_warning("District facade detail unavailable: "+path)
  else:
   var res:=ResourceLoader.load_threaded_get(path) as PackedScene
   if not retiring and speculative and _dist2(i,last)>ENTER_M*ENTER_M:
    if res!=null and _dist2(i,last)<=PREFETCH_M*PREFETCH_M:_warm_store(i,res)
    else:discarded_prefetch+=1
   else:
    install(i,res);realized=not retiring
 if retiring:
  queue_free();set_process(false);return
 # A loaded page (including a cache hit) is visible at the same radius as
 # before. The prefetch phase itself is never a second realization this tick.
 if not queued.is_empty() and not realized:
  var i:=queued.pop_front() as int
  if hot.has(i):
   var page:Node3D=hot[i];hot.erase(i)
   add_child(page);active[i]=page;reused+=1;loads+=1;peak_pages=maxi(peak_pages,active.size())
  elif warm.has(i):
   var res:PackedScene=warm[i];warm.erase(i);prefetch_hits+=1;install(i,res)
  elif serial_reads:
   read_count+=1;install(i,ResourceLoader.load(_path(i),"PackedScene",ResourceLoader.CACHE_MODE_REUSE) as PackedScene)
  elif ResourceLoader.load_threaded_request(_path(i),"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)==OK:
   read_index=i;read_count+=1
  else:
   failed[i]=true;push_warning("District facade detail request failed: "+_path(i))
 elif queued.is_empty() and not ahead.is_empty() and not realized and read_index<0:
  # Do not build ahead in slow frames, or on DummyRenderer. The loader still
  # makes all ordinary near pages when headless so physics QA stays exact.
  # Headless tests may explicitly call this small routine to measure reuse.
  if serial_reads or _delta>.027:
   ahead.clear()
  else:
   var i:=ahead.pop_front() as int
   if warm.size()<WARM_LIMIT and not hot.has(i) and not warm.has(i) and not active.has(i):
    if ResourceLoader.load_threaded_request(_path(i),"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)==OK:
     read_index=i;reading_ahead=true;read_count+=1;prefetch_reads+=1
    else:preload_failed[i]=true
   else:ahead.clear()
 if read_index<0 and queued.is_empty() and ahead.is_empty():set_process(false)

func install(i:int,res:PackedScene)->void:
 if res==null:
  failed[i]=true;push_warning("District facade not readable: "+_path(i));return
 if retiring or _dist2(i,last)>LEAVE_M*LEAVE_M:ignored+=1;return
 var page:=res.instantiate() as Node3D
 var pos:Array=pages[i].origin;page.position=Vector3(float(pos[0]),0,float(pos[1]))
 for v:MeshInstance3D in page.get_children():v.material_override=skin
 add_child(page);active[i]=page;loads+=1;peak_pages=maxi(peak_pages,active.size())
