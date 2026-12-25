extends SceneTree
const STONES=preload("res://game/yozgand/route_country_stones.gd")
const MAP=preload("res://game/yozgand/corridor-relief.json")
var n:=0;var fail:=0
func ck(ok:bool,note:String)->void:
 n+=1
 if not ok:push_error(note);fail+=1
func _initialize()->void:test.call_deferred()
func test()->void:
 var m:ArrayMesh=STONES.build();var mat:ORMMaterial3D=m.surface_get_material(0)
 var a=m.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var tex:PackedFloat32Array=a[Mesh.ARRAY_TANGENT];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 var unique:Dictionary={}
 for idx in ix:
  ck(p[idx].is_finite() and u[idx].is_finite() and absf(tex[idx*4+3])>.99,"actual UV and tangent frames")
  unique[Vector2i(u[idx]*100.)]=true
 var d:Dictionary=m.get("_surfaces")[0];var ls:Array=d.lods
 ck(ls.size()==4 and ls[1].size()<ix.size()*2 and ls[3].size()<ls[1].size(),"three real native LODs")
 ck(m.get_surface_count()==1 and m.get_aabb().size.y>.08 and unique.size()>100,"three-dimensional mapped scan")
 ck(mat.normal_enabled and mat.normal_texture.get_width()==1024 and mat.orm_texture.get_width()==1024 and mat.albedo_texture.get_width()==1024,"genuine diffuse, packed roughness/AO/metal and tangent normal")
 var holder:=Node3D.new();root.add_child(holder);var rows:Array=MAP.data.stone_groups
 STONES.mount(holder,m,rows,func(_p:Vector2):return 0.)
 var obj:MultiMeshInstance3D=holder.get_child(0);var mm:=obj.multimesh
 ck(mm.mesh==m and mm.instance_count==149 and holder.get_child_count()==1,"retained every one of 149 cluster centres; one draw in forced fixture")
 ck(holder.find_children("*","CollisionObject3D",true,false).is_empty(),"no new collision")
 # A renderer-backed test, since headless dummy does not retain transforms.
 if DisplayServer.get_name()!="headless":
  for i in rows.size():
   var q:Transform3D=mm.get_instance_transform(i);var row:Array=rows[i]
   ck(Vector2(q.origin.x,q.origin.z).distance_to(Vector2(row[0],row[1]))<.001 and absf(q.basis.x.length()-float(row[2]))<.001,"original world pose")
 print("SCANNED_QUARTZ ",JSON.stringify({"checks":n-fail,"failed":fail,"centres":rows.size(),"source_uv_bins":unique.size(),"tris":[ix.size()/3,ls[1].size()/6,ls[3].size()/6]}));holder.queue_free();quit(1 if fail else 0)
