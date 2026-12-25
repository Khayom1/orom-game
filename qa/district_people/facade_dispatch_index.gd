extends SceneTree
## Headless parity and CPU microbench, using the shipped 300-house registry.
## Reference is the opportunity selector from e8599781. No frame-rate claims.
const S:=preload("res://game/people/facade_home_life.gd")
class Fixtures extends Node3D:
	var walkers:={}
	var taxi_claims:={}
var svc:=S.new()
var f:=Fixtures.new()
var cases:=0
var choices_seen:=0
var failures:=0

func _ref(stamp:int,pos:Vector3)->Array:
	var ids:=svc.nearby.keys()
	var choices:Array=[]
	for step in ids.size():
		var i:=posmod(step+svc.branches,ids.size());var h:Dictionary=svc.homes[ids[i]];var id:String=h.resident_id
		if f.walkers.has(id) or svc.live.has(id) or f.taxi_claims.has(id) or svc.elapsed<float(svc.retry_after.get(id,0.)) or not S.Cars.scheduled_duty(id,stamp).is_empty() or int(h.visit_day)!=posmod(floori(float(stamp)/1440.),2):continue
		var t:=svc.timing(h,stamp);if t.y<=0:continue
		var m:=posmod(stamp,1440);var ret:=m>=t.z;var age:=m-(t.z if ret else t.x)
		if age<0 or age>=t.y-1:continue
		var key:=floori(float(stamp)/1440.)*2+int(ret)
		if int(svc.recent.get(id,-2))>=key:continue
		var fraction:=float(age)/t.y
		var probe:Vector3=svc._sample(svc.paths[h.id],float(svc.legs[h.id])*(1.-fraction if ret else fraction))[0]
		var dist:=Vector2(pos.x-probe.x,pos.z-probe.z).length_squared()
		if dist<=S.STREAM_IN*S.STREAM_IN:choices.append([dist,h,ret,age])
	choices.sort_custom(func(a:Array,b:Array)->bool:return float(a[0])<float(b[0]))
	return choices

func _check(stamp:int,pos:Vector3)->void:
	svc._update_zone(pos);svc.branches+=97;cases+=1
	var old:=_ref(stamp,pos);var now:=svc._departure_choices(f,stamp,pos)
	# Check ordered records, floating distances, ages and directions exactly.
	if old!=now:
		failures+=1
		if failures<3:printerr("Selector differs at ",stamp," ",pos)
	choices_seen+=now.size()

func _bench(use_new:bool,pos:Vector3,base:int,count:int)->int:
	svc._update_zone(pos);svc.branches=0;svc._block_valid=false
	var begin:=Time.get_ticks_usec()
	for i in count:
		var stamp:=base+floori(.29*i)
		if use_new:svc._departure_choices(f,stamp,pos)
		else:_ref(stamp,pos)
		svc.branches+=1
	return Time.get_ticks_usec()-begin

func _initialize()->void:
	svc.setup();svc.elapsed=8.5
	var all_homes:=svc.all_sites()
	# Cover every address at entry/exit times, with time seeks, both calendar
	# parities, new map cells and both sides of the streaming radius.
	for k in all_homes.size():
		var h:Dictionary=all_homes[k];var day:=int(h.visit_day)+(k%5)*2
		var t:=svc.timing(h,day*1440);var p:=svc._v(h.screen)
		for minute:int in [t.x-1,t.x,t.x+t.y-2,t.x+t.y-1,t.z-1,t.z,t.z+t.y-2,t.z+t.y-1]:
			_check(day*1440+minute,p)
		_check((day+1)*1440+t.x,p+Vector3(72,0,0))
		_check(-1,p)
	var zones:={}
	# Choose the densest inspected cell in each actual settlement for timing.
	for h:Dictionary in all_homes:
		var pos:=svc._v(h.screen);svc._update_zone(pos)
		if not zones.has(h.zone) or svc.nearby.size()>int(zones[h.zone][0]):
			zones[h.zone]=[svc.nearby.size(),pos]
	# Mutating claims even within the same stamp does not reuse stale selections.
	for idx in all_homes.size():
		var h:Dictionary=all_homes[idx];var id:String=h.resident_id
		match idx%6:
			0:f.walkers[id]=true
			1:svc.live[id]=true
			2:f.taxi_claims[id]=true
			3:svc.retry_after[id]=9.0
			4:svc.recent[id]=99
	for zone:String in zones:
		var pos:Vector3=zones[zone][1]
		for m in range(415,1150):_check(m,pos)
	f.walkers.clear();svc.live.clear();f.taxi_claims.clear();svc.retry_after.clear();svc.recent.clear()
	_check(1020,Vector3(99999,0,-99999))
	print("FACADES scheduled choices: ",cases," matching cases, ",choices_seen," nonempty candidate records inspected; failures=",failures)
	for zone:String in zones:
		var pos:Vector3=zones[zone][1];var old:Array[int]=[];var new:Array[int]=[]
		# Alternating same-process passes; warm both loops before sampling.
		_bench(false,pos,420,100);_bench(true,pos,420,100)
		for n in 7:
			if n%2==0:
				old.append(_bench(false,pos,420,1500));new.append(_bench(true,pos,420,1500))
			else:
				new.append(_bench(true,pos,420,1500));old.append(_bench(false,pos,420,1500))
		old.sort();new.sort()
		print("CPU selector ",zone,": nearby=",zones[zone][0]," sum of 1500 polls median of seven, before_us=",old[3]," after_us=",new[3])
	f.free()
	quit(1 if failures>0 or choices_seen==0 else 0)
