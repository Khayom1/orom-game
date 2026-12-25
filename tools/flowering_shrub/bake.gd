extends SceneTree
const MAT=preload("res://assets/flowering_shrub/shrub.tres")
func data(folder:String,file:String)->Dictionary:
 return JSON.parse_string(FileAccess.get_file_as_string(folder+"/"+file+".json"))
func _initialize()->void:
 var p:=OS.get_environment("SHRUB_BAKE");var states:=[PackedInt32Array(),PackedInt32Array()]
 var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array()
 for part in ["stems","flowers","near","medium"]:
  var d:=data(p,part);var base:=v.size()
  for j in d.v.size():
   var a:Array=d.v[j];var b:Array=d.n[j];var c:Array=d.uv[j];v.append(Vector3(a[0],a[1],a[2]));n.append(Vector3(b[0],b[1],b[2]).normalized())
   uv.append(Vector2(c[0],c[1]));uv2.append(Vector2(1. if part=="flowers" else 0.,0.))
  for lod in 2:
   if part=="near" and lod==1 or part=="medium" and lod==0:continue
   for idx in d.i:states[lod].append(base+int(idx))
 var d:=data(p,"bounds");var far:=PackedInt32Array()
 for axis in 2:
  var rect:Array=d.rect[axis];var right:=Vector3.BACK if axis else Vector3.RIGHT
  var base:=v.size()
  for q in [Vector2(rect[0],rect[3]),Vector2(rect[0],rect[1]),Vector2(rect[2],rect[1]),Vector2(rect[2],rect[3])]:
   v.append(right*((q.x/256.-.5)*2.*float(d.r))+Vector3.UP*(1.-q.y/256.)*float(d.H))
   n.append((Vector3.UP*.88+(Vector3.RIGHT if axis else Vector3.BACK)*.42).normalized())
   uv.append(Vector2((q.x+256.*axis)/512.,q.y/768.));uv2.append(Vector2(1.,0.))
  far.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))
 var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2;a[Mesh.ARRAY_INDEX]=states[0]
 var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{.012:states[1],.037:far});m.surface_set_material(0,MAT);m.resource_name="Poly Haven flowering shrub, six sourced sprigs"
 var err:=ResourceSaver.save(m,"res://assets/flowering_shrub/shrub.res",ResourceSaver.FLAG_COMPRESS)
 print("SHRUB_BAKE ",m.get_aabb(),"; triangles ",states[0].size()/3," / ",states[1].size()/3," / ",far.size()/3," saved=",err)
 quit(err)
