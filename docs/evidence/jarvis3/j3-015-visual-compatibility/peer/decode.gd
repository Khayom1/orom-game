extends SceneTree
var failures: Array[String] = []
func inspect_mesh(file_path: String, root: Node) -> void:
 var instances := root.find_children("*", "MeshInstance3D", true, false)
 if root is MeshInstance3D: instances.push_front(root)
 if instances.size() != 1:
  failures.append(file_path + " No unique mesh")
  return
 var obj := instances[0] as MeshInstance3D
 var m := obj.mesh
 var bins := PackedInt32Array()
 var peak_err := 0.0
 var height := m.get_aabb().size.y
 var vertices := 0
 var bad_opaque := 0
 var num_tri := 0
 var no_color := 0
 var min_a := 1.0
 var max_a := 0.0
 for i in m.get_surface_count():
  var mat := m.surface_get_material(i) as BaseMaterial3D
  if mat == null or not mat.vertex_color_use_as_albedo: no_color += 1
  if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: bad_opaque += 1
  var arr := m.surface_get_arrays(i)
  var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
  var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
  if arr[Mesh.ARRAY_INDEX] == null: num_tri += v.size()/3
  else: num_tri += arr[Mesh.ARRAY_INDEX].size()/3
  if c.size() != v.size():
   failures.append(file_path+" Missing per vertex color")
   continue
  for j in v.size():
   var a := c[j].a
   min_a = min(min_a, a)
   max_a = max(max_a, a)
   if file_path.contains("j3-010"):
    peak_err = max(peak_err, abs(a-v[j].y/height))
   if not bins.has(roundi(a*255)): bins.append(roundi(a*255))
   vertices += 1
 print("PEER_JSON ", JSON.stringify({"name":file_path.get_file(),"mesh_surfaces":m.get_surface_count(),"vertices":vertices,"tri":num_tri,"alpha_min":min_a,"alpha_max":max_a,"alpha_bins":bins.size(),"bend_max_error":peak_err,"nonopaque":bad_opaque,"hidden_color":no_color}))
 if peak_err>.006 or bad_opaque != 0 or no_color != 0 or vertices==0: failures.append(file_path+" material/weight")
func _initialize():
 for path: String in OS.get_cmdline_user_args():
  var doc := GLTFDocument.new()
  var state := GLTFState.new()
  if doc.append_from_file(path, state) != OK:
   failures.append(path+" parse failed")
   continue
  var node := doc.generate_scene(state)
  if node==null: failures.append(path+" generation failed")
  else:
   inspect_mesh(path, node)
   node.free()
 print("PEER_ISSUES ", failures)
 quit(0 if failures.size()==0 else 1)
