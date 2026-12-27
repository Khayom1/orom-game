extends Node
## A single host runs the original booked household taxi/Sprinter services.
## Guests can observe but cannot book, drive or author traffic with a snapshot.
const Route:=preload("regional_traffic_route.gd")
const Car:=preload("regional_traffic_car.gd")
const Floor:=preload("room_road_support.gd")
const Vision:=preload("regional_traffic_visibility.gd")
const Taxi:=preload("school_taxi_service.gd")
const Bus:=preload("school_minibus_service.gd")
const Book:=preload("school_taxi_register.gd")
const TransitSkin:=preload("panj_service_skin.gd")
const Fit:=preload("traffic_cabin_fit.gd")
const BusSeats:=preload("school_minibus_cabin.gd")
const Seat:=preload("res://game/people/seated_near.gd")
const Calendar:=preload("res://game/people/district_schedule.gd")
const DIR:=preload("res://game/people/district_people.gd")
const MAX_MODELS:=3
const EXPIRE:=1.7
const TYPES:=[&"regional_school_taxi",&"regional_school_minibus"]
const PHASES:=["stand","panj_stand","outbound","inbound","home_pickup","class_wait","return_board","home_walk","child_drop_wait","idle"]
var visit:CanvasLayer
var world:Node3D
var clock:Day
var route:=Route.new()
var d:Node3D
var bus:Node
var taxis:Node
var support:Node3D
var remote_eyes:Array=[]
var recently_received:=EXPIRE+1.
var seq_seen:=-1
var authority:=false
var foot_view:Node3D
var foot_samples:=[]
var foot_seq:=-1
var foot_age:=EXPIRE+1.
var pool:=preload("res://game/people/people_art.gd").new()
var ghosts:={}
var records:={}
var lookup:={}
var leases:={}
class Day extends RefCounted:
	const START:=476.
	var source:Callable
	var elapsed:float:
		get:return float(source.call())-START
	func now()->int:return floori(float(source.call()))
func setup(s:CanvasLayer,c:Callable)->void:
	visit=s;world=s.world;clock=Day.new();clock.source=c
	authority=visit.lan_role=="host"
	for i in Calendar.PEOPLE.data.size():lookup[Calendar.PEOPLE.data[i].id]=i
	if not authority:
		foot_view=preload("res://game/people/shared_resident_view.gd").new()
		foot_view.name="ObservedTransitPedestrians";world.add_child(foot_view);foot_view.setup(visit);return
	route.begin(world)
	support=Floor.new();support.name="RoomTransitRoadSupport";world.add_child(support);support.setup(world.corridor)
	# Pure roster/geometry owner for the original passenger lease and footway
	# controllers; never enable its Solo neighborhood/household simulation.
	d=DIR.new();d.name="HostPassengerRegister";world.add_child(d);d.set_physics_process(false)
	d.set_meta(&"room_transit_owner",weakref(self))
	d.session=visit;d.land=world;d.player=visit.visitor;d.clock_source=c
	d._shape.height=1.73;d._shape.radius=.28
	for member:Dictionary in Calendar.PEOPLE.data:d.rows[member.id]=member
	# Transit needs measured foot support and actual Panj route anchors, not
	# facade-neighbor searches, a classroom renderer, speech, or extra HUD.
	d.village_school=preload("res://game/people/village_classroom.gd").new();d.add_child(d.village_school)
	bus=Bus.new();bus.name="SchoolMinibusService";add_child(bus);bus.d=d;bus.setup(self)
	taxis=Taxi.new();taxis.name="SchoolMarketTaxis";add_child(taxis);taxis.d=d;taxis.setup(self)
func road_space()->PhysicsDirectSpaceState3D:return world.get_world_3d().direct_space_state
func traffic_guard_mask()->int:return Car.GUARD|Floor.REMOTE_FOOT
func traffic_support_mask()->int:return 1|Floor.REMOTE_FLOOR
func _visible(p:Vector3,profile:Dictionary={})->bool:return Vision.observed(visit,world,p,profile)
func interest_eye(at:Vector3,viewer:Vector3)->Vector3:
	var best:=viewer
	for p:Vector3 in remote_eyes:
		if p.distance_squared_to(at)<best.distance_squared_to(at):best=p
	return best
func observers(positions:Array)->void:
	if not authority:return
	remote_eyes.clear()
	for p:Vector3 in positions:
		if remote_eyes.size()<2 and p.is_finite():remote_eyes.append(p)
	support.refresh(remote_eyes,visit.visitor.global_position)
func _physics_process(dt:float)->void:
	if authority:
		if not route.ready:route.advance();return
		d._anchors()
		# Completed riders enter a stationary handoff in the native Solo
		# controller; the room's shared workplace/classroom projection takes
		# over that identity rather than leaving an extra host-only body.
		for id:String in d.walkers.keys():d._remove(id)
		return
	foot_age+=dt
	if foot_age>EXPIRE and foot_seq>=0:
		foot_samples.clear();foot_view.apply_shared_residents([]);foot_seq=-1
	recently_received+=dt
	if recently_received>EXPIRE:
		if not ghosts.is_empty() or not records.is_empty() or not leases.is_empty():_clear()
		return
	for id:int in ghosts:
		var g:Dictionary=ghosts[id]
		g.t=minf(1.,g.t+dt/.22)
		var n:StaticBody3D=g.node;var last:=n.global_position
		var target:=Transform3D(g.from.basis.slerp(g.target.basis,g.t),g.from.origin.lerp(g.target.origin,g.t))
		n.follow(target,visit.visitor.global_position)
		var moved:=n.global_position.distance_to(last)
		if moved>.0001 and moved<2.:g.skin._roll(moved,0.)
		g.skin._braking(float(g.speed)<.2)
func _vehicle_record(id:int,mode:String,car:RefCounted,seats:Dictionary)->Array:
	if not is_instance_valid(car) or not is_instance_valid(car.body) or not PHASES.has(mode):return []
	var passengers:=PackedByteArray();passengers.resize(6);passengers.fill(255)
	for who:String in seats:
		var slot:int=seats[who]
		if lookup.has(who) and slot>=0 and slot<(6 if id==10 else 4):passengers[slot]=lookup[who]
	return [id,PHASES.find(mode),car.body.global_transform,float(car.speed),passengers]
func rows(eye:Vector3)->Array:
	var near:=[];var out:=[]
	if not authority or not is_instance_valid(taxis):return out
	for u:Dictionary in taxis.units:
		if not u.car:continue
		var riders:={}
		for r:RefCounted in u.riders:riders[r.id]=r.slot
		var row:=_vehicle_record(u.n,u.phase,u.car,riders)
		if not row.is_empty():near.append([eye.distance_squared_to(row[2].origin),row])
	if is_instance_valid(bus) and is_instance_valid(bus.car):
		var row:=_vehicle_record(10,bus.phase,bus.car,bus.boarded)
		if not row.is_empty():near.append([eye.distance_squared_to(row[2].origin),row])
	near.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0] if a[0]!=b[0] else a[1][0]<b[1][0])
	for i in mini(MAX_MODELS,near.size()):
		if near[i][0]<190.*190.:out.append(near[i][1])
	return out
func lease_mask()->PackedByteArray:
	var bits:=PackedByteArray();bits.resize(ceili(Calendar.PEOPLE.data.size()/8.));leases.clear()
	if authority and is_instance_valid(d):
		for id:String in d.taxi_claims:
			if not lookup.has(id):continue
			leases[id]=true;var j:int=lookup[id];bits[j>>3]|=1<<(j%8)
	return bits
func _drop(id:int)->void:
	if not ghosts.has(id):return
	var g:Dictionary=ghosts[id]
	g.skin.retire()
	if is_instance_valid(g.node):g.node.collision_layer=0;g.node.hide();g.node.queue_free()
	ghosts.erase(id)
func _clear()->void:
	for id:int in ghosts.keys():_drop(id)
	records.clear();leases.clear();seq_seen=-1
func _exit_tree()->void:
	if not authority:
		_clear()
		if is_instance_valid(foot_view):foot_view.queue_free()
	if is_instance_valid(support):support.queue_free()
	if is_instance_valid(d):d.queue_free()
func _mount(id:int,row:Array)->Dictionary:
	var p:Transform3D=row[2]
	var node:=preload("room_transit_hull.gd").new();node.collision_layer=0;node.collision_mask=0;node.name="ObservedTransit"+str(id);node.set_meta("replicated",true);world.add_child(node);node.global_transform=p
	var is_bus:=id==10;var driver:String=Book.MINIBUS_DRIVER if is_bus else Book.DRIVERS[id]
	var spec:={"model":"mercedes_sprinter" if is_bus else "opel_astra_g","role":TYPES[int(is_bus)],"label":"" if is_bus else "ТАКСӢ","tint":"d4c6aa" if is_bus else "cabd9a","driver_model":0 if is_bus or id%2==0 else 4,"driver_id":driver,"household_driver":Calendar.PEOPLE.data[lookup[driver]]}
	if not is_bus:spec.merge({"taxi_driver_style":id,"stripe":"715936"})
	else:
		for model:Dictionary in preload("res://game/yozgand/road_vehicle_catalog.gd").ROSTER.data.models:
			if model.model=="mercedes_sprinter":spec.traffic_profile=model;break
	node.setup(spec)
	var skin:=TransitSkin.new()
	if not skin.mount(node,visit.fleet.visual,TYPES[int(is_bus)],spec):
		node.queue_free();return {}
	node.set_meta("taxi_driver",driver)
	return {"node":node,"skin":skin,"from":p,"target":p,"t":1.,"speed":0.,"seats":{}}
func apply(rows_in:Array,mask:PackedByteArray,seq:int)->void:
	if authority or not is_instance_valid(visit.fleet) or visit.fleet.visual==null:return
	if seq_seen>=0 and recently_received<=EXPIRE:
		var gap:=posmod(seq-seq_seen,65536)
		if gap==0 or gap>=32768:return
	seq_seen=seq;recently_received=0.;leases.clear()
	for j in Calendar.PEOPLE.data.size():
		if mask[j>>3]&(1<<(j%8)):leases[Calendar.PEOPLE.data[j].id]=true
	records.clear()
	for row:Array in rows_in:records[row[0]]=row
	for id:int in ghosts.keys():
		if not records.has(id):_drop(id)
	var detailed:=-1
	var nearest:=17.*17.
	for id:int in records:
		var gap:float=visit.visitor.global_position.distance_squared_to(records[id][2].origin)
		if gap<nearest:nearest=gap;detailed=id
	for id:int in records:
		var row:Array=records[id];var target:Transform3D=row[2]
		if visit.visitor.global_position.distance_squared_to(target.origin)>190.*190.:_drop(id);continue
		if not ghosts.has(id):
			var g:=_mount(id,row)
			if g.is_empty():continue
			ghosts[id]=g
		var g:Dictionary=ghosts[id]
		if g.node.global_position.distance_squared_to(target.origin)>30.*30.:
			_drop(id);continue # do not interpolate a stream discontinuity
		g.from=g.node.global_transform;g.target=target;g.speed=row[3];g.t=0.
		var phase:String=PHASES[row[1]]
		g.node.set_meta("transit_phase",phase)
		if id!=10:g.skin.set_taxi_destination("Панҷ" if phase in ["stand","outbound"] else "Ёзғанд")
		var near:bool=id==detailed
		g.skin.set_detail(near)
		var seated:Dictionary=g.seats;var ids:PackedByteArray=row[4];var register_seats:={}
		for k in ids.size():
			var ordinal:int=ids[k]
			if ordinal!=255:register_seats[k]=Calendar.PEOPLE.data[ordinal].id
			if seated.has(k) and (not near or ordinal==255 or seated[k].id!=ordinal):
				seated[k].seat.hide();seated[k].seat.queue_free();seated.erase(k)
			if not near or ordinal==255 or seated.has(k):continue
			var who:Dictionary=Calendar.PEOPLE.data[ordinal];var sc:=pool.get_scene(who.art,false)
			if not sc:continue
			var seat:Node3D
			if id==10:seat=BusSeats.mount(g.node,who,sc,k)
			elif Book.allowed_seat(who,k):
				seat=Seat.new();g.node.add_child(seat);seat.setup(who,sc,false);seat.position=Book.SEATS[k];seat.rotation.y=PI;seat.freeze_cabin_pose();Fit.fit_taxi_passenger(g.node,seat,k)
			if is_instance_valid(seat):seated[k]={"id":ordinal,"seat":seat}
		g.node.set_meta("passenger_seats",register_seats)
	# Packets may be reordered: retiring a foot rider when they occupy a real
	# seat never depends on the next pedestrian packet arriving first.
	if not foot_samples.is_empty():_refresh_walkers()

func _foot_row(near:Array,r:RefCounted,state:int,eye:Vector3)->void:
	if not is_instance_valid(r) or not is_instance_valid(r.body) or not r.body.is_inside_tree() or not r.body.visible or not lookup.has(r.id) or not d.taxi_claims.has(r.id):return
	var pos:Vector3=r.body.global_position;var gap:=pos.distance_squared_to(eye)
	if gap>57.*57.:return
	near.append([gap,[lookup[r.id],pos,float(r.body.y_face),r.body.gait_speed>.13,state]])
func walker_rows(eye:Vector3)->Array:
	var near:=[];var rows0:=[]
	if not authority or not is_instance_valid(taxis):return rows0
	for e:Dictionary in taxis.offboard:
		var r:RefCounted=e.r
		if e.state in ["to_rank","delivering","visit"]:_foot_row(near,r,1 if r.arrived else 0,eye)
	for e:Dictionary in bus.riders.values():
		if e.state in ["to_stop","school_walk","early_home_walk","home_walk"]:
			_foot_row(near,e.r,1 if e.r.arrived else (3 if e.state in ["early_home_walk","home_walk"] else 2),eye)
	near.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0] if a[0]!=b[0] else a[1][0]<b[1][0])
	for i in mini(5,near.size()):rows0.append(near[i][1])
	return rows0
func apply_walkers(rows0:Array,seq:int)->void:
	if authority or not is_instance_valid(foot_view):return
	var gap:=posmod(seq-foot_seq,65536)
	if foot_seq>=0 and foot_age<=EXPIRE and (gap==0 or gap>=32768):return
	foot_age=0.;foot_seq=seq;foot_samples=rows0
	_refresh_walkers()
func _refresh_walkers()->void:
	var within:=[];var seated:={}
	for rec:Array in records.values():
		for j:int in rec[4]:
			if j!=255:seated[Calendar.PEOPLE.data[j].id]=true
	for r:Array in foot_samples:
		if not seated.has(r[0]) and leases.has(r[0]) and r[1].distance_squared_to(visit.visitor.global_position)<=62.*62.:within.append(r)
	foot_view.apply_shared_residents(within)
