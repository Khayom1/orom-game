extends RefCounted
## Detached visual roles only; source layout, registry and hashes are verified before launch.
## Threaded workers decode imported PackedScene resources; every node/mesh operation is here on main.
const FAR := ["body_far","wheel_far"]
const NEAR := ["body_near","interior_near","wheel_near"]
const ALL := ["body_far","body_near","interior_near","wheel_far","wheel_near"]
const MAX_PENDING := 40
const MAX_IN_FLIGHT := 2
var models: Dictionary = {}
var extension := ""
var _allowed: Dictionary = {}
var _pending: Array[String] = []
var _inflight: Dictionary = {}
var _requests: Dictionary = {}
var _meshes: Dictionary = {}
var _paints: Dictionary = {}
var live: Dictionary = {}
var error := ""
var peak_inflight := 0
var peak_pending := 0
var request_count := 0
var import_extract_count := 0
var main_thread_violation := false

func configure(manifest: Dictionary, suffix: String, rows: Array) -> bool:
 if not _on_main() or extension != "" or suffix not in ["gltf","glb"]:
  return false
 if manifest.get("schema")!="orom.lr127.vehicle-art/1" or not manifest.get("models") is Dictionary or manifest.models.size()!=8:
  return false
 if suffix=="glb" and manifest.get("transport_revision")!="orom.lr130.glb-lossless/1":
  return false
 for model: String in manifest.models:
  for role: String in ALL:
   if not manifest.models[model].files.has(role):
    return false
   if manifest.models[model].files[role].path != "res://generated/%s/%s.%s"%[model,role,suffix]:
    return false
 if rows.size()!=24:
  return false
 var accepted: Dictionary={}
 var counts: Dictionary={}
 for i in rows.size():
  var row: Variant=rows[i]
  var id: String="lr127_detached_demo%02d"%(i+1)
  if not row is Dictionary or row.get("instance_id")!=id or row.get("scope")!="synthetic_yard" or row.get("fictional_plate")!="OROM-YARD-%03d"%(i+1):
   return false
  if not manifest.models.has(row.get("model_key")) or not row.get("paint_rgb_hex") is String or not Color.html_is_valid(row.paint_rgb_hex):
   return false
  accepted[id]={"model":row.model_key,"rgb":row.paint_rgb_hex}
  counts[row.model_key]=counts.get(row.model_key,0)+1
 for m: String in manifest.models:
  if counts.get(m,0)!=3:
   return false
 extension=suffix
 _allowed=accepted
 models=manifest.models.duplicate(true)
 return true

func _on_main() -> bool:
 if OS.get_thread_caller_id()!=OS.get_main_thread_id():
  main_thread_violation=true
  return false
 return true

func roles(lod: String) -> Array:
 return FAR if lod=="far" else NEAR if lod=="near" else []

func _path(model: String, role: String) -> String:
 return "res://generated/%s/%s.%s"%[model,role,extension]

func ask(model: String, lod: String) -> bool:
 if not _on_main() or not error.is_empty() or not models.has(model) or roles(lod).is_empty():
  return false
 var added: Array[String]=[]
 for role: String in roles(lod):
  var p:=_path(model,role)
  if not _requests.has(p):
   added.append(p)
 if _requests.size()+added.size()>MAX_PENDING:
  return false
 for p: String in added:
  _requests[p]=true
  _pending.push_back(p)
 peak_pending=maxi(peak_pending,_pending.size())
 return true

func ready(model: String, lod: String) -> bool:
 if not models.has(model) or roles(lod).is_empty():
  return false
 for role: String in roles(lod):
  if not _meshes.has(_path(model,role)):
   return false
 return true

func _extract(scene: PackedScene) -> Mesh:
 var tmp:=scene.instantiate()
 var answer: Mesh=null
 if tmp is MeshInstance3D:
  answer=tmp.mesh
 else:
  var leaves:=tmp.find_children("*","MeshInstance3D",true,false)
  if leaves.size()==1:
   answer=(leaves[0] as MeshInstance3D).mesh
 tmp.free()
 return answer

func pump() -> Dictionary:
 var result: Dictionary={"work":false,"issued":0,"get":0,"extract":0}
 if not _on_main() or not error.is_empty():
  return result
 for p: String in _inflight.keys():
  var status:=ResourceLoader.load_threaded_get_status(p)
  if status==ResourceLoader.THREAD_LOAD_FAILED or status==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
   error="threaded resource refused: "+p
   return result
  if status!=ResourceLoader.THREAD_LOAD_LOADED:
   continue
  # get can block if queried early; it is reachable only after the native LOADED status.
  result.work=true
  result.get=1
  var scene:=ResourceLoader.load_threaded_get(p) as PackedScene
  if scene==null:
   error="expected an imported PackedScene: "+p
   return result
  var mesh:=_extract(scene)
  result.extract=1
  if mesh==null:
   error="expected exactly one native mesh: "+p
   return result
  _inflight.erase(p)
  _meshes[p]=mesh
  import_extract_count+=1
  return result
 if _inflight.size()<MAX_IN_FLIGHT and not _pending.is_empty():
  var p: String=_pending.pop_front()
  result.work=true
  result.issued=1
  if ResourceLoader.load_threaded_request(p,"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)!=OK:
   error="background request was not accepted: "+p
   return result
  _inflight[p]=true
  peak_inflight=maxi(peak_inflight,_inflight.size())
  request_count+=1
 return result

func _bind(part: MeshInstance3D, mesh: Mesh, model: String, role: String, rgba: String, painted: bool) -> bool:
 part.mesh=mesh
 for i in mesh.get_surface_count():
  part.set_surface_override_material(i,null)
 part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 if not painted:
  return true
 for i in mesh.get_surface_count():
  var mat:=mesh.surface_get_material(i) as BaseMaterial3D
  if mat==null or mat.resource_name!="Paint":
   continue
  var digest:=model+"/"+role+"/"+rgba.to_lower()
  if not _paints.has(digest):
   var override:=mat.duplicate() as BaseMaterial3D
   override.albedo_color=Color(rgba)
   _paints[digest]=override
  part.set_surface_override_material(i,_paints[digest])
  return true
 return false

func _paint_slot(mesh: Mesh) -> int:
 for i in mesh.get_surface_count():
  var mat:=mesh.surface_get_material(i) as BaseMaterial3D
  if mat!=null and mat.resource_name=="Paint":
   return i
 return -1

func _start_visual(source: Dictionary) -> Dictionary:
 var root:=Node3D.new()
 root.name="FleetVisual"
 var body:=MeshInstance3D.new()
 body.name="Body"
 root.add_child(body)
 var hubs: Array[Node3D]=[]
 var rolls: Array[Node3D]=[]
 var wheels: Array[MeshInstance3D]=[]
 for i in 4:
  var hub:=Node3D.new()
  hub.name="WheelAnchor%d"%i
  hub.position=source.mounts[i]
  root.add_child(hub)
  var roll:=Node3D.new()
  roll.name="Roll"
  hub.add_child(roll)
  var wheel:=MeshInstance3D.new()
  wheel.name="Wheel"
  wheel.scale=Vector3(1.0,source.radius_scale,source.radius_scale)
  roll.add_child(wheel)
  hubs.append(hub)
  rolls.append(roll)
  wheels.append(wheel)
 var seat:=Marker3D.new()
 seat.name="DetachedDriverSeat"
 seat.position=source.seat
 root.add_child(seat)
 source.root=root
 source.body=body
 source.hubs=hubs
 source.rolls=rolls
 source.wheels=wheels
 return source

func _variant(record: Dictionary, lod: String, body_mesh: Mesh) -> void:
 var model: String=record.model
 var body_role: String="body_"+lod
 record.body.set_meta("role",body_role)
 _bind(record.body,body_mesh,model,body_role,record.rgb,true)
 for wheel: MeshInstance3D in record.wheels:
  var wheel_role: String="wheel_"+lod
  wheel.set_meta("role",wheel_role)
  _bind(wheel,_meshes[_path(model,wheel_role)],model,wheel_role,record.rgb,false)
 var existing:=record.root.get_node_or_null("Interior") as MeshInstance3D
 if lod=="near" and existing==null:
  var cabin:=MeshInstance3D.new()
  cabin.name="Interior"
  cabin.set_meta("role","interior_near")
  record.root.add_child(cabin)
  _bind(cabin,_meshes[_path(model,"interior_near")],model,"interior_near",record.rgb,false)
 elif lod=="far" and existing!=null:
  existing.free()
 record.lod=lod

func put(container: Node3D, model: String, id: String, lod: String, rgba: String, mounts: Array, seat: Vector3, radius_scale: float) -> bool:
 if not _on_main() or not ready(model,lod) or not error.is_empty() or not is_instance_valid(container):
  return false
 if not _allowed.has(id) or _allowed[id].model!=model or _allowed[id].rgb!=rgba or not Color.html_is_valid(rgba) or mounts.size()!=4 or not is_finite(radius_scale) or radius_scale<=0.0 or radius_scale>1.15:
  return false
 if not seat.is_finite():
  return false
 for mount: Variant in mounts:
  if not mount is Vector3 or not mount.is_finite():
   return false
 if live.has(id):
  var record: Dictionary=live[id]
  if record.container!=container or record.model!=model or record.rgb!=rgba or record.mounts!=mounts or record.seat!=seat or record.radius_scale!=radius_scale:
   return false
  if record.lod==lod:
   return true
 var body: Mesh=_meshes[_path(model,"body_"+lod)]
 if _paint_slot(body)<0:
  error="paint/geometry parity failed"
  return false
 if live.has(id):
  _variant(live[id],lod,body)
 else:
  var x:=_start_visual({"container":container,"model":model,"rgb":rgba,"mounts":mounts.duplicate(),"seat":seat,"radius_scale":radius_scale,"lod":""})
  _variant(x,lod,body)
  live[id]=x
  container.add_child(x.root)
 return true

func set_wheel_pose(container: Node3D, id: String, index: int, steer_y_rad: float, roll_x_rad: float, travel_m: float) -> bool:
 # Pure preview transform: authoritative steering/wheel state stays outside this cache.
 if not _on_main() or not live.has(id) or index<0 or index>=4 or not is_finite(steer_y_rad) or not is_finite(roll_x_rad) or not is_finite(travel_m):
  return false
 var x: Dictionary=live[id]
 if not is_instance_valid(container) or x.container!=container or absf(steer_y_rad)>1.3 or absf(travel_m)>.35:
  return false
 var where: Vector3=x.mounts[index]
 var hub: Node3D=x.hubs[index]
 hub.position=where+Vector3(0,travel_m,0)
 hub.rotation.y=steer_y_rad
 var roll: Node3D=x.rolls[index]
 roll.rotation.x=wrapf(roll_x_rad,-PI,PI)
 return true

func stats() -> Dictionary:
 return {"cached_mesh_roles":_meshes.size(),"native_requests":request_count,"native_extractions":import_extract_count,
         "paint_cache_materials":_paints.size(),"pending":_pending.size(),"inflight":_inflight.size(),
         "peak_pending":peak_pending,"peak_inflight":peak_inflight,"main_thread_violation":main_thread_violation}
