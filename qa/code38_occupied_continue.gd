extends "res://qa/code38_solo_continue_world.gd"
## Real ordered BMW and actual normal handle entry, followed by independent
## process continuation from a genuine app-pause checkpoint.
const MODEL:="bmw_m5_cs"
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
func ticks(n:int)->void:
 for i in n:await physics_frame
func run()->void:
 var args:=OS.get_cmdline_user_args()
 var write:bool="--write-bmw" in args
 if not write and not "--read-bmw" in args:quit(2);return
 root.size=Vector2i(1280,720)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
 for i in 120:
  await process_frame
  if is_instance_valid(current_scene):break
 var game:=current_scene
 if not is_instance_valid(game):end();return
 if write:
  if Checkpoint.valid_save():quit(2);return
  game.menu.solo_start=&"panj";game._solo()
  check(await wait_ready(game),"fresh real Solo mounted")
  if not is_instance_valid(game.session):end();return
  var s:CanvasLayer=game.session
  var f:Node3D=s.fleet
  var actor:CharacterBody3D=s.visitor
  var orders:RefCounted=f.orders
  var start:=actor.global_position
  var row:Dictionary=orders._row_for(MODEL)
  orders.request(MODEL);await ticks(4)
  var car:RigidBody3D=orders.owned(row.instance_id)
  if not is_instance_valid(car):
   var dims:Vector3=Catalog.get_stage_spec(MODEL).dims
   for ring:float in [8.,16.,26.,40.,58.,80.]:
    for angle:float in [0.,60.,120.,180.,240.,300.]:
     var pos:=start+Basis(Vector3.UP,deg_to_rad(angle)).z*ring
     pos.y=s.world.visit_floor_at(pos.x,pos.z)+.07
     if not s.world.valid_visit_position(pos):continue
     actor.global_position=pos;actor.last_safe_position=pos;actor.reset_motion();s.world.set_visit_focus(pos)
     await ticks(6)
     if orders.find_delivery(pos,actor.yaw,dims,null,MODEL).is_empty():continue
     orders.next_request=0;orders.request(MODEL);await ticks(4)
     car=orders.owned(row.instance_id)
     if is_instance_valid(car):break
    if is_instance_valid(car):break
  check(is_instance_valid(car) and car==f.panj_bmw,"real BMW delivered")
  if not is_instance_valid(car):end();return
  car.far_visual(false)
  var door:Vector3=f.door_position(car,0)
  actor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
  actor.last_safe_position=actor.global_position;actor.reset_motion();await ticks(12)
  f._update_near(false);s.visit_controls._activate(&"context")
  for i in 150:
   await physics_frame
   if f.is_driver():break
  check(f.is_driver() and f.current==car,"normal native handle action boards BMW")
  if not f.is_driver():end();return
  f._set_beam_mode(car,2)
  s.visit_controls._activate(&"camera");await ticks(5)
  game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
  var state:=Checkpoint.read_save()
  check(state.get("occupied","")==row.instance_id and state.get("seat",-1)==0,"app pause records actual BMW driver")
  if state.get("occupied","")!=row.instance_id:end();return
  var saved:Dictionary={}
  for candidate:Dictionary in state.cars:
   if candidate.id==row.instance_id:saved=candidate
  check(not saved.is_empty() and saved.beam==2 and saved.interior and not String(saved.condition).is_empty(),"actual lights cabin and full car condition captured")
  end();return
 var prior:=Checkpoint.read_save()
 check(not prior.is_empty() and prior.get("occupied","")=="panj_bmw_m5_cs","separate process reads actual BMW checkpoint")
 if prior.is_empty():end();return
 var button:=game.menu.find_child("ContinueButton",true,false) as Button
 check(is_instance_valid(button) and not button.disabled,"real Continue enabled")
 if not is_instance_valid(button):end();return
 button.pressed.emit()
 for i in 120:
  if game._loading:break
  await process_frame
 check(await wait_ready(game),"Continue opens real world")
 if not is_instance_valid(game.session):end();return
 var s:CanvasLayer=game.session
 var f:Node3D=s.fleet
 check(f.is_driver() and is_instance_valid(f.current) and f.current.instance_id==prior.occupied,"healthy BMW restores in driver seat")
 if not f.is_driver() or not is_instance_valid(f.current):end();return
 check(not s.solo_resume_recovered and not s._spawn_input_locked,"healthy occupied save not mislabelled recovery")
 check(int(f.current.get_meta(&"beam_mode",0))==2 and f._interior,"actual high beam and interior restored")
 var saved:Dictionary={}
 for candidate:Dictionary in prior.cars:
  if candidate.id==prior.occupied:saved=candidate
 check(not saved.is_empty() and f.current.global_position.distance_to(Checkpoint.vector(saved.origin))<.4,"car restored at saved real position")
 check(f.current.driver_range==int(saved.gear) and f.current.ignition_requested==bool(saved.engine),"gear and ignition restored")
 end()
