extends Node3D
## Original OROM neighborhood art on real road/roof outlines west of the old
## mosque crop. Base silhouettes, lanes and collision persist; detail pages
## load in the background. Local focus never changes resolution, gameplay or
## network state and no file I/O/generation is performed on the player thread.
const DATA:JSON=preload("res://game/yozgand/west-neighborhood.json")
const ENVELOPES:PackedScene=preload("res://assets/yozgand_west/base.scn")
const MANIFEST:JSON=preload("res://assets/yozgand_west/cells.json")
const DIRECTORY:="res://assets/yozgand_west/"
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

static func combined_roads(old:Array)->Array:
 # Keep already rendered sections and native route IDs intact. Append only
 # the previously missing geometry. All systems share the exact seam point.
 return old+DATA.data.roads

func setup(shell_material:Material,street_material:Material)->void:
 skin=shell_material
 envelope=ENVELOPES.instantiate()
 for node:Node in envelope.get_children():
  if node is MeshInstance3D:
   node.material_override=street_material if String(node.name).begins_with("Lane_") else skin
   node.visibility_range_end=FAR_SKIN_M
 add_child(envelope)
 pages=MANIFEST.data.cells
 for page:Dictionary in pages:
  var b:Array=page.bounds;boxes.append(Rect2(float(b[0]),float(b[1]),float(b[2]),float(b[3])))
 set_process(false)

func _dist2(i:int,p:Vector2)->float:
 var b:=boxes[i];return p.distance_squared_to(p.clamp(b.position,b.end))
func _path(i:int)->String:return DIRECTORY+String(pages[i].file)

func update_focus(at:Vector3)->void:
 if not at.is_finite():return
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
   failed[i]=true;push_warning("Western facade detail unavailable: "+path)
  else:
   var res:=ResourceLoader.load_threaded_get(path) as PackedScene
   if res!=null and _dist2(i,last)<=LEAVE_M*LEAVE_M:
    var page:=res.instantiate() as Node3D
    var pos:Array=pages[i].origin;page.position=Vector3(float(pos[0]),0,float(pos[1]))
    for v:MeshInstance3D in page.get_children():v.material_override=skin
    add_child(page);active[i]=page;loads+=1;peak_pages=maxi(peak_pages,active.size())
   else:ignored+=1
 if not queued.is_empty():
  var i:=queued.pop_front() as int
  if ResourceLoader.load_threaded_request(_path(i),"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)==OK:
   read_index=i
  else:
   failed[i]=true;push_warning("Western facade detail request failed: "+_path(i))
 if read_index<0 and queued.is_empty():set_process(false)
