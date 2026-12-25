extends SceneTree
## Real packed seated actors, measured in each original van's local frame.
const VanSkin:=preload("res://game/yozgand/panj_service_skin.gd")
const TT:=preload("res://game/yozgand/panj_service_timetable.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
 var good:=0;var bad:=0
 for role:StringName in [&"clinic_transport",&"market_supply"]:
  var car:=Node3D.new();root.add_child(car)
  car.transform=Transform3D(Basis(Vector3.UP,1.10 if role==&"clinic_transport" else -2.14),Vector3(-1880,2.2,4910))
  var skin:=VanSkin.new()
  if not (skin.mount(car,RefCounted.new(),role,TT.RUNS[role]) and skin.set_detail(true)):quit(2);return
  for i in 3:await process_frame
  var who:Node=skin.driver;var rig:Skeleton3D=who.skeleton
  var points:={}
  for key:String in ["Head","Pelvis","L Hand","R Hand","L Foot","R Foot"]:
   var i:=rig.find_bone("Bip01 "+key)
   if i<0:quit(3);return
   var at:Vector3=car.to_local(rig.global_transform*rig.get_bone_global_pose(i).origin)
   points[key]=at
  var left:Vector3=points["L Hand"];var right:Vector3=points["R Hand"]
  var hip:Vector3=points.Pelvis;var head:Vector3=points.Head
  var clinic:=role==&"clinic_transport"
  var checks:Array[bool]=[
   who.ready_for_animation and who._sitting,
   -0.57<head.x and head.x<-.14 and head.y>(1.32 if clinic else 1.12) and head.y<(1.66 if clinic else 1.48) and (head.z< -1.03 and head.z> -1.24 if clinic else head.z<.01 and head.z>-.37),
   hip.distance_to(Vector3(-.305,.954,-1.143) if clinic else Vector3(-.306,.621,-.138))<.06,
   left.distance_to(Vector3(-.551,1.369,-1.408) if clinic else Vector3(-.480,.919,-.450))<.035,
   right.distance_to(Vector3(-.272,1.369,-1.408) if clinic else Vector3(-.132,.919,-.450))<.035,
   points["L Foot"].distance_to(Vector3(-.425,.892,-1.59))<.03 if clinic else points["L Foot"].distance_to(Vector3(-.446,.317,-.681))<.035,
   points["R Foot"].distance_to(Vector3(-.225,.892,-1.60))<.03 if clinic else points["R Foot"].distance_to(Vector3(-.264,.317,-.685))<.035,
   not who.animator.is_playing()]
  for ok in checks:
   if ok:good+=1
   else:bad+=1
  print("CABIN_SKELETON ",role," ",points)
  skin.retire();car.queue_free();await process_frame
 print("SERVICE_CABIN_FIT ",good,"/",good+bad);quit(1 if bad else 0)
