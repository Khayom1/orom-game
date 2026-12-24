extends SceneTree
func _initialize()->void:
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
 var dest:String=OS.get_cmdline_user_args()[1]
 for key:String in doc:
  var r:Dictionary=doc[key]
  var p:PackedVector3Array=[];var n:PackedVector3Array=[];var tex:PackedVector2Array=[]
  for i:int in range(0,r.positions.size(),3):
   p.append(Vector3(r.positions[i],r.positions[i+1],r.positions[i+2]))
   n.append(Vector3(r.normals[i],r.normals[i+1],r.normals[i+2]))
  for i:int in range(0,r.uv.size(),2):tex.append(Vector2(r.uv[i],r.uv[i+1]))
  var arr:=[];arr.resize(Mesh.ARRAY_MAX)
  arr[Mesh.ARRAY_VERTEX]=p;arr[Mesh.ARRAY_NORMAL]=n;arr[Mesh.ARRAY_TEX_UV]=tex;arr[Mesh.ARRAY_INDEX]=PackedInt32Array(r.indices)
  var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
  var error:int=ResourceSaver.save(mesh,dest.path_join(key+".res"),ResourceSaver.FLAG_COMPRESS)
  if error!=OK:printerr("BAKE_FAIL ",key," ",error);quit(1);return
  print("SOURCE_PROP ",key," ",mesh.get_aabb()," tris=",mesh.surface_get_array_index_len(0)/3)
 quit()
