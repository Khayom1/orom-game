extends SceneTree
## Direct production claim, manifest retry and shared-clock return-policy checks.
const Service=preload("res://game/yozgand/school_taxi_service.gd")
const Bus=preload("res://game/yozgand/school_minibus_service.gd")
const Book=preload("res://game/yozgand/school_taxi_register.gd")
const Data=preload("res://game/people/roster.json")
class Empty extends RefCounted:
 var trip:Dictionary={}
class DistrictStub extends Node3D:
 var rows:Dictionary={}
 var taxi_claims:Dictionary={}
 var walkers:Dictionary={}
 var passage:=Empty.new()
 func room_for(_id:String)->Node3D:return null
class RiderStub extends RefCounted:
 var slot:=0
 var id:=""
class TaxiProbe extends "res://game/yozgand/school_taxi_service.gd":
 var blocked:Dictionary={}
 var calls:Dictionary={}
 func _eligible(_id:String)->bool:return false
 func _new(id:String,_track:RefCounted,_home:bool,_bay:int,slot:int)->Variant:
  calls[id]=int(calls.get(id,0))+1
  if blocked.has(id):return null
  var r:=RiderStub.new();r.id=id;r.slot=slot;return r
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,what:String)->void:
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",what)
func run()->void:
 var d:=DistrictStub.new();root.add_child(d)
 for row:Dictionary in Data.data:d.rows[row.id]=row
 var svc:=Service.new();root.add_child(svc);svc.set_physics_process(false);svc.d=d
 var id:String=Book.DRIVERS[0]
 d.taxi_claims[id]=true
 ck(not svc._ensure_lease(id),"foreign lease cannot create duplicate driver")
 svc._cease(id);ck(d.taxi_claims.has(id),"foreign lease cannot be forcibly released")
 d.taxi_claims.clear()
 ck(svc._ensure_lease(id) and svc._ensure_lease(id),"owned lease is idempotent")
 svc._cease(id);ck(not d.taxi_claims.has(id),"owned release clears only owned claim")
 var p:=TaxiProbe.new();root.add_child(p);p.set_physics_process(false);p.d=d
 p.tracks=[RefCounted.new(),RefCounted.new()]
 var day_manifest:Array=Book.manifest(d.rows,0)
 var blocked_id:String=day_manifest[0][0]
 p.blocked[blocked_id]=true
 p._demand(350.)
 ck(not p.used_on.has(blocked_id),"blocked manifest passenger stays pending")
 var others:=p.offboard.size()
 p.blocked.clear();p._demand(351.)
 ck(p.used_on.get(blocked_id,-1)==0 and p.offboard.size()==others+1,"same-day retry queues exact pending rider")
 var total:=p.offboard.size();p._demand(352.)
 ck(total==p.offboard.size(),"same rider not queued twice")
 var seen:Dictionary={}
 for e:Dictionary in p.offboard:
  var key:=str(e.bay)+":"+str(e.r.slot)
  ck(not seen.has(key),"queue berth not double-booked");seen[key]=true
 var q:=TaxiProbe.new();root.add_child(q);q.set_physics_process(false);q.d=d;q.tracks=p.tracks
 for row:Array in day_manifest:
  for person:String in row:q.blocked[person]=true
 q._demand(345.);q.blocked.clear();q._demand(450.)
 for row:Array in day_manifest:
  for person:String in row:
   if Book.purpose(person)=="school":ck(not q.used_on.has(person),"late school passenger is not fabricated")
 ck(is_equal_approx(Bus._return_ready_time(0,465.),765.),"five game hours from 07:45 is 12:45")
 ck(is_equal_approx(Bus._return_ready_time(1,1440.+480.),2220.),"next day uses absolute shared game clock")
 ck(is_equal_approx(Bus._return_ready_time(0,410.),746.),"never collects before school dismissal")
 var planned:=0
 var people:Dictionary={}
 for day in 7:
  for m in range(340,1151,15):
   for row:Dictionary in Data.data:
    var duty:=Service.scheduled_trip(row,day*1440+m,true)
    if duty.is_empty():continue
    if Book.purpose(row.id)=="shopping":
     ck(duty.purpose=="shopping" and duty.destination_site=="panj_bazaar" and duty.phase=="outbound","market admission comes from mapped family calendar")
     planned+=1;people[row.id]=true
 ck(planned>0 and people.size()>1,"week of actual family schedules supplies non-fabricated taxi demand")
 print("CALENDAR_TAXI_SHOPPERS ",people.size()," observed due time samples=",planned)
 print("TAXI_REAL_DEMAND_POLICY ",checks-failures,"/",checks)
 quit(int(failures>0))
