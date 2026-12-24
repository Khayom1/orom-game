extends Node3D
## The *real per-stem* close tier; a large MultiMesh bounding box must never
## activate high-poly versions of every tree in a settlement. Keep original
## medium cell draws unchanged except a single per-instance alpha switch.
## No whole-world per-frame scan, per-tree nodes, timers or physics bodies.
const BANK=preload("tree_bank.gd")
const SHADOW=preload("shadow_bank.gd")
const CELL=12.0
const ENTER=6.0
const LEAVE=7.5
const POLL=.065
const MAX_CLOSE=2
# At most 2 exact candidate stems can be promoted on any displayed frame.
var _bins:Dictionary={}
var _batch_rows:Dictionary={}
var _live:Dictionary={}
var _ticker:=0.
var _last:=Vector3.INF
var _last_camera:Camera3D
var _changed:=true
var _scans:=0
var _visits:=0
var _promoted:=0
var _demoted:=0
var _peak:=0
var _peak_candidates:=0

func _ready()->void:
 set_process(true)

func _key(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x/CELL),floori(p.z/CELL))

func register(batch:MultiMeshInstance3D,k:int,poses:Array[Transform3D],colors:PackedColorArray,detail_override:ArrayMesh=null)->void:
 var id:=batch.get_instance_id()
 if _batch_rows.has(id):return
 var mm:=batch.multimesh
 # Consume authored CPU poses/colors (no synchronous GPU readback) once
 # at the original realization point.
 # World transforms do not move; authored positions remain exact.
 var records:Array=[]
 for i:int in poses.size():
  var tf:=batch.global_transform*poses[i]
  var entry:=[StringName("%d:%d"%[id,i]),batch,i,k,tf,colors[i],detail_override]
  var key:=_key(tf.origin)
  if not _bins.has(key):_bins[key]=[]
  _bins[key].append(entry);records.append([key,entry])
 _batch_rows[id]=records
 var cleanup:=_forget.bind(id)
 if not batch.tree_exiting.is_connected(cleanup):batch.tree_exiting.connect(cleanup,CONNECT_ONE_SHOT)
 _changed=true


func rebind(batch:MultiMeshInstance3D,k:int,poses:Array[Transform3D],colors:PackedColorArray,detail_override:ArrayMesh=null)->void:
 var id:=batch.get_instance_id()
 var retained:Array=[]
 if _batch_rows.has(id):
  for row:Array in _batch_rows[id]:
   var key:Vector2i=row[0];var entry:Array=row[1];var eid:StringName=entry[0]
   if _live.has(eid):
    retained.append(_live[eid]);_live.erase(eid)
   var items:Array=_bins.get(key,[]);items.erase(entry)
   if items.is_empty():_bins.erase(key)
  _batch_rows.erase(id)
 register(batch,k,poses,colors,detail_override)
 # The publisher has already restored all live medium slot colors. If an
 # authored stem still exists, retain its high visual node and suppress the
 # new slot exactly; no single-frame model flicker as neighbours reclassify.
 for pair:Array in retained:
  var previous:Array=pair[0];var slot:Node3D=pair[1]
  var next:Array=[]
  for row:Array in _batch_rows.get(id,[]):
   var entry:Array=row[1]
   if entry[4]==previous[4] and entry[3]==previous[3] and entry[6]==previous[6]:
    next=entry;break
  if next.is_empty():
   if is_instance_valid(slot):slot.hide();slot.queue_free()
   _demoted+=1
  else:
   var hidden:Color=next[5];hidden.a=0.
   batch.multimesh.set_instance_color(next[2],hidden)
   _live[next[0]]=[next,slot]
 _changed=true

func _forget(id:int)->void:
 if not _batch_rows.has(id):return
 for row:Array in _batch_rows[id]:
  var key:Vector2i=row[0];var entry:Array=row[1];var eid:StringName=entry[0]
  if _live.has(eid):_hide(eid,false)
  var a:Array=_bins.get(key,[]);a.erase(entry)
  if a.is_empty():_bins.erase(key)
 _batch_rows.erase(id);_changed=true

func _process(delta:float)->void:
 _ticker+=delta
 if _ticker<POLL and not _changed:return
 _ticker=0.
 var cam:=get_viewport().get_camera_3d()
 if not is_instance_valid(cam):
  _drop_all();_changed=false;return
 _update_shadows()
 var p:=cam.global_position
 if not p.is_finite():return
 if not _changed and _last_camera==cam and _last.distance_squared_to(p)<.0144:return
 _last_camera=cam;_last=p;_changed=false
 update_at(p)

func _select(p:Vector3)->Array:
 var candidates:Array=[]
 var center:=_key(p)
 _scans+=1
 # 3x3 fixed local-cell lookup, no world-length work. Hysteresis retains
 # warm close art until the camera really leaves the near inspection zone.
 for x in range(center.x-1,center.x+2):
  for z in range(center.y-1,center.y+2):
   for entry:Array in _bins.get(Vector2i(x,z),[]):
    _visits+=1
    var node:MultiMeshInstance3D=entry[1]
    if not is_instance_valid(node) or not node.is_visible_in_tree():continue
    var tf:Transform3D=entry[4]
    # Distance to stem base in the actual tree world, including camera height.
    # Upper canopy never has an independent high node or collider.
    var d2:=tf.origin.distance_squared_to(p)
    var warm:=_live.has(entry[0])
    if d2>(LEAVE*LEAVE if warm else ENTER*ENTER):continue
    candidates.append([d2,entry])
 _peak_candidates=maxi(_peak_candidates,candidates.size())
 candidates.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
 return candidates.slice(0,mini(MAX_CLOSE,candidates.size()))

func update_at(p:Vector3)->void:
 var want:Dictionary={}
 for option:Array in _select(p):
  var entry:Array=option[1];want[entry[0]]=entry
 for id:StringName in _live.keys():
  if not want.has(id):_hide(id,true)
 for id:StringName in want:
  if not _live.has(id):_show(want[id])
 _peak=maxi(_peak,_live.size())

func _show(entry:Array)->void:
 if _live.size()>=MAX_CLOSE:return
 var batch:MultiMeshInstance3D=entry[1];var index:int=entry[2];var k:int=entry[3]
 if not is_instance_valid(batch) or not batch.is_inside_tree() or not is_inside_tree():return
 var tf:Transform3D=entry[4];var tint:Color=entry[5]
 var mm:=MultiMesh.new()
 mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=entry[6] if entry[6]!=null else BANK.high(k);mm.instance_count=1
 mm.set_instance_transform(0,Transform3D.IDENTITY);mm.set_instance_color(0,tint)
 var slot:=MultiMeshInstance3D.new()
 slot.name="Close_%d_%d"%[batch.get_instance_id(),index]
 slot.multimesh=mm;slot.cast_shadow=batch.cast_shadow;slot.layers=batch.layers
 slot.custom_aabb=mm.mesh.get_aabb().grow(.12)
 add_child(slot)
 slot.global_transform=tf
 # The shared material alpha-clips this *one* corresponding medium instance.
 # Keep its transform/other colors so collision, visible bounds, reflection
 # and future restore are all exactly the original authored pose.
 var suppressed:=tint;suppressed.a=0.
 batch.multimesh.set_instance_color(index,suppressed)
 _live[entry[0]]=[entry,slot];_promoted+=1
 _refresh_slot_shadow(entry,slot,_shadow_sun())


# A single directly authored world sun (the same node visit_lighting uses).
# If a second direct shadow light is introduced, retain full real geometry.
func _shadow_sun()->DirectionalLight3D:
 var sun:DirectionalLight3D=null
 for child in get_viewport().get_children():
  if child is Light3D and child.shadow_enabled and child.is_visible_in_tree():
   if not child is DirectionalLight3D or sun!=null:return null
   sun=child
 return sun

func _refresh_slot_shadow(entry:Array,slot:MultiMeshInstance3D,sun:DirectionalLight3D)->void:
 var batch:MultiMeshInstance3D=entry[1]
 if not is_instance_valid(batch) or not is_instance_valid(slot):return
 var original:=batch.cast_shadow
 var proxy:=slot.get_node_or_null("SourceTreeShadow") as MeshInstance3D
 var data:Dictionary={}
 if original==GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
  data=SHADOW.proxy_for(slot.multimesh.mesh,slot.global_transform,sun)
 if data.is_empty():
  if is_instance_valid(proxy):proxy.hide()
  slot.cast_shadow=original
  return
 if not is_instance_valid(proxy):
  proxy=MeshInstance3D.new()
  proxy.name="SourceTreeShadow"
  proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
  proxy.layers=slot.layers
  proxy.mesh=data["mesh"]
  proxy.custom_aabb=data["bounds"]
  slot.add_child(proxy)
 proxy.show()
 slot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _update_shadows()->void:
 if _live.is_empty():return
 var sun:=_shadow_sun()
 for pair:Array in _live.values():
  _refresh_slot_shadow(pair[0],pair[1],sun)

func _hide(id:StringName,restore:bool)->void:
 var pair:Array=_live[id];_live.erase(id)
 var entry:Array=pair[0];var slot:Node3D=pair[1];var batch:MultiMeshInstance3D=entry[1]
 if restore and is_instance_valid(batch) and batch.multimesh!=null:
  batch.multimesh.set_instance_color(entry[2],entry[5])
 if is_instance_valid(slot):
  slot.hide();slot.queue_free()
 _demoted+=1

func _drop_all()->void:
 for id:StringName in _live.keys():_hide(id,true)

func diagnostics()->Dictionary:
 return {"registered_batches":_batch_rows.size(),"spatial_bins":_bins.size(),"active":_live.size(),
  "peak":_peak,"peak_candidates":_peak_candidates,"local_queries":_scans,"near_entries_examined":_visits,
  "promotions":_promoted,"demotions":_demoted,"rows":_batch_rows.values().size()}

func _exit_tree()->void:
 _drop_all()
