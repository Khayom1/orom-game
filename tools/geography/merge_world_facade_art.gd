extends SceneTree
## Only append the new tagged exterior mouldings to pre-existing near pages.
## Base shell/road/physics scenes are deliberately read-only. Unlike a full
## rebake this preserves original near faces/arrays and all node transforms.
func _initialize()->void:run.call_deferred()

func run()->void:
 var generated:=OS.get_environment("OROM_DETAIL_BAKE")
 var destination:=OS.get_environment("OROM_DETAIL_DEST")
 if generated.is_empty() or destination.is_empty():quit(2);return
 var listing:=DirAccess.get_files_at(destination)
 var updated:=0;var additions:=0;var original_tri:=0;var failed:=false
 var data_path:=destination.path_join("cells.json")
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(data_path))
 for f in listing:
  if not f.begins_with("near_") or not f.ends_with(".scn"):continue
  if not FileAccess.file_exists(generated.path_join(f)):failed=true;printerr("missing ",f);continue
  var old:=load(destination.path_join(f)) as PackedScene
  var next:=load(generated.path_join(f)) as PackedScene
  if old==null or next==null:failed=true;continue
  var scene:=old.instantiate() as Node3D;var revised:=next.instantiate() as Node3D
  var page_added:=0
  for n:Node in scene.get_children():
   var part:=n as MeshInstance3D
   if part==null:continue
   var source:=revised.get_node_or_null(NodePath(String(n.name))) as MeshInstance3D
   if source==null or part.transform!=source.transform or part.mesh.get_surface_count()!=1 or source.mesh.get_surface_count()!=1:
    failed=true;printerr("unaligned page ",f," ",n.name);continue
   var a:Array=part.mesh.surface_get_arrays(0);var b:Array=source.mesh.surface_get_arrays(0)
   var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];var src:PackedInt32Array=b[Mesh.ARRAY_INDEX]
   var tag:PackedVector2Array=b[Mesh.ARRAY_TEX_UV2]
   var add:PackedInt32Array=[]
   for i in range(0,src.size(),3):
    if tag[src[i]].x>19.9 and tag[src[i]].x<20.4 and tag[src[i+1]].x>19.9 and tag[src[i+2]].x>19.9:
     add.append_array(src.slice(i,i+3))
   if add.is_empty():continue
   original_tri+=ix.size()/3
   var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   var normal:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
   var color:PackedColorArray=a[Mesh.ARRAY_COLOR]
   var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
   var uv2:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
   var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
   var src_tangent:PackedFloat32Array=b[Mesh.ARRAY_TANGENT]
   var n_old:int=v.size()
   var added_indices:Dictionary={}
   if normal.size()!=n_old or color.size()!=n_old or uv.size()!=n_old or uv2.size()!=n_old:
    failed=true;printerr("invalid original attributes ",f);continue
   for i:int in add:
    if not added_indices.has(i):
     added_indices[i]=n_old+added_indices.size()
     v.append(b[Mesh.ARRAY_VERTEX][i]);normal.append(b[Mesh.ARRAY_NORMAL][i])
     color.append(b[Mesh.ARRAY_COLOR][i]);uv.append(b[Mesh.ARRAY_TEX_UV][i]);uv2.append(b[Mesh.ARRAY_TEX_UV2][i])
     if not tangent.is_empty():
      for j in 4:tangent.append(src_tangent[i*4+j])
    ix.append(int(added_indices[i]))
   a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=normal;a[Mesh.ARRAY_COLOR]=color;a[Mesh.ARRAY_TANGENT]=tangent
   a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2;a[Mesh.ARRAY_INDEX]=ix
   var mesh:=ArrayMesh.new()
   mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
   if mesh.get_surface_count()!=1 or mesh.surface_get_array_len(0)!=v.size() or mesh.surface_get_array_index_len(0)!=ix.size():
    failed=true;printerr("invalid merged surface ",f," ",n.name," format=",part.mesh.surface_get_format(0));continue
   mesh.surface_set_material(0,part.mesh.surface_get_material(0))
   part.mesh=mesh
   page_added+=add.size()/3
  if page_added>0 and not failed:
   # Keep page loading extents conservative if a newly fitted bit projects
   # a few centimetres beyond the existing near-surface bounds.
   for row:Dictionary in manifest.cells:
    if row.file!=f:continue
    var box:=Rect2(row.bounds[0],row.bounds[1],row.bounds[2],row.bounds[3])
    var origin:=Vector2(row.origin[0],row.origin[1])
    for n:MeshInstance3D in scene.get_children():
     var bb:=n.transform*n.mesh.get_aabb()
     var r:=Rect2(Vector2(bb.position.x,bb.position.z)+origin,Vector2(bb.size.x,bb.size.z))
     if not box.encloses(r):
      box=box.merge(r)
      row.bounds=[box.position.x,box.position.y,box.size.x,box.size.y]
   var packed:=PackedScene.new()
   if packed.pack(scene)!=OK or ResourceSaver.save(packed,destination.path_join(f),ResourceSaver.FLAG_COMPRESS)!=OK:
    failed=true;printerr("save failed ",f)
   else:
    updated+=1;additions+=page_added
  scene.free();revised.free()
 if updated>0 and not failed:
  var out:=FileAccess.open(data_path,FileAccess.WRITE);out.store_line(JSON.stringify(manifest))
 print("WORLD_FACADE_PAGE_MERGE updated=",updated," original_triangles_kept=",original_tri," added_triangles=",additions," failed=",failed)
 quit(1 if failed or updated==0 else 0)
