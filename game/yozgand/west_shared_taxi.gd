extends Node
## The real, map-backed west-neighbourhood circuit. Dormant if that district
## content isn't present. No hidden fleet of RigidBodies far from the player.
const Route := preload("res://game/yozgand/west_service_route.gd")
const Table := preload("res://game/yozgand/panj_service_timetable.gd")
const Car := preload("res://game/yozgand/panj_service_car.gd")
const ROLE:=&"western_shared_taxi"
const RANGE_IN:=90.
const RANGE_OUT:=125.
var visit:CanvasLayer
var clock:RefCounted
var town:Node3D # Car's world/shape-query interface, not a Panj-relative origin.
var mapped:RefCounted
var car:RefCounted
var deployment_count:=0
var _scan:=0.
var _done:=-1
var _invalid:=false
var _gate_dispatch:=-1
var _merge_done:=false
var _merge_clear:=0.
var _junction_shape:=BoxShape3D.new()
var _junction_probe:=PhysicsShapeQueryParameters3D.new()
var waits_at_merge:=0

func setup(s:CanvasLayer,day:RefCounted)->void:
	visit=s;clock=day;town=visit.world
	_junction_shape.size=Vector3(4.8,1.62,19.0)
	_junction_probe.shape=_junction_shape;_junction_probe.collision_mask=2|4|8|16
	_junction_probe.margin=.045

func _pose(s:float)->Transform3D:
	return town.global_transform*mapped.pose(s)

func _physics_process(dt:float)->void:
	if _invalid or not is_instance_valid(visit) or not visit.active() or not is_instance_valid(town):return
	if visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open:return
	_scan-=dt
	if _scan<=0.:
		_scan=.33 if is_instance_valid(car) else .55
		_poll()
	if is_instance_valid(car):car.tick(dt)

func _poll()->void:
	var at:Vector3=town.to_local(visit.visitor.global_position)
	if at.x < -810. or at.x > -40. or at.z < -180. or at.z > 590.:
		_release();return
	if not mapped:
		var west:=town.get_node_or_null("WesternNeighborhood")
		if west==null:return
		var candidate:=Route.new()
		if not candidate.build(town,west):_invalid=true;return
		mapped=candidate
	if is_instance_valid(car):
		var gap:float=visit.visitor.global_position.distance_squared_to(car.body.global_position)
		if gap>RANGE_OUT*RANGE_OUT or (car.complete and gap>18.*18. and not _watched(car.body.global_position)):
			_release();return
		if gap<16.*16. and not car.near_model:car.set_detail(true)
		elif gap>22.*22. and car.near_model:car.set_detail(false)
		return
	if visit.fleet.visual==null:return
	var w:=Table.window(ROLE,clock.now())
	if w.x<0 or w.x==_done:return
	# Cheap timetable only, without instantiating even an inactive vehicle
	# model or repeatedly querying a remote physics sector.
	var virtual:=Table.virtual_trip(mapped.stops,float(Table.RUNS[ROLE].speed),w.y)
	if virtual.complete:_done=w.x;return
	var p:Transform3D=_pose(float(virtual.s)+mapped.origin)
	if visit.visitor.global_position.distance_squared_to(p.origin)>RANGE_IN*RANGE_IN:return
	var next:=Car.new()
	if next.start(self,ROLE,w,mapped.stops,mapped.crossing_offsets):
		car=next;deployment_count+=1

func _watched(p:Vector3)->bool:
	var observers:=town.get_node_or_null("DistrictMarketLife")
	return is_instance_valid(observers) and observers._watched(p)

func _release()->void:
	if not is_instance_valid(car):return
	if car.complete:_done=car.departure
	car.release();car=null

func _exit_tree()->void:_release()

# A full stop on the village branch, then yield to people/vehicles on the
# mapped primary road. This changes the civil vehicle only, not road physics.
func junction_speed_limit(vehicle:RefCounted)->float:
	if _gate_dispatch!=vehicle.departure:
		_gate_dispatch=vehicle.departure;_merge_done=false;_merge_clear=0.
	var gap:float=mapped.merge_station-vehicle.station
	if _merge_done or gap>14. or gap< -1.2:return 99.
	if gap>.30:return sqrt(2.*Car.BRAKE*maxf(0.,gap-.11))
	if vehicle.speed>.10:return 0.
	_junction_probe.transform=town.global_transform*mapped.merge_pose
	_junction_probe.exclude=[vehicle.body.get_rid()]
	if not town.get_world_3d().direct_space_state.intersect_shape(_junction_probe,1).is_empty():
		_merge_clear=0.;return 0.
	_merge_clear+=.12
	if _merge_clear<1.20:return 0.
	_merge_done=true;waits_at_merge+=1
	return 99.


# The taxi keeps priority in a genuine opposed-lane encounter. Leave a
# bumper buffer while the civilian finds room; the normal route then flows
# without a signal, extra steering, movement override or a forced pass.
func opposing_lane_gap(vehicle:RefCounted)->float:
	var regional:=get_parent().get_node_or_null("RegionalRoadTraffic")
	if not is_instance_valid(regional):return INF
	var nearby:=false
	for group:Node in [regional,regional.get_node_or_null("LocalRoadTraffic")]:
		if not is_instance_valid(group):continue
		for peer:RefCounted in group.live.values():
			if is_instance_valid(peer.body) and peer.body.global_position.distance_squared_to(vehicle.body.global_position)<12.*12. and peer.body.global_basis.z.dot(vehicle.body.global_basis.z)<-.55:
				nearby=true;break
		if nearby:break
	if not nearby:return INF
	var space:=town.get_world_3d().direct_space_state
	for ahead:float in [.55,1.5,2.5,4.1,5.7,7.4]:
		var p:Transform3D=vehicle.pose(vehicle.station+ahead)
		vehicle._probe.transform=Transform3D(p.basis,p*vehicle.collider_center)
		for found:Dictionary in space.intersect_shape(vehicle._probe,5):
			var n:Node3D=found.collider as Node3D
			if not is_instance_valid(n) or not n.has_meta(&"route_trip_id") or n.global_basis.z.dot(vehicle.body.global_basis.z)>-.55:continue
			var rel:Vector3=vehicle.body.to_local(n.global_position)
			if rel.z< -3.:return -rel.z
	return INF
