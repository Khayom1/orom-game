extends "res://assets/yozgand_real/foliage.gd"
## One inventory, no per-tree nodes/timers, no new species mesh/atlas. Uses the
## exact native village trees for near and far at all quality presets. Cells
## outside the camera neighborhood have neither a renderer nor a physics body.
const LAND_DATA:JSON=preload("res://game/yozgand/district-landscape.json")
const SECTOR:=160.0
const WAKE_DISTANCE:=555.0
const SLEEP_DISTANCE:=665.0
var all:Dictionary={}
var groups:Dictionary={}
var pending:Array[Vector2i]=[]
var last_view:=Vector2.INF
var realized:=0
var peak:=0
var count:=0
var region_names:Dictionary={}
var additional_streets:Node3D
func _cell(p:Vector2)->Vector2i:return Vector2i(floori(p.x/SECTOR),floori(p.y/SECTOR))
func setup(bank:Node3D,land:Node3D)->void:
 _near=bank._near;_far=bank._far
 stats={"triangles_near_all":0,"triangles_far_all":0,"batches_near":0,"batches_far":0}
 for region:Dictionary in LAND_DATA.data.regions:
  for row:Array in region.records:
   var x:=float(row[0]);var z:=float(row[1]);var k:=int(row[2]);var key:=_cell(Vector2(x,z));var scalev:=float(row[3])
   scalev*=.01
   var y:float=land.height_local(x,z) if region.name=="west" else land.corridor.base_height(Vector2(x,z))
   var tf:=Transform3D(Basis(Vector3.UP,float(row[5])*.01).scaled_local(Vector3(scalev,scalev*float(row[4])*.01,scalev)),Vector3(x,y,z))
   var tint:=float(row[6])*.001
   var color:=Color(.846+tint,.871+tint,.807+tint,1.)
   if not all.has(key):all[key]=[[],[],[],[],[]];region_names[key]=region.name
   all[key][k].append([tf,color]);count+=1
 _records=all
 additional_streets=preload("res://game/yozgand/local_street_plants.gd").new()
 additional_streets.name="LocalStreetVergeDressing"
 add_child(additional_streets);additional_streets.setup(bank,land,self)
 set_process(false)
func collect_wood_contacts(index:Node3D)->void:
 super.collect_wood_contacts(index)
 if is_instance_valid(additional_streets):additional_streets.collect_wood_contacts(index)
func _rect_dist(key:Vector2i,p:Vector2)->float:
 var origin:=Vector2(key)*SECTOR;return p.distance_squared_to(p.clamp(origin,origin+Vector2.ONE*SECTOR))
func update_focus(at:Vector3)->void:
 if not at.is_finite():return
 if is_instance_valid(additional_streets):additional_streets.update_focus(at)
 var p:=Vector2(at.x,at.z)
 if last_view.is_finite() and p.distance_squared_to(last_view)<36.0:return
 last_view=p;pending.clear()
 for key:Vector2i in all:
  var dd:=_rect_dist(key,p)
  if groups.has(key):
   if dd>SLEEP_DISTANCE*SLEEP_DISTANCE:
    var g:Node3D=groups[key];remove_child(g);g.queue_free();groups.erase(key)
  elif dd<WAKE_DISTANCE*WAKE_DISTANCE:pending.append(key)
 pending.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return _rect_dist(a,p)<_rect_dist(b,p))
 set_process(not pending.is_empty())
func _process(_delta:float)->void:
 if pending.is_empty():set_process(false);return
 var key:Vector2i=pending.pop_front()
 var cell:=Node3D.new();cell.name="G_%d_%d"%[key.x,key.y];add_child(cell);groups[key]=cell
 var shift:=Vector3(float(key.x)*SECTOR,0,float(key.y)*SECTOR)
 for k in 3:
  var arr:Array=all[key][k]
  if arr.is_empty():continue
  make_pair(cell,arr,k,key,shift)
 realized+=1;peak=maxi(peak,groups.size());set_process(not pending.is_empty())

func make_pair(cell:Node3D,arr:Array,k:int,key:Vector2i,shift:Vector3)->void:
 # A tight, actual occupied AABB shared by near and far. Many outer cells
 # contain only one garden tree; a 96 m/160 m solid box forces invisible
 # crowns into shadow and reflection passes. Spatial grouping never drops a
 # tree, simplified texture, internal pixel or original near/far species mesh.
 var stock:ArrayMesh=_near[k];var distant:ArrayMesh=_far[k]
 var unit:=stock.get_aabb().merge(distant.get_aabb())
 var box:=AABB();var transforms:Array[Transform3D]=[];var close_colors:=PackedColorArray()
 for i in arr.size():
  var tf:Transform3D=arr[i][0];tf.origin-=shift;transforms.append(tf);close_colors.append(arr[i][1])
  var b:=tf*unit;box=b if i==0 else box.merge(b)
 box=box.grow(.12)
 for far:bool in [false,true]:
  var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
  mm.mesh=distant if far else stock;mm.instance_count=arr.size()
  for i in arr.size():
   mm.set_instance_transform(i,transforms[i]);mm.set_instance_color(i,arr[i][1])
  mm.custom_aabb=box
  var inst:=MultiMeshInstance3D.new();inst.name="%s_%d_%d_%s"%[SPECIES[k],key.x,key.y,"far" if far else "near"]
  inst.position=shift;inst.multimesh=mm;inst.custom_aabb=box
  inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
  inst.visibility_range_begin=SWITCH if far else 0.;inst.visibility_range_end=515. if far else SWITCH
  cell.add_child(inst)
  if not far:ART.register_close(inst,k,transforms,close_colors)
