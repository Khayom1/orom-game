extends Node
const RoadVehicles:=preload("res://game/yozgand/road_vehicle_catalog.gd")
## Local civilian through-traffic on the mapped Yozgand–Panj corridor.
## Only the authorized Solo mount owns this; never start a second guest AI.
const Route:=preload("res://game/yozgand/regional_traffic_route.gd")
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")
const Car:=preload("res://game/yozgand/regional_traffic_car.gd")
const Vision:=preload("regional_traffic_visibility.gd")
const IN_M:=114.
const OUT_M:=149.
var pull_aside:=preload("solo_pullaside.gd").new()
var visit:CanvasLayer
var world:Node3D
var clock:RefCounted
var route:=Route.new()
var live:Dictionary={}
var _delays:Dictionary={}
var _done:Dictionary={}
var _scan:=.20
var _day:=-10000
var _now:=0.
var peak_live:=0
var peak_detail:=0
var _detail_owner:WeakRef
var _detail_changed_frame:=-1000
var materializations:=0
var rejected_visibility:=0
var last_rows:=0
var last_spawn_watched:=false
var spawn_positions:Array=[]
func setup(s:CanvasLayer,c:RefCounted)->void:
	visit=s;world=s.world;clock=c
	route.begin(world);pull_aside.setup(self)
	var local:=preload("res://game/yozgand/local_road_traffic.gd").new()
	local.name="LocalRoadTraffic";add_child(local);local.setup(self)
	var school_bus:=preload("res://game/yozgand/school_minibus_service.gd").new()
	school_bus.name="SchoolMinibusService";add_child(school_bus);school_bus.setup(self)
	var service:=preload("res://game/yozgand/school_taxi_service.gd").new()
	service.name="SchoolMarketTaxis";add_child(service);service.setup(self)
func solo_pullaside()->RefCounted:return pull_aside
func road_space()->PhysicsDirectSpaceState3D:return world.get_world_3d().direct_space_state

func _visible(p:Vector3,profile:Dictionary={})->bool:
	return Vision.observed(visit,world,p,profile)

func _physics_process(dt:float)->void:
	if not is_instance_valid(visit) or not visit.active() or visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open:return
	if not route.ready:route.advance();return
	_now=float(clock.START)+clock.elapsed
	_scan-=dt
	if _scan<=0.:
		_scan=.42;_refresh()
	for id:int in live:live[id].tick(dt)

func _drop(id:int,completed:bool)->void:
	var car:RefCounted=live[id]
	if completed:_done[id]=true
	else:
		# A short return to a queued road must not magic the delayed car
		# through its blocker. Preserve only the timetable's amount of delay.
		var idx:int=clampi(car.track.dist.bsearch(car.s),0,car.track.times.size()-1)
		_delays[id]=maxf(0.,_now-float(car.depart)-float(car.track.times[idx]))
	car.release();live.erase(id)
func refresh_visual_tier()->void:
	# One near rig across both road systems. A 6m hysteresis band retains a
	# followed car; turning around at the boundary cannot churn near scenes.
	var focus:Vector3=visit.visitor.global_position
	var owner:RefCounted=_detail_owner.get_ref() if _detail_owner else null
	var keep:bool=is_instance_valid(owner) and is_instance_valid(owner.body) and owner.skin.near_model and owner.body.global_position.distance_squared_to(focus)<24.*24.
	# Hold a close owner for half a second after promotion, so orbit/pan
	# does not churn meshes when a player quickly looks back and forth.
	if keep and (Engine.get_physics_frames()-_detail_changed_frame<30 or _visible(owner.body.global_position,owner.spec.get("traffic_profile",{}))):return
	var local_node:=get_node_or_null("LocalRoadTraffic")
	var candidate:RefCounted=null;var nearest:=18.*18.
	var groups:Array=[live]
	if is_instance_valid(local_node):groups.append(local_node.live)
	for group:Dictionary in groups:
		for car:RefCounted in group.values():
			if car==owner or not is_instance_valid(car.body) or not is_instance_valid(car.skin_root):continue
			var d:=focus.distance_squared_to(car.body.global_position)
			# Never spend our one detailed driver and cabin on a car behind the
			# active cameras when another car passes in front at arm's length.
			if d<nearest and _visible(car.body.global_position,car.spec.get("traffic_profile",{})):
				nearest=d;candidate=car
	if keep and not candidate:return
	if is_instance_valid(owner) and is_instance_valid(owner.body) and owner.skin.near_model:owner.skin.set_detail(false)
	_detail_owner=null
	if candidate and candidate.skin.set_detail(true):
		_detail_owner=weakref(candidate);_detail_changed_frame=Engine.get_physics_frames();peak_detail=maxi(peak_detail,1)

func _refresh()->void:
	if visit.fleet.visual==null:return
	var today:=floori(_now/Times.DAY)
	if today!=_day:
		_day=today
		for k:int in _delays.keys():
			if Times.trip_day(k)<today-1:_delays.erase(k)
		for k:int in _done.keys():
			if Times.trip_day(k)<today-1:_done.erase(k)
	var p:Vector3=visit.visitor.global_position
	for id:int in live.keys():
		var car:RefCounted=live[id];var at:Vector3=car.body.global_position
		var d:=p.distance_squared_to(at)
		var observed:bool=_visible(at,car.spec.get("traffic_profile",{})) if d>OUT_M*OUT_M or car.hold_time>4. else false
		# Use one continuous envelope: beyond the drawable sphere an approaching
		# car is kept warm, then the ordinary observed check takes over. A hard
		# 190 m cutoff here would strand a slow car between the two ranges.
		var warm:bool=d<=Vision.FORWARD_OUT*Vision.FORWARD_OUT and d>OUT_M*OUT_M and Vision.beyond_visible_ahead(visit,world,at)
		if d>Vision.FORWARD_OUT*Vision.FORWARD_OUT or d>OUT_M*OUT_M and not observed and not warm:
			_drop(id,car.hold_time>0.);continue
	refresh_visual_tier()
	# Sparse terminal/late-night roads retain the original cap. The open
	# two-lane highway has a four-body bubble, not a global NPC flood.
	var close_route:Vector3=world.corridor.nearest(Vector2(p.x,p.z))
	var day_minute:=fposmod(_now,Times.DAY)
	var cap:=Times.MAX_ACTIVE
	if not close_route.is_finite() or close_route.x<150. or close_route.x>world.corridor.length_m-130. or day_minute<330. or day_minute>1250.:cap=2
	if live.size()>=cap:return
	var options:Array=[]
	var rows:=Times.candidates(_now,route,_delays,true)
	last_rows=rows.size()
	for row:Dictionary in rows:
		var id:int=row.id
		if live.has(id) or _done.has(id) or row.complete:continue
		var tr:RefCounted=route.outbound if row.direction==0 else route.inbound
		var at:Vector3=tr.point(row.station);var d:=p.distance_squared_to(at)
		if d>Vision.FORWARD_IN*Vision.FORWARD_IN:continue
		# Supplementary trips must not materialize close behind the player or
		# bunch with a delayed highway/town car, even when both are off camera.
		var local:=get_node_or_null("LocalRoadTraffic")
		if Times.dense_trip(id) or posmod(id,100)>=64:
			if d<27.*27.:continue
		# Entirely off-camera activation, even a phone camera, not a fade in
		# at a visible bend or beside a new player.
		var preset:=RoadVehicles.spec_for(Times.PRESETS[row.style],id,row.direction,"corridor")
		if preset.get("traffic_profile",{}).get("wide_trunk",false):
			if not tr.wide_admits(row.station):continue
			at=tr.wide_point(row.station)
		# A driver looking straight ahead must not have to turn away to meet
		# oncoming traffic. Prime the same scheduled body beyond its draw range.
		if d>IN_M*IN_M and not Vision.beyond_visible_ahead(visit,world,at):continue
		# Use actual hull centre (including wide minibus turnout), and
		# admit only in the same conservative gap used by the local routes.
		if is_instance_valid(local) and not local._space_between(at):continue
		if _visible(at,preset.get("traffic_profile",{})):rejected_visibility+=1;continue
		options.append([d,row,tr,preset])
	options.sort_custom(func(a,b):return a[0]<b[0])
	for choice:Array in options:
		var row:Dictionary=choice[1];var preset:Dictionary=choice[3]
		preset.driver_id="panj_traffic_"+str(row.id)
		var car:=Car.new()
		if car.mount(self,row,choice[2],preset):
			live[row.id]=car;materializations+=1;peak_live=maxi(peak_live,live.size())
			last_spawn_watched=_visible(car.body.global_position,preset.get("traffic_profile",{}))
			spawn_positions.append(car.body.global_position)
			if spawn_positions.size()>12:spawn_positions.pop_front()
			break
func _exit_tree()->void:
	for id:int in live:live[id].release()
	live.clear()
