extends Node
const Track=preload("school_taxi_track.gd")
const Book=preload("school_taxi_register.gd")
const Person=preload("school_taxi_rider.gd")
const Car=preload("regional_traffic_car.gd")
var reg:Node
var d:Node3D
var units:Array=[]
## Ten persistent taxi identities share two physical rank paths and only
## stream local bodies. Journeys belong to people, not to the taxi that
## dropped them off: the next driver can bring them home after class/work.
var tracks:Array=[]
var offboard:Array=[]
var assigned:Dictionary={}
var used_on:Dictionary={}
var ranks_ready:=false
var poll:=0.
var dispatches:=0
var arrivals:=0
var boardings:=0
var homecomings:=0
var rank_swaps:=0
var reservations:Dictionary={}
var pool_cursor:=0
var school_day:=-1
const NEAR_CAP:=4
# Existing residents from both villages; only genuine, mapped addresses.
# No fake worker or phantom passenger gets created when demand is low.
const SHOPPERS:=["p022_n01","p018_n03","cha_firuza","cha_jamshed","p015_n01","p039_n03","bog_family_02_n01","cha_family_02_n01","p011_n01","p010_n03","p020_n01","p032_n02","bog_madina","cha_sitora","p022_n02","p018_n01","p013_n01","p039_n01","p012_n02","p022_n03","p020_n02","cha_yusuf","p017_n01","p035_n02"]
const SEED_CARGO:=["p022_n01","p018_n03","cha_firuza","cha_jamshed","p015_n01","p039_n03","bog_family_02_n01","cha_family_02_n01","p011_n01","p010_n03"]
func setup(owner:Node)->void:reg=owner
func _physics_process(dt:float)->void:
	if not reg or not reg.route.ready or not reg.visit.active() or reg.visit._app_paused or not reg.visit._app_focused or reg.visit.visit_controls.menu_open:return
	if not is_instance_valid(d):d=reg.world.get_node_or_null("DistrictMarketLife/DistrictResidents")
	if not is_instance_valid(d) or d.rows.is_empty():return
	var now:float=float(reg.clock.START)+reg.clock.elapsed
	if tracks.size()<2:
		var tr:=Track.new();tr.build(reg,tracks.size());tracks.append(tr);return
	if not ranks_ready:_open(now)
	var eye:Vector3=d.player.global_position
	poll-=dt;var scan:=poll<=0.
	if scan:poll=.22
	_update(dt,now,eye,scan)
func _update(dt:float,now:float,eye:Vector3,scan:bool)->void:
	if scan:_demand(now);_exchange(now)
	_walks(dt,now,eye,scan)
	for u:Dictionary in units:_run(u,dt,now,eye,scan)
func _ensure_lease(id:String)->bool:
	if d.taxi_claims.has(id):return true
	if is_instance_valid(d.room_for(id)) or d.passage.trip.has(id):return false
	if d.walkers.has(id):
		var a:CharacterBody3D=d.walkers[id]
		# A current passerby must actually leave the observer before the
		# timetable can reclaim them at a distant doorway/cab.
		if is_instance_valid(a) and d._watched(a.global_position) and a.global_position.distance_squared_to(d.player.global_position)<45.*45.:return false
		d._remove(id)
	d.taxi_claims[id]=true
	return true
func _cease(id:String)->void:d.taxi_claims.erase(id)
func _car(u:Dictionary,eye:Vector3)->void:
	var pose:Transform3D=u.track.pose(u.s);var dist:=eye.distance_to(pose.origin)
	if u.car and dist>202.:
		for rider in u.riders:rider.unseat()
		u.car.release();u.car=null
	if u.car or dist>193. or reg.visit.fleet.visual==null:return
	var live:=0
	for v in units:
		if v.car:live+=1
	if live>=NEAR_CAP:return
	# Nearby cars may not pop up in front of the main or handset camera.
	if dist<=182. and reg._visible(pose.origin):return
	var driver:String=Book.DRIVERS[u.n]
	if not _ensure_lease(driver):return
	var spec:Dictionary={"model":"opel_astra_g","tint":"cabd9a","stripe":"715936","label":"ТАКСӢ","role":&"regional_school_taxi","driver_model":0 if u.n%2==0 else 4,"driver_id":driver}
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
	return p+t.basis.z*(.58+idx*.78)
func _drive(u:Dictionary,dt:float,eye:Vector3,goal:float)->bool:
	if u.car:
		u.car.end_station=goal;u.car.tick(dt);u.s=u.car.s
	else:
		var t:Transform3D=u.track.pose(u.s);var dist:=t.origin.distance_to(eye)
		# Far simulation is budgeted in game-time: one second of the game
		# clock represents one minute. Only accelerate outside all view.
		# Do not let a newly observed lane jump across its assembly radius.
		if dist<180.:return false # no phantom taxi can arrive beside the observer
		var next:float=u.track.virtual_advance(u.s,u.phase=="outbound",dt) if dist>205. else u.s+dt*u.track.cap(u.s)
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
	return not assigned.has(id) and not Book.Ownership.owns_car(id) and not id in Book.DRIVERS and d.rows.has(id) and Book.FOOTWAYS.data.has(str(int(d.rows[id].address)))
func _new(id:String,track:RefCounted,home:bool,bay:int,slot:int)->Variant:
	if not _eligible(id) or not _ensure_lease(id):return null
	var row:Dictionary=d.rows[id];var u:Dictionary={"track":track}
	var path:=Book.house_path(row,_curb(u,true,slot)) if home else Book.panj_path(reg.world.panj,_curb(u,false,slot),Book.purpose(id))
	if not home:path.reverse()
	if path.size()<2:_cease(id);return null
	var r:=Person.new();r.prepare(d,row,path,slot);assigned[id]=r
	return r
func _go_rank(r:RefCounted,home:bool,bay:int,now:float)->void:
	offboard.append({"r":r,"state":"to_rank","home":home,"bay":bay,"due":now})
func _open(now:float)->void:
	# A saved world opens mid-service: these are six trips already in
	# progress, not six cars teleporting away from the newly watched rank.
	var fractions:=[.82,.51,.22,.82,.51,.22]
	for i in 10:
		var bay:=i%2;var t:RefCounted=tracks[bay];var phase:="stand";var s:=0.
		if i in [2,3]:phase="panj_stand";s=t.market
		elif i>=4:
			phase="outbound" if i<7 else "inbound"
			s=t.service_station(i<7,fractions[i-4])
		var u:Dictionary={"n":i,"bay":bay,"track":t,"s":s,"phase":phase,"car":null,"riders":[],"board_at":now,"cycles":0}
		units.append(u);_ensure_lease(Book.DRIVERS[i])
		if i>=4:
			var r=_new(SEED_CARGO[i-4],t,phase=="outbound",bay,0)
			if r:r.board();u.riders.append(r);used_on[r.id]=floori(now/1440.)
	# Two original Panj visitors per rank, finishing real market errands.
	for n in 4:
		var bay:=n%2;var r=_new(SEED_CARGO[6+n],tracks[bay],false,bay,n/2)
		if r:_go_rank(r,false,bay,now);used_on[r.id]=floori(now/1440.)
	ranks_ready=true
func _queue_size(home:bool,bay:int)->int:
	var count:=0
	for e in offboard:
		if e.state=="to_rank" and e.home==home and e.bay==bay:count+=1
	for u in units:
		if u.bay==bay and u.phase==("stand" if home else "panj_stand"):count+=u.riders.size()
	return count
func _demand(now:float)->void:
	var day:=floori(now/1440.);var minute:=fposmod(now,1440.)
	if minute>=345. and minute<760. and school_day!=day:
		school_day=day;var ids:=Book.manifest(d.rows,day)
		for bay in 2:
			for id:String in ids[bay]:
				var r=_new(id,tracks[bay],true,bay,_queue_size(true,bay)%4)
				if r:used_on[id]=day;_go_rank(r,true,bay,now)
	# Extra ordinary errands are staggered and at most once per resident
	# per day. A school passenger must already attend the real Panj shift.
	if minute<340. or minute>1150.:return
	for bay in 2:
		if _queue_size(true,bay)>=1:continue
		for j in SHOPPERS.size():
			var idx: int=posmod(pool_cursor+j+day*7,SHOPPERS.size());var id: String=SHOPPERS[idx]
			if used_on.get(id,-1)==day or not _eligible(id):continue
			var r=_new(id,tracks[bay],true,bay,_queue_size(true,bay))
			if r:
				_go_rank(r,true,bay,now);used_on[id]=day;pool_cursor+=j+1;break
func _reclaim(r:RefCounted,path:PackedVector3Array)->bool:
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
				d.walkers.erase(r.id);d.taxi_claims[r.id]=true;r.body=a;r.start(path);r.position=q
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
			var p:=Book.panj_path(reg.world.panj,_curb({"track":t},false,r.slot),Book.purpose(r.id));p.reverse()
			if _reclaim(r,p):e.state="to_rank"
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
func _occupant(home:bool,bay:int)->Dictionary:
	var ph:="stand" if home else "panj_stand"
	for u in units:
		if u.phase==ph and u.bay==bay:return u
	return {}
func _board(u:Dictionary,now:float,eye:Vector3)->void:
	var home:bool=u.phase=="stand"
	if u.riders.size()>=Book.SEATS.size() or now<u.board_at:return
	if not u.car and eye.distance_to(u.track.pose(u.s).origin)<193.:return
	var waiting:Dictionary={}
	for e in offboard:
		if e.state!="to_rank" or e.home!=home or e.bay!=u.bay:continue
		if e.r.at_door:waiting=e;break
		if e.r.arrived and waiting.is_empty():waiting=e
	if waiting.is_empty():return
	var r:RefCounted=waiting.r
	if not r.arrived:return
	if not r.at_door:
		var door:Vector3=u.track.home_curb if home else u.track.town_curb
		r.start(PackedVector3Array([r.position,door]));r.at_door=true
		if is_instance_valid(r.body):r.body.follow_once(PackedVector3Array([door]))
		return
	r.slot=u.riders.size();r.board();u.riders.append(r);offboard.erase(waiting);u.board_at=now+1.3;boardings+=1
func _waiting_for_door(u:Dictionary)->bool:
	for e in offboard:
		if e.state=="to_rank" and e.bay==u.bay and e.home==(u.phase=="stand") and e.r.at_door:return true
	return false
func _depart(u:Dictionary)->void:
	var home:bool=u.phase=="stand"
	u.s=0. if home else u.track.market
	if u.car:u.car.s=u.s;u.car.hold_time=0.;u.car.speed=0.
	u.phase="outbound" if home else "inbound";dispatches+=1;_label(u)
func _exchange(now:float)->void:
	# Symmetric headway even during the after-school surge: release one
	# loaded car at each end as a pair, instead of drifting to 0:6 or 6:0.
	# Physical departures may naturally beat the two arrivals by seconds.
	var at_home:Dictionary={};var at_town:Dictionary={}
	var close_h:=INF;var close_t:=INF
	for incoming in units:
		if incoming.phase not in ["inbound","outbound"] or reservations.has(incoming.n):continue
		var home:bool=incoming.phase=="inbound";var distance:float=(incoming.track.limit_m if home else incoming.track.market)-incoming.s
		if distance>45.:continue
		var occupied:=_occupant(home,incoming.bay)
		if occupied.is_empty() or occupied.riders.is_empty() or now<occupied.board_at or _waiting_for_door(occupied):continue
		if home and distance<close_h:at_home=incoming;close_h=distance
		if not home and distance<close_t:at_town=incoming;close_t=distance
	if at_home.is_empty() or at_town.is_empty():return
	for inbound in [at_home,at_town]:
		var home:bool=inbound.phase=="inbound"
		var outgoing:=_occupant(home,inbound.bay)
		reservations[inbound.n]=true;_depart(outgoing);rank_swaps+=1
func _dock(u:Dictionary,home:bool,now:float)->void:
	reservations.erase(u.n)
	if u.car:u.car.speed=0.
	for r in u.riders:
		r.unseat()
		var p:=Book.house_path(r.p,_curb(u,true,r.slot)) if home else Book.panj_path(reg.world.panj,_curb(u,false,r.slot),Book.purpose(r.id))
		if home:p.reverse()
		# Step out at the actual kerbside door, not several queue slots away.
		p.insert(0,u.track.home_curb if home else u.track.town_curb);r.start(p)
		offboard.append({"r":r,"state":"delivering","home":home,"bay":u.bay,"due":now})
	u.riders=[];u.phase="stand" if home else "panj_stand";u.cycles+=1;u.board_at=now+1.2
	u.s=0. if home else u.track.market
	if u.car:u.car.s=u.s
	_label(u);arrivals+=1
func _run(u:Dictionary,dt:float,now:float,eye:Vector3,scan:bool)->void:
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
	if ahead<75. and not reservations.has(u.n):
		goal=maxf(u.s,terminal-22.)
	# No offscreen rear-ending a second held arrival in the same bay.
	for v in units:
		if v.n==u.n or v.bay!=u.bay or v.phase!=u.phase:continue
		if v.s>u.s and v.s-u.s<80.:goal=minf(goal,maxf(u.s,v.s-9.))
	if _drive(u,dt,eye,goal) and goal>=terminal-.026:
		if _occupant(home,u.bay).is_empty():_dock(u,home,now)
func snapshot()->Dictionary:
	var out:Dictionary={"stand":0,"panj_stand":0,"outbound":0,"inbound":0,"live":0,"drivers":{},"seated":{},"occupied_transit":0}
	for u in units:
		out[u.phase]+=1;out.drivers[Book.DRIVERS[u.n]]=true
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
