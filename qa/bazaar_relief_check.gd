extends SceneTree
func _initialize()->void: run.call_deferred()
func run()->void:
 var close := (load("res://assets/bazaar/bazaar_near.glb") as PackedScene).instantiate()
 var far := (load("res://assets/bazaar/bazaar_far.glb") as PackedScene).instantiate()
 var near_mi:MeshInstance3D
 var far_mi:MeshInstance3D
 if close is MeshInstance3D:near_mi=close
 else:
  for n in close.find_children("*","MeshInstance3D",true,false):near_mi=n;break
 if far is MeshInstance3D:far_mi=far
 else:
  for n in far.find_children("*","MeshInstance3D",true,false):far_mi=n;break
 if near_mi==null or far_mi==null:
  print("BAZAAR_RELIEF missing meshes");quit(1);return
 var native_mat:=near_mi.get_active_material(0) as StandardMaterial3D
 var far_mat:=far_mi.get_active_material(0) as StandardMaterial3D
 var a:=near_mi.mesh.surface_get_arrays(0)
 var triangle_count:int=(a[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3
 var ok := near_mi.mesh.get_surface_count()==1 and triangle_count==37527 and native_mat.normal_enabled and native_mat.normal_texture!=null and native_mat.normal_texture.get_size()==Vector2(2048,2048) and absf(native_mat.normal_scale-.63)<.001 and a[Mesh.ARRAY_TANGENT]!=null and (a[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size()>0 and not far_mat.normal_enabled
 print("BAZAAR_RELIEF native_normal=",native_mat.normal_enabled," size=",native_mat.normal_texture.get_size() if native_mat.normal_texture!=null else Vector2.ZERO," triangles=",triangle_count," tangent_floats=",(a[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size()," far_unchanged=",not far_mat.normal_enabled," ok=",ok)
 close.free();far.free();quit(0 if ok else 1)
