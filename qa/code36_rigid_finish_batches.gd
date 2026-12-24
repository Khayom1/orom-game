extends SceneTree
const ART=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const BATCH=preload("res://game/yozgand/fleet/runtime/stage/urban_finish_batch.gd")
var failures:=0
func expect(ok:bool,what:String):
 if not ok:failures+=1;push_error(what)
func _initialize():
 var st=ART.new()
 for model:String in [ART.ASTRA,ART.COROLLA]:
  for role:String in ["premium_near","premium_far"]:
   var orig:Node3D=st._source(model,role)
   var processed=0;var corners=0;var removed=0;var worst:=0.;var vertex_error:=0.;var box_error:=0.
   var t0:=Time.get_ticks_usec()
   for g:MeshInstance3D in orig.find_children("*","MeshInstance3D",true,false):
    if not g.mesh is ArrayMesh or g.mesh.get_surface_count()<3 or g.skin!=null:continue
    var mesh:ArrayMesh=g.mesh
    BATCH._combine(g)
    if mesh==g.mesh:continue
    processed+=1
    removed+=mesh.get_surface_count()-g.mesh.get_surface_count()
    var src_box:AABB=mesh.custom_aabb if mesh.custom_aabb!=AABB() else mesh.get_aabb()
    expect(g.mesh.custom_aabb==src_box,"effective renderer culling bounds changed on "+str(g.name))
    var new_box:=g.mesh.get_aabb()
    box_error=maxf(box_error,maxf(src_box.position.distance_to(new_box.position),src_box.end.distance_to(new_box.end)))
    var keep=0;var off=0;var cursor=0;var slot=0
    var arr:Array=g.mesh.surface_get_arrays(g.mesh.get_surface_count()-1)
    var nv:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var nn:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
    var nu:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV];var ni:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
    for i in mesh.get_surface_count():
     var mat=mesh.surface_get_material(i) as StandardMaterial3D
     if not BATCH._eligible(mat):
      expect(g.mesh.surface_get_material(keep)==mat,"non-eligible surface lost")
      keep+=1;continue
     var old:Array=mesh.surface_get_arrays(i)
     var ov:PackedVector3Array=old[Mesh.ARRAY_VERTEX];var on:PackedVector3Array=old[Mesh.ARRAY_NORMAL]
     for j in ov.size():
      vertex_error=maxf(vertex_error,ov[j].distance_to(nv[off+j]))
      worst=maxf(worst,on[j].distance_to(nn[off+j]))
      if roundi(nu[off+j].x)!=slot:failures+=1;break
     var ix:PackedInt32Array=old[Mesh.ARRAY_INDEX] if old[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
     var count=ix.size() if not ix.is_empty() else ov.size()
     for j in count:
      var old_id:int=ix[j] if not ix.is_empty() else j
      if ni[cursor+j]!=off+old_id:failures+=1;break
     cursor+=count;corners+=count;off+=ov.size();slot+=1
    expect(cursor==ni.size() and off==nv.size(),"extra/lost triangles")
   expect(vertex_error==0. and worst<.0002 and box_error<.00001,"source coordinates or normals changed")
   print("RIGID36 ",model," ",role," nodes=",processed," reduced_surfaces=",removed," checked_corners=",corners," position_err_m=",vertex_error," normal_delta=",worst," render_AABB_exact=true; decoded_box_err_m=",box_error," check_ms=",int((Time.get_ticks_usec()-t0)/1000))
   orig.free()
 print("RIGID36 failures=",failures);quit(0 if failures==0 else 1)
