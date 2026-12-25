extends SceneTree
## Tests real registered traffic LODs and real shipped adult resident rigs, not proxy joints.
const Service=preload("res://game/yozgand/panj_service_skin.gd")
const Roster=preload("res://assets/traffic_fleet/roster.json")
const Residents=preload("res://game/people/roster.json")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(v:bool,msg:String):
 checks+=1
 if not v:failures+=1;printerr("FAIL ",msg)
func vertices(car:Node3D,model:Node3D)->PackedVector3Array:
 var points:=PackedVector3Array()
 for n:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
  if not n.skin or not n.mesh:continue
  var sk:=n.get_node_or_null(n.skeleton) as Skeleton3D
  if not sk:continue
  var binds:Array[Transform3D]=[];var rig:=car.global_transform.affine_inverse()*sk.global_transform
  for j in n.skin.get_bind_count():
   var idx:=sk.find_bone(n.skin.get_bind_name(j)) if n.skin.get_bind_name(j)!=&"" else n.skin.get_bind_bone(j)
   binds.append(rig*sk.get_bone_global_pose(idx)*n.skin.get_bind_pose(j) if idx>=0 else Transform3D.IDENTITY)
  for s in n.mesh.get_surface_count():
   var a:=n.mesh.surface_get_arrays(s);var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   var bones:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
   if verts.is_empty() or w.is_empty():continue
   @warning_ignore("integer_division")
   var stride:=int(w.size()/verts.size())
   for i in verts.size():
    var p:=Vector3.ZERO
    for k in stride:
     var b:=i*stride+k
     if w[b]>.00001:p+=(binds[bones[b]]*verts[i])*w[b]
    points.append(p)
 return points
func gap(car:Node3D,shell:Node3D,points:PackedVector3Array)->float:
 if points.is_empty():return -INF
 var bounds:=AABB(points[0],Vector3.ZERO)
 for p in points:bounds=bounds.expand(p)
 var tops:=PackedFloat32Array();tops.resize(points.size());tops.fill(-INF)
 var meshes:=shell.find_children("*","MeshInstance3D",true,false)
 if shell is MeshInstance3D:meshes.append(shell)
 for n:MeshInstance3D in meshes:
  if not n.is_visible_in_tree() or not n.mesh:continue
  var t:=car.global_transform.affine_inverse()*n.global_transform
  var b:=t*n.get_aabb()
  if b.end.x<bounds.position.x or b.position.x>bounds.end.x or b.end.z<bounds.position.z or b.position.z>bounds.end.z or b.end.y<bounds.position.y-.12:continue
  var faces:=n.mesh.get_faces()
  for i in range(0,faces.size(),3):
   var a:=t*faces[i];var c:=t*faces[i+1];var d:=t*faces[i+2]
   if maxf(a.y,maxf(c.y,d.y))<bounds.position.y-.15:continue
   var x0:=minf(a.x,minf(c.x,d.x));var x1:=maxf(a.x,maxf(c.x,d.x))
   var z0:=minf(a.z,minf(c.z,d.z));var z1:=maxf(a.z,maxf(c.z,d.z))
   if x1<bounds.position.x or x0>bounds.end.x or z1<bounds.position.z or z0>bounds.end.z:continue
   var u:=c-a;var v:=d-a;var det:=u.x*v.z-v.x*u.z
   if absf(det)<.00000001:continue
   for j in points.size():
    var p:=points[j]
    if p.x<x0 or p.x>x1 or p.z<z0 or p.z>z1:continue
    var w:=p-a;var s:=(w.x*v.z-v.x*w.z)/det;var h:=(u.x*w.z-w.x*u.z)/det
    if s>=0. and h>=0. and s+h<=1.:tops[j]=maxf(tops[j],a.y+u.y*s+v.y*h)
 var out:=INF
 for j in points.size():out=minf(out,tops[j]-points[j].y)
 return out

func run():
 var prof:Dictionary
 for m:Dictionary in Roster.data.models:
  if m.model=="lada_niva":prof=m
 var holders:Array[Dictionary]=[]
 for person:Dictionary in Residents.data:
  if int(person.age)>=18:holders.append(person)
 var child:=Node3D.new();root.add_child(child)
 var im:=load("res://assets/traffic_fleet/niva_artist_base.res") as Texture2D
 var orm:=load("res://assets/traffic_fleet/niva_artist_orm.res") as Texture2D
 var normal:=load("res://assets/traffic_fleet/niva_artist_normal.res") as Texture2D
 check(im.get_size()==Vector2(2048,2048) and orm.get_size()==im.get_size() and normal.get_size()==im.get_size(),"three shared source PBR maps")
 var caps=[0,0]
 for person:Dictionary in holders:
  var skin=Service.new();var car:=Node3D.new();child.add_child(car)
  var spec={"model":prof.model,"traffic_profile":prof,"label":"","household_driver":person,"tint":"969f9c"}
  check(skin.mount(car,null,&"regional_civilian",spec),"mount "+person.art)
  for level:bool in [false,true]:
   check(skin.set_detail(level),"detail")
   var t:=0;var surf:=0;var ct:=0
   for n:MeshInstance3D in skin.shell.find_children("*","MeshInstance3D",true,false):
    check(n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"solar proxy, not full shell")
    for i in n.mesh.get_surface_count():
     var mat=n.get_active_material(i);var ar=n.mesh.surface_get_arrays(i)
     t+=ar[Mesh.ARRAY_INDEX].size()/3;surf+=1
     if mat.resource_name=="Niva_Artist_Atlas":ct+=1;check(mat.albedo_texture==im and mat.roughness_texture==orm and mat.metallic_texture==orm and (mat.normal_texture==normal if level else mat.normal_texture==null) and not mat.emission_enabled,"shared source PBR material")
   check(ct==(5 if level else 1) and surf==(6 if level else 2),"existing draw limits")
   check(t<= (15200 if level else 6387),"no additional geometry over baseline")
   caps[int(level)]=t
   check(car.find_child("GroundContactShade",false,false)!=null,"retains contact patch")
   skin._braking(true)
   for optic:MeshInstance3D in skin._lamps:
    check(optic.visible and is_equal_approx(absf(optic.position.x),.410) and optic.position.y>.639 and optic.position.y<.742 and optic.position.z>1.767,"brake lands in real donor tail cluster")
   skin._braking(false)
   check(not skin._lamps[0].visible and not skin._lamps[1].visible,"brake release")
   check((skin.driver!=null)==level,"far LOD does not instantiate occupant; close has real occupant")
   for front:bool in [true,false]:
    for left:bool in [true,false]:
     var name="Wheel"+("F" if front else "R")+("L" if left else "R")
     var w:=skin.shell.find_child(name,true,false) as Node3D
     var x=(prof.track_m if front else prof.get("rear_track_m",prof.track_m))*(-.5 if left else .5)
     var expected:=Vector3(x,prof.radius_m,prof.front_axle_z if front else prof.rear_axle_z)
     check(w!=null and w.position.distance_to(expected)<.00005,"unchanged wheel anchors "+name)
     if level:
      var wheel_mesh:=w.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
      var box:=wheel_mesh.mesh.get_aabb()
      check(absf(box.position.y+prof.radius_m)<.025 and absf(box.end.y-prof.radius_m)<.025,"actual tire radius ±25 mm "+name)
  await process_frame
  var pts0:=vertices(car,skin.driver);var high:=-INF;var low:=INF
  for v:Vector3 in pts0:high=maxf(high,v.y);low=minf(low,v.y)
  var top:=PackedVector3Array()
  for v:Vector3 in pts0:
   if v.y>high-.015:top.append(v)
  var roof:=gap(car,skin.shell,top)
  print("NIVA_DRIVER ",person.id," ",person.art," points=",pts0.size()," roof_m=",roof," lowest_y_m=",low)
  check(pts0.size()>1000 and low>.405 and roof>.006,"shoes and head inside rendered shell "+person.art)
  var wheel:=skin.shell.find_child("WheelFL",true,false) as Node3D
  var old_basis:Basis=wheel.basis
  skin._roll(.3,.18)
  check(not old_basis.is_equal_approx(wheel.basis),"actual production rolling rotates source pivot")
  var held:Transform3D=car.global_transform.affine_inverse()*skin.driver.global_transform
  car.global_transform=Transform3D(Basis.from_euler(Vector3(.2,.41,PI)),Vector3(4,7,18))
  await process_frame
  var now:Transform3D=car.global_transform.affine_inverse()*skin.driver.global_transform
  check(now.is_equal_approx(held),"seat transform during roll")
  var pts1:=vertices(car,skin.driver);var delta:=0.
  if pts0.size()==pts1.size():
   for j in pts0.size():delta=maxf(delta,pts0[j].distance_to(pts1[j]))
  check(pts0.size()==pts1.size() and delta<.0001,"all skinned vertices hold chassis-local position across inversion")
  skin.retire();car.free();await process_frame
 print("NIVA_NATIVE ",checks-failures,"/",checks," native_mesh_triangles_far_near=",caps)
 quit(int(failures>0))
