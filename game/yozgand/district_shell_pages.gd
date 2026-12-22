extends Node3D
## Shared importer for original baked envelopes. One asynchronous façade page
## at a time, physical shells independent of detail residency. Each layer
## binds the live game's own road/house materials including day/rain changes.
const ENTER_M:=165.0
const LEAVE_M:=220.0
const FAR_SKIN_M:=1500.0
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

# Leave the actual base and all collision at once when leaving its region.
# Keep only this tiny detached loader alive until its one outstanding async
# request is consumed; abandoning it leaks an engine request on world teardown.
func retire()->void:
 retiring=true;queued.clear();last=Vector2(INF,INF)
 visible=false
 if envelope:
  envelope.queue_free();envelope=null
 for k in active:
  var page:Node3D=active[k];page.queue_free()
 active.clear()
 if read_index<0:queue_free()
 else:set_process(true)
func _exit_tree()->void:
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

func update_focus(at:Vector3)->void:
 if retiring or not at.is_finite():return
 var p:=Vector2(at.x,at.z)
 if last==p:return
 last=p
 queued.clear()
 for i:int in pages.size():
  var d:=_dist2(i,p)
  if active.has(i):
   if d>LEAVE_M*LEAVE_M:
    var page:Node3D=active[i];active.erase(i);remove_child(page);page.queue_free();drops+=1
  elif i!=read_index and not failed.has(i) and d<=ENTER_M*ENTER_M:
   queued.append(i)
 queued.sort_custom(func(a:int,b:int)->bool:return _dist2(a,p)<_dist2(b,p))
 set_process(read_index>=0 or not queued.is_empty())

func _process(_delta:float)->void:
 # At most one pending read and one scene realization per idle frame.
 if read_index>=0:
  var i:=read_index;var path:=_path(i)
  var status:=ResourceLoader.load_threaded_get_status(path)
  if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
  read_index=-1
  if status!=ResourceLoader.THREAD_LOAD_LOADED:
   failed[i]=true;push_warning("District facade detail unavailable: "+path)
  else:
   var res:=ResourceLoader.load_threaded_get(path) as PackedScene
   install(i,res)
 if retiring:
  queue_free();set_process(false);return
 if not queued.is_empty():
  var i:=queued.pop_front() as int
  if serial_reads:
   # Headless DummyRenderer cannot safely realize region-scoped meshes from
   # worker threads. Preserve the one-read/one-mount/frame limit; hardware
   # and software graphical renderers continue using the asynchronous path.
   install(i,ResourceLoader.load(_path(i),"PackedScene",ResourceLoader.CACHE_MODE_REUSE) as PackedScene)
  elif ResourceLoader.load_threaded_request(_path(i),"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)==OK:
   read_index=i
  else:
   failed[i]=true;push_warning("District facade detail request failed: "+_path(i))
 if read_index<0 and queued.is_empty():set_process(false)

func install(i:int,res:PackedScene)->void:
 if res==null:
  failed[i]=true;push_warning("District facade not readable: "+_path(i));return
 if retiring or _dist2(i,last)>LEAVE_M*LEAVE_M:ignored+=1;return
 var page:=res.instantiate() as Node3D
 var pos:Array=pages[i].origin;page.position=Vector3(float(pos[0]),0,float(pos[1]))
 for v:MeshInstance3D in page.get_children():v.material_override=skin
 add_child(page);active[i]=page;loads+=1;peak_pages=maxi(peak_pages,active.size())
