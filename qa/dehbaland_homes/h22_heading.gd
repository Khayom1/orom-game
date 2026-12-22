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
func local_xz(h:Node3D)->Vector2:
 var v:=h.to_local(actor.global_position);return Vector2(v.x,v.z)
func step_stick(h:Node3D,axis:Vector2,frames:int)->Dictionary:
 send_finger(true)
 var fd:=h.global_transform.basis*Vector3(axis.x,0,axis.y);fd.y=0
 actor.yaw=atan2(-fd.x,-fd.z)
 steer(Vector2.UP)
 var start:=actor.global_position;var old:=start;var peak:=0.;var deep:=0;var gr:=0;var floor_y:=start.y;var maxy:=0.;var contact:={}
 for i in frames:
  await physics_frame
  var here:=actor.global_position;peak=maxf(peak,here.distance_to(old));old=here;gr+=int(actor.is_on_floor());maxy=maxf(maxy,abs(here.y-floor_y))
  if actor.is_on_wall():
   for n in actor.get_slide_collision_count():
    var sc:=actor.get_slide_collision(n)
    if sc.get_normal().y>.5:continue
    var o=sc.get_collider()
    if o and o is CollisionObject3D:
     var sh=o.shape_owner_get_owner(o.shape_find_owner(sc.get_collider_shape_index()))
     contact[str(sh.name) if sh else str(o.name)]=true
 send_finger(false)
 return {"start":str(h.to_local(start)),"stop":str(h.to_local(actor.global_position)),"travel":actor.global_position.distance_to(start),"max_step":peak,"grounded":gr,"frames":frames,"max_dy":maxy,"walls":contact.keys()}
func run()->void:
 if not check(await mount_solo(),"real touch Solo"):quit(1);return
 var stage=world.get_node("DehbalandHouseholds")
 var row:Dictionary=SITES.data.sites.back();var road:=xv(row.road_edge_xz);var gate_est:=xv(row.gate_xz);var ahead:=road.direction_to(gate_est);var start:=road-ahead*.4
 place(Vector3(start.x,world.visit_floor_at(start.x,start.y)+.13,start.y));await ticks(30)
 for i in 1200:
  if stage.active.has(146):break
  await physics_frame
 if not check(stage.active.has(146),"H22 streaming"):quit(3);return
 var h:Node3D=stage.active[146].get_node("NativeHome")
 var gate:=xy(h.get_node(row.anchors.gate).global_position);var door:=xy(h.get_node(row.anchors.front).global_position)
 var inward:=xy(h.global_position).direction_to(door)*-1.
 var route:=[gate,gate+ahead*1.2,door-inward*1.25,door,door+inward*1.15,xy(h.to_global(Vector3(0,0,-3))),xy(h.to_global(Vector3(0,0,0))),xy(h.to_global(Vector3(0,0,3.9)))]
 var entry:=await walk_points(route)
 if not check(entry.passed==route.size(),"on foot at reported H22 hall"):print("ENTRY ",entry);quit(5);return
 var zlist:=[3.90,3.78,3.60,3.90,3.78,3.60]
 var dirs:=[1.,1.,1.,-1.,-1.,-1.]
 var results:=[]
 for n in zlist.size():
  # Each round starts at center of existing hall, using actual movement; recovery is steering back into the opening, not relocation.
  var targetz:float=zlist[n];var side:float=dirs[n]
  var settle:=await walk_points([xy(h.to_global(Vector3(0,0,targetz)))])
  if not check(settle.passed==1,"walk to test start"):break
  send_finger(false);await ticks(12)
  var actual:=local_xz(h)
  var direct:=await step_stick(h,Vector2(side*.969,.246),120)
  await ticks(8)
  var endx:=local_xz(h).x
  if "--stock-heading" not in OS.get_cmdline_user_args():check(side*endx>=1.55,"complete walking clearance beyond the far jamb")
  var reversed:=await step_stick(h,Vector2(-side,0),12)
  var from:=local_xz(h);var routeback:=[]
  if abs(from.x)>.62:routeback.append(xy(h.to_global(Vector3(from.x,0,3.2))))
  routeback.append(xy(h.to_global(Vector3(0,0,3.2))))
  var recovered:=await walk_points(routeback);await ticks(8)
  var record:={"z":targetz,"side":side,"start_xz":str(actual),"achieved_x":endx,"direct":direct,"reverse":reversed,"recenter":recovered};print("H22_PORTAL ",JSON.stringify(record));results.append(record)
  if not check(recovered.passed==routeback.size(),"user can steer into open hall without reset"):break
 var exitroute:=[xy(h.to_global(Vector3(0,0,0))),xy(h.to_global(Vector3(0,0,-3))),door,door-inward*1.25,gate+ahead*1.2,gate,start]
 var leave:=await walk_points(exitroute);check(leave.passed==exitroute.size(),"continuous on-foot return to street")
 print("H22_FINAL ",JSON.stringify({"passed":checks-failures,"checks":checks,"exit":leave,"samples":results.size()}))
 quit(1 if failures else 0)
