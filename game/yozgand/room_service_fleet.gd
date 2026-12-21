extends Node
## Separate from wire/protocol/authentication. Only a compatible room may
## activate this controller. Host drives real cars; guests display interpolated
## host poses with no CollisionObject3D, seats, timers, route AI or ownership.
const PublicLoop:=preload("res://game/yozgand/panj_public_loop.gd")
const HostTraffic:=preload("res://game/yozgand/panj_service_traffic.gd")
const TransitSkin:=preload("res://game/yozgand/panj_service_skin.gd")
const Table:=preload("res://game/yozgand/panj_service_timetable.gd")
const CENTRE:=Vector3(0,0,-45)
const BLEND_TIME:=.25
const STALE_TIME:=1.30
const MAX_GUESTS:=2
const MAX_KEYS:=3
const MAX_MODELS:=2
const VISUAL_IN:=95.
const VISUAL_OUT:=120.
var visit:CanvasLayer
var town:Node3D
var clock:RoomClock
var road:Curve3D
var loop_length:=0.
var director:Node
var remotes:Array[Vector3]=[]
var _remote_age:=0.
var _town_scan:=0.
var samples:Dictionary={}
var ghosts:Dictionary={}
var _age:=0.
var _lod:=0.
var _bridge:Callable
var _mode:=""

class RoomClock extends RefCounted:
	var source:Callable
	func now()->int:
		return floori(float(source.call())) if source.is_valid() else -1

func setup(session:CanvasLayer,clock_callable:Callable)->void:
	visit=session;_bridge=clock_callable;town=visit.world.panj
	_mode=str(visit.lan_role)
	clock=RoomClock.new();clock.source=clock_callable
	if _mode not in ["host","guest"]:set_physics_process(false)

func set_service_observers(positions:Array)->void:
	if _mode!="host":return
	remotes.clear();_remote_age=0.
	for p:Variant in positions:
		if remotes.size()>=MAX_GUESTS:break
		if p is Vector3 and p.is_finite():remotes.append(p)

func nearest_interest2(at:Vector3)->float:
	var d:float=visit.visitor.global_position.distance_squared_to(at)
	for p:Vector3 in remotes:d=minf(d,p.distance_squared_to(at))
	return d

func remote_road_occupied(at:Transform3D)->bool:
	for p:Vector3 in remotes:
		var local:=at.affine_inverse()*p
		if absf(local.x)<1.17 and absf(local.z)<2.45 and local.y>-.65 and local.y<1.75:return true
	return false

func shared_service_clock()->bool:return true

func _pose(station:float)->Transform3D:
	return PublicLoop.pose(town,road,loop_length,station)

func _enabled()->bool:
	return _mode in ["host","guest"] and is_instance_valid(visit) and is_instance_valid(town) and _bridge.is_valid() and clock.now()>=0

func _physics_process(dt:float)->void:
	if not _enabled():
		_clear();return
	if not visit.active() or visit._app_paused or not visit._app_focused:return
	_remote_age+=dt
	if _remote_age>STALE_TIME:remotes.clear()
	if _mode=="host":
		_town_scan-=dt
		if _town_scan<=0.:
			_town_scan=.34
			if not town.built and nearest_interest2(town.to_global(CENTRE))<145.*145.:
				# Build actual Panj once even when only the guest is physically here.
				# Never feed a distant observer into host LOD every tick.
				town.update_focus(town.to_global(CENTRE))
		if town.built and director==null:
			road=PublicLoop.build(town);loop_length=road.get_baked_length()
			director=HostTraffic.new();director.name="RoomAuthorityTraffic"
			add_child(director);director.setup(self);director.set_physics_process(false)
		if director!=null:director._physics_process(dt)
	else:
		_age+=dt
		if _age>STALE_TIME:_clear_ghosts();return
		_lod-=dt
		if _lod<=0.:
			_lod=.25;_materialize()
		for id:int in ghosts:
			var g:Dictionary=ghosts[id];var sample:Dictionary=samples[id]
			var n:Node3D=g.node
			sample.t=minf(BLEND_TIME,float(sample.t)+dt)
			var t:=float(sample.t)/BLEND_TIME
			var before:=n.global_position;var previous:=n.global_rotation.y
			n.global_position=Vector3(sample.from).lerp(sample.to,t)
			n.global_rotation.y=lerp_angle(float(sample.from_yaw),float(sample.yaw),t)
			var travel:=n.global_position.distance_to(before)
			if travel<1.50 and travel>.0001:
				var steering:=clampf(atan(2.61*wrapf(n.global_rotation.y-previous,-PI,PI)/travel),-.50,.50)
				g.skin._roll(travel,steering)
			g.skin._braking(float(sample.speed)<.2 or bool(sample.braking))

func capture_service_frame()->Array:
	var out:Array=[]
	if not _enabled() or _mode!="host" or not is_instance_valid(director):return out
	for id:int in MAX_KEYS:
		var role:StringName=Table.ROLES[id]
		if not director.cars.has(role):continue
		var car:RefCounted=director.cars[role]
		if is_instance_valid(car.body):
			out.append([id,car.body.global_position,car.body.global_rotation.y,float(car.speed)])
	return out

func _scalar(v:Variant)->bool:return (v is float or v is int) and is_finite(float(v))

func apply_service_frame(rows:Array)->void:
	if _mode!="guest" or not _enabled():return
	if rows.is_empty():_clear_ghosts();return
	if rows.size()>MAX_KEYS:return
	var accepted:Dictionary={}
	for row:Variant in rows:
		if not row is Array or row.size()!=4 or not row[0] is int or not row[1] is Vector3:return
		var id:int=row[0];var p:Vector3=row[1]
		if id<0 or id>=MAX_KEYS or accepted.has(id) or not p.is_finite() or not _scalar(row[2]) or not _scalar(row[3]):return
		if absf(float(row[2]))>PI+.04 or float(row[3])<0. or float(row[3])>7.:return
		var local:=town.to_local(p)
		if absf(local.x)>19.5 or absf(local.y)>2. or local.z< -82. or local.z>2.5:return
		accepted[id]=row
	_age=0.
	for id:int in samples.keys():
		if not accepted.has(id):_remove(id);samples.erase(id)
	for id:int in accepted:
		var row:Array=accepted[id];var p:Vector3=row[1]
		var prior:Dictionary=samples.get(id,{})
		var prev:Vector3=prior.get("to",p)
		# Following a missed run/new dispatch, never interpolate across civic
		# buildings or between two nonadjacent corners. Await a coherent pair.
		if not prior.is_empty() and prev.distance_squared_to(p)>8.*8.:
			_remove(id)
			samples[id]={"from":p,"to":p,"from_yaw":row[2],"yaw":row[2],"speed":row[3],"t":0.,"armed":false,"braking":false}
			continue
		var old_y:float=prior.get("yaw",float(row[2]));var from:=prev
		if ghosts.has(id):
			from=ghosts[id].node.global_position;old_y=ghosts[id].node.global_rotation.y
		samples[id]={"from":from,"to":p,"from_yaw":old_y,"yaw":row[2],"speed":row[3],"t":0.,"armed":true,"braking":float(prior.get("speed",row[3]))>float(row[3])+.20}
	_materialize()

func _materialize()->void:
	if not town.built or visit.fleet.visual==null:return
	var close:=-1;var min_d:=16.*16.;var incumbent:=-1
	var distances:Array=[]
	for id:int in samples:
		var sample:Dictionary=samples[id]
		var d:float=visit.visitor.global_position.distance_squared_to(sample.to)
		if not sample.armed or d>(VISUAL_OUT*VISUAL_OUT if ghosts.has(id) else VISUAL_IN*VISUAL_IN):
			_remove(id);continue
		distances.append([d,id])
	distances.sort_custom(func(a,b):return a[0]<b[0])
	for j in distances.size():
		var id:int=distances[j][1];var d:float=distances[j][0]
		if j>=MAX_MODELS:_remove(id);continue
		if not ghosts.has(id):
			var n:=Node3D.new();n.name="ServiceProxy_"+str(id)
			n.set_meta(&"district_job",Table.ROLES[id]);n.set_meta(&"replicated",true)
			town.add_child(n);n.global_position=samples[id].to;n.global_rotation.y=samples[id].yaw
			var skin:=TransitSkin.new()
			if not skin.mount(n,visit.fleet.visual,Table.ROLES[id],Table.RUNS[Table.ROLES[id]]):
				n.hide();n.queue_free();continue
			ghosts[id]={"node":n,"skin":skin}
		if ghosts[id].skin.near_model and d<22.*22.:incumbent=id
		if d<min_d:min_d=d;close=id
	if incumbent>=0:close=incumbent
	for id:int in ghosts:ghosts[id].skin.set_detail(id==close)

func _remove(id:int)->void:
	if not ghosts.has(id):return
	ghosts[id].skin.retire()
	var n:Node3D=ghosts[id].node
	if is_instance_valid(n):n.hide();n.queue_free()
	ghosts.erase(id)

func _clear_ghosts()->void:
	for id:int in ghosts.keys():_remove(id)
	samples.clear();_age=STALE_TIME+1.

func _clear()->void:
	_clear_ghosts()
	if is_instance_valid(director):
		director.set_physics_process(false);director.clear_services();director.queue_free();director=null
	remotes.clear()

func _exit_tree()->void:_clear()
