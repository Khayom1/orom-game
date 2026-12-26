extends SceneTree
## Real skinned CPU vertices and actual native shell faces, never proxy
## head/foot joints alone. The same near art and frozen pose helper ship.
const Service=preload("res://game/yozgand/panj_service_skin.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Roster=preload("res://assets/traffic_fleet/roster.json")
const People=preload("res://game/people/roster.json")
const Seated=preload("res://game/people/seated_near.gd")
const Cabin=preload("res://game/yozgand/chassis_seat_constraint.gd")
const Fit=preload("res://game/yozgand/traffic_cabin_fit.gd")
const Driver=preload("res://game/character_visual.gd")
const Book=preload("res://game/yozgand/school_taxi_register.gd")
const FLOORS={"opel_astra_g":.23,"toyota_corolla_s_2012":.34,"vaz_2107":.305,"daewoo_nexia":.225,"mercedes_sprinter":.72,"lada_niva":.4,"mercedes_c_class_w202":.255,"clinic_transport":.775,"market_supply":.14}
class Surfaces:
 const CELL:=.08
 var bins:Dictionary={}
 var faces:=PackedVector3Array()
 func build(car:Node3D,shell:Node3D):
  for mesh:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
   if not mesh.mesh or "Wheel" in str(mesh.name) or "Rolling" in str(mesh.name):continue
   var t:=car.global_transform.affine_inverse()*mesh.global_transform
   var raw:=mesh.mesh.get_faces()
   for i in range(0,raw.size(),3):
    var a:=t*raw[i];var b:=t*raw[i+1];var c:=t*raw[i+2]
    var u:=b-a;var v:=c-a
    if absf(u.x*v.z-v.x*u.z)<.00000001:continue
    var x0:=floori(minf(a.x,minf(b.x,c.x))/CELL);var x1:=floori(maxf(a.x,maxf(b.x,c.x))/CELL)
    var z0:=floori(minf(a.z,minf(b.z,c.z))/CELL);var z1:=floori(maxf(a.z,maxf(b.z,c.z))/CELL)
    var id:=faces.size()
    faces.append_array(PackedVector3Array([a,b,c]))
    for x:int in range(x0,x1+1):
     for z:int in range(z0,z1+1):
      var key:=Vector2i(x,z)
      if not bins.has(key):bins[key]=[]
      bins[key].append(id)
 func bounds(p:Vector3)->Vector2:
  var low:=INF;var high:=-INF
  var key:=Vector2i(floori(p.x/CELL),floori(p.z/CELL))
  for id:int in bins.get(key,[]):
   var a:=faces[id];var u:=faces[id+1]-a;var v:=faces[id+2]-a
   var det:=u.x*v.z-v.x*u.z;var dx:=p.x-a.x;var dz:=p.z-a.z
   var s:=(dx*v.z-v.x*dz)/det;var h:=(u.x*dz-dx*u.z)/det
   if s>=0. and h>=0. and s+h<=1.:
    var y:=a.y+u.y*s+v.y*h;low=minf(low,y);high=maxf(high,y)
  return Vector2(low,high)

var checks:=0
var failures:=0
var summary:Dictionary={}
var all_results:Array=[]
var quick:=false
func _initialize():run.call_deferred()
func check(v:bool,label:String):
 checks+=1
 if not v:
  failures+=1
  if failures<=35:printerr("CABIN_FAIL ",label)
func points(car:Node3D,actor:Node3D)->PackedVector3Array:
 var out:=PackedVector3Array()
 for n:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
  if not n.skin or not n.mesh:continue
  var rig:=n.get_node_or_null(n.skeleton) as Skeleton3D
  if not rig:continue
  var binds:Array[Transform3D]=[];var t:=car.global_transform.affine_inverse()*rig.global_transform
  for j in n.skin.get_bind_count():
   var idx:=rig.find_bone(n.skin.get_bind_name(j)) if n.skin.get_bind_name(j)!=&"" else n.skin.get_bind_bone(j)
   binds.append(t*rig.get_bone_global_pose(idx)*n.skin.get_bind_pose(j) if idx>=0 else Transform3D.IDENTITY)
  for s in n.mesh.get_surface_count():
   var a:=n.mesh.surface_get_arrays(s);var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   var bones:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
   if verts.is_empty() or w.is_empty():continue
   var stride:=int(float(w.size())/verts.size())
   for i in verts.size():
    var p:=Vector3.ZERO
    for k in stride:
     var b:=i*stride+k
     if w[b]>.00001:p+=(binds[bones[b]]*verts[i])*w[b]
    out.append(p)
 return out
func sample(p:PackedVector3Array,hull:Surfaces,model:String)->Dictionary:
 var low:=INF;var high:=-INF;var lo_x:=INF;var hi_x:=-INF
 for q:Vector3 in p:
  low=minf(low,q.y);high=maxf(high,q.y);lo_x=minf(lo_x,q.x);hi_x=maxf(hi_x,q.x)
 var feet:Dictionary={};var head:Dictionary={}
 for q:Vector3 in p:
  if q.y<low+.155:
   var k:=Vector2i(floori(q.x/.025),floori(q.z/.025))
   if not feet.has(k) or q.y<feet[k].y:feet[k]=q
  elif q.y>high-.09:
   var k:=Vector2i(floori(q.x/.025),floori(q.z/.025))
   if not head.has(k) or q.y>head[k].y:head[k]=q
 var floor_gap:=INF;var roof_gap:=INF;var misses:=0;var worst:=Vector3.ZERO;var bottom:=0.
 for q:Vector3 in feet.values():
  var b:=hull.bounds(q)
  if not is_finite(b.x):misses+=1;continue
  if q.y-b.x<floor_gap:floor_gap=q.y-b.x;worst=q;bottom=b.x
 for q:Vector3 in head.values():
  var b:=hull.bounds(q)
  if not is_finite(b.y):misses+=1;continue
  roof_gap=minf(roof_gap,b.y-q.y)
 return {"n":p.size(),"lowest":low,"highest":high,"floor_fit":low-float(FLOORS[model]),"outer_bottom":floor_gap,"roof":roof_gap,"missing":misses,"min_x":lo_x,"max_x":hi_x,"worst_body_point":str(worst),"body_face_y":bottom}
func aggregate(model:String,before:Dictionary,after:Dictionary,label:String):
 if not summary.has(model):summary[model]={"profiles":0,"min_before_floor":999.,"min_after_floor":999.,"min_before_outer":999.,"min_after_outer":999.,"min_roof":999.,"min_after_skin_y":999.,"missing":0}
 var s:Dictionary=summary[model];s.profiles+=1
 s.min_before_floor=minf(s.min_before_floor,before.floor_fit);s.min_after_floor=minf(s.min_after_floor,after.floor_fit)
 s.min_before_outer=minf(s.min_before_outer,before.outer_bottom);s.min_after_outer=minf(s.min_after_outer,after.outer_bottom)
 s.min_roof=minf(s.min_roof,after.roof);s.min_after_skin_y=minf(s.min_after_skin_y,after.lowest);s.missing+=after.missing
 all_results.append({"model":model,"rig":label,"before":before,"after":after})
 check(after.n>1000 and before.n==after.n,"full weighted mesh retained "+model+" "+label)
 check(after.outer_bottom>=.005 and is_finite(after.outer_bottom),"outer underside "+model+" "+label+" "+str(after.outer_bottom))
 # Actual fitted seats must not dip through the exterior. Small shoe/floor
 # contacts are inspected against the measured interior reference too.
 check(after.floor_fit>=-.015,"interior floor "+model+" "+label+" "+str(after.floor_fit))
 check(after.roof>=.006 and after.missing==0,"actual roof/coverage "+model+" "+label+" "+str(after.roof)+" misses="+str(after.missing))
 var half_width:=.95 if model=="mercedes_sprinter" else .74
 check(after.min_x>-half_width and after.max_x<half_width,"body and hands laterally contained "+model+" "+label)
func holder_pos(model:String,profile:Dictionary)->Vector3:
 var p:=Vector3(-.341,.45,.082) if model=="toyota_corolla_s_2012" else Vector3(-.36,.422,.005)
 if not profile.is_empty():
  var a:Array=profile.driver_base;p=Vector3(a[0],a[1],a[2])+Vector3(0,.46,.46)
  if model=="daewoo_nexia":p+=Vector3(0,-.045,.06)
 return p
func attach_holder(car:Node3D,p:Dictionary,model:String,profile:Dictionary)->Node3D:
 var seat:=Seated.new()
 var source:=load("res://game/people/rigs/"+String(p.art)+"_LOD1.scn") as PackedScene
 car.add_child(seat);seat.setup(p,source,false);seat.position=holder_pos(model,profile);seat.rotation.y=PI;seat.freeze_cabin_pose()
 return seat
func poses(car:Node3D,model:String,profile:Dictionary,hull:Surfaces,holders:Array):
 for p:Dictionary in holders:
  var seated:=attach_holder(car,p,model,profile)
  if model=="lada_niva":
   Fit.limb(car,seated.rig,"L Thigh","L Calf","L Foot",Vector3(-.49,.498,-.67),Vector3(-.14,.85,-.75));Fit.limb(car,seated.rig,"R Thigh","R Calf","R Foot",Vector3(-.26,.482,-.67),Vector3(.14,.85,-.75))
   Fit.limb(car,seated.rig,"L UpperArm","L Forearm","L Hand",Vector3(-.51,.998,-.25),Vector3(-.65,-.72,.19));Fit.limb(car,seated.rig,"R UpperArm","R Forearm","R Hand",Vector3(-.23,.998,-.25),Vector3(.65,-.72,.19))
  elif model=="mercedes_c_class_w202":
   Fit.limb(car,seated.rig,"L Thigh","L Calf","L Foot",Vector3(-.492,.365,-.652),Vector3(-.16,.85,-.78));Fit.limb(car,seated.rig,"R Thigh","R Calf","R Foot",Vector3(-.254,.349,-.657),Vector3(.16,.85,-.78))
   Fit.limb(car,seated.rig,"L UpperArm","L Forearm","L Hand",Vector3(-.504,.851,-.422),Vector3(-.65,-.72,.19));Fit.limb(car,seated.rig,"R UpperArm","R Forearm","R Hand",Vector3(-.246,.851,-.422),Vector3(.65,-.72,.19))
  var before:=sample(points(car,seated),hull,model)
  if model in ["lada_niva","mercedes_c_class_w202"]:
   seated.free();seated=attach_holder(car,p,model,profile)
  Fit.fit_driver(car,seated.rig,model)
  var final=points(car,seated);var after:=sample(final,hull,model)
  aggregate(model,before,after,p.id)
  if model=="opel_astra_g":
   var hip:=car.to_local(seated.rig.to_global(seated.rig.get_bone_global_pose(seated.rig.find_bone("Bip01 Pelvis")).origin)) as Vector3
   check(hip.distance_to(Vector3(-.36,.485,-.025 if p.art=="F01M02" else -.065))<.002,"driver fitted anatomical hip on cushion "+p.id)
   var overlap:=0;var deepest:=-INF
   for q:Vector3 in final:
    if q.y<.48 or q.y>.94 or absf(q.x+.36)>.155:continue
    var backrest_front:float=.0372+(q.y-.60)*.25
    deepest=maxf(deepest,q.z-backrest_front)
    if q.z>backrest_front+.012 and q.z<.20:overlap+=1
   print("DRIVER_BACKREST ",p.id," vertices=",overlap," depth=",deepest)
   check(overlap==0 and deepest>-.065,"driver torso is in front of, near original backrest "+p.id)
   var head_overlap:=0
   for q:Vector3 in final:
    if q.y>=1.002 and q.y<=1.159 and q.x>=-.485 and q.x<=-.235 and q.z>.131 and q.z<.255:head_overlap+=1
   check(head_overlap==0,"driver head clear of original headrest "+p.id)
   var wheel:=Transform3D(Basis(Vector3.RIGHT,-.36),Vector3(-.36,.812,-.350))
   for side:String in ["L","R"]:
    var wrist:Vector3=car.to_local(seated.rig.to_global(seated.rig.get_bone_global_pose(seated.rig.find_bone("Bip01 "+side+" Hand")).origin))
    var radial:=Vector3(-.16 if side=="L" else .16,.112,0).normalized()
    var target:=wheel*(radial*.215+Vector3.BACK*.070)
    check(wrist.distance_to(target)<.015,"driver wrist near real rim "+p.id+" "+side+" "+str(wrist.distance_to(target)))

  # Native authored parent attachment checked for every driver using two
  # transforms, and all vertices after inversion on one representative.
  var rel:=car.global_transform.affine_inverse()*seated.global_transform
  car.global_transform=Transform3D(Basis.from_euler(Vector3(.2,.41,PI)),Vector3(50,6,-30))
  var now:=car.global_transform.affine_inverse()*seated.global_transform
  check(rel.is_equal_approx(now),"rolled chassis-local seat "+p.id)
  if p==holders[0]:
   var newp:=points(car,seated);var e:=0.
   for i in final.size():e=maxf(e,final[i].distance_to(newp[i]))
   check(e<.0001,"all weighted vertices keep chassis frame through rollover")
   var max_shift:=0.;var max_axis:=0.
   for step in range(1,25):
    var pos:=Vector3(float(step)*67./60.,2.,-float(step)*.3)
    car.global_transform=Transform3D(Basis.from_euler(Vector3(.2*sin(float(step)*.15),.41,PI*float(step)/24.)),pos)
    var actual:=car.global_transform.affine_inverse()*seated.global_transform
    max_shift=maxf(max_shift,actual.origin.distance_to(rel.origin));max_axis=maxf(max_axis,actual.basis.y.distance_to(rel.basis.y))
   check(max_shift<.0001 and max_axis<.0001,"67m/s transform trajectory with 180 degree roll")
  car.global_transform=Transform3D.IDENTITY
  seated.free()
func anonymous(s:RefCounted,hull:Surfaces,model:String,driver_ids:Array):
 for ix:int in driver_ids:
  if is_instance_valid(s.driver):s.driver.free()
  s.driver=Driver.new();s.driver.model_index=ix;s.body.add_child(s.driver)
  var cushion:=Vector3(-.341,.505,.082) if model=="toyota_corolla_s_2012" else Vector3(-.36,.446,.005)
  if s.spec.has("traffic_profile"):
   var a:Array=s.spec.traffic_profile.driver_base;cushion=Vector3(a[0],a[1],a[2])+Vector3(0,.51,.46)
  s.driver.transform=Cabin.frame(model,0,cushion);s.driver.set_instant_vehicle_pose(true,true)
  var before:=sample(points(s.body,s.driver.body),hull,model)
  Fit.fit_driver(s.body,s.driver.skeleton,model,true)
  var after:=sample(points(s.body,s.driver.body),hull,model);aggregate(model,before,after,"service_"+str(ix))
func taxi(car:Node3D,hull:Surfaces):
 var subset:Array=People.data.filter(func(p):return Book.PURPOSES.has(p.id))
 for p:Dictionary in subset:
  for slot in 4:
   var n:=attach_holder(car,p,"opel_astra_g",{})
   n.position=Book.SEATS[slot];var before:=sample(points(car,n),hull,"opel_astra_g")
   Fit.fit_taxi_passenger(car,n,slot)
   var after:=sample(points(car,n),hull,"opel_astra_g")
   var hip:Vector3=car.to_local(n.rig.to_global(n.rig.get_bone_global_pose(n.rig.find_bone("Bip01 Pelvis")).origin))
   var target:=Vector3(Book.SEATS[slot].x,.465 if slot==0 else (.52 if int(p.age)<18 else .495),-.085 if slot==0 else .795)
   check(hip.distance_to(target)<.002,"taxi pelvis fitted to measured cushion "+p.id+"_"+str(slot))
   var overlap:=0
   for q:Vector3 in points(car,n):
    if q.y<1.002 or q.y>1.159 or absf(q.x-Book.SEATS[slot].x)>.125:continue
    var near_headrest:=.119 if slot==0 else 1.072
    var far_headrest:=.255 if slot==0 else 1.208
    if slot!=2 and q.z>near_headrest+.012 and q.z<far_headrest:overlap+=1
   check(overlap==0,"taxi head clear of measured headrest volume "+p.id+"_"+str(slot)+" "+str(overlap))
   aggregate("opel_astra_g",before,after,"taxi_"+p.id+"_"+str(slot));n.free()
func run():
 quick=OS.get_environment("SEAT_QUICK")=="1"
 var art:=Visual.new();var models:Array=[{"model":"opel_astra_g"},{"model":"toyota_corolla_s_2012"}]
 for profile:Dictionary in Roster.data.models:models.append({"model":profile.model,"traffic_profile":profile})
 models.append({"model":"clinic_transport","test_role":&"clinic_transport"});models.append({"model":"market_supply","test_role":&"market_supply"})
 var holders:Array=People.data.filter(func(p):return p.age>=18)
 if OS.get_environment("SEAT_TAXI_DRIVERS")=="1":
  holders=holders.filter(func(p):return Book.DRIVERS.has(p.id))
 elif quick:
  var seen:Dictionary={};var few:Array=[]
  for p in holders:
   if not seen.has(p.art):seen[p.art]=true;few.append(p)
  holders=few
 for input:Dictionary in models:
  var filter:=OS.get_environment("SEAT_MODEL")
  if not filter.is_empty() and input.model!=filter:continue
  var car:=AnimatableBody3D.new();car.sync_to_physics=false;root.add_child(car);var skin:=Service.new();var spec:=input.duplicate()
  spec.merge({"label":"","driver_model":4 if input.model=="market_supply" else 0,"driver_id":"seatproof","tint":"777777"})
  check(skin.mount(car,art,input.get("test_role",&"regional_native"),spec) and skin.set_detail(true),"actual production shell admitted "+input.model)
  var hull:=Surfaces.new();hull.build(car,skin.shell)
  if input.has("test_role"):
   var sample0:=sample(points(car,skin.driver.body),hull,input.model)
   var current=sample0.duplicate()
   if input.model=="market_supply":
    Fit.limb(car,skin.driver.skeleton,"L Thigh","L Calf","L Foot",Vector3(-.446,.317,-.681),Vector3(0.,.65,-.85));Fit.limb(car,skin.driver.skeleton,"R Thigh","R Calf","R Foot",Vector3(-.264,.317,-.685),Vector3(0.,.65,-.85))
    sample0=sample(points(car,skin.driver.body),hull,input.model)
   aggregate(input.model,sample0,current,"dedicated")
  else:
   # Test real mounted traffic driver first, then every actual resident rig
   # on the same native shell, not a procedural replacement.
   if is_instance_valid(skin.driver):skin.driver.free();skin.driver=null
   poses(car,input.model,input.get("traffic_profile",{}),hull,holders)
   anonymous(skin,hull,input.model,[0,4])
   if input.model=="opel_astra_g":taxi(car,hull)
  print("TRAFFIC_CABIN ",input.model," ",JSON.stringify(summary[input.model]))
  skin.retire();car.queue_free();await process_frame
 var report={"checks":checks,"failures":failures,"quick":quick,"household_profiles":holders.size(),"summary":summary,"profiles":all_results}
 var path:=OS.get_environment("SEAT_RESULT")
 if not path.is_empty():
  var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
 print("TRAFFIC_CABIN_FINAL ",checks-failures,"/",checks," households=",holders.size())
 quit(int(failures>0))
