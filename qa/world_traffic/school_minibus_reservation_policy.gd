extends SceneTree
## Isolated policy test, not world/physics evidence. Uses actual production
## minibus controller methods and real roster IDs. Native route/clock/seat
## evidence is tested separately on stock Solo.
const Bus=preload("res://game/yozgand/school_minibus_service.gd")
const Book=preload("res://game/yozgand/school_taxi_register.gd")
class EmptyLane extends RefCounted:
 var trip:Dictionary={}
 var trips:Dictionary={}
 var seated:Dictionary={}
 var live:Dictionary={}
class DistrictStub extends Node3D:
 var taxi_claims:Dictionary={}
 var passage:=EmptyLane.new()
 var village_motion:=EmptyLane.new()
 var home_life:=EmptyLane.new()
 var street:=EmptyLane.new()
 func room_for(_id:String)->Node3D:return null
var failures:=0
var checks:=0
func _initialize():run.call_deferred()
func ck(ok:bool,name:String)->void:
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",name)
func run()->void:
 var d:=DistrictStub.new();root.add_child(d)
 var s:=Bus.new();root.add_child(s);s.set_physics_process(false);s.d=d
 s.track=RefCounted.new();s.profile={"loaded":true};s.current_minute=345.
 var selected:Array=Book.MINIBUS_PUPILS.duplicate();selected.append(Book.MINIBUS_DRIVER)
 for id:String in selected:ck(s.claims_resident(id),"ordinary 05:45 manifest reserves "+id)
 ck(not s.claims_resident("navruz"),"unrelated resident not reserved")
 s.current_minute=339.
 for id:String in selected:ck(not s.claims_resident(id),"before reservation interval")
 s.current_minute=5.*1440.+345.
 for id:String in selected:ck(not s.claims_resident(id),"weekend no school reservation")
 s.current_minute=345.;d.taxi_claims[Book.MINIBUS_DRIVER]=true
 for id:String in selected:ck(not s.claims_resident(id),"driver busy, sedan fallback not excluded")
 d.taxi_claims.clear();s.day=0
 for id:String in selected:ck(not s.claims_resident(id),"expired or completed run not permanently excluded")
 s.phase="home_pickup"
 for id:String in Book.MINIBUS_PUPILS:ck(s.claims_resident(id),"real pickup reserves selected child")
 s.phase="class_wait";s.riders[Book.MINIBUS_PUPILS[0]]={"r":null}
 ck(s.claims_resident(Book.MINIBUS_PUPILS[0]),"actual attendance/return ledger retains lease")
 ck(not s.claims_resident(Book.MINIBUS_PUPILS[1]),"unassigned child fallback remains available")
 s.riders.clear();s.phase="idle";s.day=-1;s.profile={}
 for id:String in selected:ck(not s.claims_resident(id),"missing actual vehicle source no reservation")
 print("SCHOOL_MINIBUS_RESERVATIONS ",checks-failures,"/",checks)
 quit(int(failures>0))
