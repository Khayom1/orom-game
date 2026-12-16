extends SceneTree
## Native ResourceLoader plus imported mesh inspection; not a GPU framebuffer/render test.
const CFG: String="res://probe.json"
var instances: Array[Node]=[]
var resources: Array[PackedScene]=[]
var meshes: Array[Mesh]=[]
var failed: Array[String]=[]

func _initialize() -> void:
 call_deferred("_run")

func _fold(a: Variant) -> String:
 var h:=HashingContext.new()
 h.start(HashingContext.HASH_SHA256)
 h.update(var_to_bytes(a))
 return h.finish().hex_encode()

func _material(m: Material) -> Dictionary:
 if m==null or not m is BaseMaterial3D:
  return {}
 var mat: BaseMaterial3D=m
 return {"resource_name":mat.resource_name,"class":mat.get_class(),"albedo_linear":mat.albedo_color,
  "metallic":mat.metallic,"roughness":mat.roughness,"albedo_texture":mat.albedo_texture!=null,
  "transparency":mat.transparency,"cull_mode":mat.cull_mode,"vertex_color":mat.vertex_color_use_as_albedo,
  "blend":mat.blend_mode,"shading":mat.shading_mode}

func _memory() -> Dictionary:
 return {"godot_static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),
  "godot_static_peak_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
  "native_objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),
  "native_resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
  "native_nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}

func _hold_for_host(label: String) -> void:
 # Native scene/resources stay live while parent reads only their /proc stats.
 print("LR130_PHASE "+label)
 await create_timer(.24).timeout

func _run() -> void:
 var cfg: Variant=JSON.parse_string(FileAccess.get_file_as_string(CFG))
 if not cfg is Dictionary or not cfg.get("roles") is Dictionary or cfg.roles.size()!=40:
  quit(2)
  return
 var before:=_memory()
 await _hold_for_host("EMPTY")
 var stage:=Node3D.new()
 stage.name="DetachedAssets"
 root.add_child(stage)
 var native: Dictionary={}
 var first_load_total:=0
 var cold_instance_total:=0
 var cold_read_total:=0
 var observed_triangles:=0
 var observed_surfaces:=0
 for label: String in cfg.roles:
  var expected: Dictionary=cfg.roles[label]
  var path: String=expected.path
  var usec:=Time.get_ticks_usec()
  var scene:=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_REUSE) as PackedScene
  first_load_total+=Time.get_ticks_usec()-usec
  if scene==null:
   failed.append("native_scene "+label)
   continue
  var made:=Time.get_ticks_usec()
  var node:=scene.instantiate()
  stage.add_child(node)
  cold_instance_total+=Time.get_ticks_usec()-made
  instances.append(node)
  resources.append(scene)
  var read:=Time.get_ticks_usec()
  var found:=node.find_children("*","MeshInstance3D",true,false)
  if node is MeshInstance3D:
   found.push_front(node)
  if found.size()!=1 or not node.find_children("*","AnimationPlayer",true,false).is_empty() or not node.find_children("*","CollisionObject3D",true,false).is_empty():
   failed.append("asset_roles_have_no_collision_or_animation "+label)
   continue
  var mesh_node: MeshInstance3D=found[0]
  var mesh:=mesh_node.mesh as ArrayMesh
  if mesh==null or mesh.get_surface_count()<1:
   failed.append("native_mesh "+label)
   continue
  var evidence: Array=[]
  var tc:=0
  var ts:=0
  for s in mesh.get_surface_count():
   var arr:=mesh.surface_get_arrays(s)
   var m:=_material(mesh.surface_get_material(s))
   if m.is_empty() or m.albedo_texture or mesh.surface_get_primitive_type(s)!=Mesh.PRIMITIVE_TRIANGLES:
    failed.append("native_material_or_format "+label)
    continue
   var idx: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
   var verts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
   if idx.size()==0 or idx.size()%3!=0 or verts.is_empty():
    failed.append("native_indexed_geometry "+label)
    continue
   var count:=floori(idx.size()/3.0)
   tc+=count
   ts+=1
   evidence.append({"geometry_arrays_sha256":_fold(arr),"material_sha256":_fold(m),
     "material_name":m.resource_name,"triangles":count,"vertices":verts.size(),
     "blend_shape_records":mesh.get_blend_shape_count()})
  if tc!=int(expected.triangles) or ts!=int(expected.surfaces):
   failed.append("native_triangle_or_material_budget "+label)
  native[label]={"surface_readback":evidence,"render_mesh_sha256":_fold(evidence),
    "transform_sha256":_fold(mesh_node.global_transform),"native_aabb_sha256":_fold(mesh.get_aabb()),
    "amount_triangles":tc,"amount_surfaces":ts}
  meshes.append(mesh)
  cold_read_total+=Time.get_ticks_usec()-read
  observed_surfaces+=ts
  observed_triangles+=tc
 if not failed.is_empty() or native.size()!=40:
  _report({"validated_roles":native.size(),"errors":failed})
  return
 var retained:=_memory()
 await _hold_for_host("MOUNTED")
 var warm_cost:=0
 var warm_id_match:=0
 for _round in 3:
  var index:=0
  for label: String in cfg.roles:
   var begin:=Time.get_ticks_usec()
   var live:=ResourceLoader.load(cfg.roles[label].path,"PackedScene",ResourceLoader.CACHE_MODE_REUSE) as PackedScene
   warm_cost+=Time.get_ticks_usec()-begin
   if live!=null and live==resources[index]:
    warm_id_match+=1
   index+=1
 var warm_end:=_memory()
 await _hold_for_host("WARM_REUSED")
 _report({"cold_process_first_resource_load_sum_us":first_load_total,
  "cold_process_node_creation_sum_us":cold_instance_total,"cold_native_mesh_readback_sum_us":cold_read_total,
  "warm_cache_lookup_sum_us":warm_cost,"warm_resource_cache_identity_matches":warm_id_match,
  "warm_resource_cache_lookup_count":120,
  "categories":{"empty":before,"mounted":retained,"reused":warm_end},
  "native_triangles_once_per_package_role":observed_triangles,"native_mesh_surfaces_once_per_package_role":observed_surfaces,
  "validated_roles":native.size(),"native_role_data":native,"errors":failed})

func _report(out: Dictionary) -> void:
 var basic:={"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),
  "native_render_mesh_data_inspected":true,"pixel_framebuffer_measured":false,"gpu_memory_measured":false,
  "native_audio_measured":false,"animation_evaluation_in_cohort":false,"physical_collision_in_cohort":false}
 basic.merge(out)
 print("LR130_MOUNT "+JSON.stringify(basic))
 quit(0 if failed.is_empty() else 2)
