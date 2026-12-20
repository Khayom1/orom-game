extends "res://qa/yozgand_world_physics_stress.gd"
## The stock district and its physical host vehicles, with two local controller
## endpoints and an injected trusted clock. Capture/apply exercised directly;
## an actual wire round trip is a separate district-room integration test.
const RoomFleet:=preload("res://game/yozgand/room_service_fleet.gd")
const Table:=preload("res://game/yozgand/panj_service_timetable.gd")
var minute:=-1.
var host:Node
var guest:Node
var town:Node3D
var town_point:Vector3
var visitor:Node3D
class Endpoint extends CanvasLayer:
	var visitor:Node3D
	var fleet:Node
	var world:Node3D
	var visit_controls:Control
	var lan_role:=""
	var _app_paused:=false
	var _app_focused:=true
	func active()->bool:return true

func _endpoint(role:String,observer:Node3D)->Node:
	var ep:=Endpoint.new();ep.lan_role=role;ep.world=world;ep.fleet=game.session.fleet;ep.visitor=observer
	ep.visit_controls=game.session.visit_controls
	world.add_child(ep)
	var controller:=RoomFleet.new();ep.add_child(controller);controller.setup(ep,func():return minute)
	return controller

func _pulse(n:int,focus:Vector3=Vector3.INF)->void:
	for j in n:
		if j%14==0 and focus.is_finite():host.set_service_observers([focus])
		await physics_frame

func _advance(row:Array,p:Vector3,yaw:float=NAN)->Array:
	return [row[0],p,float(row[2]) if is_nan(yaw) else yaw,float(row[3])]

func run()->void:
	if not check(await mount_solo(),"stock Solo mounts real district for endpoint component QA"):quit(1);return
	# No duplicate existing Solo simulation in this fixture. Real Friends mounts
	# only the room endpoint; it never mounts Solo's PanjMarketTaxi in the first place.
	var solo:Node=world.get_node("PanjMarketTaxi");solo.set_physics_process(false)
	solo.get_node("PanjServiceTraffic").set_physics_process(false)
	town=world.panj;town_point=town.to_global(Vector3(3.,0.,-39.))
	visitor=Node3D.new();world.add_child(visitor)
	visitor.global_position=town_point
	host=_endpoint("host",actor);guest=_endpoint("guest",visitor)
	var other:=_endpoint("",visitor)
	host.set_service_observers([town_point]);await _pulse(60)
	check(host.director==null and guest.ghosts.is_empty() and not town.built,"incompatible/absent clock cannot build Panj or enable services")
	check(other.capture_service_frame().is_empty() and other.director==null,"Solo or obsolete endpoint has no authority")
	minute=645.
	for j in 1600:
		await _pulse(1,town_point)
		if host.capture_service_frame().size()==2:break
	var first:Array=host.capture_service_frame()
	if not check(first.size()==2 and town.built and actor.global_position.distance_to(town_point)>1000.,
		"guest interest constructs actual far-Panj host services with host still in Yozgand"):quit(1);return
	check(first[0].size()==4 and first[1].size()==4 and first[0][0]!=first[1][0],"one compact row per distinct active service key")
	# Local frame parity: floor/body coordinates come from physical cars.
	var first_row:Array=first[0];var id:int=first_row[0]
	var c:RefCounted=host.director.cars[Table.ROLES[id]]
	check(Vector3(first_row[1]).is_equal_approx(c.body.global_position) and c.body.collision_layer==16,"captured pose is the actual authoritative collision body")
	visitor.global_position=Vector3(first_row[1])+Vector3(3.6,0,.7)
	guest.apply_service_frame(first);await _pulse(2,town_point)
	if not check(guest.ghosts.has(id) and guest.capture_service_frame().is_empty() and guest.director==null,"guest renders host state without a local authority"):quit(1);return
	var g:Dictionary=guest.ghosts[id]
	check(g.node.get_class()=="Node3D" and g.node.find_children("*","CollisionObject3D",true,false).is_empty(),"visible guest replica has no collisions, seats or physics-body root")
	check(g.skin.near_model and g.skin._wheels.size()==4 and g.skin.driver.ready_for_animation and g.skin.driver._sitting,"guest close visual reuses the four wheel pivots, service stripe and seated driver")
	var old:Vector3=g.node.global_position
	var p:Vector3=c.pose(c.station+1.1).origin
	guest.apply_service_frame([_advance(first_row,p)]);await _pulse(7,town_point)
	var middle:Vector3=g.node.global_position
	check(old.distance_to(middle)>.10 and middle.distance_to(p)>.10,"guest interpolates rather than snapping the first seven ticks")
	await _pulse(14,town_point)
	check(g.node.global_position.distance_to(p)<.02,"guest arrives at the host target")
	await _pulse(16,town_point)
	check(g.node.global_position.distance_to(p)<.02 and guest.ghosts.size()==1,"stopped data does not extrapolate into scenery and departed service is removed")
	guest.apply_service_frame([[id,p,0.,2.],[id,p,0.,2.]])
	check(guest.ghosts.has(id) and guest.samples.size()==1,"duplicate identities do not replace the last valid state")
	guest.apply_service_frame([[id,Vector3(INF,0,1),0.,0.]])
	guest.apply_service_frame([[id,p+Vector3(3000,0,0),0.,0.]])
	guest.apply_service_frame([[id,p,2.9,500.]])
	guest.apply_service_frame([[id,p,NAN,0.]])
	check(guest.samples[id].to.is_equal_approx(p) and guest.samples.size()==1,"nonfinite, out-of-town or nonsensical motion is discarded as a whole")
	var distant:Vector3=c.pose(c.station+19.).origin
	guest.apply_service_frame([_advance(first_row,distant)])
	check(not guest.ghosts.has(id) and not guest.samples[id].armed,"late inconsistent jump cannot drag a model through the town")
	guest.apply_service_frame([_advance(first_row,distant+Vector3(.07,0,0))])
	check(guest.ghosts.has(id),"coherent next host sample restores the rejoined vehicle")
	var observed:Transform3D=c.body.global_transform
	host.set_service_observers([observed.origin,observed.origin,observed.origin])
	check(host.remotes.size()==2 and host.remote_road_occupied(observed),"bounded remote pedestrians contribute to host traffic occupancy")
	guest.apply_service_frame([]);check(guest.samples.is_empty() and guest.ghosts.is_empty(),"empty host frame clears guest vehicles immediately")
	guest.apply_service_frame(first);await _pulse(88,town_point)
	check(guest.ghosts.is_empty() and guest.samples.is_empty(),"stale samples expire even if the channel forgets to send an empty frame")
	guest.apply_service_frame(first);minute=-1.;await _pulse(3)
	check(guest.ghosts.is_empty() and host.director==null and host.remotes.is_empty(),"compatibility loss releases host and guest state and observer positions")
	check(game.session.fleet.cars.size()==4 and not game.session.fleet.aboard,"no service enters or replaces any of four owner car slots")
	game.return_to_menu();await ticks(8);print("ROOM_SERVICE_COMPONENT ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
