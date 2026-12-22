extends "res://qa/yozgand_world_physics_stress.gd"
## Verify that the same route geometry serves the new day trips and none
## replace a pre-existing journey or change the existing Friends timetable.
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")
func run()->void:
 if not check(await mount_solo(),"regular title button opens Solo"):quit(1);return
 var local:Node=world.find_child("LocalRoadTraffic",true,false)
 var reg:Node=world.find_child("RegionalRoadTraffic",true,false)
 for i in 1000:
  if reg.route.ready and local.routes_ready():break
  await physics_frame
 var distinct:Dictionary={};var per:={"panj":0,"village":0};var companions:=0
 var shared:=true
 for id:int in local.registry:
  var item:Dictionary=local.registry[id];var t:RefCounted=item.track
  distinct[t.get_instance_id()]=true;per[item.zone]+=1
  if id==int(item.primary):continue
  companions+=1
  shared=shared and t==local.registry[item.primary].track and t.limit_m>=650.
  var cycle:float=t.seconds+(0. if t.loop else 30.+float(int(item.primary)%23))
  var separation:float=fposmod((local._timeline[id].s-local._timeline[item.primary].s)/t.cruise,cycle)
  shared=shared and is_equal_approx(separation,.5*cycle)
 check(distinct.size()==26 and per=={"panj":18,"village":19} and companions==11 and shared,"11 additional drivers share existing long lanes with half-cycle staggering")
 var days:Dictionary={};var originals:Dictionary={};var departures:Dictionary={}; var good:=true
 for minute in range(-10,3060,7):
  var base:Array=Times.candidates(minute,reg.route)
  var mixed:Array=Times.candidates(minute,reg.route,{},true)
  var ids:Dictionary={}
  for r:Dictionary in mixed:
   if ids.has(r.id):good=false
   ids[r.id]=r
   var signature:=[r.direction,r.depart]
   if departures.has(r.id) and signature!=departures[r.id]:good=false
   departures[r.id]=signature
   if not days.has(floori(float(r.depart)/1440)):days[floori(float(r.depart)/1440)]={}
   days[floori(float(r.depart)/1440)][r.id]=true
  for r:Dictionary in base:
   if r.depart>=0 and r.depart<1440:originals[r.id]=true
   if not ids.has(r.id) or r!=ids[r.id]:good=false
 check(good and originals.size()==31 and days[0].size()==47 and days[1].size()==47,"31 original daily departures unchanged, plus 16 Solo trips/day; unique IDs across midnight")
 var closest:=1440
 for dir in 2:
  var times:Array=[]
  for r:Array in departures.values():
   if r[0]==dir and r[1]>=0 and r[1]<1440:times.append(r[1])
  times.sort()
  for i in range(1,times.size()):closest=mini(closest,int(times[i]-times[i-1]))
 check(closest==28,"same-direction starts separated by at least 28 game minutes")
 print("STAGGERED_TIMETABLE ",{"unique_routes":distinct.size(),"local_trips":per,"base_road":originals.size(),"solo_road":days[0].size(),"min_gap":closest}," ",checks-failures,"/",checks)
 game.return_to_menu();await ticks(10);quit(int(failures>0))
