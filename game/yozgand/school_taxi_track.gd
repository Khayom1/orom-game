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
		var edge:=Vector2(-h.y,h.x)*1.0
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
	if data.limit_m<CHILD_DROP_BASE+CHILD_DROP_TAPER or market>=CHILD_DROP_BASE-CHILD_DROP_TAPER:return false
	var anchor:=data.point(CHILD_DROP_BASE)
	# Fail closed if the map/route has changed since its native audit.
	if Vector2(anchor.x,anchor.z).distance_to(Vector2(9.,122.))>8.:return false
	var old:=data
	var changed:=Regional.Track.new()
	var new_station:=-1.
	var lo:=CHILD_DROP_BASE-CHILD_DROP_TAPER
	var hi:=CHILD_DROP_BASE+CHILD_DROP_TAPER
	for i in old.pts.size():
		if old.dist[i]>=lo:break
		changed.append(old.pts[i],old.speed[i])
	for j in range(57):
		var s:=lo+float(j)
		var p:=old.pose(s)
		var taper:=1.-smoothstep(6.,CHILD_DROP_TAPER,absf(s-CHILD_DROP_BASE))
		var v:=p.origin+p.basis.x*CHILD_DROP_OFFSET*taper
		v.y=world.visit_floor_at(v.x,v.z)+.103
		if not v.is_finite():return false
		changed.append(v,minf(3.25,old.cap(s)))
		if j==28:new_station=changed.limit_m
	for i in old.pts.size():
		if old.dist[i]>hi:changed.append(old.pts[i],old.speed[i])
	if new_station<=market:return false
	data=changed;limit_m=data.limit_m;child_drop_station=new_station
	child_drop_door=data.pose(child_drop_station)*Vector3(1.6,0.,.2)
	return true
