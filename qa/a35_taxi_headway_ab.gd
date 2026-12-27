extends SceneTree
const Area=preload("res://game/yozgand/yozgand_real.tscn")
const Regional=preload("res://game/yozgand/regional_traffic_route.gd")
const TaxiTrack=preload("res://game/yozgand/school_taxi_track.gd")
const Book=preload("res://game/yozgand/school_taxi_register.gd")
const Car=preload("res://game/yozgand/regional_traffic_car.gd")
class RoadHost extends Node:
 var route:RefCounted
 var world:Node3D
class Meter extends RefCounted:
 var base:RefCounted
 var points:=0
 var poses:=0
 var market:float
 var limit_m:float
 func _init(source:RefCounted,market_m:float,limit:float)->void:base=source;market=market_m;limit_m=limit
 func point(s:float)->Vector3:points+=1;return base.point(s)
 func pose(s:float)->Transform3D:poses+=1;return base.pose(s)
var meters:Array[Meter]=[]
var cases:Array=[]
var checks:=0
var failures:=0
var live_car:RefCounted=Car.new()
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:
  failures+=1
  if failures<12:printerr("HEADWAY_FAIL ",label)
func old_goal(u:Dictionary,units:Array,goal:float)->float:
 var pose:Transform3D=u.track.pose(u.s)
 var forward:Vector3=-pose.basis.z
 for v:Dictionary in units:
  if v.n==u.n or v.phase!=u.phase:continue
  if v.bay==u.bay:
   if v.s>u.s and v.s-u.s<80.:goal=minf(goal,maxf(u.s,v.s-9.))
  elif not u.car:
   var other:Transform3D=v.track.pose(v.s)
   var delta:Vector3=other.origin-pose.origin
   var along:=delta.dot(forward)
   var side:=delta-forward*along
   if delta.length_squared()<80.*80. and along>.015 and side.length_squared()<3.2*3.2 and forward.dot(-other.basis.z)>.65:goal=minf(goal,maxf(u.s,u.s+along-9.))
 if not u.car:u.track.point(u.s)
 return goal
func new_goal(u:Dictionary,units:Array,goal:float)->float:
 var pos:Vector3=u.track.point(u.s) if not u.car else Vector3.ZERO
 var forward:=Vector3.ZERO;var own_pose:=false
 for v:Dictionary in units:
  if v.n==u.n or v.phase!=u.phase:continue
  if v.bay==u.bay:
   if v.s>u.s and v.s-u.s<80.:goal=minf(goal,maxf(u.s,v.s-9.))
  elif not u.car:
   var other_at:Vector3=v.track.point(v.s)
   var delta:Vector3=other_at-pos
   if not (delta.length_squared()<80.*80.):continue
   if not own_pose:forward=-u.track.pose(u.s).basis.z;own_pose=true
   var along:=delta.dot(forward)
   var side:=delta-forward*along
   if along>.015 and side.length_squared()<3.2*3.2 and forward.dot(-v.track.pose(v.s).basis.z)>.65:goal=minf(goal,maxf(u.s,u.s+along-9.))
 return goal
func reset_counts()->void:
 for m:Meter in meters:m.points=0;m.poses=0
func tally()->Vector2i:
 var a:=Vector2i.ZERO
 for m:Meter in meters:a+=Vector2i(m.points,m.poses)
 return a
func wire(source:RefCounted,market:float,limit:float)->Meter:
 var m:=Meter.new(source,market,limit);meters.append(m);return m
func unit(i:int,bay:int,s:float,phase:String,track:Meter,present:bool)->Dictionary:
 return {"n":i,"driver":Book.DRIVERS[i],"bay":bay,"s":s,"phase":phase,"track":track,"car":live_car if present else null}
func goal_for(u:Dictionary)->float:
 var terminal:float=u.track.market if u.phase=="outbound" else u.track.limit_m
 return maxf(float(u.s),terminal-22.) if u.s>terminal-75. and int(u.n)%2==0 else terminal
func actual_cases(pair:Array)->void:
 var gaps:=[0.,.014999,.015,.015001,8.9999,9.,9.0001,35.,79.9999,80.,80.0001,150.,600.]
 for frame in 240:
  var group:Array=[]
  for i in 10:
   var bay:=i%2;var t:Meter=pair[bay];var phase: String=["outbound","inbound","stand","panj_stand"][(i+frame)%4] if frame%5==0 else ("outbound" if frame%2==0 else "inbound")
   var terminal:=t.market if phase=="outbound" else t.limit_m
   var base:=terminal*float((frame*17)%97)/96.
   if frame%11==0:base=0.
   elif frame%11==1:base=t.market
   elif frame%11==2:base=t.limit_m
   elif frame%11==3:base=-12.
   elif frame%11==4:base=t.limit_m+12.
   var s:=base+float(gaps[(frame+i*3)%gaps.size()])*(-1. if i%3==0 else 1.)
   var present:=frame%6==0 or (frame%6 in [1,2] and i%3==0)
   group.append(unit(i,bay,s,phase,t,present))
  cases.append(group)
func threshold_cases()->void:
 for lateral:float in [0.,3.1999,3.2,3.2001,5.]:
  var a:=Regional.Track.new();a.append(Vector3(0,0,0),10.);a.append(Vector3(500,0,0),10.)
  var b:=Regional.Track.new();b.append(Vector3(0,0,lateral),10.);b.append(Vector3(500,0,lateral),10.)
  var m0:=wire(a,250.,a.limit_m);var m1:=wire(b,250.,b.limit_m)
  for gap:float in [-.015,.014999,.015,.015001,8.9999,9.,9.0001,79.9999,80.,80.0001]:
   for same:bool in [true,false]:
    for present:bool in [true,false]:
     var g:Array=[unit(0,0,0.,"outbound",m0,present),unit(1,0 if same else 1,gap,"outbound",m0 if same else m1,false)]
     for i in range(2,10):g.append(unit(i,i%2,0.,"stand",m0 if i%2==0 else m1,false))
     cases.append(g)
func batch(fast:bool)->Dictionary:
 reset_counts();var checksum:=0.;var start:=Time.get_ticks_usec()
 for group:Array in cases:
  for u:Dictionary in group:
   if u.phase in ["stand","panj_stand"]:continue
   var goal:=goal_for(u)
   checksum+=new_goal(u,group,goal) if fast else old_goal(u,group,goal)
 return {"usec":Time.get_ticks_usec()-start,"count":tally(),"checksum":checksum}
func run()->void:
 if Book.DRIVERS.size()!=10:quit(2);return
 var land:=Area.instantiate() as Node3D;root.add_child(land)
 for i in 3000:
  if is_instance_valid(land.corridor) and is_instance_valid(land.panj) and land.panj.prepared:break
  await process_frame
 if not is_instance_valid(land.corridor) or not is_instance_valid(land.panj):printerr("HEADWAY_ROUTE_MISSING");quit(2);return
 var host:=RoadHost.new();host.world=land;host.route=Regional.new();host.route.begin(land)
 for i in 1000:
  if host.route.ready:break
  host.route.advance()
 if not host.route.ready:printerr("HEADWAY_ROUTE_NOT_READY");host.free();quit(2);return
 var pair:Array=[]
 for bay in 2:
  var t:=TaxiTrack.new();t.build(host,bay);ck(t.limit_m>12000. and t.market>6000.,"real bay "+str(bay));pair.append(wire(t,t.market,t.limit_m))
 actual_cases(pair);threshold_cases()
 for group:Array in cases:
  ck(group.size()==10,"all identities");var ids:={}
  for u:Dictionary in group:
   ids[u.driver]=true
   ck(u.track.pose(u.s).origin==u.track.point(u.s),"pose origin exact "+str(u.s))
   if u.phase not in ["stand","panj_stand"]:
    var goal:=goal_for(u);ck(old_goal(u,group,goal)==new_goal(u,group,goal),"exact goal "+str(u.n)+" "+str(u.s))
  ck(ids.size()==10,"ten named identities")
 var warm_a:=batch(false);var warm_b:=batch(true)
 ck(warm_a.checksum==warm_b.checksum,"exact checksum");ck(warm_b.count.y<warm_a.count.y,"fewer full tangent poses")
 var a_times:Array[int]=[];var b_times:Array[int]=[]
 var differences:Array[int]=[]
 for i in 7:
  var a:Dictionary;var b:Dictionary
  if i%2==0:a=batch(false);b=batch(true)
  else:b=batch(true);a=batch(false)
  a_times.append(a.usec);b_times.append(b.usec);differences.append(a.usec-b.usec);ck(a.checksum==b.checksum,"paired exact checksum")
 a_times.sort();b_times.sort()
 print("HEADWAY_AB cases=",cases.size()," old(point,pose)=",warm_a.count," new=",warm_b.count," old_us=",a_times," new_us=",b_times," paired_delta_us=",differences," median=",a_times[3],"/",b_times[3]," checksum=",warm_a.checksum)
 host.free();land.queue_free();await process_frame;await process_frame;print("HEADWAY_FINAL ",checks-failures,"/",checks);quit(int(failures>0))
