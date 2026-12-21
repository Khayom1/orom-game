extends Node
## One optional Solo district taxi using the same supported mapped road and
## obstruction-aware physics as the ordinary commuters. It never connects to
## Friends data, reallocates a private slot, charges money, or writes saves.
const RoadCar:=preload("res://game/yozgand/regional_traffic_car.gd")
const VILLAGE_DEPARTURE:=0.0
const VILLAGE_ARRIVAL_BEFORE_TAIL:=24.0
# Separate berth on the same existing bypass, not the market taxi's stop.
const PANJ_BERTH_BEFORE_SHARED_CURB:=24.0
const PANJ_PULL_OUT:=2.70
# Do not station a second vehicle simply because a player is browsing the
# adjacent civic block or testing the distinct local taxi. Hire is curb-local.
const RANK_RANGE:=18.0
const IN_SERVICE_FROM:=335
const IN_SERVICE_TO:=1310
const DRIVER:=&"road_taxi_driver"
const TAG:=&"local_transit_passenger"
var visit:CanvasLayer
var world:Node3D
var regional:Node
var car:RefCounted
var retiring:RefCounted
var clock:RefCounted
var direction:=0
var mode:=&"idle"
var stops:=0
var journeys:=0
var _scan:=0.
var _wait:=0.
var _ended_position:=Vector3.INF
var _trip_serial:=0
var rank_denials:=Vector3i.ZERO

class StreetLeg extends RefCounted:
	var original:RefCounted
	var from_station:float
	var limit_m:float
	var prefix:RefCounted
	var prefix_length:float
	var entry_shift:float
	var exit_shift:float
	const RAMP:=14.
	func _init(t:RefCounted,a:float,b:float,tail_before_join:RefCounted=null,join_length:=0.,entry:=0.,exit:=0.)->void:
		original=t;from_station=a;prefix=tail_before_join;prefix_length=join_length;limit_m=b-a+prefix_length
		entry_shift=entry;exit_shift=exit
	func _road(s:float)->Transform3D:
		if prefix!=null and s<prefix_length:return prefix.pose(prefix.limit_m-prefix_length+s)
		return original.pose(from_station+s-prefix_length)
	func _lateral(s:float)->float:
		return entry_shift*(1.-smoothstep(0.,RAMP,s))+exit_shift*smoothstep(limit_m-RAMP,limit_m,s)
	func _edge(s:float)->Vector3:
		var road:=_road(s)
		return road.origin+road.basis.x*_lateral(s)
	func _in_ramp(s:float)->bool:
		return (entry_shift!=0. and s<RAMP+1.15) or (exit_shift!=0. and s>limit_m-RAMP-1.15)
	func pose(m:float)->Transform3D:
		var s:=clampf(m,0.,limit_m)
		if not _in_ramp(s):return _road(s)
		var ahead:=_edge(minf(limit_m,s+.72))
		var back:=_edge(maxf(0.,s-.72))
		var h:=ahead-back
		return Transform3D(Basis.looking_at(h.normalized(),Vector3.UP) if h.length_squared()>.0001 else _road(s).basis,_edge(s))
	func cap(m:float)->float:
		var s:=clampf(m,0.,limit_m)
		var road_cap:float=prefix.cap(prefix.limit_m-prefix_length+s) if prefix!=null and s<prefix_length else original.cap(from_station+s-prefix_length)
		return minf(road_cap,2.65) if _in_ramp(s) else road_cap

func setup(s:CanvasLayer,r:Node,c:RefCounted)->void:
	visit=s;world=s.world;regional=r;clock=c

func road_space()->PhysicsDirectSpaceState3D:
	return world.get_world_3d().direct_space_state

func leg(d:int,through_tail:=false)->StreetLeg:
	var t:RefCounted=regional.route.outbound if d==0 else regional.route.inbound
	if d==0:return StreetLeg.new(t,VILLAGE_DEPARTURE,t.limit_m-PANJ_BERTH_BEFORE_SHARED_CURB,null,0.,0.,PANJ_PULL_OUT)
	var tail:float=t.limit_m-(VILLAGE_ARRIVAL_BEFORE_TAIL if not through_tail else 0.)
	# Begin return at the same berth, travel the actual remaining bypass
	# before joining the already coincident inbound track. Never reposition.
	return StreetLeg.new(t,0.,tail,regional.route.outbound,PANJ_BERTH_BEFORE_SHARED_CURB,PANJ_PULL_OUT,0.)

func vehicle()->AnimatableBody3D:
	return car.body if car!=null and is_instance_valid(car.body) else null

func at_stop(boarding:bool)->bool:
	if not is_instance_valid(vehicle()) or car.speed>.085:return false
	return mode==&"rank" if boarding else mode in [&"rank",&"ready",&"arrived"]

func begin_ride(body:AnimatableBody3D)->void:
	if vehicle()==body and mode==&"rank" and body.has_meta(TAG):
		mode=&"ready";_wait=1.65

func _drop()->void:
	if car!=null:car.release();car=null
	mode=&"idle"

func _physics_process(dt:float)->void:
	if not is_instance_valid(visit) or not visit.active() or visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open:return
	if not regional.route.ready:return
	_tick_retiring(dt)
	if mode==&"idle":
		_scan-=dt
		if _scan<=0.:_scan=.50;_offer_rank()
		return
	if not is_instance_valid(vehicle()):_drop();return
	var held:bool=car.body.has_meta(TAG)
	match mode:
		&"rank":
			if not held and visit.visitor.global_position.distance_to(car.body.global_position)>96. and not regional._visible(car.body.global_position):_drop()
		&"ready":
			if not held:mode=&"rank";return
			_wait-=dt
			if _wait<=0.:mode=&"driving"
		&"driving":
			car.tick(dt)
			if car.hold_time>0.:
				mode=&"arrived";stops+=1;journeys+=1;_wait=3.8
		&"arrived":
			# Existing passenger controller tests right-hand curb and keeps the
			# passenger aboard if people/objects temporarily obstruct both doors.
			if held:return
			_wait-=dt
			if _wait<=0.:_offer_return()

func _offer_rank()->void:
	var minute:=posmod(clock.now(),1440)
	if minute<IN_SERVICE_FROM or minute>=IN_SERVICE_TO or visit.fleet.visual==null:return
	# Do not activate the extra optional rank car just because somebody
	# drives a player-owned car past it, or is actively using the phone.
	if visit.fleet.aboard or not visit.visitor.enabled or visit.visit_controls.phone_focus:return
	var p:Vector3=visit.visitor.global_position
	for d in 2:
		var run:=leg(d);var start:=run.pose(0.).origin
		if start.distance_squared_to(p)>RANK_RANGE*RANK_RANGE:continue
		if regional._visible(start):rank_denials.x+=1;continue
		if retiring!=null and is_instance_valid(retiring.body) and retiring.body.global_position.distance_to(start)<8. and retiring.speed>.085:continue
		if start.distance_to(_ended_position)<7.:continue
		var candidate:=RoadCar.new()
		var row:={"id":-70000-_trip_serial,"direction":d,"depart":clock.now(),"station":0.}
		var look:={"model":"opel_astra_g","tint":"c1ad74","role":&"regional_shared_taxi","driver_model":0,"driver_id":DRIVER,"label":"ТАКСӢ","stripe":"575044"}
		if not candidate.mount(self,row,run,look):rank_denials.y+=1;continue
		# Paused cab at the rank; its four native wheels and occupant already
		# exist. Unseen materialization is never a passenger motion shortcut.
		if not candidate.skin.set_detail(true):
			rank_denials.z+=1;candidate.release();continue
		car=candidate;direction=d;mode=&"rank";_trip_serial+=1;_ended_position=Vector3.INF
		return

func _offer_return()->void:
	var back:=leg(1-direction)
	var old:Transform3D=car.body.global_transform
	var start:=back.pose(0.)
	if old.origin.distance_to(start.origin)<.17 and (-old.basis.z).dot(-start.basis.z)>.92:
		# At Panj both legs share the exact local berth before the join.
		# Keep the existing car and seated driver; no new body or relocation.
		direction=1-direction;car.direction=direction;car.track=back
		car.s=0.;car.speed=0.;car.hold_time=0.;car._scan=0.;mode=&"rank";return
	if direction==1:
		# On the narrow village street the return arrival and outbound rank
		# sit on different sections. Continue out naturally after unloading.
		if retiring!=null:return
		car.track=leg(direction,true);car.hold_time=0.;car._scan=0.
		_ended_position=old.origin;retiring=car;car=null;mode=&"idle";_scan=.25
	else:
		# Never fake a reversal, cross active traffic, or teleport a parked
		# body to cure noncoincident source endpoints.
		if visit.visitor.global_position.distance_to(old.origin)>78. and not regional._visible(old.origin):_drop()
		else:_wait=.35

func _tick_retiring(dt:float)->void:
	if retiring==null:return
	if not is_instance_valid(retiring.body):retiring=null;return
	retiring.tick(dt)
	var far:float=retiring.body.global_position.distance_to(visit.visitor.global_position)
	if (retiring.hold_time>4. and far>18. or far>104.) and not regional._visible(retiring.body.global_position):
		retiring.release();retiring=null

func _exit_tree()->void:
	_drop()
	if retiring!=null:retiring.release();retiring=null
