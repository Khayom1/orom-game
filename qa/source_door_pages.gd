extends SceneTree
# Compare staged near pages to an unmodified checkout of apk37-final.
# OROM_DOOR_BASELINE=/absolute/previous/repo godot --headless -s qa/source_door_pages.gd
var good:=0
var checks:=0
func check(ok:bool,label:String):
 checks+=1
 if ok:good+=1
 else:printerr("DOOR_PAGE_FAIL ",label)
func _initialize():
 call_deferred("run")
func kept(mesh:Mesh) -> Dictionary:
 var a:=mesh.surface_get_arrays(0)
 var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
 var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
 var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
 var t:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
 var glaze:=PackedVector3Array()
 var sash:=PackedVector3Array()
 var count_door:=0
 for i in vs.size():
  if t[i].x>15.5 and t[i].x<19.:
   glaze.append(vs[i]);glaze.append(ns[i]);glaze.append(Vector3(u[i].x,u[i].y,t[i].x))
  elif absf(t[i].x-24.0)<0.008:sash.append(vs[i]);sash.append(ns[i]);sash.append(Vector3(u[i].x,u[i].y,t[i].x))
  elif absf(t[i].x-24.0625)<0.008:count_door+=1
 return {"glaze":glaze,"sash":sash,"door":count_door}
func run():
 var base:=OS.get_environment("OROM_DOOR_BASELINE")
 if base.is_empty():printerr("Set OROM_DOOR_BASELINE to the unmodified checkout");quit(2);return
 var pages:=0;var batches:=0;var doors:=0
 for area in ["panj_quarter","yozgand_west"]:
  var folder:String="assets/"+area+"/"
  var idx:Dictionary=(load("res://"+folder+"cells.json") as JSON).data
  var baseline_idx=JSON.parse_string(FileAccess.get_file_as_string(base+"/"+folder+"cells.json"))
  check(idx==baseline_idx,area+" manifest unchanged")
  check(FileAccess.get_sha256(base+"/"+folder+"base.scn")==FileAccess.get_sha256("res://"+folder+"base.scn"),area+" shell, road and collision byte-identical")
  for tile:Dictionary in idx.cells:
   var f:String=tile.file
   var original:=load(base+"/"+folder+f) as PackedScene
   var replacement:=load("res://"+folder+f) as PackedScene
   if original==null or replacement==null:
    printerr("Invalid near scene ",area," ",f);quit(3);return
   var old:Node3D=original.instantiate()
   var current:Node3D=replacement.instantiate()
   check(old.get_child_count()==current.get_child_count(),area+f+" same draw groups")
   for mesh:MeshInstance3D in current.get_children():
    var a:=old.get_node(NodePath(mesh.name)) as MeshInstance3D
    check(a.transform==mesh.transform and a.mesh.get_surface_count()==mesh.mesh.get_surface_count() and a.cast_shadow==mesh.cast_shadow and a.visibility_range_end==mesh.visibility_range_end,area+f+" draw/shadow/LOD policy and placement")
    var before=kept(a.mesh);var after=kept(mesh.mesh);doors+=int(after.door)
    check(before.glaze==after.glaze and before.sash==after.sash and before.door==0,area+f+" retained window glass and source sash")
    check(a.get_aabb().is_equal_approx(mesh.get_aabb()),area+f+" identical streaming bounds")
    batches+=1
   pages+=1;old.free();current.free()
 check(doors>0,"source door vertices present in runtime pages")
 print("DOOR_RUNTIME_PAGES ",pages," batches=",batches," source_door_vertices=",doors," passed=",good,"/",checks)
 quit(0 if good==checks else 1)
