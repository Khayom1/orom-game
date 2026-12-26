extends "res://qa/code38_solo_continue_world.gd"
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Model:="opel_astra_g"
const ID:="yozgand_parked_01"
func ticks(n:int)->void:
 for i in n:await physics_frame
func position_actor(s:CanvasLayer,p:Vector3)->void:
 var actor:CharacterBody3D=s.visitor
 p.y=s.world.visit_floor_at(p.x,p.z)+.07
 actor.global_position=p;actor.last_safe_position=p;actor.reset_motion()
 s.world.set_visit_focus(p)
func safe_order_point(s:CanvasLayer,base:Vector3,min_from:Vector3,min_m:float)->bool:
 for ring:float in [0.,8.,16.,28.,45.,80.,110.,150.,180.]:
  for angle:float in [0.,45.,90.,135.,180.,225.,270.,315.]:
   var p:=base+Basis(Vector3.UP,deg_to_rad(angle)).z*ring
   if p.slide(Vector3.UP).distance_to(min_from.slide(Vector3.UP))<min_m or not s.world.valid_visit_position(p):continue
   position_actor(s,p);await ticks(7)
   if not s.fleet.orders.find_delivery(s.visitor.global_position,s.visitor.yaw,Catalog.get_stage_spec(Model).dims).is_empty():return true
 return false
func run()->void:
 var args:=OS.get_cmdline_user_args()
 var write:bool="--write-deferred" in args
 if not write and "--read-deferred" not in args:quit(2);return
 root.size=Vector2i(1280,720)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
 for i in 8:await physics_frame
 var game:=current_scene
 if write:
  if Checkpoint.valid_save():quit(2);return
  game.menu.solo_start=&"panj";game._solo()
 else:game._continue_solo()
 check(await wait_ready(game),"stock Solo ready through selected title action")
 if not is_instance_valid(game.session):end();return
 var s:CanvasLayer=game.session;var actor:CharacterBody3D=s.visitor;var fleet:Node3D=s.fleet
 var orders:RefCounted=fleet.orders
 if write:
  var spawn:Vector3=actor.global_position
  if not await safe_order_point(s,spawn,spawn,0.):check(false,"locate real first delivery space");end();return
  orders.request(Model);await ticks(4)
  var car:RigidBody3D=orders.owned(ID)
  check(is_instance_valid(car),"ordinary order created physical car")
  if not is_instance_valid(car):end();return
  var initial:Vector3=car.global_position
  fleet._set_beam_mode(car,2)
  var raw:PackedByteArray=fleet.condition.checkpoint_one(ID)
  check(not raw.is_empty(),"actual registered condition checkpoint")
  if not await safe_order_point(s,spawn,initial,95.):check(false,"locate supported remote delivery neighbourhood");end();return
  check(actor.global_position.distance_to(initial)>85.,"player really saves farther than deferred materialization range")
  game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
  var saved:=Checkpoint.read_save()
  check(saved.get("cars",[]).size()==1 and saved.cars[0].id==ID and saved.cars[0].beam==2,"actual pause checkpoint has original vehicle state")
  end();return
 var saved:=Checkpoint.read_save()
 if saved.get("cars",[]).size()!=1:check(false,"prior saved car present");end();return
 var row:Dictionary=saved.cars[0]
 var old:=Checkpoint.vector(row.at)
 check(not is_instance_valid(orders.owned(ID)) and not s.pending_solo_car(ID).is_empty(),"remote car is still pending after real Continue")
 # Same player, actual native support and order method, no synthetic body.
 var here:Vector3=actor.global_position
 if not await safe_order_point(s,here,old,90.):check(false,"find remote ordinary delivery site");end();return
 orders.next_request=0;orders.request(Model);await ticks(4)
 var delivered:RigidBody3D=orders.owned(ID)
 check(is_instance_valid(delivered) and fleet.cars.size()==1,"reorder creates exactly one matching live identity")
 if not is_instance_valid(delivered):end();return
 var after:Vector3=delivered.global_position
 check(after.distance_to(old)>85. and s.pending_solo_car(ID).is_empty(),"new position supersedes distant pending row")
 check(int(delivered.get_meta("beam_mode",0))==int(row.beam) and not fleet.condition.checkpoint_one(ID).is_empty(),"restored beam and native condition survive delivery")
 var fresh:Dictionary=s.capture_solo_checkpoint(&"panj")
 check(fresh.cars.size()==1 and Checkpoint.vector(fresh.cars[0].origin).distance_to(after)<.02,"next checkpoint records relocated car, not old pending position")
 position_actor(s,old+Vector3(8,0,0));await ticks(24)
 s._restore_nearby_checkpoint_car(Time.get_ticks_msec()+10000,actor.global_position)
 check(fleet.cars.size()==1 and delivered.global_position.distance_to(after)<.02,"return to old location cannot rewind or duplicate the car")
 # Two saved parked IDs: first blocked by the observer, second genuinely
 # has a supported clear destination. One attempt per restore interval.
 var dims:Vector3=Catalog.get_stage_spec(Model).dims
 var slot:Dictionary=orders.find_delivery(actor.global_position,actor.yaw,dims)
 check(not slot.is_empty(),"real secondary restore location is available")
 if not slot.is_empty():
  var good:=row.duplicate(true);good.id="panj_visitor_opel";good.condition=""
  var basis:Basis=slot.basis;var anchor:Vector3=slot.anchor
  good.at=Checkpoint.values(anchor);good.origin=Checkpoint.values(anchor-basis*delivered.get_visual_datum_local_m()+basis.y*.016)
  good.basis=[Checkpoint.values(basis.x),Checkpoint.values(basis.y),Checkpoint.values(basis.z)]
  good.yaw=slot.yaw
  var blocked:=good.duplicate(true);blocked.id="yozgand_parked_02"
  var foot:Vector3=actor.global_position
  blocked.at=Checkpoint.values(foot);blocked.origin=Checkpoint.values(foot-basis*delivered.get_visual_datum_local_m()+basis.y*.016)
  s._solo_pending_cars.assign([blocked,good]);s._solo_car_restore_cursor=0;s._solo_next_car_restore_ms=0
  var now:=Time.get_ticks_msec()+50000
  s._restore_nearby_checkpoint_car(now,foot)
  check(not is_instance_valid(orders.owned(good.id)) and not s.pending_solo_car(blocked.id).is_empty(),"first blocked checkpoint remains pending without consuming second")
  s._restore_nearby_checkpoint_car(now+1000,foot)
  check(is_instance_valid(orders.owned(good.id)) and s.pending_solo_car(good.id).is_empty() and not s.pending_solo_car(blocked.id).is_empty(),"second valid checkpoint restores next interval instead of starving")
 end()
