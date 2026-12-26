extends Node
const RoadVehicles:=preload("res://game/yozgand/road_vehicle_catalog.gd")
## Optional compatible Friends-only transport adapter. All occupancy, throttle
## and yielding belong to the host. The guest only interpolates a host-reported
## metre station on the same surveyed road, never a separate guest AI/collider.
const Route:=preload("regional_traffic_route.gd")
const Times:=preload("regional_traffic_day.gd")
const Car:=preload("regional_traffic_car.gd")
const Floor:=preload("room_road_support.gd")
const RoadSkin:=preload("panj_service_skin.gd")
const Vision:=preload("regional_traffic_visibility.gd")
const MAX_PEERS:=2
const MAX_LOCAL:=2
const MAX_HOST:=4
const STALE:=1.3
const FAR_VIS:=185.
const WINDOW:=228.
const DROP:=255.
var visit:CanvasLayer
var world:Node3D
var route:=Route.new()
var live:Dictionary={}
var ghosts:Dictionary={}
var latest:Dictionary={}
var support:Node3D
var _mode:=""
var _time:Callable
var _scan:=0.
var _age:=STALE+1.
var _observer_age:=STALE+1.
var _stamp:=0.
var _day:=-10000
var _delays:Dictionary={}
var _completed:Dictionary={}
var _observers:Array[Vector3]=[]
var peak_bodies:=0
var peak_direct_lods:=0
var peak_guest_rigs:=0
func setup(session:CanvasLayer,clock:Callable)->void:
	visit=session;world=visit.world;_mode=str(visit.lan_role);_time=clock
	if _mode not in ["host","guest"]:set_physics_process(false);return
	route.begin(world)
	if _mode=="host":
		support=Floor.new();support.name="RemoteTrafficRoadOccupancy";world.add_child(support);support.setup(world.corridor)
func road_space()->PhysicsDirectSpaceState3D:return world.get_world_3d().direct_space_state
func traffic_guard_mask()->int:return Car.GUARD|Floor.REMOTE_FOOT
func traffic_support_mask()->int:return 1|Floor.REMOTE_FLOOR
func draw_road_skin(at:Vector3)->bool:return visit.visitor.global_position.distance_squared_to(at)<FAR_VIS*FAR_VIS
func enabled()->bool:return _mode in ["host","guest"] and is_instance_valid(visit) and _time.is_valid() and float(_time.call())>=0.
func set_road_observers(positions:Array)->void:
	if _mode!="host":return
	_observers.clear();_observer_age=0.
	for x:Variant in positions:
		if _observers.size()>=MAX_PEERS:break
		if x is Vector3 and x.is_finite():_observers.append(x)
func _dist(at:Vector3)->float:
	var d:float=visit.visitor.global_position.distance_squared_to(at)
	for p:Vector3 in _observers:d=minf(d,p.distance_squared_to(at))
	return d
func _eye(at:Vector3,profile:Dictionary={})->bool:
	return Vision.observed(visit,world,at,profile)
func _room_local_cap(f:Vector3)->bool:
	var count:=0
	for id:int in live:
		if live[id].body.global_position.distance_squared_to(f)<(WINDOW+12.)*(WINDOW+12.):count+=1
	return count<MAX_LOCAL
func _permit(at:Vector3,profile:Dictionary={})->bool:
	var own:Vector3=visit.visitor.global_position
	var local:=own.distance_squared_to(at)
	var allowed:=local<=114.*114. and _room_local_cap(own)
	if local<FAR_VIS*FAR_VIS and _eye(at,profile):return false
	for p:Vector3 in _observers:
		var d:=p.distance_squared_to(at)
		# The host does not assume a guest camera direction. First create at
		# the screen-invisible boundary, so a watched close street never pops.
		if d<FAR_VIS*FAR_VIS:return false
		if d<=WINDOW*WINDOW and _room_local_cap(p):allowed=true
	return allowed
func _physics_process(dt:float)->void:
	if not enabled():_clear();return
	if not visit.active() or visit._app_paused or not visit._app_focused:return
	if not route.ready:route.advance();return
	if _mode=="host":
		_stamp=float(_time.call());_observer_age+=dt
		if _observer_age>STALE and not _observers.is_empty():_observers.clear();support.refresh([],visit.visitor.global_position)
		_scan-=dt
		if _scan<=0.:_scan=.32;_dispatch()
		for id:int in live:live[id].tick(dt)
	else:
		_age+=dt
		if _age>STALE:_clear_ghosts();return
		_scan-=dt
		if _scan<=0.:_scan=.22;_guest_lod()
		for id:int in ghosts:
			var g:Dictionary=ghosts[id];var sample:Dictionary=latest[id]
			sample.t=minf(.25,float(sample.t)+dt)
			var s:=lerpf(sample.from,sample.to,sample.t/.25)
			var tr:RefCounted=route.outbound if sample.dir==0 else route.inbound
			var n:Node3D=g.node
			var last:=n.global_position;var yaw:=n.global_rotation.y
			n.global_transform=tr.road_pose(s,g.wide)
			var move:=n.global_position.distance_to(last)
			if move>.0001 and move<1.15:
				g.skin._roll(move,clampf(atan(2.62*wrapf(n.global_rotation.y-yaw,-PI,PI)/move),-.5,.5))
			g.skin._braking(sample.speed<.16 or sample.braking)
			g.s=s
func _release(id:int,done:bool)->void:
	var car:RefCounted=live[id]
	if done:_completed[id]=true
	else:
		_delays[id]=maxf(0.,_stamp-car.depart-car.track.elapsed_at(car.s))
	car.release();live.erase(id)
func _dispatch()->void:
	if not is_instance_valid(support) or visit.fleet.visual==null:return
	var day:=floori(_stamp/Times.DAY)
	if day!=_day:
		_day=day
		for k:int in _completed.keys():
			if k<(day-1)*100:_completed.erase(k)
		for k:int in _delays.keys():
			if k<(day-1)*100:_delays.erase(k)
	var viewer:Vector3=visit.visitor.global_position
	support.refresh(_observers,viewer)
	var best:=19.*19.;var detailed:=-100000
	for id:int in live.keys():
		var car:RefCounted=live[id];var p:Vector3=car.body.global_position
		var d:=_dist(p);var local:=viewer.distance_squared_to(p)
		if d>DROP*DROP or (d>FAR_VIS*FAR_VIS and (not car._supported or car.hold_time>4.)):
			_release(id,car.hold_time>0.);continue
		if not car.skin_visible(draw_road_skin(p)):continue
		if car.skin.near_model and local<24.*24.:best=-1.;detailed=id
		elif local<best:best=local;detailed=id
	for id:int in live:
		var car:RefCounted=live[id]
		if is_instance_valid(car.skin_root):car.skin.set_detail(id==detailed)
	var rigs:=0
	for id:int in live:rigs+=int(live[id].skin.near_model)
	peak_direct_lods=maxi(peak_direct_lods,rigs)
	if live.size()>=MAX_HOST:return
	var options:=[]
	for row:Dictionary in Times.candidates(_stamp,route,_delays):
		if row.complete or live.has(row.id) or _completed.has(row.id):continue
		var tr:RefCounted=route.outbound if row.direction==0 else route.inbound
		var at:Vector3=tr.point(row.station)
		var d:=_dist(at)
		if d>WINDOW*WINDOW:continue
		var spec:=RoadVehicles.spec_for(Times.PRESETS[row.style],row.id,row.direction,"corridor")
		if spec.get("traffic_profile",{}).get("wide_trunk",false):
			if not tr.wide_admits(row.station):continue
			at=tr.wide_point(row.station)
		if not _permit(at,spec.get("traffic_profile",{})):continue
		options.append([d,row,tr,spec])
	options.sort_custom(func(a,b):return a[1].id<b[1].id if a[0]==b[0] else a[0]<b[0])
	for opt:Array in options:
		var row:Dictionary=opt[1];var car:=Car.new()
		var spec:Dictionary=opt[3];spec.driver_id="panj_traffic_"+str(row.id)
		if car.mount(self,row,opt[2],spec):
			live[row.id]=car;peak_bodies=maxi(peak_bodies,live.size());break
func capture_road_frame(observer:Vector3)->Array:
	var sort_rows:=[];var frame:=[]
	if _mode!="host" or not enabled() or not route.ready or not observer.is_finite():return frame
	for id:int in live:
		var car:RefCounted=live[id];var d:=observer.distance_squared_to(car.body.global_position)
		if d<242.*242.:sort_rows.append([d,[id,car.direction,car.s,car.speed]])
	sort_rows.sort_custom(func(a,b):return a[1][0]<b[1][0] if a[0]==b[0] else a[0]<b[0])
	for i in mini(MAX_LOCAL,sort_rows.size()):frame.append(sort_rows[i][1])
	return frame
func _scalar(v:Variant)->bool:return (v is float or v is int) and is_finite(float(v))
func _valid_id(id:int,dir:int)->bool:
	var day:=floori(float(_time.call())/Times.DAY)
	var n:=posmod(id,100)-dir*32
	return floori(float(id)/100.) in [day,day-1] and n>=0 and n<(16 if dir==0 else 15)
func apply_road_frame(rows:Array)->void:
	if _mode!="guest" or not enabled() or not route.ready:return
	if rows.is_empty():_clear_ghosts();return
	if rows.size()>MAX_LOCAL:return
	var accepted:Dictionary={}
	for x:Variant in rows:
		if not x is Array or x.size()!=4 or not x[0] is int or not x[1] is int or not _scalar(x[2]) or not _scalar(x[3]):return
		var id:int=x[0];var dir:int=x[1]
		if dir not in [0,1] or not _valid_id(id,dir) or accepted.has(id):return
		var tr:RefCounted=route.outbound if dir==0 else route.inbound
		if x[2]<0. or x[2]>tr.limit_m+.03 or x[3]<0. or x[3]>12.:return
		accepted[id]=x
	_age=0.
	for id:int in latest.keys():
		if not accepted.has(id):_remove_ghost(id);latest.erase(id)
	for id:int in accepted:
		var x:Array=accepted[id];var last:Dictionary=latest.get(id,{})
		var s:float=x[2];var old:float=last.get("to",s);var dir:int=x[1]
		if not last.is_empty() and (dir!=last.dir or s<old-.05 or s>old+10.):
			_remove_ghost(id);latest[id]={"to":s,"from":s,"dir":dir,"speed":x[3],"t":0.,"braking":false,"armed":false};continue
		latest[id]={"to":s,"from":ghosts[id].s if ghosts.has(id) else old,"dir":dir,"speed":x[3],"t":0.,"braking":float(last.get("speed",x[3]))>float(x[3])+.20,"armed":true}
	_guest_lod()
func _guest_lod()->void:
	if visit.fleet.visual==null:return
	var viewer:Vector3=visit.visitor.global_position;var best:=19.*19.;var winner:=-100000
	for id:int in latest:
		var row:Dictionary=latest[id]
		var tr:RefCounted=route.outbound if row.dir==0 else route.inbound
		var pose:Transform3D=tr.pose(row.to);var d:=viewer.distance_squared_to(pose.origin)
		if not row.armed or d>245.*245.:_remove_ghost(id);continue
		if not ghosts.has(id):
			var spec:Dictionary=RoadVehicles.spec_for(Times.PRESETS[posmod(id+(2 if row.dir==1 else 0),Times.PRESETS.size())],id,row.dir,"corridor")
			var wide:bool=spec.get("traffic_profile",{}).get("wide_trunk",false)
			if wide:pose=tr.road_pose(row.to,true)
			if d<FAR_VIS*FAR_VIS and _eye(pose.origin,spec.get("traffic_profile",{})):continue
			var n:=Node3D.new();n.name="RegionalTrafficProxy_"+str(id);n.set_meta("trip",id);n.set_meta("replicated",true)
			world.add_child(n);n.global_transform=pose
			spec.driver_id="panj_traffic_"+str(id)
			var skin:=RoadSkin.new()
			if not skin.mount(n,visit.fleet.visual,spec.role,spec):n.queue_free();continue
			ghosts[id]={"node":n,"skin":skin,"s":row.to,"wide":wide}
		if ghosts[id].skin.near_model and d<24.*24.:best=-1.;winner=id
		elif d<best:best=d;winner=id
	var count:=0
	for id:int in ghosts:
		ghosts[id].skin.set_detail(id==winner);count+=int(ghosts[id].skin.near_model)
	peak_guest_rigs=maxi(peak_guest_rigs,count)
func _remove_ghost(id:int)->void:
	if not ghosts.has(id):return
	ghosts[id].skin.retire()
	var n:Node3D=ghosts[id].node
	if is_instance_valid(n):n.hide();n.queue_free()
	ghosts.erase(id)
func _clear_ghosts()->void:
	for id:int in ghosts.keys():_remove_ghost(id)
	latest.clear();_age=STALE+1.
func _clear()->void:
	for id:int in live.keys():_release(id,false)
	_clear_ghosts();_observers.clear();_delays.clear();_completed.clear();_day=-10000;_scan=0.
	if is_instance_valid(support) and (not support.pages.is_empty() or not support.feet.is_empty()):support.clear()
func _exit_tree()->void:
	_clear()
	if is_instance_valid(support):support.queue_free()
