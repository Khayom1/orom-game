extends Node3D
## Continuous local access ribbons. Ground/collision comes from the graded
## civic pad or the original DSM triangles, not a floating second roadway.
var bounds:Array[Rect2]=[]
var triangles:Array[PackedVector3Array]=[]
var _route:Node3D
var _town:Node3D
const SUPPORT_CELL:=8.
var _support_bins:Dictionary={}
var _support_index_ready:=false
func as2(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func at3(p:Vector2,y:float)->Vector3:return Vector3(p.x,y,p.y)
func _deck(p:Vector2)->float:
 var q:Vector3=_town.to_local(at3(p,_town.approach_origin.y))
 var h:float=_town.pad_support_at(Vector2(q.x,q.z))
 if is_finite(h):return h
 return _route.base_height(p)

const DISTRICT_DATA: JSON = preload("res://game/yozgand/panj-quarter.json")
static func _world(point:Vector2)->Array:
 var center:Array=DISTRICT_DATA.data.center
 var axis:Array=DISTRICT_DATA.data.native_forward
 return [float(center[0])-point.x*float(axis[1])-point.y*float(axis[0]),float(center[1])+point.x*float(axis[0])-point.y*float(axis[1])]

static func _link_local(key:String,points:Array,width:float)->Dictionary:
 var line:Array=[]
 for p:Vector2 in points:line.append(_world(p))
 return {"id":key,"width_m":width,"points":line,"junction_fill":true}

static func _link_between(key:String,tail:Array,points:Array,head:Array,width:float)->Dictionary:
 var row:=_link_local(key,points,width)
 row.points.push_front(tail);row.points.append(head)
 return row

static func district_roads(roads:Array)->Array:
 var out:=roads.duplicate()
 # Bridges cut when the original protected plaza was removed from the OSM
 # mesh. Keep the survey endpoints, and route fictional fills around the
 # flat pad/real buildings instead of extrapolating a road through a house.
 var by_id:Dictionary={}
 for r:Dictionary in DISTRICT_DATA.data.roads:by_id[r.id]=r.points
 var a:Array=by_id["panj-quarter:377332212:0"];var b:Array=by_id["panj-quarter:377332212:1"]
 out.append(_link_between("east-entry",a[-1],[Vector2(57.4,1.9),Vector2(59.7,.1),Vector2(63.4,-1.8),Vector2(67.4,-4.1),Vector2(69.9,-6.4)],b[0],4.8))
 a=by_id["panj-quarter:377332244:0"];b=by_id["panj-quarter:377332244:1"]
 out.append(_link_between("west-entry",a[-1],[Vector2(-63.2,2.8),Vector2(-66.1,1.8),Vector2(-68.8,.5),Vector2(-70.8,-1.8),Vector2(-72.1,-5.5),Vector2(-72.3,-12.),Vector2(-72.,-24.),Vector2(-71.8,-38.),Vector2(-71.85,-47.5)],b[0],4.8))
 # The service loop previously stopped 9.45 m short of the visitor lane.
 # Join it to the transverse residential street; no road through bazaar stalls.
 out.append(_link_local("market-to-residential",[Vector2(0.,-76.7),Vector2(0.,-80.2),Vector2(0.,-86.2),Vector2(0.,-92.5)],5.0))
 # This 4.8 m public lane goes through the clear gap between lots 2 and 3.
 a=by_id["panj-quarter:377332172:0"]
 var rear:=_link_local("rear-residential-exit",[Vector2(-18.7,-92.5),Vector2(-18.7,-99.),Vector2(-18.7,-107.5),Vector2(-19.,-110.8),Vector2(-20.3,-113.5),Vector2(-23.8,-117.4)],4.8)
 rear.points.append(a[0]);out.append(rear)
 return out
func _row(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,uvs:PackedVector2Array)->void:
 var v:=[a,b,c];var norm:Vector3=(b-a).cross(c-a).normalized()
 if norm.y<0.:norm=-norm
 var ord:=[0,1,2] if (b-a).cross(c-a).y<0. else [0,2,1]
 for k:int in ord:
  t.set_normal(norm);t.set_color(color);t.set_uv(uvs[k]);t.set_uv2(Vector2(.12,2.5));t.add_vertex(v[k]+Vector3.UP*.089)
func setup(town:Node3D,route:Node3D,st:Material,roads:Array)->void:
 _town=town;_route=route
 _support_index_ready=false;_support_bins.clear();bounds.clear();triangles.clear()
 var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
 for row:Dictionary in district_roads(roads):
  var cs:=PackedVector2Array()
  for pair:Array in row.points:
   var p:=Vector2(pair[0],pair[1])
   if cs.is_empty():cs.append(p);continue
   var prev:=cs[-1];var n:=maxi(1,ceili(prev.distance_to(p)/1.25))
   for i in range(1,n+1):cs.append(prev.lerp(p,float(i)/n))
  var start:=true;var far:=0.;var old_l:=Vector3.ZERO;var old_r:=Vector3.ZERO;var prior:=0.
  var box:=Rect2(cs[0],Vector2.ZERO);var tris:=PackedVector3Array()
  for i in cs.size():
   var p:=cs[i]
   if i>0:far+=cs[i-1].distance_to(p)
   var d0:=cs[maxi(i-1,0)].direction_to(p);var d1:=p.direction_to(cs[mini(i+1,cs.size()-1)])
   if i==0:d0=d1
   if i==cs.size()-1:d1=d0
   var n0:=Vector2(-d0.y,d0.x);var n1:=Vector2(-d1.y,d1.x);var n:=(n0+n1).normalized()
   var lx:=absf(_town.to_local(at3(p,_town.approach_origin.y)).x)
   var halfw:=float(row.width_m)*.5 if row.get("junction_fill",false) else lerpf(2.5,3.3,smoothstep(68.,86.,lx))
   n*=halfw/maxf(.70,n.dot(n1))
   var l:=at3(p-n,_deck(p-n));var r:=at3(p+n,_deck(p+n))
   box=box.expand(p-n).expand(p+n)
   if not start:
    var uv0:=Vector2(-2.5,prior);var uv1:=Vector2(2.5,prior);var uv2:=Vector2(-2.5,far);var uv3:=Vector2(2.5,far)
    _row(t,old_l,r,old_r,Color("#666562"),PackedVector2Array([uv0,uv3,uv1]))
    _row(t,old_l,l,r,Color("#666562"),PackedVector2Array([uv0,uv2,uv3]))
    var faces:=PackedVector3Array([old_l,r,old_r,old_l,l,r])
    tris.append_array(faces)
    # Base terrain and pad already own support. A new coincident trimesh
    # here formerly left two competing wheel normals at the strip edges.
   start=false;old_l=l;old_r=r;prior=far
  bounds.append(box.grow(.015));triangles.append(tris)
 _build_support_index()
 t.index();var mesh:=MeshInstance3D.new();mesh.name="StreetAdapters";mesh.mesh=t.commit();mesh.material_override=st
 mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mesh);preload("res://game/people/shoe_support.gd").install(mesh)
# Index only the horizontal coverage of the already-authored triangles.
# Every candidate is still tested with precisely the old barycentric rules
# and original insertion order; no mesh, support height, collider or LOD
# changes. Conservative padding covers the +/-0.0001 edge tolerance.
func _build_support_index()->void:
 _support_bins.clear()
 for i in triangles.size():
  var faces:=triangles[i]
  for j in range(0,faces.size(),3):
   var box:=Rect2(as2(faces[j]),Vector2.ZERO).expand(as2(faces[j+1])).expand(as2(faces[j+2]))
   box=box.grow(.005+.0003*maxf(box.size.x,box.size.y))
   var low:=Vector2i((box.position/SUPPORT_CELL).floor())
   var high:=Vector2i((box.end/SUPPORT_CELL).floor())
   for z in range(low.y,high.y+1):
    for x in range(low.x,high.x+1):
     var key:=Vector2i(x,z)
     if not _support_bins.has(key):_support_bins[key]=[]
     _support_bins[key].append(Vector2i(i,j))
 _support_index_ready=true

func _contains(faces:PackedVector3Array,j:int,p:Vector2)->bool:
 var a:=faces[j];var b:=faces[j+1];var c:=faces[j+2]
 var ab:=as2(b-a);var ac:=as2(c-a);var ap:=p-as2(a);var den:=ab.cross(ac)
 if absf(den)<.00001:return false
 var u:=ap.cross(ac)/den;var v:=ab.cross(ap)/den
 return u>=-.0001 and v>=-.0001 and u+v<=1.0001

func _support_unindexed(p:Vector2)->float:
 for i in bounds.size():
  if not bounds[i].has_point(p):continue
  var faces:=triangles[i]
  for j in range(0,faces.size(),3):
   if _contains(faces,j,p):return _deck(p)
 return NAN

func support_y(p:Vector2)->float:
 if not p.is_finite():return NAN
 if not _support_index_ready:return _support_unindexed(p)
 var key:=Vector2i((p/SUPPORT_CELL).floor())
 if not _support_bins.has(key):return NAN
 for pair:Vector2i in _support_bins[key]:
  if bounds[pair.x].has_point(p) and _contains(triangles[pair.x],pair.y,p):return _deck(p)
 return NAN
