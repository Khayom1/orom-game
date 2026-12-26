extends SceneTree
## Direct production claim, manifest retry and shared-clock return-policy checks.
const Service=preload("res://game/yozgand/school_taxi_service.gd")
const Bus=preload("res://game/yozgand/school_minibus_service.gd")
const Book=preload("res://game/yozgand/school_taxi_register.gd")
const Calendar=preload("res://game/people/district_schedule.gd")
const Data=preload("res://game/people/roster.json")
class Empty extends RefCounted:
 var trip:Dictionary={}
class DistrictStub extends Node3D:
 var rows:Dictionary={}
 var taxi_claims:Dictionary={}
 var walkers:Dictionary={}
 var passage:=Empty.new()
 func room_for(_id:String)->Node3D:return null
class TrackStub extends RefCounted:
 var market:=500.
 func point(station:float)->Vector3:return Vector3(station,0.,0.)
 func service_station(_home:bool,fraction:float)->float:return market*fraction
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
 # A cold midnight start must not claim ten adults or create invisible trips.
 ck(not Service.service_window(0.) and not Service.service_window(339.) and Service.service_window(340.) and Service.service_window(1150.) and not Service.service_window(1151.) and Service.service_window(1780.),"real shared-clock shift boundaries span midnight")
 svc._open(0.)
 ck(svc.units.is_empty() and svc.owned_claims.is_empty() and not svc.ranks_ready,"midnight cold start leaves drivers in ordinary life")
 svc.tracks=[TrackStub.new(),TrackStub.new()]
 var probe:=TaxiProbe.new();root.add_child(probe);probe.set_physics_process(false);probe.d=d;probe.tracks=svc.tracks
 probe._open(340.)
 ck(probe.ranks_ready and probe.units.size()==10 and probe.owned_claims.size()==10,"dawn creates exactly ten logical taxis and own driver leases")
 probe.offboard.append({"state":"visit"})
 ck(not probe._try_close_shift(Vector3(900.,0.,0.)),"late actual visitor prevents service closure")
 probe.offboard.clear()
 ck(not probe._try_close_shift(Vector3.ZERO),"nearby cab prevents visible night disappearance")
 var foreign_id:=String(Book.DRIVERS[0])
 probe._cease(foreign_id);d.taxi_claims[foreign_id]=true
 ck(not probe._departure_ready(probe.units[0],1200.,true),"cab without its own driver cannot dispatch")
 ck(probe._try_close_shift(Vector3(900.,0.,0.)) and not probe.ranks_ready and probe.units.is_empty(),"empty offscreen service closes without claiming a depot building")
 ck(d.taxi_claims.has(foreign_id) and probe.owned_claims.is_empty(),"closing releases only owned driver leases")
 d.taxi_claims.clear()
 probe._open(1780.)
 ck(probe.ranks_ready and probe.units.size()==10,"next morning reopens ten original identities")
 probe._try_close_shift(Vector3(900.,0.,0.))
 var p:=TaxiProbe.new();root.add_child(p);p.set_physics_process(false);p.d=d
 p.tracks=[RefCounted.new(),RefCounted.new()]
 var day_manifest:Array=Book.manifest(d.rows,0)
 for day in 2:
  for driver:String in Book.DRIVERS:
   for minute:int in [0,339,340,1150,1151,1210]:
    var expected:="taxi_service" if minute>=340 and minute<=1150 else ("sleep" if minute<385 or minute>=1210 else "indoors")
    ck(Calendar.at(d.rows[driver],day*1440+minute).activity==expected,"named driver follows shared work/rest window")
 for day in 7:
  var scheduled:Array=Book.manifest(d.rows,day)
  var named:Array=scheduled[0]+scheduled[1]
  ck(not "family_02_n01" in named and not "p021_n02" in named and not "p021_n01" in named,"shopper only boards at real calendar time")
  if day<5:ck("p019_n01" in named,"scheduled marketplace worker kept in weekday manifest")
  else:ck(named.is_empty(),"weekend does not fabricate a fixed dawn rider")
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
