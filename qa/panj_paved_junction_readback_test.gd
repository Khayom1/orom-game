extends SceneTree
## Exact native readback of staged vs original base scene. Only the
## overlapping unsealed/raised shoulder surfaces are permitted to change.
const RESOLVER=preload("res://assets/yozgand_real/paved_intersections.gd")
const BASE="res://assets/panj_quarter/base.scn"
var yes:=0
var fail:=0
var solid_faces:=0
var appended:=0
var unchanged_paved:=0
var worst_plane:=0.
func _initialize()->void:run.call_deferred()
func ck(ok:bool,why:String)->void:
 if ok:yes+=1
 else:
  fail+=1
  if fail<16:printerr("PAVED_JOIN_FAIL ",why)
func xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func bary(p:Vector2,a:Vector2,b:Vector2,c:Vector2)->Vector3:
 var e:=b-a;var f:=c-a;var d:=p-a
 var den:=e.cross(f)
 if absf(den)<1.e-8:return Vector3(-INF,-INF,-INF)
 var u:=d.cross(f)/den;var v:=e.cross(d)/den
 return Vector3(1.-u-v,u,v)
func pavement(a:Array)->PackedInt32Array:
 var result:=PackedInt32Array()
 var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 var style:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
 for j in range(0,idx.size(),3):
  if style[idx[j]].x<.18:result.append_array(idx.slice(j,j+3))
 return result
func coverage(root:Node3D,p:Vector2,asphalt:bool)->bool:
 for mesh:MeshInstance3D in root.get_children().filter(func(x:Node)->bool:return x is MeshInstance3D and x.name.begins_with("Lane_")):
  var data:=mesh.mesh.surface_get_arrays(0)
  var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX];var tag:PackedVector2Array=data[Mesh.ARRAY_TEX_UV2]
  var local:=p-xy(mesh.position)
  for i in range(0,idx.size(),3):
   var style:=tag[idx[i]].x
   if (style>=.18 if asphalt else not (style>.18 and style<.39)):continue
   var w:=bary(local,xy(verts[idx[i]]),xy(verts[idx[i+1]]),xy(verts[idx[i+2]]))
   if w.x>=-.0001 and w.y>=-.0001 and w.z>=-.0001:return true
 return false
func run()->void:
 var path:=OS.get_environment("OROM_PAVED_OUTPUT")
 var reference:=OS.get_environment("OROM_PAVED_BEFORE")
 if reference.is_empty():reference=BASE
 if path.is_empty():path=BASE
 var old:=load(reference).instantiate() as Node3D
 var fixed:=load(path).instantiate() as Node3D
 ck(old.get_child_count()==fixed.get_child_count(),"no new or deleted scene groups")
 for n:Node in old.get_children():
  var next:=fixed.get_node_or_null(NodePath(String(n.name)))
  ck(next!=null and next.transform==n.transform and next.get_class()==n.get_class(),"scene group transform/class preserved "+String(n.name))
  if next==null:continue
  if n is StaticBody3D:
   ck(n.collision_layer==next.collision_layer and n.collision_mask==next.collision_mask and n.get_child_count()==next.get_child_count(),"existing support/body unchanged")
   for col:CollisionShape3D in n.get_children():
    var neo:=next.get_node(NodePath(String(col.name))) as CollisionShape3D
    var faces:PackedVector3Array=col.shape.get_faces()
    ck(neo.transform==col.transform and faces==neo.shape.get_faces() and col.shape.backface_collision==neo.shape.backface_collision,"every original solid triangle retained")
    solid_faces+=faces.size()/3
  elif n is MeshInstance3D:
   var a:Array=n.mesh.surface_get_arrays(0);var b:Array=next.mesh.surface_get_arrays(0)
   ck(n.cast_shadow==next.cast_shadow and n.visibility_range_end==next.visibility_range_end and n.get_active_material(0)==next.get_active_material(0),"same mesh/material/LOD policy")
   if not n.name.begins_with("Lane_"):
    ck(a==b,"non-road shell render mesh exact")
    continue
   var ap:=pavement(a);var bp:=pavement(b)
   ck(ap==bp,"every paved asphalt index unchanged")
   unchanged_paved+=ap.size()/3
   var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var new:PackedVector3Array=b[Mesh.ARRAY_VERTEX]
   ck(new.slice(0,vertices.size())==vertices,"original vertices/height stay unchanged")
   ck(b[Mesh.ARRAY_COLOR].slice(0,vertices.size())==a[Mesh.ARRAY_COLOR] and b[Mesh.ARRAY_TEX_UV].slice(0,vertices.size())==a[Mesh.ARRAY_TEX_UV] and b[Mesh.ARRAY_TEX_UV2].slice(0,vertices.size())==a[Mesh.ARRAY_TEX_UV2],"original pigment, UV style widths unchanged")
   var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];var tags:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
   var nt:PackedVector2Array=b[Mesh.ARRAY_TEX_UV2]
   for i in range(vertices.size(),new.size()):
    appended+=1
    var p:=new[i];var style:=nt[i].x;var best:=INF
    for j in range(0,ix.size(),3):
     if absf(tags[ix[j]].x-style)>.0001:continue
     var v0:=vertices[ix[j]];var v1:=vertices[ix[j+1]];var v2:=vertices[ix[j+2]]
     var w:=bary(xy(p),xy(v0),xy(v1),xy(v2))
     if minf(w.x,minf(w.y,w.z))<-.0003:continue
     var height:=v0.y*w.x+v1.y*w.y+v2.y*w.z
     best=minf(best,absf(height-p.y))
    ck(best<.001,"new clipped vertex lies on original side-road/support-art plane")
    worst_plane=maxf(worst_plane,best)
 var r:=RESOLVER.new()
 var before:=r.audit(old);var after:=r.audit(fixed)
 ck(before.paved_triangles==after.paved_triangles and unchanged_paved==after.paved_triangles,"all original paved geometry unchanged")
 ck(before.dirt_over_asphalt_m2>95. and after.dirt_over_asphalt_m2<.02,"no positive area of dirt overlaps paved road")
 ck(before.raised_shoulder_over_asphalt_m2>15. and after.raised_shoulder_over_asphalt_m2<.02,"no raised loose shoulder is over main pavement")
 ck(absf(before.dirt_area_m2-after.dirt_area_m2-before.dirt_over_asphalt_m2)<.10,"only previously overlapping dirt is clipped")
 ck((after.dirt_area_m2/before.dirt_area_m2)>.99,"all unsealed roadways preserved outside asphalt intersection footprints")
 var join:=Vector2(3036.38,5512.67);var branch:=Vector2(2975.54,5433.13)
 var side:=join+join.direction_to(branch)*6.
 ck(coverage(old,side,false) and coverage(fixed,side,false),"original unsealed side road continues into Akbar Sharifi junction")
 ck(coverage(old,join,true) and coverage(fixed,join,true) and not coverage(fixed,join,false),"Akbar Sharifi paved intersection centre no longer contains dirt")
 print("PAVED_JUNCTION_READBACK ",JSON.stringify({"pass":yes,"fail":fail,"same_solid_triangles":solid_faces,"same_paved_triangles":unchanged_paved,"new_interpolated_vertices":appended,"maximum_visual_plane_error_m":worst_plane,"before":before,"after":after}))
 old.free();fixed.free();quit(0 if fail==0 else 1)
