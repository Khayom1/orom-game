extends SceneTree
## Audit every physical outing variant and a representative entire week of its
## actual household bookings. No extra game actors are created by this check.
const Homes:=preload("res://game/people/facade_home_life.gd")
const Walks:=preload("res://game/people/neighborhood_walks.gd")
const Cars:=preload("res://game/people/private_car_owners.gd")
var n:=0
var bad:=0
func ck(ok:bool,why:String)->void:
	n+=1
	if not ok:
		bad+=1
		if bad<11:printerr("STREET_INVALID ",why)
func overlaps(e:Dictionary,b:int,f:int)->bool:return int(e.begin)<f and b<int(e.end)
func _initialize()->void:run.call_deferred()
func run()->void:
	var home:=Homes.new();home.setup()
	var walks:=Walks.new();walks.load_map(home)
	var samples:=0;var routes:=0;var books:=0;var hosted:=0
	var zones:={}
	for hid:String in walks.paths:
		var h:Dictionary=home.homes[hid]
		for spec:Array in walks.paths[hid]:
			routes+=1
			var pts:PackedVector3Array=spec[0]
			ck(pts[0].distance_to(pts[-1])<.001 and pts[0].distance_to(home._v(h.path[0]))<.02,"not a complete round walk "+hid)
			for q:Vector3 in pts:
				samples+=1;ck(home._outside_lane(q),"traffic conflict: "+hid)
	for day in 7:
		walks.day=day;walks.itineraries.clear()
		for hid:String in walks.paths:
			var h:Dictionary=home.homes[hid];var pid:=String(h.resident_id)
			var commitments:Array=[]
			var own:Dictionary=Cars.FACADE.data.get(pid,{})
			if not own.is_empty():commitments.append(Vector2i(floori(own.start),ceili(own.finish)))
			if int(h.visit_day)==day%2:
				var v:Vector3i=home.timing(h,day*1440)
				if v.y>0:commitments.append(Vector2i(v.x,v.z+v.y))
			for guest:Dictionary in walks.guests.get(hid,[]):
				if int(guest.visit_day)==day%2:
					var v:Vector3i=home.timing(guest,day*1440)
					if v.y>0:hosted+=1;commitments.append(Vector2i(v.x+v.y,v.z))
			var listed:=walks._schedule(h,home,day*1440)
			ck(listed.size()<=2,"unlimited trips "+pid)
			for e:Dictionary in listed:
				books+=1;zones[h.zone]=true
				ck(e.begin>=390 and e.end<=1185 and e.begin<e.end,"overnight "+pid)
				for c:Vector2i in commitments:ck(not overlaps(e,c.x,c.y),"double-booked "+pid)
				commitments.append(Vector2i(e.begin,e.end))
	ck(zones.size()==3 and routes>300 and books>100,"expected real three-region network")
	print("STREET_BOOKING native checks=",n-bad,"/",n," routes=",routes," footway_samples=",samples," outings_over_week=",books," host_appointments_checked=",hosted," zones=",zones.keys())
	quit(1 if bad else 0)
