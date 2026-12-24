extends SceneTree
## Offline/native validation before publishing *only* appended near-page
## surfaces. The original base .scn road/collider content does not change.
var passed:=0
var failures:=0
var triangles:=0
var added:=0
var max_position_delta:=0.
var max_normal_delta:=0.
var max_color_delta:=0.
var max_uv_delta:=0.
var max_uv2_delta:=0.
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
 if ok:passed+=1
 else:
  failures+=1
  if failures<16:printerr("WORLD_PAGE_FAIL ",label)
func compare(before:String,after:String)->void:
 for f in DirAccess.get_files_at(before):
  if not f.begins_with("near_") or not f.ends_with(".scn"):continue
  var a:=load(before.path_join(f)) as PackedScene
  var b:=load(after.path_join(f)) as PackedScene
  ck(a!=null and b!=null,f+" native resource loads")
  if a==null or b==null:continue
  var old:=a.instantiate() as Node3D;var new:=b.instantiate() as Node3D
  ck(old.get_child_count()==new.get_child_count(),f+" same draw nodes")
  for mi:MeshInstance3D in old.get_children():
   var target:=new.get_node(NodePath(String(mi.name))) as MeshInstance3D
   ck(target.transform==mi.transform and target.visibility_range_end==mi.visibility_range_end and target.cast_shadow==mi.cast_shadow,"same LOD and transform "+f+"/"+String(mi.name))
   var src:=mi.mesh.surface_get_arrays(0);var now:=target.mesh.surface_get_arrays(0)
   var iv:PackedInt32Array=src[Mesh.ARRAY_INDEX];var jv:PackedInt32Array=now[Mesh.ARRAY_INDEX]
   ck(jv.size()>=iv.size() and jv.slice(0,iv.size())==iv,"identical old triangle index prefix "+f)
   triangles+=iv.size()/3;added+=(jv.size()-iv.size())/3
   var size:int=src[Mesh.ARRAY_VERTEX].size();var exact:=true
   for k in size:
    var p:float=src[Mesh.ARRAY_VERTEX][k].distance_to(now[Mesh.ARRAY_VERTEX][k])
    var n:float=src[Mesh.ARRAY_NORMAL][k].distance_to(now[Mesh.ARRAY_NORMAL][k])
    var c0:Color=src[Mesh.ARRAY_COLOR][k];var c1:Color=now[Mesh.ARRAY_COLOR][k]
    var c:=maxf(maxf(absf(c0.r-c1.r),absf(c0.g-c1.g)),maxf(absf(c0.b-c1.b),absf(c0.a-c1.a)))
    var uv:float=src[Mesh.ARRAY_TEX_UV][k].distance_to(now[Mesh.ARRAY_TEX_UV][k])
    var uv2:float=src[Mesh.ARRAY_TEX_UV2][k].distance_to(now[Mesh.ARRAY_TEX_UV2][k])
    max_position_delta=maxf(max_position_delta,p);max_normal_delta=maxf(max_normal_delta,n)
    max_color_delta=maxf(max_color_delta,c);max_uv_delta=maxf(max_uv_delta,uv);max_uv2_delta=maxf(max_uv2_delta,uv2)
    # ArrayMesh packs/unpacks octahedral normals; a single encode may shift
    # the least-significant unit. Vertices, pigments and both UVs remain exact.
    if p>.000001 or n>.00015 or c>.000001 or uv>.000001 or uv2>.000001:exact=false
   ck(exact,"original vertices/colors/UVs unchanged, normals within quantization "+f)
   var tags:PackedVector2Array=now[Mesh.ARRAY_TEX_UV2];var only:=true
   for i in range(iv.size(),jv.size()):
    var tag:=tags[jv[i]].x
    if tag<19.9 or tag>20.4:only=false
   ck(only,"appended geometry alone is tagged facade art")
  old.free();new.free()
func run()->void:
 compare("res://assets/panj_quarter",OS.get_environment("OROM_COMPARE_PANJ"))
 compare("res://assets/yozgand_west",OS.get_environment("OROM_COMPARE_WEST"))
 ck(added>150000,"meaningful actual added native facade geometry")
 print("WORLD_FACADE_PREFIX ",passed,"/",passed+failures," original_triangles=",triangles," appended_triangles=",added," max_position=",max_position_delta," max_normal=",max_normal_delta," max_color=",max_color_delta," max_uv=",max_uv_delta," max_uv2=",max_uv2_delta)
 quit(1 if failures>0 else 0)
