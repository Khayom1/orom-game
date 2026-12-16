extends SceneTree
## Cold process visual-only work at the exact public stage loader boundary.
const Original:=preload("res://source_stage_visual.gd")
const Candidate:=preload("res://load_cache.gd")
const WHEELS:=["front_left","front_right","rear_left","rear_right"]
const NEAR:=["body_near","interior_near","wheel_near","wheel_near","wheel_near","wheel_near"]
const FAR:=["body_far","wheel_far","wheel_far","wheel_far","wheel_far"]
const DEADLINE_STEPS:=6000
class StubCar extends RigidBody3D:
 var mounts:=PackedVector3Array()
 var radius:=0.0
 func get_visual_datum_local_m() -> Vector3:
  return Vector3.ZERO
 func get_wheel_mounts_local_m() -> PackedVector3Array:
  return mounts
 func get_vehicle_spec() -> Dictionary:
  return {"radius":radius}
 func get_spawn_origin_height_m() -> float:
  return 0.0

var manifest: Dictionary
var rows: Array
var parents: Dictionary={}
var original_parts: Dictionary={}
var fingerprints: Dictionary={}
var geometry: Dictionary={}
var fatal: Array[String]=[]
var base
var candidate
var active: Dictionary={}
var steps: Array[int]=[]
var work: Array[int]=[]
var first_attach_us:=0
var start_us:=0
var mode: String
var suffix: String
var fault_injected:=false

func _initialize() -> void:
 call_deferred("run")

func check(ok: bool, message: String) -> bool:
 if not ok:
  fatal.append(message)
 return ok

func arrvec(a: Array) -> Vector3:
 return Vector3(float(a[0]),float(a[1]),float(a[2]))

func vec(a: Vector3) -> Array:
 return [snappedf(a.x,.000001),snappedf(a.y,.000001),snappedf(a.z,.000001)]

func mounts(model_key: String) -> Array:
 var meta: Dictionary=manifest.models[model_key]
 var result: Array=[]
 for wheel in WHEELS:
  var point:=arrvec(meta.wheels[wheel].position_m)
  point.y=float(meta.dimensions_m.tire_outer_radius)
  result.append(point)
 return result

func make_parents() -> void:
 for row: Dictionary in rows:
  var car:=StubCar.new()
  car.name=row.instance_id
  car.radius=float(manifest.models[row.model_key].dimensions_m.tire_outer_radius)
  car.mounts=PackedVector3Array(mounts(row.model_key))
  car.freeze=true
  car.collision_layer=0
  car.collision_mask=0
  car.position=Vector3(float(row.position_xz_m[0]),0,float(row.position_xz_m[1]))
  car.rotation.y=float(row.yaw_rad)
  root.add_child(car)
  parents[row.instance_id]=car

func metric_begin() -> void:
 steps.clear()
 work.clear()
 first_attach_us=0
 start_us=Time.get_ticks_usec()

func summary() -> Dictionary:
 var by_step:=steps.duplicate()
 by_step.sort()
 var by_work:=work.duplicate()
 by_work.sort()
 return {"wall_to_barrier_us":Time.get_ticks_usec()-start_us,"first_scene_attach_us":first_attach_us,
  "frames":steps.size(),"active_work_steps":work.size(),"work_us_sum":int(work.reduce(func(a: int,b: int)->int:return a+b,0)),
  "max_main_step_us":0 if by_step.is_empty() else by_step.back(),
  "p95_main_step_us":0 if by_step.is_empty() else by_step[mini(by_step.size()-1,ceili(by_step.size()*.95)-1)],
  "p95_active_work_us":0 if by_work.is_empty() else by_work[mini(by_work.size()-1,ceili(by_work.size()*.95)-1)]}

func append_sample(before: int, busy: bool) -> void:
 var elapsed:=Time.get_ticks_usec()-before
 steps.append(elapsed)
 if busy:
  work.append(elapsed)

func _record_attach() -> void:
 if first_attach_us==0:
  first_attach_us=maxi(1,Time.get_ticks_usec()-start_us)

func _original_initial() -> Dictionary:
 metric_begin()
 await process_frame
 # Matches public Adapter.prewarm(): every role for all eight before the first car.
 var t:=Time.get_ticks_usec()
 var covered: Dictionary={}
 for row: Dictionary in rows:
  if not covered.has(row.model_key):
   if not check(base.warm(row.model_key),"public synchronous prewarm"):
    return {}
   covered[row.model_key]=true
 append_sample(t,true)
 var prewarm_us:=steps[0]
 for i in range(0,rows.size(),2):
  await process_frame
  t=Time.get_ticks_usec()
  for j in range(i,mini(rows.size(),i+2)):
   var row: Dictionary=rows[j]
   var parts: Dictionary=base.attach(parents[row.instance_id],row)
   if not check(not parts.is_empty(),"public exact visual attach"):
    return {}
   original_parts[row.instance_id]=parts
   base.set_far(parts,true)
   active[row.instance_id]="far"
   _record_attach()
  append_sample(t,true)
 var note:=summary()
 note["one_main_thread_synchronous_prewarm_us"]=prewarm_us
 return note

func _switch_original(lod: String) -> Dictionary:
 metric_begin()
 for i in range(0,rows.size(),2):
  await process_frame
  var t:=Time.get_ticks_usec()
  for j in range(i,mini(rows.size(),i+2)):
   var id: String=rows[j].instance_id
   base.set_far(original_parts[id],lod=="far")
   active[id]=lod
  _record_attach()
  append_sample(t,true)
 return summary()

func _candidate_phase(lod: String) -> Dictionary:
 metric_begin()
 var t:=Time.get_ticks_usec()
 for row: Dictionary in rows:
  if not check(candidate.ask(row.model_key,lod),"finite candidate queue"):
   return {}
 append_sample(t,true)
 var waiting: Array=rows.duplicate()
 var max_issues:=0
 var max_get:=0
 var max_extract:=0
 var max_swaps:=0
 var wait_frames:=0
 while not waiting.is_empty() and wait_frames<DEADLINE_STEPS:
  await process_frame
  wait_frames+=1
  t=Time.get_ticks_usec()
  var swapped:=0
  var pulse: Dictionary={"work":false,"issued":0,"get":0,"extract":0}
  var found: int=-1
  for i in waiting.size():
   if candidate.ready(waiting[i].model_key,lod):
    found=i
    break
  if found>=0:
   var row: Dictionary=waiting.pop_at(found)
   var seat:=arrvec(manifest.models[row.model_key].seats.driver)
   if not check(candidate.put(parents[row.instance_id],row.model_key,row.instance_id,lod,row.paint_rgb_hex,mounts(row.model_key),seat,1.0),"candidate put refused sealed row"):
    return {}
   swapped=1
   active[row.instance_id]=lod
   _record_attach()
  else:
   pulse=candidate.pump()
   if fault_injected and not candidate.error.is_empty():
    return {"fault_stopped_before_spawning":active.is_empty(),"fault_resource_is_canonical":candidate.error.contains("res://generated/")}
   if not check(candidate.error.is_empty(),candidate.error):
    return {}
  max_issues=maxi(max_issues,pulse.issued)
  max_get=maxi(max_get,pulse.get)
  max_extract=maxi(max_extract,pulse.extract)
  max_swaps=maxi(max_swaps,swapped)
  if not check(int(pulse.issued)+int(pulse.extract)+swapped<=1,"multiple expensive operations in a frame"):
   return {}
  append_sample(t,pulse.work or swapped!=0)
 if not check(waiting.is_empty(),"bounded scheduler timeout"):
  return {}
 var note:=summary()
 note["max_request_in_one_frame"]=max_issues
 note["max_loaded_get_in_one_frame"]=max_get
 note["max_extractions_in_one_frame"]=max_extract
 note["max_swaps_in_one_frame"]=max_swaps
 return note

func bytes_of(a: Variant)->int:
 if a is PackedVector3Array:
  return a.size()*12
 if a is PackedVector2Array:
  return a.size()*8
 if a is PackedFloat32Array or a is PackedInt32Array:
  return a.size()*4
 if a is PackedVector4Array or a is PackedColorArray:
  return a.size()*16
 if a is PackedInt64Array or a is PackedFloat64Array:
  return a.size()*8
 if a is PackedByteArray:
  return a.size()
 return 0

func describe(mesh: Mesh) -> Dictionary:
 var iid:=mesh.get_instance_id()
 if fingerprints.has(iid):
  return fingerprints[iid]
 var seen_bytes:=0
 var triangles:=0
 var ctx:=HashingContext.new()
 ctx.start(HashingContext.HASH_SHA256)
 for s in mesh.get_surface_count():
  var a:=mesh.surface_get_arrays(s)
  ctx.update(var_to_bytes(a))
  var idx: Variant=a[Mesh.ARRAY_INDEX]
  var v: Variant=a[Mesh.ARRAY_VERTEX]
  triangles+=int((idx.size() if idx is PackedInt32Array and not idx.is_empty() else v.size())/3.0)
  for value in a:
   seen_bytes+=bytes_of(value)
 var box:=mesh.get_aabb()
 var d:={"arrays_sha256":ctx.finish().hex_encode(),"triangle_count":triangles,"surfaces":mesh.get_surface_count(),
         "aabb":[vec(box.position),vec(box.end)],"native_array_payload_lower_bound":seen_bytes}
 fingerprints[iid]=d
 return d

func snapshot(lod: String) -> Dictionary:
 var unique_mesh: Dictionary={}
 var visible_unique: Dictionary={}
 var unique_mat: Dictionary={}
 var counts_by_role: Dictionary={}
 var nodes_total:=0
 var nodes_visible:=0
 var records: Dictionary={}
 for row: Dictionary in rows:
  var id: String=row.instance_id
  var visible: Array=[]
  if mode=="eager":
   for p: MeshInstance3D in original_parts[id].near+original_parts[id].far:
    if p.visible:
     visible.append(p)
  else:
   var held: Dictionary=candidate.live[id]
   visible.append(held.body)
   var cab: Node=held.root.get_node_or_null("Interior")
   if cab!=null:
    visible.append(cab)
   visible.append_array(held.wheels)
  var expected: Array=FAR if lod=="far" else NEAR
  check(visible.size()==expected.size(),"visible LOD count")
  var signature: Array=[]
  var seat: Marker3D=original_parts[id].seat if mode=="eager" else candidate.live[id].root.get_node("DetachedDriverSeat")
  for i in mini(visible.size(),expected.size()):
   var p: MeshInstance3D=visible[i]
   var role: String=expected[i]
   var identity:=p.mesh.get_instance_id()
   var d:=describe(p.mesh)
   var meta: Dictionary=manifest.models[row.model_key].files[role]
   var geo_key: String=row.model_key+"/"+role
   if counts_by_role.has(geo_key):
    check(counts_by_role[geo_key]==identity,"duplicate native mesh for same model role")
   else:
    counts_by_role[geo_key]=identity
   geometry[geo_key]=d
   visible_unique[identity]=d.native_array_payload_lower_bound
   check(d.triangle_count==int(meta.triangles) and d.surfaces==int(meta.surfaces),"manifest geometry mismatch "+geo_key)
   var rel: Vector3=p.global_position-parents[id].global_position
   var paint: String=""
   for s in p.mesh.get_surface_count():
    var paint_mat:=p.get_surface_override_material(s) as BaseMaterial3D
    if paint_mat!=null:
     paint=paint_mat.albedo_color.to_html(true)
   signature.append({"role":role,"mesh":d.arrays_sha256,"anchor":vec(rel),"scale":vec(p.scale),"paint":paint})
  records[id]={"parts":signature,"seat":vec(seat.position),"position":vec(parents[id].position),"yaw":snappedf(parents[id].rotation.y,.000001)}
  for chunk: Node in parents[id].find_children("*","MeshInstance3D",true,false):
   var piece:=chunk as MeshInstance3D
   nodes_total+=1
   if piece.visible:
    nodes_visible+=1
   var native:=describe(piece.mesh)
   unique_mesh[piece.mesh.get_instance_id()]=native.native_array_payload_lower_bound
   for s in piece.mesh.get_surface_count():
    var material:=piece.get_surface_override_material(s)
    if material==null:
     material=piece.mesh.surface_get_material(s)
    if material!=null:
     unique_mat[material.get_instance_id()]=true
 return {"ids_ordered_hash":JSON.stringify(rows.map(func(r: Dictionary)->String:return r.instance_id)).sha256_text(),
         "records":records,"mesh_nodes_total":nodes_total,"mesh_nodes_visible":nodes_visible,"distinct_linked_meshes":unique_mesh.size(),
         "distinct_visible_meshes":visible_unique.size(),"linked_material_count":unique_mat.size(),
         "unique_linked_native_array_payload_lower_bound_bytes":int(unique_mesh.values().reduce(func(a: int,b: int)->int:return a+b,0)),
         "unique_visible_native_array_payload_lower_bound_bytes":int(visible_unique.values().reduce(func(a: int,b: int)->int:return a+b,0)),
         "godot_static_memory_profile_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),
         "godot_headless_video_memory_report_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))}

func _pose_control() -> Dictionary:
 var row: Dictionary=rows[0]
 var id: String=row.instance_id
 var body: Node3D=parents[id]
 var rec: Dictionary=candidate.live[id]
 var seat: Marker3D=rec.root.get_node("DetachedDriverSeat")
 var hub: Node3D=rec.hubs[0]
 var roll: Node3D=rec.rolls[0]
 var wheel: MeshInstance3D=rec.wheels[0]
 var old_far:=wheel.mesh.get_instance_id()
 var seat_id:=seat.get_instance_id()
 var hub_id:=hub.get_instance_id()
 var roll_id:=roll.get_instance_id()
 var wheel_id:=wheel.get_instance_id()
 var next_datum: Vector3=hub.position+Vector3(0,.031,0)
 var bad: bool=candidate.set_wheel_pose(body,id,4,0,0,0) or candidate.set_wheel_pose(body,id,0,NAN,0,0)
 var applied: bool=candidate.set_wheel_pose(body,id,0,.29,1.37,.031)
 var changed: bool=candidate.put(body,row.model_key,id,"near",row.paint_rgb_hex,mounts(row.model_key),seat.position,1.0)
 var still: Dictionary=candidate.live[id]
 var same: bool=still.hubs[0].get_instance_id()==hub_id and still.rolls[0].get_instance_id()==roll_id and still.wheels[0].get_instance_id()==wheel_id and still.root.get_node("DetachedDriverSeat").get_instance_id()==seat_id
 var pose: bool=hub.position.is_equal_approx(next_datum) and is_equal_approx(hub.rotation.y,.29) and is_equal_approx(roll.rotation.x,1.37)
 var mesh_changed:=wheel.mesh.get_instance_id()!=old_far
 var returned: bool=candidate.put(body,row.model_key,id,"far",row.paint_rgb_hex,mounts(row.model_key),seat.position,1.0)
 var same_back: bool=wheel.mesh.get_instance_id()==old_far and is_equal_approx(roll.rotation.x,1.37)
 check(not bad and applied and changed and same and pose and mesh_changed and returned and same_back,"LOD changed anatomy/pose or reused wrong mesh")
 return {"stable_native_wheel_axle_roll_and_seat":same,"pose_retained_forward":pose,"mesh_changed_for_near":mesh_changed,
  "original_mesh_and_pose_return":same_back,"invalid_pose_refused":not bad,"physics_animation_not_integrated":true}

func run() -> void:
 var arg:=OS.get_cmdline_user_args()
 if arg.size()<2 or arg[0] not in ["eager","staged"] or arg[1] not in ["gltf","glb"] or (arg[0]=="eager" and arg[1]!="gltf"):
  quit(2)
  return
 mode=arg[0]
 suffix=arg[1]
 fault_injected="fault" in arg
 manifest=JSON.parse_string(FileAccess.get_file_as_string("res://generated/manifest.json"))
 rows=JSON.parse_string(FileAccess.get_file_as_string("res://registry.json")).instances
 make_parents()
 var r: Dictionary={"mode":mode,"suffix":suffix,"fixture_only":true,"count":rows.size()}
 if mode=="eager":
  base=Original.new()
  r.cold=await _original_initial()
  if fatal.is_empty():
   r.far=snapshot("far")
   r.far_cache={"cached_mesh_roles":base.get("_mesh_cache").size(),"paint_cache_materials":base.get("_paint_cache").size()}
   r.promote=await _switch_original("near")
   r.near=snapshot("near")
   r.retreat=await _switch_original("far")
   r.far_again=snapshot("far")
 else:
  candidate=Candidate.new()
  check(candidate.configure(manifest,suffix,rows),"sealed manifest configure")
  check(not candidate.ask("unsupported_model","far") and not candidate.ask(rows[0].model_key,"invalid_lod"),"unknown model or LOD accepted")
  r.cold=await _candidate_phase("far")
  if fault_injected:
   check(r.cold.get("fault_stopped_before_spawning",false) and r.cold.get("fault_resource_is_canonical",false),"remove import did not hold before synthetic mounting")
   print("LR130_LOAD "+JSON.stringify(r))
   quit(0 if fatal.is_empty() else 2)
   return
  if fatal.is_empty():
   r.far=snapshot("far")
   r.far_cache=candidate.stats()
   var ownerless:=Node3D.new()
   var first: Dictionary=rows[0]
   var chair:=arrvec(manifest.models[first.model_key].seats.driver)
   check(not candidate.put(ownerless,first.model_key,first.instance_id,"far",first.paint_rgb_hex,mounts(first.model_key),chair,1.0),"identity rebind accepted")
   check(not candidate.put(ownerless,first.model_key,"lr127_detached_demo99","far",first.paint_rgb_hex,mounts(first.model_key),chair,1.0),"unknown identity accepted")
   ownerless.free()
   r.promote=await _candidate_phase("near")
   r.near=snapshot("near")
   r.near_cache=candidate.stats()
   r.retreat=await _candidate_phase("far")
   r.far_again=snapshot("far")
   r.final_cache=candidate.stats()
  r.pose_custody=_pose_control()
 r.geometry=geometry
 r.check_failures=fatal
 print("LR130_LOAD "+JSON.stringify(r))
 quit(0 if fatal.is_empty() else 2)
