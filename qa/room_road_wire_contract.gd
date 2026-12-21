extends SceneTree
## Small deterministic companion to the live two-process distant-drive test.
## Old-capability rooms, ordinary packet loss/reordering and fractional stations.
const Link:=preload("res://game/yozgand/district_room_road_wire.gd")
class Lane extends RefCounted:
	var limit_m:=7199.23
class MapRoutes extends RefCounted:
	var ready:=true
	var outbound:=Lane.new()
	var inbound:=Lane.new()
class LocalTraffic extends Node:
	var route:=MapRoutes.new()
	var count:=0
	var last_rows:Array=[]
	func _valid_id(id:int,dir:int)->bool:return id in [3,34] and dir==int(id==34)
	func apply_road_frame(rows:Array)->void:count+=1;last_rows=rows
	func _clear()->void:last_rows=[]
class Session extends Node:
	var role:="guest"
	var linked:=true
	func _has_host_link()->bool:return linked
class Wire extends RefCounted:
	var lan:=Session.new()
	var capability:=64
	func features()->int:return capability
var checks:=0
var failures:=0
func check(ok:bool,reason:String)->void:
	checks+=1
	if not ok:failures+=1;print("FAIL ",reason)
func _initialize()->void:run.call_deferred()
func run()->void:
	var link:=Link.new();var traffic:=LocalTraffic.new();root.add_child(traffic)
	var w:=Wire.new();root.add_child(w.lan);link.room=traffic
	var a:=[3,0,1234.46,7.123];var b:=[34,1,7199.23,0.]
	var both:=Link.pack([a,b],65535)
	check(both.size()==26,"two cars are bounded to 26 bytes")
	check(Link.pack([a],0).size()==17 and Link.pack([],0).size()==8,"single and empty byte counts")
	check(Link.pack([a,b,a],1).is_empty(),"only two nearby trips in one frame")
	link.apply(w,1,both,1000)
	check(traffic.count==1 and traffic.last_rows.size()==2,"negotiated guest consumes two real route records")
	check(traffic.last_rows[0][0]==3 and traffic.last_rows[0][1]==0 and absf(traffic.last_rows[0][2]-a[2])<=.063 and absf(traffic.last_rows[0][3]-a[3])<.001,"motion and trip/direction are retained at advertised precision")
	check(absf(traffic.last_rows[1][2]-b[2])<=.063,"endpoint quantization preserves legal terminal")
	link.apply(w,1,both,1005);check(traffic.count==1,"duplicate sequence cannot update position")
	link.apply(w,1,Link.pack([a],65534),1010);check(traffic.count==1,"later-arriving old sequence has no effect")
	link.apply(w,1,Link.pack([b],0),1015);check(traffic.count==2 and traffic.last_rows[0][0]==34,"sequence counter wraps without losing a car")
	w.capability=0;link.apply(w,1,Link.pack([a],1),1020);check(traffic.count==2,"mixed older room does not display unsupported commuter data")
	w.capability=64;w.lan.linked=false;link.apply(w,1,Link.pack([a],1),1030);check(traffic.count==2,"not a linked guest session")
	w.lan.linked=true;w.lan.role="host";link.apply(w,1,Link.pack([a],1),1035);check(traffic.count==2,"authority never consumes a display frame")
	w.lan.role="guest";link.apply(w,3,Link.pack([a],1),1040);check(traffic.count==2,"other visitor is not the road owner")
	link.apply(w,1,Link.pack([],1),1045);check(traffic.count==3 and traffic.last_rows.is_empty(),"explicit interest exit clears former proxy")
	link.clear();await process_frame;await process_frame
	check(not is_instance_valid(traffic) and link.sent==0 and link.received==0 and link.last_ms<0,"teardown drops former room and sequence")
	w.lan.free()
	print("ROOM_ROAD_WIRE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
