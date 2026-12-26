extends RefCounted
## One stream-local civilian body. Unlike the slow civic loop, trunk speeds
## need continuous cast_motion queries across the full braking distance.
const RoadVehicles:=preload("road_vehicle_catalog.gd")
const Visual:=preload("res://game/yozgand/panj_service_skin.gd")
const ACC:=1.48
const BRAKE:=3.85
const LAT:=2.10
const GUARD:=1|2|4|8|16
var host:Node
var track:RefCounted
var circuit:=false
var skin:=Visual.new()
var skin_root:Node3D
var support_mask:=1
var id:int
var direction:int
var depart:int
var spec:Dictionary
var s:=0.
var speed:=0.
var wheel_travel:=0.
var mode:StringName=&"appearing"
var body:AnimatableBody3D
var _shape:=BoxShape3D.new()
var _probe:=PhysicsShapeQueryParameters3D.new()
var _support_ray:=PhysicsRayQueryParameters3D.new()
var _up:=Vector3(0,.83,0)
var tread_half:=.66
var front_axle:=-1.25
var rear_axle:=1.3
var _track_half:=.68
var _wheelbase:=2.63
var rear_tread_half:=.66
var _wide:=false
var end_station:=0.
var _support_distance:=0.
var _check_axles:=false
var _scan:=0.
var _safe:=99.
var _turn:=99.
var _steer:=0.
var _blocked:=false
var _supported:=true
var casts:=0
var hold_time:=0.
var _yield_wait:=0.
var _yield_retry:=0.
var _yield_probe:=0
var _yield_peer:=0
var _pullout:RefCounted

func at(offset:float)->Transform3D:return track.road_pose(offset,true) if _wide else track.pose(offset)
func clear_at(p:Transform3D)->bool:
	_probe.motion=Vector3.ZERO;_probe.transform=Transform3D(p.basis,p*_up)
	return host.road_space().intersect_shape(_probe,1).is_empty()

func supported(p:Transform3D)->bool:
	var space:PhysicsDirectSpaceState3D=host.road_space()
	# New bodies use their actual axle positions, not a point at the
	# chassis middle. Baseline stock cars retain their original two probes.
	var actual_axles:=spec.has("traffic_profile")
	_support_ray.collision_mask=support_mask
	for i in (2 if actual_axles else 1):
		var axle:float=(front_axle if i==0 else rear_axle) if actual_axles else 0.
		var half:float=rear_tread_half if axle==rear_axle else _track_half
		for side in 2:
			var foot:=p*Vector3(-half if side==0 else half,0,axle)
			_support_ray.from=foot+Vector3.UP*.7;_support_ray.to=foot-Vector3.UP*.56
			var g:=space.intersect_ray(_support_ray)
			if g.is_empty() or g.normal.y<.76 or absf(g.position.y-foot.y)>.41:return false
	return true

func mount(manager:Node,row:Dictionary,path:RefCounted,preset:Dictionary)->bool:
	host=manager;track=path;circuit=host.has_method("logical_station") and bool(path.loop);spec=preset;id=row.id;direction=row.direction;depart=row.depart;s=row.station
	end_station=track.limit_m
	var corolla:bool=spec.model=="toyota_corolla_s_2012"
	_shape.size=Vector3(1.77,1.29,4.55) if corolla else Vector3(1.73,1.29,4.14)
	if spec.has("traffic_profile"):
		var profile:Dictionary=spec.traffic_profile
		_check_axles=true
		_shape.size=RoadVehicles.vector(profile.hull)
		_up=RoadVehicles.vector(profile.hull_center)
		tread_half=float(profile.track_m)*.5;_track_half=tread_half
		front_axle=profile.front_axle_z;rear_axle=profile.rear_axle_z
		_wheelbase=rear_axle-front_axle
		rear_tread_half=float(profile.get("rear_track_m",profile.track_m))*.5
		_wide=profile.get("wide_trunk",false)
		if _wide:
			if not track.has_method("wide_admits") or not track.wide_admits(s):return false
			end_station=track.wide_last
	_probe.shape=_shape;_probe.margin=.075;_probe.collision_mask=GUARD
	if host.has_method("solo_pullaside"):_pullout=host.solo_pullaside()
	if host.has_method("traffic_guard_mask"):
		_probe.collision_mask=host.traffic_guard_mask()
		support_mask=host.traffic_support_mask()
	var p:=at(s)
	if not supported(p) or not clear_at(p):return false
	body=AnimatableBody3D.new();body.name="RoadCommuter_"+str(id)
	body.sync_to_physics=false;body.collision_layer=16;body.collision_mask=0
	body.set_meta(&"district_job",spec.role);body.set_meta(&"route_trip_id",id)
	body.set_meta(&"impact_material",&"metal")
	host.world.add_child(body);body.global_transform=p
	var col:=CollisionShape3D.new();col.name="VehicleHull";col.position=_up;col.shape=_shape;body.add_child(col)
	_probe.exclude=[body.get_rid()]
	if (not host.has_method("draw_road_skin") or host.draw_road_skin(p.origin)) and not skin_visible(true):
		release();return false
	# A car joining physics from offscreen is already cruising. Verify the
	# complete brake envelope before giving it any speed.
	speed=mini(6, int(track.cap(s))) if s>14. and s<end_station-14. else 0.
	_scan=0.;_inspect()
	speed=minf(speed,minf(_safe,_turn))
	return true

func skin_visible(wanted:bool)->bool:
	if not wanted:
		if is_instance_valid(skin_root):skin.retire();skin_root.queue_free();skin_root=null;skin=Visual.new()
		return true
	if is_instance_valid(skin_root):return true
	skin_root=Node3D.new();skin_root.name="CivilianPaintAndDriver";body.add_child(skin_root)
	if skin.mount(skin_root,host.visit.fleet.visual,spec.role,spec):return true
	skin_root.queue_free();skin_root=null;skin=Visual.new()
	return false

func _inspect()->void:
	_scan=.14
	var limit:float=track.cap(s)
	var taxi:=spec.has("taxi_driver_style") and track.has_method("taxi_speed_limit")
	if taxi:limit=track.taxi_speed_limit(s,int(spec.taxi_driver_style))
	if _wide:limit=minf(limit,lerpf(3.4,11.65,smoothstep(0.,55.,minf(s-track.wide_first,end_station-s))))
	var p:=at(s)
	var f:=-p.basis.z
	var curvature:=0.
	# Look ahead far enough to shed speed before a town bend, not on its apex.
	for d:float in [2.4,5.,10.]:
		var heading:Vector3=-at(s+d).basis.z
		curvature=maxf(curvature,absf(f.signed_angle_to(heading,Vector3.UP))/d)
	_steer=clampf(atan(_wheelbase*f.signed_angle_to(-at(s+2.1).basis.z,Vector3.UP)/2.1),-.51,.51)
	_turn=minf(limit,sqrt(LAT/maxf(.001 if taxi else .010,curvature)))
	var reach:=clampf(2.+speed*.24+speed*speed/(2.*BRAKE),2.,110. if taxi else 32.)
	var space:PhysicsDirectSpaceState3D=host.road_space()
	var safe:=INF;var advanced:=0.
	# Consecutive static route sweeps share exactly the previous endpoint.
	var a:=p
	while advanced<reach-.02:
		var delta:=minf(5.,reach-advanced)
		var b:=at(s+advanced+delta)
		_probe.transform=Transform3D(a.basis,a*_up)
		_probe.motion=(b*_up)-(a*_up)
		var hit:=space.cast_motion(_probe);casts+=1
		if hit.size()==2 and hit[0]<.999:
			safe=advanced+delta*clampf(hit[0],0.,1.);break
		# cast_motion ignores initial overlap (and shape rotation). Catch the
		# new orientation at each sampled bend/segment boundary explicitly.
		if not clear_at(b):
			safe=advanced;break
		advanced+=delta;a=b
	_probe.motion=Vector3.ZERO
	_supported=supported(at(s+maxf(.5,minf(reach*.5,5.25))))
	if not _supported:safe=0.
	_blocked=is_finite(safe)
	_safe=sqrt(2.*BRAKE*maxf(0.,safe-1.05-speed*.16)) if _blocked else 99.
	# On a genuinely conflicting lane, stop before the bumpers meet. This
	# leaves the retreat swept hull free; untouched lanes keep stock braking.
	if is_instance_valid(_pullout) and _pullout.near_opposing(self):
		var opposite:CollisionObject3D=_pullout._approach(self)
		if is_instance_valid(opposite):
			var gap:float=-body.to_local(opposite.global_position).z
			_safe=minf(_safe,.76*sqrt(2.*BRAKE*maxf(0.,gap-6.35-maxf(0.,_shape.size.z-4.55)*.5)))
			_blocked=true

func tick(dt:float)->void:
	if not is_instance_valid(body):return
	if is_instance_valid(_pullout) and _pullout.active(self):
		_pullout.tick(self,dt);return
	_scan-=dt
	if _scan<=0.:_inspect()
	var remaining:=INF if circuit else maxf(0.,end_station-s)
	if is_instance_valid(_pullout) and _blocked and speed<.065 and remaining>4.:
		_yield_wait+=dt;_yield_retry-=dt
		if _yield_wait>=1.35 and _yield_retry<=0.:
			_yield_retry=.19
			if _pullout.try_start(self):return
	else:_yield_wait=0.;_yield_retry=0.;_yield_probe=0
	var goal:=minf(_turn,minf(_safe,sqrt(2.*BRAKE*remaining)))
	skin._braking(goal+.14<speed or speed<.1 and (_blocked or remaining<.1))
	speed=move_toward(speed,goal,(BRAKE if goal<speed else ACC)*dt)
	var m:=minf(remaining,speed*dt)
	if m>.00001:
		var p:=at(s+m)
		# Validate actual axles again every 0.8m travelled. Timed braking scans
		# also look ahead; a paused/stopped van performs no per-frame foot work.
		_support_distance-=m
		if _check_axles and _support_distance<=0.:
			if not supported(p):
				_supported=false;speed=0.;_safe=0.;_blocked=true;_scan=.14;mode=&"yielding";return
			_support_distance=.80
		# Fast taxis may move farther than a narrow obstacle per replay
		# step. Guard the complete current motion, not only its endpoint.
		if spec.has("taxi_driver_style") and m>.20:
			var old:=body.global_transform
			_probe.transform=Transform3D(old.basis,old*_up)
			_probe.motion=(p*_up)-(old*_up)
			var swept:PackedFloat32Array=host.road_space().cast_motion(_probe)
			_probe.motion=Vector3.ZERO
			if swept.size()==2 and swept[0]<.999:
				speed=0.;_blocked=true;_safe=0.;_scan=0.;mode=&"yielding";return
		if not clear_at(p):
			speed=0.;_blocked=true;_safe=0.;mode=&"yielding";return
		s=fposmod(s+m,track.limit_m) if circuit else s+m;wheel_travel+=m;body.global_transform=p;skin._roll(m,_steer)
	if remaining<.025:speed=0.;hold_time+=dt;mode=&"terminal"
	elif _blocked:mode=&"yielding"
	else:mode=&"driving"
func release()->void:
	if is_instance_valid(_pullout):_pullout.cancel(self)
	_pullout=null
	skin.retire()
	if is_instance_valid(body):body.collision_layer=0;body.hide();body.queue_free()
	body=null
