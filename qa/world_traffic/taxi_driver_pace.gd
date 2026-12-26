extends "res://qa/world_traffic/intertown_taxi_service_regression.gd"
## Stock Solo world, exact authored regional taxi track and live native hulls.
## Only the QA observer and fixture initial stations are placed; all moving
## bodies use the production Car.mount/tick acceleration, brake and hull scans.
const TrafficCar=preload("res://game/yozgand/regional_traffic_car.gd")
const TaxiTrack=preload("res://game/yozgand/school_taxi_track.gd")
func closest_station(track:RefCounted,q:Vector3,from:float,to:float)->float:
 var near_s:=from;var best:=INF
 for i in range(track.data.pts.size()):
  var s:float=track.data.dist[i]
  if s<from or s>to:continue
  var d:float=track.data.pts[i].slide(Vector3.UP).distance_squared_to(q.slide(Vector3.UP))
  if d<best:best=d;near_s=s
 return near_s
func fixture(track:RefCounted,s:float,style:int,id:int)->RefCounted:
 var car:=TrafficCar.new()
 var row:Dictionary={"id":id,"depart":0,"direction":0,"station":s}
 var spec:Dictionary={"model":"opel_astra_g","tint":"cabd9a","stripe":"715936","label":"ТАКСӢ","role":&"regional_school_taxi","driver_model":0,"taxi_driver_style":style}
 return car if car.mount(svc.reg,row,track,spec) else null
func run()->void:
 if not check(await mount_solo(),"stock title to Solo"):quit(1);return
 svc=world.find_child("SchoolMarketTaxis",true,false)
 for i in 600:
  if svc.units.size()==10:break
  await physics_frame
 if not check(svc.units.size()==10,"ten named taxi drivers present"):quit(1);return
 var tr:RefCounted=svc.tracks[0]
 var peaks:=PackedFloat32Array();peaks.resize(10)
 var troughs:=PackedFloat32Array();troughs.resize(10);troughs.fill(100.)
 var longest:=0.;var start:=0.;var run_start:=-1.
 var count:=0;var good:=true
 for s in range(0,int(tr.limit_m),10):
  var base:float=tr.cap(s)
  for j in 10:
   var v:float=tr.taxi_speed_limit(s,j)
   good=good and v>0. and v<=25.001
   if base<9.:good=good and v<=base+.001
   if base>=11.64:
    peaks[j]=maxf(peaks[j],v*3.6);troughs[j]=minf(troughs[j],v*3.6)
  var point:Vector3=tr.point(s)
  # Keep the physical paired test in the continuously supported native
  # village grid; the separate end-to-end road audit streams remote tiles.
  if s<tr.market and absf(point.x)<850. and absf(point.z)<850. and base>=11.64 and tr.taxi_speed_limit(s,3)>21.5:
   if run_start<0.:run_start=s
   if s-run_start>longest:longest=s-run_start;start=run_start
  else:run_start=-1.
  count+=1
 print("PACE_PROFILE peaks_kph=",peaks," troughs=",troughs," samples=",count," long_fast_segment=",longest," start=",start)
 check(good and count>1000,"ten bounded profiles respect village/terminal caps over exact district route")
 check(peaks[0]>=60. and peaks[0]<=70. and peaks[3]>=80. and peaks[3]<=90.001,"both ordinary 60–70 and faster 80–90 targets actually occur on open trunk")
 check(absf(TaxiTrack.driver_cruise_kph(3,0.)-TaxiTrack.driver_cruise_kph(3,300.))>.5,"same driver changes pace gradually with station")
 if not check(longest>240.,"mapped continuous straight supports a physical high-speed encounter"):quit(1);return
 # Set up two opposing fixtures on the real road, not a synthetic strip.
 # Observer is carried along for road streaming; NPC positions are never
 # modified after normal mount. Existing game traffic is paused only for
 # this isolated native physics regression.
 svc.set_physics_process(false)
 for u:Dictionary in svc.units:
  if u.car:u.car.release();u.car=null
 svc.reg.set_physics_process(false)
 for c in svc.reg.live.values():c.release()
 svc.reg.live.clear()
 var local:Node=svc.reg.get_node_or_null("LocalRoadTraffic")
 if is_instance_valid(local):
  local.set_physics_process(false)
  for c in local.live.values():c.release()
  local.live.clear()
 var s0:=start+20.
 var s1:=s0+minf(440.,longest-40.)
 var q:Vector3=tr.point(s1)
 var b_s:=closest_station(tr,q,tr.market,tr.limit_m)
 var mid:Vector3=tr.point((s0+s1)*.5)
 var side:Vector3=tr.pose((s0+s1)*.5).basis.x
 place(Vector3(mid.x+side.x*8.,world.visit_floor_at(mid.x+side.x*8.,mid.z+side.z*8.)+.08,mid.z+side.z*8.))
 await ticks(35)
 var a:=fixture(tr,s0,3,990101)
 var b:=fixture(tr,b_s,0,990102)
 if not check(a!=null and b!=null,"opposed cars mount stock collision support on both lanes"):
  if a:a.release()
  if b:b.release()
  quit(1);return
 var a_id:int=a.body.get_instance_id();var b_id:int=b.body.get_instance_id()
 var a0:float=a.s;var b0:float=b.s;var peak_a:=0.;var peak_b:=0.;var near_gap:=INF
 var passed:=false;var collided:=false;var max_step:=0.
 var qbox:=BoxShape3D.new();qbox.size=Vector3(1.73,1.29,4.14)
 var query:=PhysicsShapeQueryParameters3D.new();query.shape=qbox;query.collision_mask=16;query.exclude=[a.body.get_rid()]
 for t in 2400:
  await physics_frame
  var pa:Vector3=a.body.global_position;var pb:Vector3=b.body.global_position
  a.tick(1./60.);b.tick(1./60.)
  max_step=maxf(max_step,maxf(a.body.global_position.distance_to(pa),b.body.global_position.distance_to(pb)))
  peak_a=maxf(peak_a,a.speed*3.6);peak_b=maxf(peak_b,b.speed*3.6)
  var delta:Vector3=b.body.global_position-a.body.global_position
  if absf(delta.dot(-a.body.global_basis.z))<2.:
   near_gap=minf(near_gap,delta.slide(Vector3.UP).length())
  query.transform=Transform3D(a.body.global_basis,a.body.global_transform*Vector3(0,.83,0))
  for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query,5):
   if hit.collider==b.body:collided=true
  if delta.dot(-a.body.global_basis.z)<-8.:passed=true
  if t%25==0:
   var at:Vector3=(a.body.global_position+b.body.global_position)*.5
   var edge:Vector3=a.body.global_basis.x*9.
   place(Vector3(at.x+edge.x,world.visit_floor_at(at.x+edge.x,at.z+edge.z)+.08,at.z+edge.z))
  if passed and a.s-a0>maxf(90.,(s1-s0)*.51) and b.s-b0>70.:break
 print("LIVE_OPPOSED fast_kph=",peak_a," slow_kph=",peak_b," center_gap=",near_gap," passed=",passed," collision=",collided," move=",a.s-a0,"/",b.s-b0," peak_step=",max_step)
 check(passed and not collided and near_gap>2.5 and a.body.get_instance_id()==a_id and b.body.get_instance_id()==b_id,"two actual cars pass in opposite lanes without contact or body replacement")
 check(peak_a>=70. and peak_b>=50. and peak_a>peak_b+7. and max_step<.5,"actual native acceleration yields different observed speeds with bounded motion")
 a.release();b.release();await ticks(4)
 # Same lane, different desired speeds. The faster follower must adapt
 # to the actual occupied road instead of treating its preference as speed.
 var rear_start:=start+55.
 var lead_start:=rear_start+56.
 var start_p:Vector3=tr.point((rear_start+lead_start)*.5)
 var start_side:Vector3=tr.pose(rear_start).basis.x*8.
 place(Vector3(start_p.x+start_side.x,world.visit_floor_at(start_p.x+start_side.x,start_p.z+start_side.z)+.08,start_p.z+start_side.z));await ticks(30)
 var follower:=fixture(tr,rear_start,3,990103)
 var leader:=fixture(tr,lead_start,0,990104)
 if not check(follower!=null and leader!=null,"two live same-direction taxis mount with safe initial gap"):
  if follower:follower.release()
  if leader:leader.release()
  quit(1);return
 var min_gap:=INF;var ahead:=true;var adapted:=false;var max_follow:=0.
 var before:float=follower.s
 for t in 1500:
  await physics_frame
  leader.tick(1./60.);follower.tick(1./60.)
  var gap:float=leader.s-follower.s
  min_gap=minf(min_gap,gap);ahead=ahead and gap>0.
  max_follow=maxf(max_follow,follower.speed)
  if t>300 and gap<56.5 and leader.speed>10. and absf(follower.speed-leader.speed)<2. and follower.speed<tr.taxi_speed_limit(follower.s,3)-2.:adapted=true
  if t%25==0:
   var at:Vector3=(leader.body.global_position+follower.body.global_position)*.5
   var off:Vector3=follower.body.global_basis.x*8.
   place(Vector3(at.x+off.x,world.visit_floor_at(at.x+off.x,at.z+off.z)+.08,at.z+off.z))
  if adapted and t>800:break
 print("LIVE_FOLLOW gap=",min_gap," adapted=",adapted," progress=",follower.s-before," peak_kph=",max_follow*3.6)
 check(ahead and min_gap>4.9 and adapted and follower.s-before>100.,"faster taxi adapts to slower leader and preserves a physical bumper gap")
 follower.release();leader.release();game.return_to_menu();await ticks(8)
 print("TAXI_DRIVER_PACE ",checks-failures,"/",checks);quit(int(failures>0))
