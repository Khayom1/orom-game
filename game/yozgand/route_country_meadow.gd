extends RefCounted
## Shared grass patch mesh and the actual state's textured leafy shrubs.
## Short spatial batches use built-in frustum/range rejection, one mesh each.
const SOURCE=preload("country-meadow.json")
const PATCH_METRES:=34.
var grass_mesh:ArrayMesh
var shrub_mesh:Mesh
var committed:=0
var rejected:=0

func _init()->void:
 # Actual CC0 Poly Haven source leaves, three-dimensional at close range.
 # Original instance transforms, threshold, collision-free behavior and
 # shared spatial batches remain. Native mesh LODs select indexed source
 # simplification then same-source baked silhouettes only at distance.
 grass_mesh=preload("res://assets/vegetation_photographic/meadow_grass.res")

func _at(route:Node3D,s:float,offset:float)->Vector3:
 var i:=clampi(route.station.bsearch(s)-1,0,route.frames.size()-2)
 if route.visible_interval[i]==0:return Vector3.INF
 var u:float=(s-float(route.station[i]))/(float(route.station[i+1])-float(route.station[i]))
 if absf(offset)<=12.:
  var a:PackedVector3Array=route._ring(i);var b:PackedVector3Array=route._ring(i+1)
  var j:=0 if offset<0 else 5;var v:float=(offset+12.)/7. if offset<0 else (offset-5.)/7.
  # Identical shared triangles to rendered/support shoulder, including slopes.
  return (a[j]*(1.-u-v)+b[j]*u+a[j+1]*v) if u+v<=1. else (b[j]*(1.-v)+a[j+1]*(1.-u)+b[j+1]*(u+v-1.))
 var center:Vector3=route.point_at(s)
 var direction:Vector2=route.directions[i].lerp(route.directions[i+1],u).normalized()
 var p:=Vector2(center.x,center.z)+direction*offset
 return Vector3(p.x,route.base_height(p),p.y)

func _clear(p:Vector3,spacing:float,footings:Array,cables:Array)->bool:
 var q:=Vector2(p.x,p.z)
 for post:Vector2 in footings:
  if post.distance_to(q)<spacing+.64:return false
 for span:Array in cables:
  if Geometry2D.get_closest_point_to_segment(q,span[0],span[1]).distance_to(q)<spacing:return false
 return true

func mount(parent:Node3D,route:Node3D,rows:Array)->void:
 if rows.is_empty():return
 var footings:Array=[];var cables:Array=[]
 var lo:float=rows[0][0]-90.;var hi:float=rows[-1][0]+90.
 var line:=route.get_node_or_null("RouteDistributionLine")
 if is_instance_valid(line):
  for post:Dictionary in line.placements:
   if post.s<lo or post.s>hi:continue
   footings.append(Vector2(post.p.x,post.p.z))
  for span:Dictionary in line.spans:
   var s:float=line.placements[int(span.to_pole)].s
   if s<lo or s>hi:continue
   cables.append([Vector2(span.a.x,span.a.z),Vector2(span.b.x,span.b.z)])
 var bins:Dictionary={}
 for row:Array in rows:
  var s:float=row[0];var offset:float=row[1];var kind:int=int(row[2]);var scale:float=row[4]
  if kind==1 and shrub_mesh==null:continue
  var p:=_at(route,s,offset)
  var margin:=.48*scale if kind==0 else .96*scale
  if not p.is_finite() or route.nearest(Vector2(p.x,p.z)).z<(5.35+margin if kind==0 else 12.5+margin) or not _clear(p,margin,footings,cables):
   rejected+=1;continue
  var group:=Vector2i(floori(s/PATCH_METRES),kind)
  if not bins.has(group):bins[group]=[]
  var basis:=Basis(Vector3.UP,float(row[3])*.01).scaled_local(Vector3(scale,scale*.88,scale))
  bins[group].append([Transform3D(basis,p-Vector3.UP*.025),int(row[5])])
  committed+=1
 for group:Vector2i in bins:
  var rows_in:Array=bins[group];var mm:=MultiMesh.new()
  mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
  mm.mesh=grass_mesh if group.y==0 else shrub_mesh
  mm.instance_count=rows_in.size()
  for i in rows_in.size():
   mm.set_instance_transform(i,rows_in[i][0])
   mm.set_instance_color(i,[Color(.79,.88,.72),Color(.92,.95,.87),Color.WHITE][rows_in[i][1]])
  var layer:=MultiMeshInstance3D.new();layer.name="Meadow_%d_%d"%[group.x,group.y];layer.multimesh=mm
  layer.set_meta("VerifiedMeadowPoses",rows_in)
  layer.visibility_range_end=86. if group.y==0 else 152.;layer.visibility_range_end_margin=16.
  layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  # Ground-clinging raw meshes only: no rigid body, new collider or blocking path.
  parent.add_child(layer)
