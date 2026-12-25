extends SceneTree
const MAT=preload("res://assets/shoulder_stones/quartz.tres")
func _initialize()->void:
 var v:=PackedVector3Array();var n:=PackedVector3Array();var t:=PackedFloat32Array();var u:=PackedVector2Array();var states:Array[PackedInt32Array]=[]
 for lod in 3:
  var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SHRUB_ROCK_BAKE")+"/"+str(lod)+".json"));var base:=v.size();var ix:=PackedInt32Array()
  for j in data.v.size():
   var p:Array=data.v[j];var nm:Array=data.n[j];var uv:Array=data.uv[j]
   v.append(Vector3(p[0],p[1],p[2]));n.append(Vector3(nm[0],nm[1],nm[2]).normalized());u.append(Vector2(uv[0],uv[1]))
  for c in data.t:t.append(c)
  for idx in data.i:ix.append(int(idx)+base)
  states.append(ix)
 var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=u;a[Mesh.ARRAY_TANGENT]=t;a[Mesh.ARRAY_INDEX]=states[0]
 var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{.005:states[1],.016:states[2]});m.surface_set_material(0,MAT);m.resource_name="Dry shoulder quartz - five scans, nine pieces"
 var err:=ResourceSaver.save(m,"res://assets/shoulder_stones/quartz.res",ResourceSaver.FLAG_COMPRESS);print("SCANNED_STONE ",m.get_aabb()," ",[states[0].size()/3,states[1].size()/3,states[2].size()/3]," ",err);quit(err)
