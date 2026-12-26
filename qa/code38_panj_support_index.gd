extends "res://qa/world_traffic/intertown_taxi_service_regression.gd"
func reference(access:Node,p:Vector2)->Dictionary:
 var n:=0
 for i in access.bounds.size():
  if not access.bounds[i].has_point(p):continue
  var faces:PackedVector3Array=access.triangles[i]
  for j in range(0,faces.size(),3):
   n+=1
   var a:Vector3=faces[j];var b:Vector3=faces[j+1];var c:Vector3=faces[j+2]
   var ab:=Vector2(b.x-a.x,b.z-a.z);var ac:=Vector2(c.x-a.x,c.z-a.z);var ap:=p-Vector2(a.x,a.z)
   var den:=ab.cross(ac)
   if absf(den)<.00001:continue
   var u:=ap.cross(ac)/den;var v:=ab.cross(ap)/den
   if u>=-.0001 and v>=-.0001 and u+v<=1.0001:return {"y":access._deck(p),"visits":n}
 return {"y":NAN,"visits":n}
func run()->void:
 if not check(await mount_solo(),"stock Solo loaded"):quit(1);return
 var access:Node=world.panj_quarter.access
 if not check(is_instance_valid(access) and access._support_index_ready,"real Panj access triangles indexed"):quit(1);return
 var points:=PackedVector2Array()
 for faces:PackedVector3Array in access.triangles:
  for j in range(0,faces.size(),3):
   var a:=Vector2(faces[j].x,faces[j].z);var b:=Vector2(faces[j+1].x,faces[j+1].z);var c:=Vector2(faces[j+2].x,faces[j+2].z)
   # Exact vertices, edge midpoints, interiors and both sides of accepted
   # barycentric tolerance (including tile boundaries and outside points).
   for uv:Vector2 in [Vector2.ZERO,Vector2.ONE*0.333333,Vector2(1,0),Vector2(0,1),Vector2(.5,0),Vector2(0,.5),Vector2(.5,.5),Vector2(-.00008,.35),Vector2(-.00012,.35),Vector2(.45,.55008),Vector2(.45,.55012)]:
    points.append(a+(b-a)*uv.x+(c-a)*uv.y)
 for box:Rect2 in access.bounds:
  for x in 19:
   for y in 19:points.append(box.position+box.size*Vector2(float(x)/18.,float(y)/18.))
 var mismatches:=0;var old_tests:=0;var new_tests:=0
 var expected:=PackedFloat32Array();var actual:=PackedFloat32Array()
 for p:Vector2 in points:
  var r:=reference(access,p);var y:float=access.support_y(p)
  if not ((is_nan(r.y) and is_nan(y)) or r.y==y):mismatches+=1
  old_tests+=int(r.visits)
  var key:=Vector2i((p/access.SUPPORT_CELL).floor())
  for pair:Vector2i in access._support_bins.get(key,[]):
   if not access.bounds[pair.x].has_point(p):continue
   new_tests+=1
   if access._contains(access.triangles[pair.x],pair.y,p):break
 # Same exact source triangles, same points, same native engine. Both paths
 # use the same _deck height function; not a GPU or phone FPS benchmark.
 var old_times:=[];var new_times:=[]
 var sink:=0.
 for repeat in 4:
  var start:=Time.get_ticks_usec()
  for p:Vector2 in points:
   var q:float=access._support_unindexed(p)
   if is_finite(q):sink+=q
  old_times.append(Time.get_ticks_usec()-start)
  start=Time.get_ticks_usec()
  for p:Vector2 in points:
   var q:float=access.support_y(p)
   if is_finite(q):sink+=q
  new_times.append(Time.get_ticks_usec()-start)
 print("PANJ_SUPPORT_INDEX points=",points.size()," old_triangle_tests=",old_tests," new_triangle_tests=",new_tests," mismatches=",mismatches," unindexed_us=",old_times," indexed_us=",new_times," checksum=",sink)
 check(mismatches==0 and points.size()>6000,"each sampled native support height exactly matches original triangle search")
 check(new_tests*2<old_tests,"at least half of redundant projected-triangle checks removed")
 game.return_to_menu();await ticks(8);print("PANJ_SUPPORT_INDEX_FINAL ",checks-failures,"/",checks);quit(int(failures>0))
