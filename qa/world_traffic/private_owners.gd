extends "res://qa/yozgand_world_physics_stress.gd"
const Own:=preload("res://game/people/private_car_owners.gd")
func stage(p:Vector3,away:Vector3)->void:
 place(Vector3(p.x,world.visit_floor_at(p.x,p.z)+.08,p.z))
 actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
func run()->void:
 if not check(await mount_solo(),"title to Solo"):quit(1);return
 var mgr:Node=world.find_child("LocalRoadTraffic",true,false)
 for i in 1200:
  if mgr and mgr.routes_ready():break
  await physics_frame
 if not check(is_instance_valid(mgr) and mgr.routes_ready(),"production road registry ready"):quit(1);return
 var civil:=mgr.parent_road.get_node_or_null("SchoolMarketTaxis") as Node
 if not check(is_instance_valid(civil) and is_instance_valid(civil.d),"single resident claims available"):quit(1);return
 for oid:int in range(Own.BASE,Own.BASE+4):
  var r:Dictionary=mgr.registry[oid];var id:String=r.owner;var tr:RefCounted=r.track
  check(civil.d.rows[id].category=="adult" and civil.d.rows[id].address==Own.OWNERS[id].address,"real household "+id)
  var dep:float=r.departure
  check(mgr._virtual(oid,dep-1.)<0. and absf(mgr._virtual(oid,dep+5.)-20.25)<.01 and mgr._virtual(oid,dep+tr.seconds+1.)<0.,"finite journey only, "+str(oid))
  check(Own.scheduled_duty(id,ceili(dep+3.)).activity=="journey","owner not at work/home in mid-trip")
  var shop:Vector2=tr.flat(0. if r.returning else tr.limit_m)
  check(shop.distance_to(Vector2(111.12,-123.10))<3.,"car uses real shop lane")
  var tested:=false;var distance:=0.
  for m in [17.,30.,39.,10.]:
   var sample:=float(m);var st:float=sample*tr.cruise;var p:Vector3=tr.point(st);var observer:Vector3=tr.point(minf(tr.limit_m-2.,st+44.))+Vector3(4,0,1)
   if observer.distance_to(p)<29.:continue
   mgr.clock.elapsed=180.-mgr.clock.START
   stage(Vector3(1700,0,3250),Vector3.RIGHT);await ticks(45)
   stage(observer,observer-p);await ticks(4)
   mgr.clock.elapsed=dep+sample-mgr.clock.START
   for f in 55:
    await physics_frame
    if mgr.live.has(oid):break
   if not mgr.live.has(oid):continue
   var vehicle:RefCounted=mgr.live[oid];var initial:float=vehicle.s
   await ticks(72)
   distance=vehicle.s-initial
   if distance<.8:continue
   check(vehicle.body.get_meta("private_owner","")==id and vehicle.spec.driver_id==id and civil.d.taxi_claims.has(id),"one leased owner identity "+str(oid))
   check(not civil.d.walkers.has(id) and not mgr.live.has(oid-1 if r.returning else oid+1),"no duplicate walker or car "+str(oid))
   tested=true;break
  check(tested,"native scheduled driver travelled "+str(distance)+"m on leg "+str(oid))
 check(mgr.visit.fleet.original_roster_intact(),"all four playable cars intact")
 game.return_to_menu();await ticks(6)
 print("PRIVATE_CARS ",checks-failures,"/",checks)
 quit(int(failures>0))
