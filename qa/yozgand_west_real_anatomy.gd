extends SceneTree
const WEST=preload("res://assets/yozgand_real/anatomical_trees/west_bank.gd")
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const BOUNDS=[1.60,3.35]
const CAPS=[1.55,1.25]
const RADII=[.15,.18]
var checks:=0
var fails:=0
func check(ok:bool,text:String)->void:
 checks+=1
 if not ok:fails+=1;push_error(text)
func _initialize()->void:run.call_deferred()
func run()->void:
 var info:Array=[]
 for k in 2:
  var mid:=WEST.medium(k);var hi:=WEST.high(k);var far:=WEST.distant(k)
  var entry:Array=[]
  for mesh:ArrayMesh in [hi,mid,far]:
   var a:=mesh.surface_get_arrays(0)
   var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   var peak:=0.
   for p:Vector3 in points:peak=maxf(peak,Vector2(p.x,p.z).length())
   check(peak+.04<=BOUNDS[k]+.001,"same-source western tree stays inside its original authored radial envelope; "+str(k)+" "+str(peak))
   entry.append(peak)
  check(hi.surface_get_material(0)==ART.high(0).surface_get_material(0) and mid.surface_get_material(0)==hi.surface_get_material(0),"same existing high/medium texture and shader")
  check(mid.surface_get_array_index_len(0)/3<=[264,592][k],"medium model triangle cap")
  check(far.surface_get_array_len(0)==12,"four true same-source far portrait triangles")
  var minimum:=INF
  for mesh:ArrayMesh in [hi,mid]:
   var a:=mesh.surface_get_arrays(0)
   var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
   var ntri:=168 if mesh==hi else 28
   for y:float in [.02,.38,.79,1.15,float(CAPS[k])]:
    var origin:=Vector3(0.,-.19,0.).lerp(Vector3(.11,2.16,.13),(y+.19)/2.35)
    for i in 24:
     var dir:=Vector3(cos(TAU*float(i)/24.),0.,sin(TAU*float(i)/24.))
     var shortest:=INF
     for tr in ntri:
      var j:=tr*3;var p:=points[indices[j]];var q:=points[indices[j+1]];var r:=points[indices[j+2]]
      var hit:Variant=Geometry3D.ray_intersects_triangle(origin,dir,p,q,r)
      if hit==null:hit=Geometry3D.ray_intersects_triangle(origin,dir,p,r,q)
      if hit is Vector3:shortest=minf(shortest,origin.distance_to(hit))
     minimum=minf(minimum,shortest)
     check(shortest<INF and shortest>RADII[k]-.002,"lower collision core stays inside actual bark rind")
  info.append([k,entry,minimum,RADII[k]])
 print("WEST_ANATOMY ",JSON.stringify(info)," checks=",checks-fails,"/",checks)
 quit(1 if fails else 0)
