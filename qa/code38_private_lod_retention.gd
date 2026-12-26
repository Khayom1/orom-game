extends SceneTree
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
class TestSession extends CanvasLayer:
 var handset:Node
var n:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,label:String):
 n+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",label)
func run():
 var f:=Fleet.new();root.add_child(f)
 f.session=TestSession.new();root.add_child(f.session)
 f.actor=CharacterBody3D.new();root.add_child(f.actor)
 f.visual=Visual.new()
 var car:=Stage.new()
 if not car.init_stage(Orders.new()._row_for("opel_astra_g"),f.visual,Condition.new(true)):quit(1);return
 root.add_child(car);car.freeze=true
 f.cars.append(car)
 var cam:=Camera3D.new();root.add_child(cam);cam.make_current()
 cam.position=Vector3(0,1.5,35);cam.look_at(Vector3(0,.72,0))
 await process_frame
 ck(not car.has_near_visual(),"original far shell")
 f.actor.position=cam.position
 f._update_visible_detail()
 ck(not car.has_near_visual(),"no additional near admission at 35m")
 cam.position.z=20.;f.actor.position=cam.position;cam.look_at(Vector3(0,.72,0))
 await process_frame;f._update_visible_detail()
 ck(car.has_near_visual(),"normal near admission at 20m")
 var rid:=car.get_rid()
 cam.position.z=35.;f.actor.position=cam.position;cam.look_at(Vector3(0,.72,0))
 await process_frame;f._visual_clock+=2.;f._update_visible_detail()
 ck(car.has_near_visual(),"existing near retained at 35m while visible")
 cam.look_at(Vector3(0,1.5,100))
 await process_frame;f._visual_clock+=2.;f._update_visible_detail()
 ck(not car.has_near_visual() and car.get_rid()==rid,"unseen detail retires, unchanged physics identity")
 ck(f.detail_promotions==1 and f.detail_releases==1,"one promotion and release only")
 print("CODE38_PRIVATE_LOD ",n-failures,"/",n)
 f.cars.clear();car.queue_free();f.queue_free();await process_frame;quit(int(failures>0))
