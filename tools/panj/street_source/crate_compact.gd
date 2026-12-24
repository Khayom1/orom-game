extends SceneTree
func _initialize()->void:
 var dir:String=OS.get_cmdline_user_args()[0]
 var base:Mesh=load(dir.path_join("crate.res"))
 var ar:=base.surface_get_arrays(0);var bank:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("lod_indices.json")))
 var old_mid:PackedInt32Array=PackedInt32Array(bank.crate[0])
 var p:PackedVector3Array=[];var n:PackedVector3Array=[];var uv:PackedVector2Array=[];var ix:PackedInt32Array=[]
 var m:Dictionary={}
 for i:int in old_mid:
  if not m.has(i):
   m[i]=p.size();p.append(ar[Mesh.ARRAY_VERTEX][i]);n.append(ar[Mesh.ARRAY_NORMAL][i]);uv.append(ar[Mesh.ARRAY_TEX_UV][i])
  ix.append(m[i])
 var a:=[];a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=p;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_INDEX]=ix
 var out:=ArrayMesh.new();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
 print("CRATE NEAR COMPACT ",ar[Mesh.ARRAY_VERTEX].size(),"->",p.size()," tris ",ix.size()/3)
 quit(ResourceSaver.save(out,dir.path_join("crate.res"),ResourceSaver.FLAG_COMPRESS))
