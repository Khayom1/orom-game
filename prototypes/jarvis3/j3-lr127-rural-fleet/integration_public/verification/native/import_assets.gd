extends SceneTree
var visited := {}

func _initialize() -> void:
 call_deferred("_inspect")

func _inspect() -> void:
 var c: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://verification-config.json"))
 if not c is Dictionary or not c.get("asset_files") is Dictionary:
  quit(2)
  return
 for file in c.asset_files:
  var pack: Resource=load("res://"+file)
  if not pack is PackedScene:
   push_error("missing imported asset "+file)
   quit(2)
   return
  var n: Node=pack.instantiate()
  var tris:=0
  var surfaces:=0
  var meshes:=n.find_children("*","MeshInstance3D",true,false)
  if n is MeshInstance3D:
   meshes.push_front(n)
  for mesh in meshes:
   var resource: Mesh=mesh.mesh
   if resource==null:
    continue
   for j in range(resource.get_surface_count()):
    var a: Array=resource.surface_get_arrays(j)
    var idx: PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    var triangles:=int(idx.size()/3.0) if not idx.is_empty() else int(a[Mesh.ARRAY_VERTEX].size()/3.0)
    tris+=triangles
    surfaces+=1
  n.free()
  if tris!=int(c.asset_files[file]) or surfaces<1:
   push_error("independently parsed vs native imported triangle count mismatch %s %s %s"%[file,tris,c.asset_files[file]])
   quit(2)
   return
  visited[file]={"native_triangles":tris,"native_surfaces":surfaces}
 print("LR127_ASSETS "+JSON.stringify({"imported_scene_files":visited,"engine":Engine.get_version_info().string,"rendered":false}))
 quit()
