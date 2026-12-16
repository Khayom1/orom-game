extends SceneTree
var errors: Array[String] = []
var stats := {"meshes":0,"materials":0,"scene_files":0,"triangles":0,"surfaces":0,"lights":0,"wind_meshes":0,"part_nodes":0}

func check(ok: bool, message: String) -> void:
 if not ok:
  errors.append(message)
  print("REJECTED ",message)

func _initialize() -> void:
 var d = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
 if typeof(d) != TYPE_DICTIONARY:
  quit(3)
  return
 var slug: String = d.scope
 for filename in d.files:
  var spec: Dictionary = d.files[filename]
  var path: String = "res://" + filename
  check(FileAccess.get_sha256(path) == spec.sha256, filename+" sha256")
  var resource = load(path)
  if filename.ends_with(".tres"):
   check(resource is StandardMaterial3D, filename+" material")
   if resource is StandardMaterial3D:
    check(resource.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and is_equal_approx(resource.roughness, {"dry.tres":0.93,"wet.tres":0.53,"puddle.tres":0.24}[filename]), filename+" roughness/opacity")
    stats.materials += 1
   continue
  check(resource is PackedScene, filename+" pack")
  if not resource is PackedScene:
   continue
  var inst = resource.instantiate()
  check(inst is Node3D, filename+" instantiate")
  if not inst is Node3D:
   continue
  var meshes: Array = inst.find_children("*","MeshInstance3D",true,false)
  if inst is MeshInstance3D:
   meshes.append(inst)
  if filename.ends_with(".gltf"):
   check(meshes.size()==1,filename+" mesh count")
   var tris := 0
   var surfaces := 0
   var wmin := 1.0
   var wmax := 0.0
   for mi in meshes:
    var m: Mesh = mi.mesh
    check(m!=null, filename+" empty mesh")
    if m==null:
     continue
    for i in range(m.get_surface_count()):
     var mat := m.surface_get_material(i)
     check(mat is StandardMaterial3D, filename+" missing material")
     if mat is StandardMaterial3D:
      check(mat.vertex_color_use_as_albedo,filename+" lost vertex color")
      check(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, filename+" unexpected transparency")
     var arrays = m.surface_get_arrays(i)
     check(arrays[Mesh.ARRAY_VERTEX]!=null and arrays[Mesh.ARRAY_COLOR]!=null and arrays[Mesh.ARRAY_NORMAL]!=null, filename+" missing color/normal/position")
     if arrays[Mesh.ARRAY_COLOR]!=null:
      for col in arrays[Mesh.ARRAY_COLOR]:
       wmin=min(wmin,col.a)
       wmax=max(wmax,col.a)
     var rows: int = arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size()
     check(rows>0 and rows%3==0 and m.surface_get_primitive_type(i)==Mesh.PRIMITIVE_TRIANGLES,filename+" not triangles")
     tris += int(rows/3)
     surfaces+=1
    var bounds: AABB = m.get_aabb()
    for axis in 3:
     check(abs(bounds.position[axis]-spec.bounds[0][axis])<=0.003 and abs(bounds.end[axis]-spec.bounds[1][axis])<=0.003,filename+" bounds "+str(axis))
   check(tris==int(spec.triangles),filename+" decoded triangle count: "+str(tris))
   check(surfaces==int(spec.materials),filename+" decoded surface count")
   if slug.begins_with("j3-010"):
    check(is_zero_approx(wmin) and is_equal_approx(wmax,1.0),filename+" wind endpoints")
    stats.wind_meshes+=1
   stats.triangles += tris
   stats.surfaces += surfaces
   stats.meshes += meshes.size()
  elif filename.ends_with(".tscn"):
   stats.scene_files += 1
   if slug.begins_with("j3-013"):
    var e = inst.get_node("Environment").environment
    var light = inst.get_node("Key")
    var cam = inst.get_node("Camera")
    check(meshes.size()==1, filename+" reference geometry")
    check(e.ambient_light_source==Environment.AMBIENT_SOURCE_COLOR,filename+" ambient source expected "+str(Environment.AMBIENT_SOURCE_COLOR)+", got "+str(e.ambient_light_source))
    check(is_equal_approx(e.ambient_light_energy,.85),filename+" ambient energy")
    check(e.fog_enabled==(filename=="fog.tscn"),filename+" fog flag")
    check(not e.volumetric_fog_enabled and not light.shadow_enabled,filename+" costly flags")
    check(light is DirectionalLight3D and is_equal_approx(light.light_energy,{"ambient_fallback.tscn":0.0,"day.tscn":1.0,"night.tscn":0.26,"fog.tscn":0.5}[filename]),filename+" light")
    check(cam is Camera3D and cam.current,filename+" current camera")
    stats.lights += 1
   if slug.begins_with("j3-014"):
    var required = ["Bird","Bird/LeftWing","Bird/RightWing","Bird/Tail","Sheep","Sheep/Head","Sheep/Leg0","Sheep/Leg1","Sheep/Leg2","Sheep/Leg3"]
    for part in required:
     var node = inst.get_node_or_null(part)
     check(node is Node3D,filename+" missing "+part)
     if node is Node3D:
      var p = node.position
      node.rotate_x(0.1)
      check(node.position.is_equal_approx(p),filename+" unstable pivot "+part)
      stats.part_nodes += 1
    check(meshes.size()==10,filename+" expected 10 instanced meshes")
  inst.free()
 print("TARGET_RECEIPT ",JSON.stringify({"engine":Engine.get_version_info().string,"scope":slug,"manifest_sha256":FileAccess.get_sha256("res://manifest.json"),"stats":stats,"errors":errors}))
 quit(0 if errors.is_empty() else 2)
