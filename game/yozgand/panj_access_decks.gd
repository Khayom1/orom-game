extends Node3D
## Two short, original slow-speed public connectors. Independent of missions,
## traffic, homes or entrances. A native flat pad supports the inner half;
## only its outer lip needs a ramp down to the existing DSM triangles.
var bounds:Array[Rect2]=[]
var triangles:Array[PackedVector3Array]=[]
var _route:Node3D
var _town:Node3D
func as2(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func at3(p:Vector2,y:float)->Vector3:return Vector3(p.x,y,p.y)
func _deck(p:Vector2)->float:
 var q:Vector3=_town.to_local(at3(p,_town.approach_origin.y))
 var h:float=_route.base_height(p);var pad:float=_town.approach_origin.y+_town.arrival_surface_min
 # Stay flush with the existing civic support until the rim, then blend into
 # the actual surface. Never sink under the broad base terrain.
 return maxf(h,lerpf(pad,h,smoothstep(0.,19.,absf(q.x)-69.)))
func _row(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,uvs:PackedVector2Array)->void:
 var v:=[a,b,c];var norm:Vector3=(b-a).cross(c-a).normalized()
 if norm.y<0.:norm=-norm
 var ord:=[0,1,2] if (b-a).cross(c-a).y<0. else [0,2,1]
 for k:int in ord:
  t.set_normal(norm);t.set_color(color);t.set_uv(uvs[k]);t.set_uv2(Vector2(.12,2.5));t.add_vertex(v[k]+Vector3.UP*.089)
func setup(town:Node3D,route:Node3D,st:Material,roads:Array)->void:
 _town=town;_route=route
 var t:=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES)
 var physical:=PackedVector3Array()
 for row:Dictionary in roads:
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
   n*=lerpf(2.5,3.3,smoothstep(68.,86.,lx))/maxf(.70,n.dot(n1))
   var l:=at3(p-n,_deck(p-n));var r:=at3(p+n,_deck(p+n))
   box=box.expand(p-n).expand(p+n)
   if not start:
    var uv0:=Vector2(-2.5,prior);var uv1:=Vector2(2.5,prior);var uv2:=Vector2(-2.5,far);var uv3:=Vector2(2.5,far)
    _row(t,old_l,r,old_r,Color("#666562"),PackedVector2Array([uv0,uv3,uv1]))
    _row(t,old_l,l,r,Color("#666562"),PackedVector2Array([uv0,uv2,uv3]))
    var faces:=PackedVector3Array([old_l,r,old_r,old_l,l,r])
    tris.append_array(faces)
    # No second road collider while the entire strip lies on original pad.
    if maxf(absf(town.to_local(l).x),absf(town.to_local(r).x))>=68.8:physical.append_array(faces)
   start=false;old_l=l;old_r=r;prior=far
  bounds.append(box.grow(.015));triangles.append(tris)
 t.index();var mesh:=MeshInstance3D.new();mesh.name="StreetAdapters";mesh.mesh=t.commit();mesh.material_override=st
 mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mesh);preload("res://game/people/shoe_support.gd").install(mesh)
 var body:=StaticBody3D.new();body.name="GroundTransition";body.collision_layer=1;body.collision_mask=0
 var hit:=CollisionShape3D.new();var solid:=ConcavePolygonShape3D.new();solid.backface_collision=true;solid.set_faces(physical);hit.shape=solid
 body.add_child(hit);add_child(body)
func support_y(p:Vector2)->float:
 for i in bounds.size():
  if not bounds[i].has_point(p):continue
  var faces:=triangles[i]
  for j in range(0,faces.size(),3):
   var a:=faces[j];var b:=faces[j+1];var c:=faces[j+2]
   var ab:=as2(b-a);var ac:=as2(c-a);var ap:=p-as2(a);var den:=ab.cross(ac)
   if absf(den)<.00001:continue
   var u:=ap.cross(ac)/den;var v:=ab.cross(ap)/den
   if u>=-.0001 and v>=-.0001 and u+v<=1.0001:return a.y+u*(b.y-a.y)+v*(c.y-a.y)
 return NAN
