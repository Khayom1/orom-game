extends "res://qa/yozgand_world_physics_stress.gd"
const Register=preload("res://game/yozgand/school_taxi_register.gd")
func run()->void:
 if not check(await mount_solo(),"title to production Solo"):quit(1);return
 var service=world.find_child("SchoolMarketTaxis",true,false)
 if not check(is_instance_valid(service),"service mounted in normal game"):quit(1);return
 for i in 330:
  if service.units.size()==10:break
  await physics_frame
 if not check(service.units.size()==10,"ten inter-settlement taxis"):quit(1);return
 var bench=service.units[0].track;var second=service.units[1].track
 var eye:Vector3=bench.home_origin+Vector3(-5.,.25,14.)
 place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z))
 actor.yaw=PI;actor.pivot.rotation.y=PI
 print("SCHOOL_STAND ",bench.home_origin," / ",second.home_origin," market ",bench.market,": ",world.panj.to_local(bench.town_origin)," second ",world.panj.to_local(second.town_origin))
 check(bench.home_origin.distance_to(second.home_origin)>7.5,"waiting sedans have over three metres bumper spacing")
 check(bench.market>6200. and bench.limit_m>13000.,"outbound and return span actual district trunk")
 check(bench.pose(bench.limit_m).origin.distance_to(bench.home_origin)<.12,"continuous driveable return to same Yozgand stand")
 var groups=Register.manifest(service.d.rows,0);var union=groups[0]+groups[1]
 check(groups[0].size()==4 and groups[1].size()==3 and union.size()==7,"overflow uses second sedan; four passenger seats plus one driver")
 var all_real:=true
 for id in union:all_real=all_real and service.d.rows.has(id) and not Register.Ownership.owns_car(id) and (Register.PURPOSES[id]!="school" or service.d.rows[id].school=="panj_town_existing")
 check(all_real,"real existing non-car-owning workers, buyers and genuine Panj pupils")
 var spawned=[false,false];var phases:={}
 for t in 4900:
  # Keep full native collisions and accelerations in a bounded long-run test;
  # the explicit 3x replay is not a device frame-time or thermal benchmark.
  if t==210:Engine.time_scale=3.
  if t%110==0:
   for u in service.units:
    if u.car and u.n<2:spawned[u.n]=true
    phases[str(u.n)+u.phase]=true
   if t==0 or t%1800==0:
    for u in service.units:
     var riderdiag:Array=[]
     for r in u.riders:riderdiag.append([r.id,r.phase,r.leg,r.arrived,r.position])
     print("TICK ",t," ",u.n," ",u.phase," ",snappedf(u.s,.1)," ",u.car!=null," ",riderdiag)
  await physics_frame
  if service.units[0].s>9. and service.units[0].phase=="outbound":break
 check(spawned[0] and spawned[1],"queued taxis are real streamed collision bodies")
 check(service.boardings>0,"real residents reached curb and boarded")
 check(service.units[0].s>7. or service.units[1].s>7.,"occupied production taxi drove away")
 print("SUMMARY ",service.boardings," ",phases," ",spawned)
 Engine.time_scale=1.;game.return_to_menu();await ticks(12);quit(int(failures>0))
