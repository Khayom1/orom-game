extends RefCounted
## Present the walkable first/last part of a scheduled trip at the real curb.
## Only actual roster IDs, sidewalks in the map, and physical support are used.
## Long inter-district transport stays virtual between its two physical stops.
const HOME:=preload("res://world/yozgand/family_sites.json")
const WEST:=preload("res://world/dehbaland/house_sites.json")
const CIVIC:=preload("res://game/yozgand/civic.json")
const DISTRICTS:=[preload("res://game/yozgand/yozgand.json"),preload("res://game/yozgand/west-neighborhood.json"),preload("res://game/yozgand/panj-quarter.json")]
const ACTOR:=preload("res://game/people/district_actor.gd")
const CAP:=3
const RANGE:=62.
var roads:={}
var curb_for:={}
var geometry:={}
var completed:={}
var live:={}
var walks:=preload("res://game/people/neighborhood_walks.gd").new()
var is_house:={}
var last_day:=-1
var mounts:=0
var finished:=0
var source_m:=0
var source_h:=0

func setup(home:RefCounted)->void:
	walks.load_map(home)
	for m:JSON in DISTRICTS:
		for road:Dictionary in m.data.roads+m.data.get("game_access",[]):roads[road.id]=road
	for h:Dictionary in HOME.data.placements:curb_for["home_%d"%int(h.address)]=String(h.road_id)
	for h:Dictionary in WEST.data.sites:curb_for["home_%d"%int(h.address)]=String(h.road)
	for c:Dictionary in CIVIC.data:curb_for["y_"+String(c.id)]=String(c.road_id)

func _xz(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func _v(p:Vector2)->Vector3:return Vector3(p.x,0.,p.y)
func _xy(v:Array)->Vector2:return Vector2(v[0],v[1])
func _lane(d:Node3D,site:String,other:String)->PackedVector3Array:
	# Cached only once both mapped thresholds exist. No cross-country chord.
	if not d.landmarks.has(site):return PackedVector3Array()
	var gate:Vector2=_xz(d.landmarks[site][0]);var join:Vector2=_xz(d.landmarks[site][1])
	var other_pos:Vector2=_xz(d.landmarks[other][0]) if d.landmarks.has(other) else (Vector2(2890,5530) if other.begins_with("panj_") else Vector2.ZERO)
	var dir:Vector2=(other_pos-gate).normalized()
	var key:=site+"|"+str(roundi(dir.x*5.))+"|"+str(roundi(dir.y*5.))
	if geometry.has(key):return geometry[key]
	var best:=INF;var line:Dictionary={};var at:=0;var curb:=Vector2.ZERO
	var allowed:Array=[roads[curb_for[site]]] if curb_for.has(site) and roads.has(curb_for[site]) else roads.values()
	for r:Dictionary in allowed:
		var pts:Array=r.points
		for j in range(1,pts.size()):
			var u:=_xy(pts[j-1]);var v:=_xy(pts[j]);if u.distance_squared_to(v)<.001:continue
			var closest:=Geometry2D.get_closest_point_to_segment(join,u,v);var dist:=join.distance_squared_to(closest)
			if dist<best:best=dist;line=r;at=j-1;curb=closest
	var path:=PackedVector3Array()
	if line.is_empty() or best>18.*18.:geometry[key]=path;return path
	var arr:Array=line.points
	var u:=_xy(arr[at]);var v:=_xy(arr[at+1])
	var along:Vector2=(v-u).normalized();var side:=Vector2(-along.y,along.x)
	var sign_side:=1. if (gate-curb).dot(side)>=0. else -1.
	var width:=float(line.width_m)*.5+1.18
	var verge:=curb+side*width*sign_side
	if gate.distance_squared_to(verge)>20.*20.:geometry[key]=path;return path
	path.append(_v(gate));var length:=0.
	# Deposit points no more than 1.4 m apart; no crossing moving traffic
	# even where an intersecting road clips the same sidewalk.
	var nodes:Array[Vector2]=[verge]
	var sign_walk:=1 if along.dot(dir)>=0. else -1
	var idx:=at
	for _n in arr.size():
		if idx<0 or idx+1>=arr.size():break
		var a:=_xy(arr[idx]);var b:=_xy(arr[idx+1])
		var tangent:Vector2=(b-a).normalized();var outer:=Vector2(-tangent.y,tangent.x)*width*sign_side
		nodes.append((b if sign_walk==1 else a)+outer);idx+=sign_walk
	var prev:=gate
	for goal:Vector2 in nodes:
		var diff:=goal-prev;var length0:=diff.length()
		if length0<.1:continue
		var count:=maxi(1,ceili(length0/1.35))
		for j in range(1,count+1):
			var q:=prev+diff*float(j)/float(count)
			if length>=66. or not d.home_life._outside_lane(_v(q)):
				geometry[key]=path;return path
			length+=_xz(path[-1]).distance_to(q);path.append(_v(q))
		prev=goal
	geometry[key]=path;return path

func _clip(path:PackedVector3Array,meters:float)->PackedVector3Array:
	var out:=PackedVector3Array([path[0]])
	for i in range(1,path.size()):
		var a:=out[-1];var n:=a.distance_to(path[i]);if n<.01:continue
		if meters<=n:
			out.append(a.lerp(path[i],meters/n));break
		out.append(path[i]);meters-=n
	return out

func _suffix(path:PackedVector3Array,meters:float)->PackedVector3Array:
	for i in range(1,path.size()):
		var span:=path[i-1].distance_to(path[i])
		if meters<span:
			var out:=path.slice(i);out.insert(0,path[i-1].lerp(path[i],meters/maxf(span,.001)));return out
		meters-=span
	return PackedVector3Array()

func offer(d:Node3D,p:Dictionary,duty:Dictionary,stamp:int,here:Vector3)->Dictionary:
	if duty.get("activity","")!="journey" or not duty.has("origin_site") or not duty.has("destination_site"):return {}
	var start:=int(duty.get("depart_abs",stamp));var end:=int(duty.get("arrive_abs",stamp));var t:=stamp-start
	var age:=end-start;if age<5 or t<0 or t>=age:return {}
	var inward:=float(t)>=float(age)*.5
	var endpoint:=String(duty.destination_site if inward else duty.origin_site)
	var far:=String(duty.origin_site if inward else duty.destination_site)
	if not d.landmarks.has(endpoint):return {}
	if _xz(here).distance_squared_to(_xz(d.landmarks[endpoint][0]))>(RANGE+64.)*(RANGE+64.):return {}
	var trip:=String(p.id)+":"+str(start)+(":in" if inward else ":out")
	if completed.has(trip):return {}
	var raw:=_lane(d,endpoint,far)
	if raw.size()<4:return {}
	# One game minute is one physical second. Walk at the person's authored
	# speed, not by accelerating a rig to fit the entire regional timetable.
	var pace:=(.80 if p.category=="elder" else 1.12)+float(posmod(String(p.id).hash(),997))/997.*.14
	raw=_clip(raw,(float(age)*.5-.55)*pace)
	if raw.size()<3:return {}
	var span:=0.
	for i in range(1,raw.size()):span+=raw[i-1].distance_to(raw[i])
	var distance:=float(t)*pace
	if inward:
		raw.reverse();distance=span-float(end-stamp)*pace
	if distance<0. or distance>span-1.0:return {}
	var rest:=_suffix(raw,distance);if rest.size()<2:return {}
	var dist:=_xz(rest[0]).distance_squared_to(_xz(here))
	if dist>RANGE*RANGE:return {}
	return {"until":end,"trip":trip,"inward":inward,"endpoint":endpoint,"other":far,"purpose":String(duty.get("purpose","journey")),"path":rest,"cost":dist,"id":p.id}

func _ground_leg(d:Node3D,raw:PackedVector3Array)->PackedVector3Array:
	var result:=PackedVector3Array()
	for pt:Vector3 in raw:
		var floor_pt:Vector3=d.home_life._sweep(d,pt)
		if not floor_pt.is_finite() or not d.home_life._outside_lane(floor_pt) or (not result.is_empty() and absf(floor_pt.y-result[-1].y)>.42):
			# Do not turn a broken route into a fake 'arrived' at a wall.
			return PackedVector3Array()
		result.append(floor_pt)
	return result

func mount(d:Node3D,row:Dictionary,c:Dictionary)->bool:
	var id:=String(row.id)
	if live.size()>=CAP or d.walkers.has(id) or d.taxi_claims.has(id) or d.taxi_visits.has(id) or d.passage.queued.has(id) or is_instance_valid(d.room_for(id)):return false
	var floor_pt:Vector3=d.foot(c.path[0],false)
	if not floor_pt.is_finite() or d.stream_visible(floor_pt) or not d.free_at(floor_pt):return false
	if not d.pool.get_scene(row.art,false):return false
	var path:=_ground_leg(d,c.path)
	if path.size()<2:return false
	var outing:bool=c.has("h")
	var activity:="neighborhood_walk" if outing else "journey"
	var a:=ACTOR.new();a.setup(row,c.endpoint,activity,path,d.pool)
	a.set_meta(&"street_trip",true);a.set_meta(&"trip_purpose",c.purpose);a.set_meta(&"trip_destination",c.endpoint if c.inward else c.other)
	a.set_meta(&"trip_origin",c.other if c.inward else c.endpoint)
	a.position=d.to_local(path[0]+Vector3.UP*.026);d.add_child(a)
	if not a.update_art(false):a.queue_free();return false
	a.follow_once(path);d.walkers[id]=a
	if outing:
		d.rows[id]=row;is_house[id]=true
		a.set_meta(&"home_id",c.h.id);a.set_meta(&"street_id",c.road_id)
		a.set_meta(&"trip_origin",c.endpoint);a.set_meta(&"trip_destination",c.endpoint)
		a.set_meta(&"turn_at",c.other)
	if outing:source_h+=1
	else:source_m+=1
	live[id]={"key":c.trip,"begin":int(c.get("begin",d.stamp)),"until":int(c.until),"inward":c.inward,"endpoint":c.endpoint,"other":c.other}
	d.bodies_mounted+=1;mounts+=1;return true

func update(d:Node3D,id:String,duty:Dictionary,here:Vector3)->void:
	var a:CharacterBody3D=d.walkers[id];var s:Dictionary=live[id]
	var f:=a.global_position
	if (f.distance_squared_to(here)>112.*112. or a.blocked_ticks>5 or d.stamp>int(s.until)+5 or d.stamp<int(s.begin)-1) and not d.stream_visible(f):
		d._remove(id);return
	if a.guided_arrived:
		# Keep the very same identity when crossing into a known destination.
		# Check each transfer corridor to the station, not just its endpoint.
		if not is_house.has(id) and s.inward and duty.site==s.endpoint and not duty.activity in ["class","class_break","village_lesson","village_study_break"]:
			var route:PackedVector3Array=d._route(a.person,duty)
			if route.size()>0 and f.distance_to(route[0])<3.8:
				var ray:=PhysicsRayQueryParameters3D.create(f+Vector3.UP*.92,route[0]+Vector3.UP*.92,1|16)
				if d.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					completed[s.key]=true;finished+=1;live.erase(id);a.remove_meta(&"street_trip")
					a.reassign(duty.activity,route);a.rest_look=d._work_focus(a.person,duty);return
		if not d.stream_visible(f) and f.distance_squared_to(here)>2.6*2.6:
			completed[s.key]=true;finished+=1;d._remove(id);return
	var close:=f.distance_squared_to(here)<(13.*13. if a.is_near else 9.*9.)
	if a.is_near!=close and d._swaps==0:
		if a.update_art(close):d._swaps=1

func forget(d:Node3D,id:String)->void:
	live.erase(id)
	if is_house.has(id):
		is_house.erase(id);d.rows.erase(id);d.duties.erase(id)

func day(stamp:int)->void:
	var next:=floori(float(stamp)/1440.)
	if last_day!=next:completed.clear();last_day=next
