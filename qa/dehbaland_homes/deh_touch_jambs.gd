extends "res://qa/yozgand_world_physics_stress.gd"
## Title -> native Solo. One staging pose on the public shoulder; inputs only thereafter.
const SITES=preload("res://world/dehbaland/house_sites.json")
var stats:=[]
var finger := Vector2(220, 580)
func send_finger(down:bool)->void:
 var e:=InputEventScreenTouch.new();e.index=7;e.position=root.get_final_transform()*finger;e.pressed=down;Input.parse_input_event(e);Input.flush_buffered_events()
func steer(d:Vector2)->void:
 var e:=InputEventScreenDrag.new();e.index=7;e.position=root.get_final_transform()*(finger+d*60.);Input.parse_input_event(e);Input.flush_buffered_events()
func xy(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func xv(p:Array)->Vector2:return Vector2(p[0],p[1])
func walk_points(route:Array)->Dictionary:
 var hud=game.session.visit_controls
 send_finger(true)
 var prev:=actor.global_position;var peak:=0.;var grounded:=0;var frames:=0;var largest_gap:=0.;var index:=0
 for v:Vector2 in route:
  var budget:=ceili(xy(actor.global_position).distance_to(v)*48.)+42
  for i in budget:
   var now:=actor.global_position;var delta2:=v-xy(now)
   if delta2.length()<.16:break
   actor.yaw=atan2(-delta2.x,-delta2.y)
   steer(Vector2.UP)
   await physics_frame
   peak=maxf(peak,prev.distance_to(actor.global_position));prev=actor.global_position
   grounded+=int(actor.is_on_floor());frames+=1
  steer(Vector2.ZERO)
  var gap:=xy(actor.global_position).distance_to(v)
  largest_gap=maxf(largest_gap,gap)
  if gap>.27:break
  index+=1
 send_finger(false)
 return {"targets":route.size(),"passed":index,"distance_from_last_target":largest_gap,"ticks":frames,"grounded":grounded,"worst_step":peak,"stop":[actor.global_position.x,actor.global_position.y,actor.global_position.z]}
func run()->void:
 var started:=await mount_solo()
 if not check(started,"ordinary touch Solo starts"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var stage:Node3D=world.get_node_or_null("DehbalandHouseholds")
 if not check(is_instance_valid(stage),"ordinary Solo mounts the six nearby rural homes without a test switch"):quit(1);return
 check(stage.active.size()==0 and stage.loads==0,"zero distant household load at starting village")
 check(world.family_layer.houses.size()==20 and stage.SITES.data.sites.size()==6,"original 20 + six additional strictly canonical house records")
 check(game.session.fleet.cars.size()==4 and game.session.fleet.failures.is_empty(),"four existing playable vehicles retained")
 var controls=game.session.visit_controls;var seen:Dictionary={};var members_seen:Dictionary={}
 for row:Dictionary in SITES.data.sites:
  var road:=xv(row.road_edge_xz);var gate_est:=xv(row.gate_xz);var ahead:=road.direction_to(gate_est)
  var start:=road-ahead*.4
  place(Vector3(start.x,world.visit_floor_at(start.x,start.y)+.13,start.y));await ticks(30)
  for i in 1200:
   if stage.active.has(int(row.address)):break
   await physics_frame
  if not check(stage.active.has(int(row.address)),"native house loaded "+str(row.address)):continue
  var lot:Node3D=stage.active[int(row.address)];var house:Node3D=lot.get_node("NativeHome")
  seen[row.address]=house.get_instance_id()
  var gate:Vector3=house.get_node(row.anchors.gate).global_position
  var door:Vector3=house.get_node(row.anchors.front).global_position
  var direction:=xy(house.global_position)-xy(door)
  if direction.length()<.01:direction=ahead
  var interior:=xy(door)+direction.normalized()*1.15
  var into_yard:=xy(gate)+ahead*1.2
  var exit_yard:=xy(door)-direction.normalized()*1.25
  check(xy(gate).distance_to(gate_est)<.002 and lot.get_meta("orom_household")==row.household_id,"canonical identity and actual street gate")
  var members:PackedStringArray=stage.household_member_ids(int(row.address))
  var correct:bool=members.size()==int(row.resident_count) and lot.get_meta("orom_resident_ids")==members and int(lot.get_meta("orom_residents"))==members.size()
  for member:String in members:
   correct=correct and not members_seen.has(member);members_seen[member]=true
  check(correct,"original individual identities registered exactly once "+str(int(row.address)))
  var lateral:=direction.normalized().orthogonal()
  var route:=[xy(gate),into_yard,exit_yard,xy(door)+lateral*.20,interior]
  # The regression includes staying on foot into the reported H22 hall from its public gate.
  if int(row.address)==146:
   for uv:Vector2 in [Vector2(0,-4.5),Vector2(0,-1.0),Vector2(.02,1.8),Vector2(.02,3.9)]:
    route.append(xy(house.to_global(Vector3(uv.x,0,uv.y))))
  var going:=await walk_points(route)
  var back:=[xy(door),exit_yard,into_yard,xy(gate),start]
  if int(row.address)==146:
   for uv:Vector2 in [Vector2(0,-4.5),Vector2(0,-1.0),Vector2(.02,1.8)]:
    back.push_front(xy(house.to_global(Vector3(uv.x,0,uv.y))))
  var leaving:=await walk_points(back)
  var result:Dictionary={"address":row.address,"visitors":row.resident_count,"gate_error_m":xy(gate).distance_to(gate_est),"go":going,"return":leaving}
  print("DEH_HOME_PASS ",JSON.stringify(result));stats.append(result)
  check(going.passed==route.size() and leaving.passed==back.size() and going.grounded>=going.ticks*.95 and leaving.grounded>=leaving.ticks*.95 and maxf(going.worst_step,leaving.worst_step)<.36,"visitor crosses actual gate and house entrance both ways")
 controls.move_vector=Vector2.ZERO
 var far:=Vector3.ZERO;far.y=world.visit_floor_at(0.,0.)+.15;place(far);await ticks(120)
 check(stage.active.is_empty() and stage.requested.is_empty() and stage.dormant.is_empty(),"all extra art and physics retire away from neighborhood")
 check(members_seen.size()==26,"26 canonical data links; no actors spawned by housing")
 check(seen.size()==6 and stage.errors.is_empty(),"six distinct addresses and no failed scene loads")
 check(stage.get_child_count()==0 and stage.loads==stage.drops and stage.loads<=18 and stage.peak<=6,"no duplicated house instances, leaked physics or repeated streaming churn")
 print("DEHBALAND_NATIVE_HOMES ",JSON.stringify({"records":stats,"loads":stage.loads,"peak_near":stage.peak,"drops":stage.drops,"errors":stage.errors,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(15);quit(1 if failures else 0)
