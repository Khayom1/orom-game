extends SceneTree
const Visual=preload("res://game/character_visual.gd")
func _initialize():run.call_deferred()
var checks:=0
var failures:=0
func check(ok:bool):
 checks+=1
 if not ok:failures+=1
func run():
 var scene:=Node3D.new()
 root.add_child(scene)
 for first:bool in [false,true]:
  for target:Vector3 in [Vector3(.68,.76,0.),Vector3(-.68,.76,0.),Vector3(.68,1.15,0.),Vector3(1.35,.76,0.)]:
   var v:=Visual.new()
   scene.add_child(v)
   await process_frame
   if not v.ready_for_animation:
    printerr("missing real player rig");quit(1);return
   var yaw:float=atan2(-target.x,-target.z)+PI
   for i in 50:v.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,first)
   var receipt:Dictionary={}
   v.action_event.connect(func(kind,phase):
    if kind=="door" and phase=="contact":
     receipt.gap=v.get_hand_transform().origin.distance_to(target)
     receipt.facing=v.global_basis.z.normalized().dot(Vector3(target.x,0.,target.z).normalized())
   )
   v.set_interaction_target(target,true);v.play_action("door")
   for i in 50:v.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,first)
   print("DOOR_POSE ",first," ",target," ",receipt)
   check(receipt.has("gap") and float(receipt.get("facing",0.))>.97)
   check(float(receipt.get("gap",INF))<.25 if absf(target.x)<1. else float(receipt.get("gap",0.))>.25)
   check(v.global_position.is_equal_approx(Vector3.ZERO))
   v.queue_free()
   await process_frame
 print("DOOR_REACH_POSE ",checks-failures,"/",checks)
 quit(int(failures>0))
