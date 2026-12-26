extends RefCounted
## Separate lay-bys for two ordinary five-seat cars. The through lanes and
## both school gates stay clear. All intervening kilometres reuse the actual
## eastbound/westbound carriageways, not a line drawn between place markers.
const Regional=preload("res://game/yozgand/regional_traffic_route.gd")
const Survey=preload("res://game/yozgand/yozgand.json")
const GATE=Vector2(-183.55,347.56)
const JOIN=Vector2(-185.68,352.68)
const FORK=Vector2(-212.54,341.54)
const JUNCTION=Vector2(13.89,115.51)
# Stable individual driving preferences; not a new dice roll each frame.
# Only the mapped inter-town trunk admits highway speeds. All other
# portions keep their existing much lower civic/village/kerb limits.
const DRIVER_KPH:=[64.,85.,68.,88.,71.,81.,90.,62.,76.,83.]
const TAXI_LAT:=2.1
const TAXI_PLAN_BRAKE:=2.35
var loop:=false
var data:=Regional.Track.new()
var market:=0.
var limit_m:=0.
var outbound_time:=0.
var town_curb:=Vector3.ZERO
var home_curb:=Vector3.ZERO
var town_origin:=Vector3.ZERO
var home_origin:=Vector3.ZERO
var child_drop_station:=-1.
var child_drop_door:=Vector3.ZERO
var child_drop_stops:Array[Dictionary]=[]
func virtual_time(s:float)->float:
	var i:int=data._index(s)
	return lerpf(data.times[i],data.times[i+1],clampf((s-data.dist[i])/maxf(.001,data.dist[i+1]-data.dist[i]),0.,1.))
func service_station(outbound:bool,fraction:float)->float:
	return data.estimate(lerpf(0. if outbound else outbound_time,outbound_time if outbound else data.seconds,fraction))
func virtual_advance(s:float,outbound:bool,dt:float)->float:
	# Equal scheduled duration each way, while retaining every speed
	# restriction and kilometre of each physically different route.
	var length_s:=outbound_time if outbound else data.seconds-outbound_time
	return data.estimate(virtual_time(s)+dt*length_s/166.)
static func driver_cruise_kph(id:int,s:float)->float:
	var i:=posmod(id,DRIVER_KPH.size())
	return clampf(DRIVER_KPH[i]+2.2*sin(s/240.+i*1.73)+.9*sin(s/83.+i*.91),60.,90.)
func driver_virtual_advance(s:float,outbound:bool,dt:float,driver:int)->float:
	# Offscreen trips preserve the production clock compression while
	# keeping the same individual pace ordering. No faster car can jump a
	# physical queue; the service controller still enforces station gaps.
	return virtual_advance(s,outbound,dt*driver_cruise_kph(driver,s)/76.)
func _driver_limit(s:float,driver:int)->float:
	var base:=data.cap(s)
	# The route builder uses 11.65 m/s as the old uniformly slow trunk
	# class, 6.15 and below on village approaches and civic loops.
	var trunk:=smoothstep(10.2,11.65,base)
	var cruise:=driver_cruise_kph(driver,s)/3.6
	var local:=base*(.91+.06*sin(s/42.+float(driver)*1.41))
	var allowed:=lerpf(local,cruise,trunk)
	# Use the actual horizontal tangent on each side of this station.
	# This remains safe on the tight loops even if a driver wants 90.
	var center:=data.point(s)
	var a:=center-data.point(s-5.)
	var b:=data.point(s+5.)-center
	a.y=0.;b.y=0.
	if a.length_squared()>.04 and b.length_squared()>.04:
		var bend:=absf(a.normalized().signed_angle_to(b.normalized(),Vector3.UP))/maxf(1.,(a.length()+b.length())*.5)
		allowed=minf(allowed,sqrt(TAXI_LAT/maxf(.003,bend)))
	return allowed
func taxi_speed_limit(s:float,driver:int)->float:
	var v:=_driver_limit(s,driver)
	# Look far enough to slow BEFORE a bend or village entry. A driver
	# aiming at 90 km/h needs over 100 m of planning at 2.35 m/s².
	var lookahead:=clampf(v*v/(2.*TAXI_PLAN_BRAKE)+12.,24.,150.)
	for step in range(6,ceili(lookahead)+6,6):
		var ahead:=minf(s+float(step),limit_m)
		var future:=_driver_limit(ahead,driver)
		v=minf(v,sqrt(future*future+2.*TAXI_PLAN_BRAKE*maxf(0.,ahead-s)))
	return v
func point(s:float)->Vector3:return data.point(s)
func pose(s:float)->Transform3D:return data.pose(s)
func cap(s:float)->float:return data.cap(s)
func _closest(t:RefCounted,v:Vector2)->int:
	var best:=INF;var k:=0
	for i in t.pts.size():
		var p:=Vector2(t.pts[i].x,t.pts[i].z);var d:=p.distance_squared_to(v)
		if d<best:best=d;k=i
	return k
func _school(world:Node3D,q:Vector2)->void:
	data.append(Vector3(q.x,world.height_local(q.x,q.y)+.103,q.y),3.25)
func _leg(world:Node3D,a:Vector2,b:Vector2)->void:
	var n:=maxi(1,ceili(a.distance_to(b)/2.))
	for i in range(1,n+1):_school(world,a.lerp(b,float(i)/n))
func build(road:Node,slot:int,town_slot_override:int=-99)->void:
	var ob:RefCounted=road.route.outbound;var ib:RefCounted=road.route.inbound
	var forward:=(FORK-JOIN).normalized();var schoolside:=Vector2(-forward.y,forward.x)
	var center:=JOIN+forward*(14.2-8.4*slot)
	var bay:=center+schoolside*4.42
	home_curb=Vector3(bay.x+schoolside.x*1.40,0,bay.y+schoolside.y*1.40)
	_school(road.world,bay);home_origin=data.pts[-1]
	var merge:=JOIN+forward*23.+schoolside*1.10
	_leg(road.world,bay,bay+forward*3.)
	_leg(road.world,bay+forward*3.,merge)
	var ob_index:=_closest(ob,FORK+Vector2(0,6.))
	var op:=Vector2(ob.pts[ob_index].x,ob.pts[ob_index].z)
	_leg(road.world,merge,FORK+Vector2(2.,.22))
	_leg(road.world,FORK+Vector2(2.,.22),op)
	for i in range(ob_index,ob.pts.size()):data.append(ob.pts[i],ob.speed[i])
	# The incoming/outgoing municipal road is one continuous loop through
	# the Panj stop. Insert a short curbside pull-in on its west street.
	var town_slot:=slot if town_slot_override==-99 else town_slot_override
	var target:=Vector2(-11.53,-35.2+8.2*town_slot)
	var town:Node3D=road.world.panj;var best:=INF;var ib_end:=_closest(ib,JUNCTION)
	var all:=Regional.Track.new()
	for i in data.pts.size():all.append(data.pts[i],data.speed[i])
	for i in range(ib_end+1):all.append(ib.pts[i],ib.speed[i])
	var stop_s:=0.
	for i in range(maxi(0,data.pts.size()-70),mini(all.pts.size(),data.pts.size()+80)):
		var local:=town.to_local(all.pts[i]);var d:=Vector2(local.x,local.z).distance_squared_to(target)
		if d<best:best=d;stop_s=all.dist[i]
	data=Regional.Track.new()
	for i in all.pts.size():
		var v:Vector3=all.pts[i];var ds:=absf(all.dist[i]-stop_s)
		if ds<13.:
			# On the outside (west) of the loop, not the median market walkway.
			v+=town.global_basis*Vector3(-2.70,0,0)*(1.-smoothstep(2.,13.,ds))
		data.append(v,all.speed[i])
		if absf(all.dist[i]-stop_s)<.01:
			market=data.limit_m;town_origin=v
			town_curb=v+town.global_basis*Vector3(-1.35,0,0)
	var path:Array=[]
	for row:Dictionary in Survey.data.roads:
		if row.id=="osm:377212635:0":path=row.points;break
	var a:=JUNCTION
	for i in range(12,path.size()-1):
		var b:=Vector2(path[i][0],path[i][1]);var h:=(b-a).normalized()
		if h.length_squared()<.1:continue
		var edge:=Vector2(-h.y,h.x)*1.25
		_leg(road.world,a+edge,b+edge);a=b
	var approach:=bay-forward*12.-schoolside*3.25
	_leg(road.world,a+schoolside,approach)
	_leg(road.world,approach,bay-forward*4.)
	_leg(road.world,bay-forward*4.,bay)
	limit_m=data.limit_m;outbound_time=virtual_time(market)


# Dedicated school van only: an independently screened inbound shoulder
# near the two southern houses. The ordinary taxi routes remain unchanged.
const CHILD_DROP_BASE:=13602.
const CHILD_DROP_OFFSET:=3.4
const CHILD_DROP_TAPER:=28.
func add_child_dropoff(world:Node3D)->bool:
	var southern:=_insert_child_dropoff(world,CHILD_DROP_BASE,CHILD_DROP_OFFSET,Vector2(9.,122.),[133,134])
	# The private route to gate 123 has no safe shoulder directly outside
	# the gate. A wider screened section one block farther on is used.
	if southern:
		_insert_child_dropoff(world,13828.,3.0,Vector2(-68.,335.),[123])
		_insert_child_dropoff(world,13140.,3.0,Vector2(-215.923,308.8653),[135])
	return southern

func _insert_child_dropoff(world:Node3D,base_station:float,lateral:float,expected:Vector2,addresses:Array)->bool:
	if data.limit_m<base_station+CHILD_DROP_TAPER or market>=base_station-CHILD_DROP_TAPER:return false
	for existing:Dictionary in child_drop_stops:
		if absf(float(existing.station)-base_station)<70.:return false
	var anchor:=data.point(base_station)
	if Vector2(anchor.x,anchor.z).distance_to(expected)>8.:return false
	var old:=data
	var changed:=Regional.Track.new()
	var new_station:=-1.
	var lo:=base_station-CHILD_DROP_TAPER
	var hi:=base_station+CHILD_DROP_TAPER
	for i in old.pts.size():
		if old.dist[i]>=lo:break
		changed.append(old.pts[i],old.speed[i])
	for j in range(57):
		var s:=lo+float(j)
		var p:=old.pose(s)
		var taper:=1.-smoothstep(6.,CHILD_DROP_TAPER,absf(s-base_station))
		var v:=p.origin+p.basis.x*lateral*taper
		v.y=world.visit_floor_at(v.x,v.z)+.103
		if not v.is_finite():return false
		changed.append(v,minf(3.25,old.cap(s)))
		if j==28:new_station=changed.limit_m
	for i in old.pts.size():
		if old.dist[i]>hi:changed.append(old.pts[i],old.speed[i])
	if new_station<=market:return false
	var delta:=changed.limit_m-old.limit_m
	data=changed;limit_m=data.limit_m
	for existing:Dictionary in child_drop_stops:
		if float(existing.station)>hi:existing.station=float(existing.station)+delta
		existing.door=data.pose(float(existing.station))*Vector3(1.6,0.,.2)
	child_drop_stops.append({"station":new_station,"door":data.pose(new_station)*Vector3(1.6,0.,.2),"addresses":addresses})
	child_drop_stops.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.station)<float(b.station))
	for existing:Dictionary in child_drop_stops:
		if 133 in existing.addresses:
			child_drop_station=float(existing.station);child_drop_door=existing.door
	return true
