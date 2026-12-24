extends SceneTree
const BASE="res://assets/yozgand_real/anatomical_trees/"
const NAMES=["west_shelter","west_orchard"]
func _initialize():
 for name:String in NAMES:
  var f:=FileAccess.open(BASE+name+".bin",FileAccess.READ)
  if f==null:printerr("failed ",name);quit(1);return
  var nv:=f.get_32();var n0:=f.get_32();var n1:=f.get_32()
  var data:=f.get_buffer(nv*56).to_float32_array()
  var idx0:=f.get_buffer(n0*4).to_int32_array();var idx1:=f.get_buffer(n1*4).to_int32_array()
  var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array();var c:=PackedColorArray()
  for p in nv:
   var a=p*14
   v.append(Vector3(data[a],data[a+1],data[a+2]))
   n.append(Vector3(data[a+3],data[a+4],data[a+5]))
   uv.append(Vector2(data[a+6],data[a+7]))
   uv2.append(Vector2(data[a+8],data[a+9]))
   c.append(Color(data[a+10],data[a+11],data[a+12],data[a+13]))
  var arr:Array=[];arr.resize(Mesh.ARRAY_MAX)
  arr[Mesh.ARRAY_VERTEX]=v;arr[Mesh.ARRAY_NORMAL]=n;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_TEX_UV2]=uv2;arr[Mesh.ARRAY_COLOR]=c
  var high_arr:Array=[];high_arr.resize(Mesh.ARRAY_MAX)
  var mid_arr:Array=[];mid_arr.resize(Mesh.ARRAY_MAX)
  for k:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR]:
   high_arr[k]=arr[k].slice(0,n0);mid_arr[k]=arr[k].slice(n0,n0+n1)
  high_arr[Mesh.ARRAY_INDEX]=idx0
  var mid_idx:=PackedInt32Array();mid_idx.resize(n1)
  for k in n1:mid_idx[k]=k
  mid_arr[Mesh.ARRAY_INDEX]=mid_idx
  var mesh:=ArrayMesh.new()
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,high_arr)
  var err=ResourceSaver.save(mesh,BASE+name+"_near.res",ResourceSaver.FLAG_COMPRESS)
  var med:=ArrayMesh.new()
  med.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mid_arr)
  var e2=ResourceSaver.save(med,BASE+name+"_mid.res",ResourceSaver.FLAG_COMPRESS)
  print("GENERATED ",name," ",err," ",e2," vertices=",nv," high=",n0/3," medium=",n1/3)
  if err or e2:quit(1);return
 quit()
