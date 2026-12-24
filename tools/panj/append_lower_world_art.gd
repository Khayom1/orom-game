extends SceneTree
## The lower Panj lane is a distinct packed scene. Append only tagged trim
## triangles, preserving its walkway, door geometry, colliders and all owners.
func _initialize()->void:run.call_deferred()
func run()->void:
 var generated:=OS.get_environment("OROM_LOWER_NEW")
 var output:=OS.get_environment("OROM_LOWER_OUT")
 if generated.is_empty() or output.is_empty():quit(2);return
 var old:PackedScene=load("res://game/yozgand/panj_lower_homes.scn")
 var next:PackedScene=load(generated)
 var scene:=old.instantiate() as Node3D;var revised:=next.instantiate() as Node3D
 var count:=0;var original:=0;var added:=0
 for zone:Node in scene.get_children():
  var mesh:=zone.get_node_or_null("FacadeNear") as MeshInstance3D
  if mesh==null:continue
  var new_zone:=revised.get_node_or_null(NodePath(String(zone.name)))
  var src:=new_zone.get_node_or_null("FacadeNear") as MeshInstance3D if new_zone else null
  if src==null or new_zone.transform*src.transform!=zone.transform*mesh.transform:printerr("bad source zone ",zone.name);quit(1);return
  var a:Array=mesh.mesh.surface_get_arrays(0);var b:Array=src.mesh.surface_get_arrays(0)
  var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];var src_ix:PackedInt32Array=b[Mesh.ARRAY_INDEX]
  var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normal:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
  var color:PackedColorArray=a[Mesh.ARRAY_COLOR];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var uv2:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
  var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT];var src_tangent:PackedFloat32Array=b[Mesh.ARRAY_TANGENT]
  var old_verts:=v.size();var old_idx:=ix.size();var map:Dictionary={}
  for j in range(0,src_ix.size(),3):
   var k:int=src_ix[j];var tag:float=b[Mesh.ARRAY_TEX_UV2][k].x
   if tag<19.90 or tag>20.40:continue
   for i:int in src_ix.slice(j,j+3):
    if not map.has(i):
     map[i]=old_verts+map.size()
     v.append(b[Mesh.ARRAY_VERTEX][i]);normal.append(b[Mesh.ARRAY_NORMAL][i]);color.append(b[Mesh.ARRAY_COLOR][i])
     uv.append(b[Mesh.ARRAY_TEX_UV][i]);uv2.append(b[Mesh.ARRAY_TEX_UV2][i])
     if not tangent.is_empty():
      for q in 4:tangent.append(src_tangent[i*4+q])
    ix.append(int(map[i]))
  a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=normal;a[Mesh.ARRAY_COLOR]=color
  a[Mesh.ARRAY_TANGENT]=tangent;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2;a[Mesh.ARRAY_INDEX]=ix
  var combined:=ArrayMesh.new();combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
  if combined.get_surface_count()!=1 or combined.surface_get_array_len(0)!=v.size() or combined.surface_get_array_index_len(0)!=ix.size():
   printerr("bad merged geometry ",zone.name);quit(1);return
  combined.surface_set_material(0,mesh.mesh.surface_get_material(0));mesh.mesh=combined
  count+=1;original+=old_idx/3;added+=(ix.size()-old_idx)/3
 var packed:=PackedScene.new()
 var result:=packed.pack(scene)
 if result==OK:result=ResourceSaver.save(packed,output,ResourceSaver.FLAG_COMPRESS)
 print("WORLD_LOWER_MERGE cells=",count," original_triangles_kept=",original," appended_triangles=",added," result=",result)
 scene.free();revised.free();quit(0 if result==OK and count==4 and added>0 else 1)
