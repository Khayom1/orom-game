extends SceneTree
func _initialize():
 var models:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("OROM_BAKE_DIR")+"/hulls.json"))
 var lib=MeshLibrary.new()
 var mat=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 for name:String in models:
  var p=PackedVector3Array()
  for a:Array in models[name][0]:p.append(Vector3(a[0],a[1],a[2])*.001)
  var arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=p;arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(models[name][1])
  var m=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);m.surface_set_material(0,mat);m.resource_name=name+"_solar_hull"
  var id=lib.get_last_unused_item_id();lib.create_item(id);lib.set_item_name(id,name);lib.set_item_mesh(id,m)
 var result=ResourceSaver.save(lib,"res://assets/traffic_fleet/afternoon_casters.res",ResourceSaver.FLAG_COMPRESS)
 print("PACK38 ",result);quit(result)
