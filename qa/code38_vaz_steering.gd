extends SceneTree
## New original wheel where the source lacked one. Inspect actual static
## triangles near the driver grip and sample the moving authored assembly.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Grip=preload("res://game/yozgand/district_wheel_grip.gd")
const Human=preload("res://game/character_visual.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
var checks:=0
var bad:=0
func _initialize():run.call_deferred()
func ck(ok:bool,label:String)->bool:
 checks+=1;if not ok:bad+=1
 print("PASS " if ok else "FAIL ",label)
 return ok
func ticks(n:int):
 for i in n:await physics_frame
func closest(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
 var ab:=b-a;var ac:=c-a;var ap:=p-a
 var d1:=ab.dot(ap);var d2:=ac.dot(ap)
 if d1<=0. and d2<=0.:return a
 var bp:=p-b;var d3:=ab.dot(bp);var d4:=ac.dot(bp)
 if d3>=0. and d4<=d3:return b
 var vc:=d1*d4-d3*d2
 if vc<=0. and d1>=0. and d3<=0.:return a+ab*d1/(d1-d3)
 var cp:=p-c;var d5:=ab.dot(cp);var d6:=ac.dot(cp)
 if d6>=0. and d5<=d6:return c
 var vb:=d5*d2-d1*d6
 if vb<=0. and d2>=0. and d6<=0.:return a+ac*d2/(d2-d6)
 var va:=d3*d6-d5*d4
 if va<=0. and d4-d3>=0. and d5-d6>=0.:return b+(c-b)*(d4-d3)/((d4-d3)+(d5-d6))
 return a+(ab*vb+ac*vc)/maxf(1.e-12,va+vb+vc)
func run():
 var row:Dictionary={}
 for r:Dictionary in Orders.new().rows():
  if r.model_key=="vaz_2107":row=r;break
 var car:=Stage.new()
 if not ck(car.init_stage(row,Visual.new(),Store.new(true)),"actual VAZ source shell and chassis"):car.free();quit(1);return
 var g:=StaticBody3D.new();var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(50.,1.,80.);cs.shape=box;g.add_child(cs);g.position.y=-.5;root.add_child(g)
 car.position.y=car.get_spawn_origin_height_m()+.03;car.collision_layer=16;car.collision_mask=1;car.road_query_mask=1;root.add_child(car);car.far_visual(false)
 if not ck(car._art.has("source_steering"),"new original steering mounted at measured VAZ grip"):quit(1);return
 var p:Node3D=car._art.source_steering
 var shell:Node3D=p.get_parent_node_3d()
 var center:=p.global_position;var axis:Vector3=p.get_meta("axis")
 var inv:=p.global_transform.affine_inverse()
 var triangles:Array=[]
 for m:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
  if p.is_ancestor_of(m) or m.mesh==null:continue
  var t:=inv*m.global_transform;var pts:=m.mesh.get_faces()
  for i in range(0,pts.size(),3):
   var a:=t*pts[i];var b:=t*pts[i+1];var c:=t*pts[i+2]
   if (b-a).cross(c-a).length_squared()<1.e-12:continue
   var lo:=a.min(b).min(c);var hi:=a.max(b).max(c)
   if lo.x>.23 or lo.y>.23 or lo.z>.23 or hi.x<-.23 or hi.y<-.23 or hi.z<-.23:continue
   triangles.append([a,b,c])
 var samples:=PackedVector3Array()
 for m:MeshInstance3D in p.find_children("*","MeshInstance3D",true,false):
  var t:=inv*m.global_transform
  for j in m.mesh.get_surface_count():
   var a:=m.mesh.surface_get_arrays(j);var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
   for i in range(0,vs.size(),3):samples.append(t*vs[i])
 var gap:=INF;var contacts:=0
 for i in 24:
  var turn:=Basis(axis,TAU*i/24.)
  for v in samples:
   var pos:=turn*v
   for tri:Array in triangles:
    var d:=pos.distance_to(closest(pos,tri[0],tri[1],tri[2]))
    gap=minf(gap,d)
    if d<.003:contacts+=1
 print("VAZ_STATIC_SAMPLE triangles=",triangles.size()," samples=",samples.size()*24," gap=",gap," near_contacts=",contacts)
 ck(samples.size()>100 and contacts==0,"sampled moving assembly does not touch original cabin triangles")
 var human:=Human.new();car.add_child(human);human.transform=Seat.frame("vaz_2107",0,car.seat_marker_local());human.set_instant_vehicle_pose(true)
 Grip.apply(human,car,0.);var neutral:Array[Vector3]=human._drive_targets.duplicate()
 Grip.apply(human,car,.20);var world_axis:Vector3=(p.get_parent_node_3d().global_basis*axis).normalized()
 ck(neutral.size()==2 and human._drive_targets.size()==2 and (human._drive_targets[0]-neutral[0]).dot(-world_axis.cross(neutral[0]-center))>0.,"measured driver grips follow the original steering direction")
 for i in 35:human.update_motion(1./60.,Vector3.ZERO,true,false,true,0.,false)
 ck(human.hand_transform().is_finite(),"driver hand IK finite");human.queue_free()
 car.request_control(0.,1.,0.,true,0.);await ticks(65);car.begin_driver_range();car.select_driver_range(1)
 for dir:float in [1.,-1.,0.]:
  car.request_control(0.,1.,dir,false,0.);await ticks(50);car.sync_visual_wheels(1./60.)
  var angle:float=car.get_steering_center_rad()
  ck((absf(angle)<.025 if dir==0. else signf(angle)==signf(dir) and absf(angle)>.1) and p.basis.is_equal_approx(Basis(axis,-angle*15.)),"native steering telemetry "+str(dir))
 car.far_visual(true);ck(not is_instance_valid(p) and not car._art.has("source_steering"),"distant detail releases wheel")
 car.far_visual(false);ck(car._art.has("source_steering"),"near detail restores wheel")
 print("VAZ_STEERING ",checks-bad,"/",checks)
 quit(int(bad>0))
