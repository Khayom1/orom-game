extends SceneTree
## Native corpus test against the previous opportunity scan using actual map
## and authored game calendars. No physics actor, assets, wire data or FPS
## is altered by this test. Exact record order, paths and costs must match.
const Home:=preload("res://game/people/facade_home_life.gd")
const Walk:=preload("res://game/people/neighborhood_walks.gd")
const Trips:=preload("res://game/people/street_journeys.gd")
class Fixture extends Node3D:
	var home_life:=Home.new()
	var walkers:Dictionary={}
	var taxi_claims:Dictionary={}
	var taxi_visits:Dictionary={}
var fixture:=Fixture.new()
var trips:=Trips.new()
var reference:=Walk.new()
var fast:=Walk.new()
var cases:=0
var sightings:=0
var failures:=0
var ref_windows:=0
var ref_suffixes:=0

# Reference copied from original pre-index collect; same order and exact
# packed path arithmetic. Counters alone were added.
func original(here:Vector3,stamp:int,out:Array)->void:
	var next:=floori(float(stamp)/1440.)
	if reference.day!=next:reference.day=next;reference.itineraries.clear()
	var cell:=reference._cell(here)
	if reference.current_cell!=cell:
		reference.current_cell=cell
		var members:={}
		for x in range(-3,4):
			for z in range(-3,4):
				var k:=cell+Vector2i(x,z);if reference.index.has(k):members.merge(reference.index[k])
		reference.nearby=members.keys()
	var m:=posmod(stamp,1440)
	for hid:String in reference.nearby:
		var h:Dictionary=fixture.home_life.homes[hid];var id:String=h.resident_id
		if fixture.walkers.has(id) or fixture.taxi_claims.has(id) or fixture.taxi_visits.has(id) or not Walk.Cars.scheduled_duty(id,stamp).is_empty():continue
		for event:Dictionary in reference._schedule(h,fixture.home_life,stamp):
			ref_windows+=1
			if m<event.begin or m>=event.end:continue
			var key:=id+":walk:"+str(reference.day)+":"+str(event.slot)
			if trips.completed.has(key):continue
			var suffix:PackedVector3Array=trips._suffix(event.path,float(m-event.begin)*float(event.speed));ref_suffixes+=1
			if suffix.size()<2:continue
			var feet:=suffix[0];var gap:=Vector2(feet.x-here.x,feet.z-here.z).length_squared()
			if gap>95.*95.:continue
			out.append({"id":id,"h":h,"trip":key,"inward":true,"endpoint":"facade_"+hid,"other":"public_verge_"+String(h.road),"purpose":"neighborhood_walk","path":suffix,"cost":gap+36.,"until":reference.day*1440+int(event.end),"road_id":h.road})

func check(stamp:int,at:Vector3)->Array:
	cases+=1
	var old:Array=[];var new:Array=[]
	original(at,stamp,old);fast.collect(fixture,trips,at,stamp,new)
	if old!=new:
		failures+=1
		if failures<4:printerr("WALK_PARITY ",stamp," ",at," old=",old.size()," new=",new.size())
	sightings+=old.size()
	return new

func bench(new:bool,p:Vector3,count:int)->Array:
	var start:=Time.get_ticks_usec();var rows:=0
	var before1:=fast.window_records if new else ref_windows
	var before2:=fast.suffix_samples if new else ref_suffixes
	for i in count:
		var out:Array=[]
		var t:=floori(438.+float(i)*.29)
		# Shift the observer as on an ordinary walk; exact distances remain
		# evaluated every time, including within a simulated minute.
		var here:=p+Vector3(sin(i*.007)*19.,0.,cos(i*.01)*19.)
		if new:fast.collect(fixture,trips,here,t,out)
		else:original(here,t,out)
		rows+=out.size()
	return [Time.get_ticks_usec()-start,rows,(fast.window_records if new else ref_windows)-before1,(fast.suffix_samples if new else ref_suffixes)-before2]

func _initialize()->void:
	fixture.home_life.setup();trips.setup(fixture.home_life)
	reference.load_map(fixture.home_life);fast.load_map(fixture.home_life)
	var home_ids:Array=fast.paths.keys()
	var route_count:=0
	var zones:Dictionary={}
	for hid:String in home_ids:
		route_count+=fast.paths[hid].size()
		var h:Dictionary=fixture.home_life.homes[hid]
		var p:=fixture.home_life._v(h.screen)
		var k:int=home_ids.find(hid)
		# Test both sides of every scheduled end and start, day seeks and
		# within-minute repeats. The test uses the source daily calendar.
		for day:int in [k%7,(k+1)%7]:
			reference.day=-999;reference.itineraries.clear()
			reference.day=day
			var calendar:=reference._schedule(h,fixture.home_life,day*1440)
			for e:Dictionary in calendar:
				for minute:int in [int(e.begin)-1,int(e.begin),int(e.begin)+1,int(e.end)-1,int(e.end)]:
					check(day*1440+minute,p)
					check(day*1440+minute,p+Vector3(47.9,0,-48.1))
		check((k%7)*1440+610,p)
		if not zones.has(h.zone) or fast.nearby.size()>int(zones[h.zone][0]):
			zones[h.zone]=[fast.nearby.size(),p]
	# Include exact midnight, abrupt observer jumps, in-flight reservations,
	# completed trips and output path copy-on-write within one timestamp.
	for zone:String in zones:
		var p:Vector3=zones[zone][1]
		for stamp:int in [-25,-1,0,1440,2879,2880,1000000]:
			check(stamp,p)
		for stamp in range(390,1185,3):
			var rows:=check(stamp,p)
			if rows.is_empty():continue
			var id:String=rows[0].id;var trip:String=rows[0].trip
			fixture.walkers[id]=true;check(stamp,p);fixture.walkers.clear()
			fixture.taxi_claims[id]=true;check(stamp,p);fixture.taxi_claims.clear()
			fixture.taxi_visits[id]=true;check(stamp,p);fixture.taxi_visits.clear()
			trips.completed[trip]=true;check(stamp,p);trips.completed.clear()
			var path:PackedVector3Array=rows[0].path
			path[0]=Vector3.INF;rows[0].path=path
			check(stamp,p)
	check(1020,Vector3(99999,0,-99999))
	print("NEIGHBORHOOD_PARITY checks=",cases," matched_rows=",sightings," homes=",home_ids.size()," route_choices=",route_count," failures=",failures)
	for zone:String in zones:
		var p:Vector3=zones[zone][1]
		var old_us:Array[int]=[];var new_us:Array[int]=[];var work:Array=[]
		bench(false,p,100);bench(true,p,100)
		for n in 7:
			var a:Array;var b:Array
			if n%2==0:
				a=bench(false,p,2200);b=bench(true,p,2200)
			else:
				b=bench(true,p,2200);a=bench(false,p,2200)
			if a[1]!=b[1] or a[2]<=b[2]:failures+=1
			old_us.append(a[0]);new_us.append(b[0]);work=[a[2],b[2],a[3],b[3],a[1]]
		old_us.sort();new_us.sort()
		print("NEIGHBORHOOD_CPU ",zone," near=",zones[zone][0]," polls=2200 median_us ",old_us[3]," -> ",new_us[3]," windows ",work[0]," -> ",work[1]," suffixes ",work[2]," -> ",work[3]," observed=",work[4])
	fixture.free()
	quit(int(failures>0 or sightings==0 or route_count<500))
