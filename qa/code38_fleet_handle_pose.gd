extends SceneTree
## Actual source handle anchors and physical catalog dimensions. This is
## a flat-ground skeleton reach check, not a full-world test of every door.
const Visual=preload("res://game/character_visual.gd")
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
class MockCar extends RigidBody3D:
 var model_key:=""
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func run():
 var scene:=Node3D.new()
 root.add_child(scene)
 var fleet:=Fleet.new()
 var v:=Visual.new()
 scene.add_child(v)
 await process_frame
 if not v.ready_for_animation:quit(1);return
 for id:String in Fleet.MODELS:
  var car:=MockCar.new()
  car.model_key=id
  var dims:Vector3=Catalog.get_spec(id).dims
  for seat:int in [0,1]:
   var h:=fleet._handle_local(seat,car)
   # Actual authored outside-door standing point, on flat support.
   var target:=h-Vector3(fleet._side(seat)*(dims.x*.5+.63),.07,h.z)
   for first:bool in [false,true]:
    var yaw:=atan2(-target.x,-target.z)+PI
    for i in 50:v.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,first)
    var result:Dictionary={}
    var cb:=func(kind,phase):
     if kind=="door" and phase=="contact":result.gap=v.get_hand_transform().origin.distance_to(target)
    v.action_event.connect(cb);v.set_interaction_target(target,true);v.play_action("door")
    for i in 50:v.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,first)
    v.action_event.disconnect(cb)
    var gap:float=result.get("gap",INF)
    checks+=1
    if gap>Fleet.ENTRY_CONTACT_TOLERANCE:failures+=1
    print("FLEET_HANDLE ",id," ",seat," ",first," gap=",gap)
  car.free()
 fleet.free()
 print("FLEET_HANDLE_POSE ",checks-failures,"/",checks)
 quit(int(failures>0))
