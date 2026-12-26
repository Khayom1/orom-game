extends Node
const Track=preload("school_taxi_track.gd")
const Book=preload("school_taxi_register.gd")
const Person=preload("school_taxi_rider.gd")
const Car=preload("regional_traffic_car.gd")
const Calendar=preload("res://game/people/district_schedule.gd")
var reg:Node
var d:Node3D
var units:Array=[]
## Ten persistent taxi identities share two physical rank paths and only
## stream local bodies. Journeys belong to people, not to the taxi that
## dropped them off: the next driver can bring them home after class/work.
var tracks:Array=[]
var offboard:Array=[]
var assigned:Dictionary={}
# Only this controller may release its own resident claims.
var owned_claims:Dictionary={}
var used_on:Dictionary={}
var ranks_ready:=false
var poll:=0.
var dispatches:=0
var arrivals:=0
var boardings:=0
var homecomings:=0
var rank_swaps:=0
var reservations:Dictionary={}
var shopper_minute:=-1
var due_shoppers:Array[String]=[]
var school_day:=-1
var pending_manifest:Array=[[],[]]
const NEAR_CAP:=4
# Game minutes use the existing shared clock (one minute per game second).
# Depart independently when an incoming car needs the bay; a late or empty
# opposite terminal must never lock the entire inter-town service.
const MIN_DWELL:=5.0
const MAX_DWELL:=22.0
const LOADED_HEADWAY:=32.0
const RANK_CLEAR_M:=8.5
const MAX_WAIT_DOOR:=6.0
const ADJACENT_BAY_WAIT:=12.0
const ADJACENT_BAY_HOLD:=16.0
const SHIFT_START:=340.
const SHIFT_END:=1150.
const OFF_DUTY_CLEARANCE:=250.
# Existing residents from both villages; only genuine, mapped addresses.
# No fake worker or phantom passenger gets created when demand is low.
# The daily household calendar supplies optional market journeys. A
# warm start may reconstruct an existing trip, never pick arbitrary names.
static func _trip_destination(id:String)->String:
	return {"school":"panj_school","pharmacy":"panj_pharmacy","seller":"panj_bazaar"}.get(Book.purpose(id),"panj_bazaar")
static func scheduled_trip(row:Dictionary,stamp:int,outbound:bool)->Dictionary:
	var id:=String(row.id)
	if Book.Ownership.owns_car(id) or id in Book.DRIVERS or not Book.FOOTWAYS.data.has(str(int(row.address))):return {}
	var duty:=Calendar.at(row,stamp)
	if duty.get("activity","")!="journey" or duty.get("phase","")!=("outbound" if outbound else "return"):return {}
	if duty.get("mode","")!="regional":return {}
	var purpose:=Book.purpose(id)
	var expected_purpose: String="work" if purpose in ["pharmacy","seller"] else purpose
	if duty.get("purpose","")!=expected_purpose:return {}
	var site:=_trip_destination(id)
	if String(duty.get("destination_site" if outbound else "origin_site",""))!=site:return {}
	return duty
func _scheduled_ids(now:float,outbound:bool,shopping_only:bool=false)->Array[String]:
	var result: Array[String]=[]
	var deadlines:Dictionary={}
	for id:String in d.rows:
		if shopping_only and Book.purpose(id)!="shopping":continue
		if not _eligible(id):continue
		var duty:=scheduled_trip(d.rows[id],floori(now),outbound)
		if duty.is_empty():continue
		# Optional taxi trips only cover the actual market shopping
		# journey, not a worker whose job happens to be at the bazaar.
		if shopping_only and duty.get("purpose","")!="shopping":continue
		result.append(id);deadlines[id]=int(duty.get("arrive_abs",0))
	result.sort_custom(func(a:String,b:String)->bool:
		return deadlines[a]<deadlines[b] or deadlines[a]==deadlines[b] and a<b)
	return result
# No new service is reconstructed outside the same calendar window used
# to book ordinary passengers. An existing late ride is allowed to finish.
static func service_window(now:float)->bool:
	var minute:=fposmod(now,1440.)
	return minute>=SHIFT_START and minute<=SHIFT_END

func setup(owner:Node)->void:reg=owner
func _physics_process(dt:float)->void:
	if not reg or not reg.route.ready or not reg.visit.active() or reg.visit._app_paused or not reg.visit._app_focused or reg.visit.visit_controls.menu_open:return
	if not is_instance_valid(d):d=reg.world.get_node_or_null("DistrictMarketLife/DistrictResidents")
	if not is_instance_valid(d) or d.rows.is_empty():return
	var now:float=float(reg.clock.START)+reg.clock.elapsed
	if tracks.size()<2:
		var tr:=Track.new();tr.build(reg,tracks.size());tracks.append(tr);return
	if not ranks_ready:
		if not service_window(now):return
		_open(now)
	var eye:Vector3=d.player.global_position
	poll-=dt;var scan:=poll<=0.
	if scan:poll=.22
	_update(dt,now,eye,scan)
func _update(dt:float,now:float,eye:Vector3,scan:bool)->void:
	if not ranks_ready:return
	if scan and not service_window(now) and _try_close_shift(eye):return
	if scan:_demand(now);_exchange(now)
	_walks(dt,now,eye,scan)
	if scan:_offer_adjacent_home_bay(now)
	for u:Dictionary in units:_run(u,dt,now,eye,scan)
# Park the service logically only after its last customer reaches the
# destination and all bodies are outside the player's streaming envelope.
# No depot geometry or visible disappearance is implied. If a customer,
# driver-car interaction, or observed cab remains, keep the existing
# transport operation intact until the safe closure condition is met.
func _try_close_shift(eye:Vector3)->bool:
	if not offboard.is_empty() or not assigned.is_empty():return false
	for u:Dictionary in units:
		if not u.riders.is_empty() or _player_slot(u)>=0:return false
		if eye.distance_to(u.track.point(u.s))<=OFF_DUTY_CLEARANCE:return false
		if u.car and is_instance_valid(u.car.body):
			if eye.distance_to(u.car.body.global_position)<=OFF_DUTY_CLEARANCE or reg._visible(u.car.body.global_position):return false
			if bool(u.car.body.get_meta("player_taxi_boarding",false)):return false
	for u:Dictionary in units:
		if u.car:u.car.release()
		_cease(Book.DRIVERS[u.n])
	units.clear();reservations.clear();ranks_ready=false
	return true

func _ensure_lease(id:String)->bool:
	if d.taxi_claims.has(id):return owned_claims.has(id)
	if is_instance_valid(d.room_for(id)) or d.passage.trip.has(id):return false
	if d.walkers.has(id):
		var a:CharacterBody3D=d.walkers[id]
		# A current passerby must actually leave the observer before the
		# timetable can reclaim them at a distant doorway/cab.
		if is_instance_valid(a) and d._watched(a.global_position) and a.global_position.distance_squared_to(d.player.global_position)<45.*45.:return false
		d._remove(id)
	d.taxi_claims[id]=true;owned_claims[id]=true
	return true
func _cease(id:String)->void:
	if owned_claims.erase(id):d.taxi_claims.erase(id)
func _car(u:Dictionary,eye:Vector3)->void:
	var pos:Vector3=u.track.point(u.s);var dist:=eye.distance_to(pos)
	if u.car and dist>225. and _player_slot(u)<0:
		for rider in u.riders:rider.unseat()
		u.car.release();u.car=null
	if u.car or dist>210. or reg.visit.fleet.visual==null:return
	var live:=0
	for v in units:
		if v.car:live+=1
	if live>=NEAR_CAP:return
	# Nearby cars may not pop up in front of the main or handset camera.
	# The owner sees an opaque startup/menu cover while loading; parked
	# rank vehicles must already exist before the view is released.
	if dist<=182. and reg._visible(pos) and not reg.visit.game._loading:return
	var driver:String=Book.DRIVERS[u.n]
	if not _ensure_lease(driver):return
	var spec:Dictionary={"model":"opel_astra_g","tint":"cabd9a","stripe":"715936","label":"ТАКСӢ","role":&"regional_school_taxi","driver_model":0 if u.n%2==0 else 4,"driver_id":driver,"household_driver":d.rows[driver],"taxi_driver_style":int(u.n)}
	var n:=Car.new()
	if n.mount(reg,{"id":2300040+u.n,"depart":0,"direction":0,"station":u.s},u.track,spec):
		u.car=n
		n.body.set_meta("taxi_driver",driver)
		n.body.set_meta("passenger_limit",Book.SEATS.size())
		_label(u)
		if u.phase not in ["outbound","inbound"]:n.speed=0.
func _release_seated(u:Dictionary)->void:
	for r in u.riders:r.unseat()
func _curb(u:Dictionary,home:bool,idx:int)->Vector3:
	var t:Transform3D=u.track.pose(0. if home else u.track.market)
	var p:Vector3=u.track.home_curb if home else u.track.town_curb
	# Waiting people are staggered along the footway. No capsule overlap.
	# Panj riders stand on the outside of the west bay, not with their
	# capsule grazing the car's shoulder. The real door remains separate.
	var extra:Vector3=Vector3.ZERO if home else (u.track.town_curb-u.track.town_origin).slide(Vector3.UP).normalized()*.95
	return p+extra+t.basis.z*(.58+idx*.78)
func _town_path(u:Dictionary,slot:int,purpose:String)->PackedVector3Array:
	var town:Node3D=reg.world.panj
	var q:=_curb(u,false,slot)
	# Use the mapped civic crossing (legacy z=1530, local z=-42).
	# Its western approach must pass around the real footway furniture,
	# not through the parked car's front swept hull or a plan-view bench.
	var path:=PackedVector3Array([q])
	if tracks.size()==2 and u.track==tracks[1]:
		# The southern bay has another real planter at z~-36.5. Four
		# capsule-swept, measured corner points take each queue slot west
		# of it without rounding through the vehicle or other queue.
		var turn:Vector2=[Vector2(-21.5,-38.0),Vector2(-21.5,-38.0),Vector2(-21.75,-39.25),Vector2(-21.25,-37.25)][clampi(slot,0,3)]
		path.append(town.to_global(Vector3(turn.x,0.,turn.y)))
	path.append(town.to_global(Vector3(-21.9,0.,-42.)))
	var old:=Book.panj_path(town,q,purpose)
	if purpose=="school":return path
	if purpose=="pharmacy":
		# The existing west-side pharmacy walk has two furniture posts.
		# Stay outside them, then rejoin the original service frontage.
		path.append(town.to_global(Vector3(-19.8,0.,-46.5)))
		path.append(town.to_global(Vector3(-19.5,0.,-59.5)))
		for i in range(2,old.size()):path.append(old[i])
	else:
		path.append(town.to_global(Vector3(-12.,0.,-42.)))
		path.append(town.to_global(Vector3(-6.,0.,-42.)))
		for i in range(3,old.size()):path.append(old[i])
	return path
func _back_to_queue(u:Dictionary,e:Dictionary,now:float)->void:
	var r:RefCounted=e.r
	var at:Vector3=r.body.global_position if is_instance_valid(r.body) else r.position
	var queue:=_curb(u,bool(e.home),int(r.slot))
	r.start(PackedVector3Array([at,queue]))
	if is_instance_valid(r.body):r.body.follow_once(PackedVector3Array([queue]))
	e.retry_door_at=now+MAX_WAIT_DOOR
func _release_door_walkers(u:Dictionary,now:float)->void:
	for e in offboard:
		if e.state=="to_rank" and e.bay==u.bay and e.home==(u.phase=="stand") and e.r.at_door:
			_back_to_queue(u,e,now)
func _drive(u:Dictionary,dt:float,eye:Vector3,goal:float)->bool:
	if u.car:
		u.car.end_station=goal;u.car.tick(dt);u.s=u.car.s
	else:
		var pos:Vector3=u.track.point(u.s);var dist:=pos.distance_to(eye)
		# Far simulation is budgeted in game-time: one second of the game
		# clock represents one minute. Only accelerate outside all view.
		# Do not let a newly observed lane jump across its assembly radius.
		if dist<180.:return false # no phantom taxi can arrive beside the observer
		var next:float=u.track.driver_virtual_advance(u.s,u.phase=="outbound",dt,int(u.n)) if dist>205. else u.s+dt*u.track.cap(u.s)
		u.s=minf(goal,next)
	return u.s>=goal-.026
func _handoff(r:RefCounted,home:bool=false)->void:
	if home:d.taxi_visits.erase(r.id)
	else:d.taxi_visits[r.id]={"pharmacy":"panj_pharmacy","school":"panj_school","seller":"panj_bazaar"}.get(Book.purpose(r.id),"panj_bazaar")
	_cease(r.id)
	# Same visible walker is handed to the resident manager rather than
	# popping under another sign. The district's normal schedule then applies.
	if is_instance_valid(r.body):
		var actor:CharacterBody3D=r.body
		var duty:Dictionary=d.duties.get(r.id,{})
		var site: String=("home_%d"%int(r.p.address)) if home else {"pharmacy":"panj_pharmacy","school":"panj_school","seller":"panj_bazaar"}.get(Book.purpose(r.id),"panj_bazaar")
		# A handoff ends the flat, authored street trip. New indoor/class
		# posts use their measured floor and their own occupation cadence.
		if actor.has_meta(&"planar_trip"):actor.remove_meta(&"planar_trip")
		if actor.has_meta(&"street_trip"):actor.remove_meta(&"street_trip")
		actor.site=site;actor.set_meta("site",site)
		actor.reassign("arrival",PackedVector3Array([actor.global_position]))
		if duty.get("site","")==site and d.landmarks.has(site) and duty.get("activity","") not in ["class","class_break"]:
			var path:PackedVector3Array=d._route(r.p,duty)
			if not path.is_empty():actor.reassign(duty.activity,path)
		d.walkers[r.id]=actor;r.body=null
	r.phase="duty"
func _label(u:Dictionary)->void:
	if not u.car:return
	var dest: String="Панҷ" if u.phase in ["stand","outbound"] else "Ёзғанд"
	u.car.body.set_meta("next_rank",dest)
	for part in u.car.skin_root.get_children() if is_instance_valid(u.car.skin_root) else []:
		if part is Label3D:part.text="ТАКСӢ · "+dest

func _eligible(id:String)->bool:
	var bus:=reg.get_node_or_null("SchoolMinibusService")
	if is_instance_valid(bus) and bus.has_method("claims_resident"):
		if bus.claims_resident(id):return false
		# A ready school fleet has its own working driver, just as the ten
		# ordinary taxis do. Do not book that driver as a shopper on a long
		# intertown journey which can outlast the next morning's reservation.
		# Their ordinary home life remains unchanged; absent/unready bus
		# leaves the resident eligible for ordinary trips.
		if bus.track!=null and not bus.profile.is_empty() and id==String(bus.DRIVER):return false
	return not assigned.has(id) and not Book.Ownership.owns_car(id) and not id in Book.DRIVERS and d.rows.has(id) and Book.FOOTWAYS.data.has(str(int(d.rows[id].address)))
func _new(id:String,track:RefCounted,home:bool,bay:int,slot:int)->Variant:
	if not _eligible(id) or not _ensure_lease(id):return null
	var row:Dictionary=d.rows[id];var u:Dictionary={"track":track}
	var path:=Book.house_path(row,_curb(u,true,slot)) if home else _town_path(u,slot,Book.purpose(id))
	if not home:path.reverse()
	if path.size()<2:_cease(id);return null
	var r:=Person.new();r.prepare(d,row,path,slot);assigned[id]=r
	return r
func _go_rank(r:RefCounted,home:bool,bay:int,now:float)->void:
	offboard.append({"r":r,"state":"to_rank","home":home,"bay":bay,"due":now})
func _open(now:float)->void:
	if not service_window(now):return
	# A saved world opens mid-service: these are six trips already in
	# progress, not six cars teleporting away from the newly watched rank.
	var fractions:=[.82,.51,.22,.82,.51,.22]
	var startup_out:=_scheduled_ids(now,true)
	var startup_back:=_scheduled_ids(now,false)
	for i in 10:
		var bay:=i%2;var t:RefCounted=tracks[bay];var phase:="stand";var s:=0.
		if i in [2,3]:phase="panj_stand";s=t.market
		elif i>=4:
			phase="outbound" if i<7 else "inbound"
			s=t.service_station(i<7,fractions[i-4])
		var u:Dictionary={"n":i,"bay":bay,"track":t,"s":s,"phase":phase,"car":null,"riders":[],"board_at":now,"stand_since":now,"cycles":0,"player_arrival_hold":false}
		units.append(u);var has_driver:=_ensure_lease(Book.DRIVERS[i])
		if i>=4 and has_driver:
			var ready:Array=startup_out if phase=="outbound" else startup_back
			while not ready.is_empty():
				var id:String=ready.pop_front()
				var r=_new(id,t,phase=="outbound",bay,0)
				if not r:continue
				r.slot=_free_slot(u,r)
				if r.slot>=0:
					r.board();u.riders.append(r);used_on[r.id]=floori(now/1440.);break
				r.retire();assigned.erase(r.id);_cease(r.id)
	# Queue only actual calendar returns that could not occupy a
	# reconstructed in-progress ride. No fabricated market visitors.
	for n in startup_back.size():
		var bay:=n%2;var place:=_free_queue_place(false,bay)
		if place<0:continue
		var r=_new(startup_back[n],tracks[bay],false,bay,place)
		if r:_go_rank(r,false,bay,now);used_on[r.id]=floori(now/1440.)
	ranks_ready=true
func _free_queue_place(home:bool,bay:int)->int:
	var used:Dictionary={}
	for e in offboard:
		if e.state=="to_rank" and e.home==home and e.bay==bay:used[int(e.r.slot)]=true
	for i in Book.SEATS.size():
		if not used.has(i):return i
	return -1
func _queue_size(home:bool,bay:int)->int:
	var count:=0
	for e in offboard:
		if e.state=="to_rank" and e.home==home and e.bay==bay:count+=1
	for u in units:
		if u.bay==bay and u.phase==("stand" if home else "panj_stand"):count+=u.riders.size()
	return count
func _demand(now:float)->void:
	var day:=floori(now/1440.);var minute:=fposmod(now,1440.)
	# Keep an actual daily manifest pending until a verified path, free
	# queue place and resident claim are all available. Never enqueue the
	# same resident twice or wrap a full queue onto an occupied position.
	if school_day!=day:
		school_day=day
		pending_manifest=Book.manifest(d.rows,day)
	if minute>=345. and minute<760.:
		for bay in 2:
			for id:String in pending_manifest[bay].duplicate():
				if used_on.get(id,-1)==day:
					pending_manifest[bay].erase(id);continue
				# A child must travel before school, not be booked as a
				# late substitute at noon after the real morning deadline.
				if Book.purpose(id)=="school" and minute>=430.:
					pending_manifest[bay].erase(id);continue
				if Book.Ownership.owns_car(id):
					pending_manifest[bay].erase(id);continue
				var place:=_free_queue_place(true,bay)
				if place<0:break
				var r=_new(id,tracks[bay],true,bay,place)
				if r:
					used_on[id]=day;_go_rank(r,true,bay,now)
					pending_manifest[bay].erase(id)
	# Additional errands follow the existing family calendar, never a
	# rotating pool of unrelated people. Cache one calculation per game minute.
	if not service_window(now):return
	var stamp:=floori(now)
	if shopper_minute!=stamp:
		shopper_minute=stamp;due_shoppers=_scheduled_ids(now,true,true)
	for bay in 2:
		if _queue_size(true,bay)>=1:continue
		var place:=_free_queue_place(true,bay)
		if place<0:continue
		for id:String in due_shoppers:
			if used_on.get(id,-1)==day or not _eligible(id):continue
			var r=_new(id,tracks[bay],true,bay,place)
			if r:
				_go_rank(r,true,bay,now);used_on[id]=day;break
func _reclaim(r:RefCounted,path:PackedVector3Array)->bool:
	if d.taxi_claims.has(r.id) and not owned_claims.has(r.id):return false
	if is_instance_valid(r.body):
		var foot:Vector3=r.body.global_position;r.start(path);r.position=foot
		r.body.follow_once(PackedVector3Array([path[0],path[1]]));return true
	if is_instance_valid(d.room_for(r.id)) or d.passage.trip.has(r.id):return false
	if d.walkers.has(r.id):
		var a:CharacterBody3D=d.walkers[r.id]
		if is_instance_valid(a):
			# Walk all the way from the actual work/market post, never
			# replace a watched person with a copy parked at the rank.
			var q:=a.global_position
			if Vector2(q.x-path[0].x,q.z-path[0].z).length()<24.:
				d.walkers.erase(r.id);d.taxi_claims[r.id]=true;owned_claims[r.id]=true;r.body=a;r.start(path);r.position=q
				a.retiring=false;a.follow_once(PackedVector3Array([path[0],path[1]]));return true
	if not _ensure_lease(r.id):return false
	r.start(path);return true
func _walks(dt:float,now:float,eye:Vector3,scan:bool)->void:
	for i in range(offboard.size()-1,-1,-1):
		var e:Dictionary=offboard[i];var r:RefCounted=e.r;var t:RefCounted=tracks[e.bay]
		if e.state=="visit":
			# A passenger with a market errand uses the existing bazaar
			# browse/buy frontage circuit, not a worker shift or frozen pose.
			if scan and r.phase=="at_site":
				r.step(.22,eye)
				if is_instance_valid(r.body) and r.body.guided and d.landmarks.has("panj_bazaar"):
					var aisle:PackedVector3Array=d._route(r.p,{"site":"panj_bazaar","activity":"shopping","lane":r.slot})
					if not aisle.is_empty():r.body.reassign("shopping",aisle)
			if not scan or now<e.due:continue
			var other:int=1-int(e.bay)
			if _queue_size(false,other)<_queue_size(false,e.bay):e.bay=other;t=tracks[other]
			var place:=_free_queue_place(false,int(e.bay))
			if place<0:continue # wait at the real errand site, not a crowded road
			var p:=_town_path({"track":t},place,Book.purpose(r.id));p.reverse()
			if _reclaim(r,p):r.slot=place;e.state="to_rank"
		elif e.state=="delivering":
			r.step(dt,eye)
			if not r.arrived:continue
			if not e.home and Book.purpose(r.id)=="shopping":r.phase="at_site"
			else:_handoff(r,e.home)
			if e.home:
				homecomings+=1;assigned.erase(r.id);offboard.remove_at(i)
			else:
				var until:=int({"p019_n03":730,"p016_n05":730,"p016_n02":790,"bog_rustam":857,"p019_n01":920}.get(r.id,0))
				e.due=maxf(now+42.,floorf(now/1440.)*1440.+until);e.state="visit"
		elif e.state=="to_rank":r.step(dt,eye)
# The village rank is one kerb with two neighbouring bays. A real resident
# already waiting at an empty bay must not ignore a usable taxi eight metres
# away. Only transfer on the same mapped roadside, as a collision-aware walk;
# never teleport, invent a rider, or change the actual destination.
func _offer_adjacent_home_bay(now:float)->void:
	for e:Dictionary in offboard:
		if e.state!="to_rank" or not e.home or e.r.at_door or not e.r.arrived:continue
		var r:RefCounted=e.r
		var own:=_occupant(true,e.bay)
		if not own.is_empty() and own.car and _free_slot(own,r)>=0:
			e.erase("rank_wait_since");continue
		if not is_instance_valid(r.body):continue
		if not e.has("rank_wait_since"):e.rank_wait_since=now
		if now-float(e.rank_wait_since)<ADJACENT_BAY_WAIT:continue
		var other:=1-int(e.bay)
		var available:=_occupant(true,other)
		if available.is_empty() or not available.car or _free_slot(available,r)<0:continue
		var place:=_free_queue_place(true,other)
		if place<0:continue
		var foot:Vector3=r.body.global_position
		var queue:=_curb(available,true,place)
		# Both Yozgand taxi bays lie along the same straight outer kerb.
		# A short bound prevents future map changes from authorising a
		# new crossing instead of this neighbouring-bay transfer.
		if foot.slide(Vector3.UP).distance_to(queue.slide(Vector3.UP))>13.0:continue
		r.start(PackedVector3Array([foot,queue]));r.slot=place
		r.body.follow_once(PackedVector3Array([queue]))
		e.bay=other;e.transfer_until=now+ADJACENT_BAY_HOLD
		e.erase("rank_wait_since")
func _waiting_for_adjacent_transfer(u:Dictionary,now:float)->bool:
	if u.phase!="stand":return false
	for e:Dictionary in offboard:
		if e.state=="to_rank" and e.home and e.bay==u.bay and now<float(e.get("transfer_until",0.)) and _free_slot(u,e.r)>=0:
			return true
	return false
func _occupant(home:bool,bay:int)->Dictionary:
	var ph:="stand" if home else "panj_stand"
	for u in units:
		if u.phase==ph and u.bay==bay:return u
	return {}
func _player_slot(u:Dictionary)->int:
	if u.car and is_instance_valid(u.car.body) and int(u.car.body.get_meta("local_transit_passenger",0))>0:
		return clampi(int(u.car.body.get_meta("player_taxi_seat",-1)),-1,Book.SEATS.size()-1)
	return -1
func _free_slot(u:Dictionary,r:RefCounted)->int:
	var occupied:Dictionary={}
	var player:=_player_slot(u)
	if player>=0:occupied[player]=true
	for rider in u.riders:occupied[int(rider.slot)]=true
	var minor:=int(r.p.get("age",0))<18 or String(r.p.get("category","")) in ["student","pre_school"]
	for slot in Book.SEATS.size():
		if not occupied.has(slot) and not (slot==0 and minor):return slot
	return -1
func _occupied_count(u:Dictionary)->int:
	return u.riders.size()+int(_player_slot(u)>=0)
func _board(u:Dictionary,now:float,eye:Vector3)->void:
	var home:bool=u.phase=="stand"
	if _occupied_count(u)>=Book.SEATS.size() or now<u.board_at:return
	if not u.car and eye.distance_to(u.track.point(u.s))<193.:return
	# Preserve exact NPC identity and reserved seat number. A minor or full
	# rear row cannot monopolise the board door indefinitely.
	var waiting:Dictionary={}
	for e in offboard:
		if e.state!="to_rank" or e.home!=home or e.bay!=u.bay:continue
		if _free_slot(u,e.r)<0 or now<float(e.get("retry_door_at",0.)):continue
		if e.r.at_door and e.r.arrived:waiting=e;break
		if e.r.at_door:
			# A blocked kerb can hold a real person, not every taxi forever.
			if now-float(e.get("door_since",now))<=MAX_WAIT_DOOR:return
			_back_to_queue(u,e,now)
			continue
		if e.r.arrived and waiting.is_empty():waiting=e
	if waiting.is_empty():return
	var r:RefCounted=waiting.r
	if not r.at_door:
		var door:Vector3=u.track.home_curb if home else u.track.town_curb
		r.start(PackedVector3Array([r.position,door]));r.at_door=true;waiting.door_since=now
		if is_instance_valid(r.body):r.body.follow_once(PackedVector3Array([door]))
		return
	var slot:=_free_slot(u,r)
	if slot<0:return
	r.slot=slot;r.board();u.riders.append(r);offboard.erase(waiting);u.board_at=now+1.3;boardings+=1

func _waiting_for_door(u:Dictionary,now:float)->bool:
	for e in offboard:
		if e.state=="to_rank" and e.bay==u.bay and e.home==(u.phase=="stand") and e.r.at_door and _free_slot(u,e.r)>=0 and now-float(e.get("door_since",now))<=MAX_WAIT_DOOR:return true
	return false
func _depart(u:Dictionary,now:float)->void:
	_release_door_walkers(u,now)
	var home:bool=u.phase=="stand"
	u.s=0. if home else u.track.market
	if u.car:u.car.s=u.s;u.car.hold_time=0.;u.car.speed=0.
	u.phase="outbound" if home else "inbound";dispatches+=1;_label(u)
func _departure_ready(u:Dictionary,now:float,needed:bool)->bool:
	if not owned_claims.has(Book.DRIVERS[u.n]):return false
	# A player who has just arrived cannot be swept away on a new trip
	# while the exit controller is waiting for a safe curb.
	if u.player_arrival_hold:
		if _player_slot(u)>=0:return false
		u.player_arrival_hold=false
	var dwell:=maxf(0.,now-float(u.stand_since))
	if dwell<MIN_DWELL or now<u.board_at:return false
	if u.car and bool(u.car.body.get_meta("player_taxi_boarding",false)):return false
	if not u.car and d.player.global_position.distance_to(u.track.point(u.s))<180.:return false
	if _waiting_for_adjacent_transfer(u,now):return false
	if dwell<MAX_DWELL and _waiting_for_door(u,now):return false
	# Empty reposition is essential to release a bay when its incoming
	# counterpart is physically near. A loaded/player cab also has a
	# finite ordinary headway if the next service is delayed upstream.
	return needed and (_occupied_count(u)>0 or dwell>=MAX_DWELL) or (_occupied_count(u)>0 and dwell>=LOADED_HEADWAY)
func _reserved_for(home:bool,bay:int)->bool:
	for incoming in units:
		if incoming.bay==bay and incoming.phase==("inbound" if home else "outbound") and reservations.has(incoming.n):return true
	return false
func _bay_released(u:Dictionary,home:bool)->bool:
	if not reservations.has(u.n):return false
	var id:=int(reservations[u.n])
	if id<0:return true
	var outgoing:Dictionary=units[id]
	var expected:="outbound" if home else "inbound"
	if outgoing.phase!=expected:return true
	var start:float=0. if home else outgoing.track.market
	return float(outgoing.s)-start>=RANK_CLEAR_M
func _exchange(now:float)->void:
	# One FIFO incoming per real physical bay. Each endpoint may dispatch
	# immediately when its own bay needs turnover, regardless of whether
	# the other terminal happens to have a loaded taxi at the same instant.
	for home:bool in [true,false]:
		for bay in 2:
			if _reserved_for(home,bay):continue
			var closest:Dictionary={};var distance:=INF
			for incoming in units:
				if incoming.bay!=bay or incoming.phase!=("inbound" if home else "outbound"):continue
				var gap:float=(incoming.track.limit_m if home else incoming.track.market)-incoming.s
				if gap<distance and gap<=75.:
					distance=gap;closest=incoming
			var outgoing:=_occupant(home,bay)
			if closest.is_empty():
				if not outgoing.is_empty() and _departure_ready(outgoing,now,false):_depart(outgoing,now)
				continue
			if outgoing.is_empty():
				# The last outgoing may still be clearing the same bay.
				var departure:=-1
				for other in units:
					if other.bay!=bay or other.phase!=("outbound" if home else "inbound"):continue
					var start:float=0. if home else other.track.market
					if float(other.s)-start<RANK_CLEAR_M:departure=other.n;break
				reservations[closest.n]=departure
			elif _departure_ready(outgoing,now,true):
				reservations[closest.n]=outgoing.n
				_depart(outgoing,now);rank_swaps+=1
func _dock(u:Dictionary,home:bool,now:float)->void:
	reservations.erase(u.n)
	if u.car:u.car.speed=0.
	for r in u.riders:
		r.unseat()
		var p:=Book.house_path(r.p,_curb(u,true,r.slot)) if home else _town_path(u,r.slot,Book.purpose(r.id))
		if home:p.reverse()
		# Step out at the actual kerbside door, not several queue slots away.
		p.insert(0,u.track.home_curb if home else u.track.town_curb);r.start(p)
		offboard.append({"r":r,"state":"delivering","home":home,"bay":u.bay,"due":now})
	u.riders=[];u.phase="stand" if home else "panj_stand";u.cycles+=1;u.board_at=now+1.2;u.stand_since=now
	u.player_arrival_hold=_player_slot(u)>=0
	u.s=0. if home else u.track.market
	if u.car:u.car.s=u.s
	_label(u);arrivals+=1
func _run(u:Dictionary,dt:float,now:float,eye:Vector3,scan:bool)->void:
	if not owned_claims.has(Book.DRIVERS[u.n]):
		if not scan or not _ensure_lease(Book.DRIVERS[u.n]):return
	if scan:
		_car(u,eye)
		if u.car:
			var gap:=eye.distance_to(u.car.body.global_position)
			if gap<16. and not u.car.skin.near_model:u.car.skin.set_detail(true)
			elif gap>23. and u.car.skin.near_model:u.car.skin.set_detail(false)
		for r in u.riders:r.seat_on(u.car)
	if u.phase in ["stand","panj_stand"]:
		if scan:_board(u,now,eye)
		return
	var home:bool=u.phase=="inbound";var terminal:float=u.track.limit_m if home else u.track.market
	var ahead:float=terminal-u.s
	var goal:=terminal
	if ahead<75. and not _bay_released(u,home):
		goal=maxf(u.s,terminal-22.)
	# No offscreen rear-ending a second held arrival in the same bay.
	var pose:Transform3D=u.track.pose(u.s)
	var forward:Vector3=-pose.basis.z
	for v in units:
		if v.n==u.n or v.phase!=u.phase:continue
		if v.bay==u.bay:
			if v.s>u.s and v.s-u.s<80.:goal=minf(goal,maxf(u.s,v.s-9.))
		elif not u.car:
			# Both bay paths join the same trunk. The offscreen virtual
			# bodies still need the same physical headway across bay IDs.
			var other:Transform3D=v.track.pose(v.s)
			var delta:Vector3=other.origin-pose.origin
			var along:=delta.dot(forward)
			var side:=delta-forward*along
			if delta.length_squared()<80.*80. and along>.015 and side.length_squared()<3.2*3.2 and forward.dot(-other.basis.z)>.65:
				goal=minf(goal,maxf(u.s,u.s+along-9.))
	if _drive(u,dt,eye,goal) and goal>=terminal-.026:
		if _occupant(home,u.bay).is_empty():_dock(u,home,now)
func snapshot()->Dictionary:
	var out:Dictionary={"stand":0,"panj_stand":0,"outbound":0,"inbound":0,"live":0,"drivers":{},"seated":{},"occupied_transit":0}
	for u in units:
		out[u.phase]+=1
		if owned_claims.has(Book.DRIVERS[u.n]):out.drivers[Book.DRIVERS[u.n]]=true
		if u.car:out.live+=1
		if u.phase in ["outbound","inbound"] and not u.riders.is_empty():out.occupied_transit+=1
		for r in u.riders:out.seated[r.id]=u.n
	return out
func _exit_tree()->void:
	for r in assigned.values():
		if is_instance_valid(d):_cease(r.id);d.taxi_visits.erase(r.id)
		r.retire()
	for u in units:
		if u.car:u.car.release()
		if is_instance_valid(d):_cease(Book.DRIVERS[u.n])
