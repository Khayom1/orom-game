extends SceneTree
## Native QA of actual baked source scenes and materials. An optional baseline
## staging directory, created from exact Code33, permits direct equality checks.
var checks:=0
var passed:=0
var original_triangles:=0
var revised_triangles:=0
var fitted_panes:=0
var metal_fittings:=0
var baseline:=OS.get_environment("OROM_PANJ_ARCH_BASELINE")
func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String):
 checks+=1
 if ok:passed+=1
 else:printerr("PANJ_ARCHITECTURE_FAIL: ",what)
func node_scene(p:String)->Node3D:
 var resource:=load(p) as PackedScene
 return resource.instantiate() as Node3D if resource!=null else null
func mesh_equal(a:Mesh,b:Mesh)->bool:
 if a.get_surface_count()!=b.get_surface_count():return false
 for i in a.get_surface_count():
  var one:=a.surface_get_arrays(i)
  var two:=b.surface_get_arrays(i)
  for attr:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_INDEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
   if one[attr]!=two[attr]:return false
 return true
func tris(m:Mesh)->int:
 var count:=0
 for i in m.get_surface_count():
  var arr:=m.surface_get_arrays(i)
  var ix=arr[Mesh.ARRAY_INDEX]
  count+=(ix.size() if ix!=null and not ix.is_empty() else arr[Mesh.ARRAY_VERTEX].size())/3
 return count
func near_check(near:MeshInstance3D)->void:
 check(near.mesh!=null and near.mesh.get_surface_count()==1,"original single batch on "+str(near.name))
 check(near.visibility_range_end>0. and near.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"near visibility policy")
 if near.mesh==null:return
 revised_triangles+=tris(near.mesh)
 for i in near.mesh.get_surface_count():
  var arr:=near.mesh.surface_get_arrays(i)
  var tags:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV2]
  for item in tags:
   if item.x>=16. and item.x<19.:fitted_panes+=1
   if absf(item.x-10.22)<.01:metal_fittings+=1
func run()->void:
 var manifest:=load("res://assets/panj_quarter/cells.json") as JSON
 check(manifest.data.buildings==339 and manifest.data.cells.size()==28,"original 339 buildings / 28 page manifest")
 var registered:=0
 for cell in manifest.data.cells:
  var name:String=cell.file
  var page:=node_scene("res://assets/panj_quarter/"+name)
  check(page!=null,"load "+name)
  if page==null:continue
  check(page.find_children("*","CollisionShape3D",true,false).is_empty(),"visual-only page "+name)
  var old:=node_scene(baseline+"/"+name) if not baseline.is_empty() else null
  if old!=null:check(old.get_child_count()==page.get_child_count(),"same page mesh groups "+name)
  for node:Node in page.get_children():
   if not node is MeshInstance3D:check(false,"near-only mesh hierarchy");continue
   near_check(node)
   if old!=null:
    var old_mesh:=old.get_node_or_null(NodePath(str(node.name))) as MeshInstance3D
    check(old_mesh!=null and old_mesh.position==node.position and old_mesh.visibility_range_end==node.visibility_range_end and old_mesh.visibility_range_end_margin==node.visibility_range_end_margin,"stable mesh "+str(node.name))
    if old_mesh!=null:original_triangles+=tris(old_mesh.mesh)
   registered+=1
  page.free()
  if old!=null:old.free()
 var low:=node_scene("res://game/yozgand/panj_lower_homes.scn")
 check(low!=null,"lower lane packed scene")
 var low_old:=node_scene(baseline+"/lower-original.scn") if not baseline.is_empty() else null
 for zone:Node in low.get_children():
  var nr:=zone.get_node_or_null("FacadeNear") as MeshInstance3D
  if nr!=null:
   near_check(nr)
   var finish:=nr.get_active_material(0) as ShaderMaterial
   check(finish!=null and finish.get_shader_parameter("panj_architecture_pbr")==true,"lower lane PBR attached")
   if low_old!=null:
    var prior:=low_old.get_node_or_null(NodePath(str(zone.name)))
    check(prior!=null,"old lower lane cell")
    var prior_mesh:=prior.get_node("FacadeNear") as MeshInstance3D
    original_triangles+=tris(prior_mesh.mesh)
    var current_base:=zone.get_node("Envelopes") as MeshInstance3D
    var old_base:=prior.get_node("Envelopes") as MeshInstance3D
    check(mesh_equal(current_base.mesh,old_base.mesh),"lower unchanged shell geometry")
    var a:=zone.get_node("ClosedShell").get_child(0) as CollisionShape3D
    var b:=prior.get_node("ClosedShell").get_child(0) as CollisionShape3D
    check(a.shape.get_faces()==b.shape.get_faces(),"lower exact original collision triangles")
 var walk:=low.get_node("NeighbourhoodFootpath") as MeshInstance3D
 if low_old!=null:
  check(mesh_equal(walk.mesh,low_old.get_node("NeighbourhoodFootpath").mesh),"lower original walk path")
 low.free()
 if low_old!=null:low_old.free()
 check(fitted_panes>0 and metal_fittings>0,"installed PBR glass and real hardware IDs")
 print("PANJ_ARCHITECTURE_NATIVE ",passed,"/",checks," near_groups=",registered,", original triangles=",original_triangles,", revised triangles=",revised_triangles,", glazing vertices=",fitted_panes,", hardware vertices=",metal_fittings)
 quit(0 if passed==checks else 1)
