extends "res://qa/yozgand_world_physics_stress.gd"
## Real native district, separate host and guest controllers. Wire proof is
## deliberately separate. Uses same floor pages/physical roster as runtime.
const Room:=preload("res://game/yozgand/room_road_traffic.gd")
const Times:=preload("res://game/yozgand/regional_traffic_day.gd")
class Endpoint extends CanvasLayer:
	var visitor:Node3D
	var fleet:Node
	var world:Node3D
	var visit_controls:Control
	var lan_role:=""
	var _app_paused:=false
	var _app_focused:=true
	func active()->bool:return true
var host:Node
var guest:Node
var remote:Node3D
var minute:=-1.
func ep(role:String,v:Node3D)->Node:
	var owner:=Endpoint.new();owner.lan_role=role;owner.world=world;owner.fleet=game.session.fleet
	owner.visit_controls=game.session.visit_controls;owner.visitor=v;world.add_child(owner)
	var room:=Room.new();owner.add_child(room);room.setup(owner,func():return minute)
	return room
func pump(n:int,net:=true)->void:
	for i in n:
		minute+=1./60.
		if i%14==0:
			host.set_road_observers([remote.global_position])
			if net:guest.apply_road_frame(host.capture_road_frame(remote.global_position))
		await physics_frame
func run()->void:
	if not check(await mount_solo(),"native district and its four-car roster are original"):quit(1);return
	var solo:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic");solo.set_physics_process(false)
	remote=Node3D.new();world.add_child(remote);remote.global_position=actor.global_position
	host=ep("host",actor);guest=ep("guest",remote)
	await ticks(10)
	check(host.live.is_empty() and guest.ghosts.is_empty() and guest.support==null,"no remote hardware or traffic authority before sharing a clock")
	minute=150.;await pump(130)
	if not check(host.route.ready and guest.route.ready,"compatible endpoints have identical source road tracks"):quit(1);return
	var tr:RefCounted=host.route.outbound;var row:Dictionary
	for r:Dictionary in Times.candidates(850.,host.route):
		if r.direction==0 and r.station>2700. and r.station<4500.:row=r;break
	if not check(not row.is_empty(),"independent long commuter has a native scheduled station"):quit(1);return
	var id:int=row.id
	var host_at:Vector3=actor.global_position;var focus:Vector3=world.corridor.last_focus
	var f:Transform3D=tr.pose(row.station+202.);remote.global_position=f*Vector3(4.,.04,0.)
	minute=850.;await pump(136)
	if not check(host.live.has(id) and guest.ghosts.has(id),"visiting guest sees a car approaching from beyond the visibility cutoff while host stays in another village"):quit(1);return
	var car:RefCounted=host.live[id];var proxy:Dictionary=guest.ghosts[id];var root_id:int=car.body.get_instance_id()
	var skins:bool=car.skin_root==null
	check(car.body.collision_layer==16 and skins and support_ok() and host_at.distance_to(car.body.global_position)>2500.,"remote authority has support and chassis, no wasteful host render or rig")
	check(world.corridor.last_focus==focus and actor.global_position.distance_to(host_at)<.03,"hosting remote play never repositions owner's world/COLLISION")
	check(proxy.node.get_class()=="Node3D" and proxy.node.find_children("*","CollisionObject3D",true,false).is_empty() and guest.live.is_empty(),"guest paint is interpolation only; no drive, body, independent AI or ownership")
	check(guest.capture_road_frame(remote.global_position).is_empty() and host.capture_road_frame(host_at).size()<=2 and host.capture_road_frame(remote.global_position).size()<=2,"individual interest frames capped and cannot originate at guest")
	var old:float=car.s;await pump(340)
	check(car.s>old+28. and proxy.node.global_position.distance_to(car.body.global_position)<5.8,"same physical host trip moves over remote exact support and guest converges")
	remote.global_position=tr.point(car.s+22.)+Vector3.UP*.04
	var gate:=false;var min_gap:=INF
	for i in 40:
		await pump(14)
		min_gap=minf(min_gap,remote.global_position.distance_to(car.body.global_position))
		if car.speed<.05 and car.mode==&"yielding":gate=true;break
	check(gate and min_gap>2.15 and min_gap<6.,"distant host brakes for the actual fresh remote pedestrian envelope")
	var parked:float=car.s
	remote.global_position=tr.pose(car.s+16.)*Vector3(5.7,.03,0.)
	await pump(205)
	check(car.body.get_instance_id()==root_id and car.s>parked+3. and guest.ghosts.has(id),"published trip resumes with same identity after guest clears the lane")
	var near:Dictionary=guest.ghosts[id]
	check(near.skin.near_model and is_instance_valid(near.skin.driver) and near.skin.driver.ready_for_animation,"nearby guest sees the actual seated native driver")
	var keep:int=guest.latest.size()
	guest.apply_road_frame([[id,0,NAN,1.]]);guest.apply_road_frame([[id,0,9900.,1.]])
	guest.apply_road_frame([[id,0,car.s,1.],[id,0,car.s,1.]])
	check(guest.latest.size()==keep and guest.ghosts.has(id),"ordinary malformed/duplicate rows cannot replace a valid local view")
	var far:=float(car.s)+70.
	guest.apply_road_frame([[id,0,far,6.]])
	check(not guest.ghosts.has(id) and not guest.latest[id].armed,"jump cannot interpolate a car through the visible street")
	guest.apply_road_frame([]);await pump(90,false)
	check(guest.ghosts.is_empty() and guest.latest.is_empty(),"empty interest or stale connection removes guest traffic")
	host.set_road_observers([]);minute=-1.;await ticks(6)
	check(host.live.is_empty() and host.support.pages.is_empty() and host.support.feet.is_empty() and game.session.fleet.cars.size()==4,"disconnect clears remote floor, vehicles, and occupancy; original roster unchanged")
	print("REGIONAL_ROOM_PROOF ",{"remote_host_distance":host_at.distance_to(remote.global_position),"remote_vehicle_yield_gap":min_gap,"sum_unique_local_rigs":host.peak_direct_lods,"guest_close_peak":guest.peak_guest_rigs,"body_budget":host.peak_bodies,"far_host_skipped_skin":skins,"max_remote_pages":host.support.max_pages})
	game.return_to_menu();await ticks(7);print("REGIONAL_ROOM_COMPONENTS ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
func support_ok()->bool:return is_instance_valid(host.support) and host.support.pages.size()>0 and host.support.pages.size()<=8
