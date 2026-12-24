extends SceneTree
func _initialize()->void:run.call_deferred()
func run()->void:
 var source:=OS.get_environment("OROM_LOWER_MERGED")
 var old:Node3D=load("res://game/yozgand/panj_lower_homes.scn").instantiate()
 var newer:Node3D=load(source).instantiate()
 var solids:=0;var triangles:=0;var appended:=0;var failed:=0
 for n:CollisionShape3D in old.find_children("*","CollisionShape3D",true,false):
  var q:=newer.get_node(old.get_path_to(n)) as CollisionShape3D
  if q==null or q.transform!=n.transform or q.get_parent().transform!=n.get_parent().transform or q.shape.get_faces()!=n.shape.get_faces():failed+=1
  solids+=1
 for m:MeshInstance3D in old.find_children("*","MeshInstance3D",true,false):
  var q:=newer.get_node(old.get_path_to(m)) as MeshInstance3D
  if q==null or q.transform!=m.transform or q.visibility_range_end!=m.visibility_range_end:failed+=1;continue
  var a:Array=m.mesh.surface_get_arrays(0);var b:Array=q.mesh.surface_get_arrays(0)
  if m.name!="FacadeNear":
   if a!=b:failed+=1
   continue
  var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
  var current:PackedInt32Array=b[Mesh.ARRAY_INDEX]
  triangles+=indices.size()/3;appended+=(current.size()-indices.size())/3
  if current.slice(0,indices.size())!=indices:failed+=1
  var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  if b[Mesh.ARRAY_VERTEX].slice(0,verts.size())!=verts:failed+=1
  for i in range(indices.size(),current.size()):
   var tag:float=b[Mesh.ARRAY_TEX_UV2][current[i]].x
   if tag<19.9 or tag>20.4:failed+=1;break
 print("WORLD_LOWER_PREFIX solids=",solids," original_triangles=",triangles," appended=",appended," failures=",failed)
 old.free();newer.free();quit(1 if failed>0 or solids<1 or appended<1 else 0)
