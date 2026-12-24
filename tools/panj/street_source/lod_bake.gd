extends SceneTree
func _initialize()->void:
 var root_dir:String=OS.get_cmdline_user_args()[0]
 var out:Dictionary={}
 for key:String in ["bench","pot","crate","box"]:
  var src:Mesh=load(root_dir.path_join(key+".res"))
  var arr:Array=src.surface_get_arrays(0)
  var mesh:=ImporterMesh.new();mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES,arr)
  mesh.generate_lods(25.,60.,[])
  var now:Array=mesh.get_surface_arrays(0)
  var count:int=mesh.get_surface_lod_count(0)
  print("PROP_LOD ",key," before=",arr[Mesh.ARRAY_INDEX].size()/3," lods=",count," equal_position=",arr[Mesh.ARRAY_VERTEX]==now[Mesh.ARRAY_VERTEX])
  if arr[Mesh.ARRAY_VERTEX]!=now[Mesh.ARRAY_VERTEX]:
   printerr("Vertex layout changed; reject offline lods");quit(2);return
  var levels:Array=[]
  for i:int in range(count):
   var index:PackedInt32Array=mesh.get_surface_lod_indices(0,i)
   print("LOD ",key," ",i," pixels-error=",mesh.get_surface_lod_size(0,i)," triangles=",index.size()/3)
   levels.append(Array(index))
  if levels.is_empty():levels.append(Array(arr[Mesh.ARRAY_INDEX]))
  var mid:Variant=levels[0];var far:Variant=levels[-1]
  for l in levels:
   if l.size()<arr[Mesh.ARRAY_INDEX].size()*.5:
    mid=l;break
  out[key]=[mid,far]
 var f:FileAccess=FileAccess.open(root_dir.path_join("lod_indices.json"),FileAccess.WRITE)
 f.store_string(JSON.stringify(out))
 quit()
