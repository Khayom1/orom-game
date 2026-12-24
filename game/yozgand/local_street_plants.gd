extends Node3D
## Illustrated local-street foliage, independent of original historical
## census and trunk-road meadow. Existing native models and renderer only.
const DATA=preload("local-street-verges.json")
const CELL:=64.
const TREE_WAKE:=545.
const TREE_SLEEP:=645.
const HERB_WAKE:=147.
const HERB_SLEEP:=185.
var inventory:Dictionary={}
var trees:Dictionary={}
var herbs:Dictionary={}
var queue:Array=[]
var group_counts:Dictionary={}
var admitted:Array=[]
var rejected:=0
var _parent:Node3D
var _bank:Node3D
var last:=Vector2.INF
var _native_placed:Dictionary={}
func _cell(p:Vector2)->Vector2i:return Vector2i(floori(p.x/CELL),floori(p.y/CELL))
func _small(p:Vector2)->Vector2i:return Vector2i(floori(p.x/8.),floori(p.y/8.))
func _near_old(p:Vector2,kind:int)->bool:
 var c:=_small(p)
 for x in range(c.x-1,c.x+2):
  for z in range(c.y-1,c.y+2):
   for item:Array in _native_placed.get(Vector2i(x,z),[]):
    var other:Vector2=item[0]
    var threshold:=4.4 if kind<3 and int(item[1])<3 else (1.0 if kind>=3 else 2.1)
    if p.distance_squared_to(other)<threshold*threshold:return true
 return false
func setup(bank:Node3D,land:Node3D,source:Node3D)->void:
 _parent=source;_bank=bank;set_process(false)
 for row:Array in bank.placed:
  var p:=Vector2(row[0],row[1]);var key:=_small(p)
  if not _native_placed.has(key):_native_placed[key]=[]
  _native_placed[key].append([p,row[2]])
 for region:Dictionary in DATA.data.regions:
  for row:Array in region.records:
   var p:=Vector2(row[0],row[1]);var k:=int(row[2])
   # The main village already owns exact native no-plant polygons, paths
   # and a water exclusion. Beyond it use the baked map-safe west/Panj data.
   if _near_old(p,k) or (region.name=="yozgand" and (not bank.allowed(p,k) or not bank._water_ok(p))):
    rejected+=1;continue
   var y:float=land.corridor.base_height(p) if region.name=="panj" else land.height_local(p.x,p.y)
   if not is_finite(y):rejected+=1;continue
   var sz:=float(row[3])*.01;var sy:=sz*float(row[4])*.01
   var tf:=Transform3D(Basis(Vector3.UP,float(row[5])*.01).scaled_local(Vector3(sz,sy,sz)),Vector3(p.x,y,p.y))
   var v:=float(row[6])*.001
   var tint:=Color(.84+v,.87+v,.81+v)
   var key:=_cell(p)
   if not inventory.has(key):inventory[key]=[[],[],[],[],[]]
   inventory[key][k].append([tf,tint])
   admitted.append([region.name,k,tf])
   group_counts[region.name]=int(group_counts.get(region.name,0))+1
 _native_placed.clear()

func collect_wood_contacts(index:Node3D)->void:
 for item:Array in admitted:
  var k:int=item[1]
  if k<3:
   index.record(item[2],Vector3(.07,-.02,.08),Vector3(.11,[10.1,6.8,4.5][k]*.32,-.05),[.13,.22,.16][k])

func gap(key:Vector2i,p:Vector2)->float:
 var start:=Vector2(key)*CELL
 return p.distance_to(p.clamp(start,start+Vector2.ONE*CELL))

func update_focus(point:Vector3)->void:
 if not point.is_finite():return
 var p:=Vector2(point.x,point.z)
 if last.is_finite() and last.distance_squared_to(p)<36.:return
 last=p;queue.clear()
 for key:Vector2i in trees.keys():
  if gap(key,p)>TREE_SLEEP:_drop(trees,key)
 for key:Vector2i in herbs.keys():
  if gap(key,p)>HERB_SLEEP:_drop(herbs,key)
 for key:Vector2i in inventory:
  var d:=gap(key,p);var a:Array=inventory[key]
  if d<TREE_WAKE and not trees.has(key) and (a[0].size()+a[1].size()+a[2].size())>0:queue.append([d,key,0])
  if d<HERB_WAKE and not herbs.has(key) and (a[3].size()+a[4].size())>0:queue.append([d,key,1])
 queue.sort_custom(func(a:Array,b:Array)->bool:return float(a[0])<float(b[0]))
 set_process(not queue.is_empty())

func _drop(dict:Dictionary,key:Vector2i)->void:
 var n:Node3D=dict[key]
 remove_child(n);n.queue_free();dict.erase(key)

func _process(_dt:float)->void:
 # Two bounded cells per frame; no per-plant logic or collision work here.
 for i in mini(2,queue.size()):
  var row:Array=queue.pop_front();var key:Vector2i=row[1];var kind:int=row[2]
  var origin:=Vector3(float(key.x)*CELL,0.,float(key.y)*CELL)
  var node:=Node3D.new();node.name="LocalVerge_%d_%d_%d"%[key.x,key.y,kind];add_child(node)
  var types:Array=inventory[key]
  if kind==0:
   trees[key]=node
   for k in 3:
    if not types[k].is_empty():_parent.make_pair(node,types[k],k,key,origin)
  else:
   herbs[key]=node
   for k in [3,4]:
    var rows:Array=types[k]
    if rows.is_empty():continue
    var mesh:Mesh=_bank._near[k];var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=mesh
    mm.instance_count=rows.size();var bounds:=AABB()
    for ii in rows.size():
     var tf:Transform3D=rows[ii][0];tf.origin-=origin
     mm.set_instance_transform(ii,tf);mm.set_instance_color(ii,rows[ii][1])
     var box:=tf*mesh.get_aabb();bounds=box if ii==0 else bounds.merge(box)
    mm.custom_aabb=bounds.grow(.18)
    var view:=MultiMeshInstance3D.new();view.name="LowPlants%d"%k
    view.multimesh=mm;view.position=origin;view.custom_aabb=mm.custom_aabb
    view.visibility_range_end=96. if k==3 else 132.;view.visibility_range_end_margin=13.
    view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.add_child(view)
 set_process(not queue.is_empty())
