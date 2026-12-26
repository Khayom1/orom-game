extends RefCounted
## Two finite directional routes on the 7.2 km mapped district road. Existing
## panels mark the actual bypass; no straight line across fields or home plots.
## Village western continuation and the Panj terminal loop are authored roads.
const Original:=preload("res://game/yozgand/yozgand.json")
const Public:=preload("res://game/yozgand/panj_public_loop.gd")
const STEP:=4.
const ROWS_PER_TICK:=42
const VILLAGE_START:=Vector2(-112.42,-20.17)
const STOP:=Vector3(-11.53,0,-35.2)
var world:Node3D
var geo:Node3D
var town:Node3D
var byway:Curve3D
var end_turn:=0.
var curb:=0.
var ready:=false
var outbound:=Track.new()
var inbound:=Track.new()
var _which:=0
var _s:=0.
var _running:=false
var _max:=0.
var max_build_us:=0
var build_ticks:=0
var lane_provenance:=PackedStringArray()

class Track extends RefCounted:
	var pts:=PackedVector3Array()
	var dist:=PackedFloat32Array()
	var times:=PackedFloat32Array()
	var speed:=PackedFloat32Array()
	var limit_m:=0.
	var seconds:=0.
	# Safe public minibus segment: the native РБ08 carriageway, excluding
	# narrow village/town ends. Stations remain in the existing packet space.
	var wide_first:=-1.
	var wide_last:=-1.
	func wide_admits(s:float)->bool:return wide_first>=0. and s>=wide_first+7. and s<=wide_last-7.
	func wide_point(s:float)->Vector3:
		var a:=clampf(s,wide_first,wide_last)
		var p:=pose(a)
		# The outer gravel verge goes to +/-5m; slide from the lane to a
		# stop just inside that existing shoulder. No new road or teleport.
		var edge:=minf(a-wide_first,wide_last-a)
		return p.origin+p.basis.x*2.05*(1.-smoothstep(0.,38.,edge))
	func road_pose(s:float,wide:bool)->Transform3D:
		if not wide:return pose(s)
		var t:=clampf(s,wide_first,wide_last)
		if minf(t-wide_first,wide_last-t)>40.:return pose(t)
		var d:=wide_point(t+.55)-wide_point(t-.55)
		return Transform3D(Basis.looking_at(d.normalized(),Vector3.UP),wide_point(t))
	func append(p:Vector3,cap:float)->void:
		if not pts.is_empty():
			var d:=pts[-1].distance_to(p)
			if d<.035:return
			limit_m+=d;seconds+=d/maxf(1.,(speed[-1]+cap)*.5)
		pts.append(p);dist.append(limit_m);times.append(seconds);speed.append(cap)
	func _index(s:float)->int:return clampi(dist.bsearch(s)-1,0,pts.size()-2)
	func point(s:float)->Vector3:
		var t:=clampf(s,0.,limit_m)
		var i:=_index(t)
		return pts[i].lerp(pts[i+1],clampf((t-dist[i])/maxf(.001,dist[i+1]-dist[i]),0.,1.))
	func pose(s:float)->Transform3D:
		# Braking scans intentionally look beyond either terminus. Clamp the
		# observation station before sampling the tangent, not after: beyond
		# the terminus both previous samples otherwise become the same point.
		var t:=clampf(s,0.,limit_m)
		var h:=point(t+1.08)-point(t-1.08)
		if h.length_squared()<.000001:
			var i:=_index(t);h=pts[i+1]-pts[i]
		return Transform3D(Basis.looking_at(h.normalized(),Vector3.UP),point(t))
	func cap(s:float)->float:return speed[_index(s)]
	# Inverse of estimate(). Saving the next sample's timestamp lets a
	# stopped vehicle skip up to one full segment when the road streams in.
	func elapsed_at(station:float)->float:
		var i:=_index(station)
		var fraction:=clampf((station-dist[i])/(dist[i+1]-dist[i]),0.,1.)
		return lerpf(times[i],times[i+1],fraction)
	func estimate(age_seconds:float)->float:
		var t:=clampf(age_seconds,0.,seconds)
		var i:=clampi(times.bsearch(t)-1,0,pts.size()-2)
		return lerpf(dist[i],dist[i+1],clampf((t-times[i])/maxf(.001,times[i+1]-times[i]),0.,1.))

func begin(land:Node3D)->void:
	world=land;geo=land.corridor;town=land.panj
	if not is_instance_valid(geo) or not is_instance_valid(town) or not town.prepared or geo.length_m<7000.:return
	byway=Public.build(town)
	end_turn=byway.get_closest_offset(Vector3.ZERO)
	curb=byway.get_closest_offset(STOP)
	_max=geo.length_m-9.
	_running=true
	# The initial continuation is on the actual existing mosque road, instead
	# of creating traffic at the landmark pin or beside the prayer-hall gate.
	_village(outbound,true)

func _village(t:Track,forward:bool)->void:
	var lane:Array=[]
	for row:Dictionary in Original.data.roads:
		if row.id=="osm:377633438:0":lane=row.points;break
	if lane.size()<8:return
	var path:=PackedVector2Array([Vector2(lane[5][0],lane[5][1]),Vector2(lane[6][0],lane[6][1]),Vector2(geo.frames[0].x,geo.frames[0].z)])
	if not forward:path.reverse()
	for j in range(path.size()-1):
		var a:=path[j];var b:=path[j+1]
		var h:=(b-a).normalized();var right:=Vector2(-h.y,h.x)
		var n:=maxi(1,ceili(a.distance_to(b)/4.))
		for k in n:
			var q:=a.lerp(b,float(k)/n)+right*1.25
			t.append(Vector3(q.x,world.height_local(q.x,q.y)+.103,q.y),5.1)
		if j==path.size()-2:
			var q:=b+right*1.25
			t.append(Vector3(q.x,world.height_local(q.x,q.y)+.103,q.y),5.1)

func _civic(t:Track,outgoing:bool)->void:
	var length:=byway.get_baked_length()
	# Near the mapped endpoint, the last two GPS samples turn back only 2.6 m.
	# Use the existing terminal apron and bypass entrance rather than forcing
	# vehicles to reproduce a location-marker turnaround on the carriageway.
	if outgoing:
		for local:Vector3 in [Vector3(1.1,.035,4.15),Vector3(.25,.035,.25)]:t.append(town.to_global(local),3.)
	var a:=fposmod(end_turn+4.2,length) if outgoing else curb
	var b:=curb if outgoing else fposmod(end_turn-4.2,length)
	var d:=fposmod(b-a,length);var n:=maxi(1,ceili(d/.95))
	for j in range(n+1):
		var p:=byway.sample_baked(fposmod(a+d*float(j)/n,length))
		t.append(town.to_global(p+Vector3.UP*.025),3.35)
	if not outgoing:
		for local:Vector3 in [Vector3(-.25,.035,.32),Vector3(-1.12,.035,4.05)]:t.append(town.to_global(local),3.)

func _highway(t:Track,s:float,signum:float)->void:
	var p:Vector3=geo.point_at(s)
	var f:Vector3=geo.point_at(s+1.5)-geo.point_at(s-1.5)
	var forward:=Vector2(f.x,f.z).normalized()*signum
	var right:=Vector2(-forward.y,forward.x)
	var trunk:=smoothstep(geo.highway_stations.x-12.,geo.highway_stations.x+20.,s)*(1.-smoothstep(geo.highway_stations.y-20.,geo.highway_stations.y+12.,s))
	var q:=Vector2(p.x,p.z)+right*lerpf(1.25,1.70,trunk)
	# Use the same graded village floor inside the native grid, rather than a
	# smoothed regional DEM placing tyres above the near lane on a bend.
	var y:=p.y+.035
	if absf(q.x)<959. and absf(q.y)<959.:y=world.height_local(q.x,q.y)+.103
	var cap:=lerpf(6.15,11.65,trunk)
	cap=lerpf(3.55,cap,smoothstep(0.,55.,geo.length_m-s))
	t.append(Vector3(q.x,y,q.y),cap)
	# Select quieter straight layover intervals halfway between the native
	# delineators (56m spacing). Leave 80m clear at both road transitions.
	if geo.highway_stations.is_finite():
		var start:=ceilf((geo.highway_stations.x+80.)/56.)*56.+28.
		var finish:=floorf((geo.highway_stations.y-108.)/56.)*56.+28.
		if s>=start and s<=finish:
			if t.wide_first<0.:t.wide_first=t.limit_m
			t.wide_last=t.limit_m

func advance()->void:
	if ready or not _running:return
	var start:=Time.get_ticks_usec()
	for _i in ROWS_PER_TICK:
		if _which==0:
			_highway(outbound,_s,1.)
			if _s>=_max:
				_civic(outbound,true);_civic(inbound,false)
				_which=1;_s=_max
			else:_s=minf(_max,_s+STEP)
		elif _which==1:
			_highway(inbound,_s,-1.)
			if _s<=0.:
				_village(inbound,false);ready=true;_running=false;_which=2
				lane_provenance=PackedStringArray(["osm:377633438:0","OROM.route-geodata.v1","РБ08","кӯчаи Чапаев","Panj civic bypass"])
				break
			_s=maxf(0.,_s-STEP)
	max_build_us=maxi(max_build_us,Time.get_ticks_usec()-start);build_ticks+=1
