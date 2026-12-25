extends SceneTree
## Bounded native integration fixture: exact production terrain sampler, route
## corridor, Panj anchor and SchoolTaxiTrack, real service/traffic controller,
## original player/avatar and actual HUD. Physics strip follows the original
## route's authored points; the rest of the full map is intentionally omitted.
## Default stages the long middle once; --continuous runs the full actual path.
## Both use native steering, support scans, reservations and ordinary touch.
const WorldBase=preload("res://game/yozgand/yozgand_real.gd")
const Session=preload("res://game/yozgand/visit.gd")
const Ride=preload("res://game/yozgand/solo_shared_ride.gd")
const Route=preload("res://game/yozgand/regional_traffic_route.gd")
const Track=preload("res://game/yozgand/school_taxi_track.gd")
const School=preload("res://game/yozgand/school_taxi_service.gd")
const Car=preload("res://game/yozgand/regional_traffic_car.gd")
const Art=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Roster=preload("res://game/people/roster.json")
const Rider=preload("res://game/yozgand/school_taxi_rider.gd")
class World extends WorldBase:
 func _ready()->void:pass # Native terrain and route metadata only; no full city loading.
class Host extends Node:
 var visit:CanvasLayer
 var world:Node3D
 var route:RefCounted
 func road_space()->PhysicsDirectSpaceState3D:return world.get_world_3d().direct_space_state
 func traffic_support_mask()->int:return 1
 func traffic_guard_mask()->int:return Car.GUARD
var checks:=0
var failures:=0
var w:World
var v:Session
var ride:Node
var svc:Node
var u:Dictionary
var c:Control
var actor:CharacterBody3D
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
 checks+=1
 if ok:print("PASS ",label)
 else:failures+=1;printerr("FAIL ",label)
 return ok
func ticks(n:int)->void:
 for i in n:await physics_frame
func touch(action:StringName)->bool:
 var centers:Dictionary=c.action_centers()
 if not centers.has(action):return false
 var at:Vector2=centers[action]
 for down:bool in [true,false]:
  var e:=InputEventScreenTouch.new();e.index=3;e.position=at;e.pressed=down
  Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
 return true
func build_route()->Host:
 w=World.new();root.add_child(w)
 var terrain:=WorldBase.TERRAIN.instantiate()
 var pads:Array=preload("res://world/yozgand/family_sites.json").data.pads.duplicate(true)
 for site:Dictionary in preload("res://game/yozgand/civic.json").data:pads.append(site.pad)
 WorldBase.DEHBALAND_HOMES.add_pads(pads);terrain.configure_pads(pads);w.terrain=terrain
 var corridor=WorldBase.ROUTE.new();w.add_child(corridor)
 if not corridor.setup(WorldBase.ROUTE_DATA.data,Callable(terrain,"height_local"),preload("res://game/yozgand/yozgand.json").data.roads,WorldBase.ROAD_RELIEF.data):return null
 w.corridor=corridor
 w.panj=WorldBase.PANJ.new()
 if not w.panj.prepare(corridor.point_at(corridor.length_m),corridor.point_at(corridor.length_m-24.)):return null
 w.add_child(w.panj);corridor.terrain_modifier=Callable(w.panj,"shape_underlay");w.panj.terrain_floor=Callable(corridor,"base_height")
 var host:=Host.new();host.world=w;host.route=Route.new();host.route.begin(w)
 for i in 400:
  if host.route.ready:break
  host.route.advance()
 return host
func strip(t:RefCounted,from:float,to:float)->void:
 var faces:=PackedVector3Array()
 var n:=ceili((to-from)/1.2)
 var last:=Vector3.ZERO;var last_side:=Vector3.ZERO
 for i in range(n+1):
  var s:=lerpf(from,to,float(i)/n);var p:Transform3D=t.pose(s)
  if s<0.:p.origin+=p.basis.z*(-s)
  var centre:Vector3=p.origin-Vector3.UP*.09
  var side:Vector3=p.basis.x*4.15
  if i>0:faces.append_array(PackedVector3Array([last-last_side,last+last_side,centre-side,last+last_side,centre+side,centre-side]))
  last=centre;last_side=side
 var ground:=StaticBody3D.new();ground.collision_layer=1;ground.collision_mask=0
 var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(faces)
 var node:=CollisionShape3D.new();node.shape=shape;ground.add_child(node);w.add_child(ground)
func blocker(body:AnimatableBody3D,side:float)->StaticBody3D:
 var b:=StaticBody3D.new();b.collision_layer=1;b.collision_mask=0
 var sh:=BoxShape3D.new();sh.size=Vector3(2.3,1.7,3.4)
 var col:=CollisionShape3D.new();col.shape=sh;b.add_child(col);w.add_child(b)
 b.global_transform=Transform3D(body.global_basis,body.to_global(Vector3(side*2.22,.90,.27)))
 return b
func run()->void:
 root.size=Vector2i(1280,720)
 var host:=build_route()
 if not check(is_instance_valid(host) and host.route.ready,"exact native production regional polyline ready"):quit(1);return
 var t:=Track.new();t.build(host,0)
 if not check(t.market>6200. and t.limit_m>13000.,"actual Yozgand/Panj track, not a synthetic straight line"):quit(1);return
 print("NATIVE_ROUTE ",t.market," ",t.limit_m," ",t.home_origin," ",t.town_origin)
 var continuous:bool="--continuous" in OS.get_cmdline_user_args()
 if continuous:strip(t,-6.,t.market+12.)
 else:strip(t,-6.,80.);strip(t,t.market-65.,t.market+12.)
 v=Session.new();root.add_child(v);v.world=w;v.set_physics_process(false);v.set_process(false)
 v.layer_ui=Control.new();v.add_child(v.layer_ui);v.layer_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 c=Session.Controls.new();v.layer_ui.add_child(c);c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);v.visit_controls=c
 v.fleet=Session.DistrictFleet.new();w.add_child(v.fleet);v.fleet.set_physics_process(false);v.fleet.set_process(false);v.fleet.visual=Art.new()
 actor=Session.Player.new();w.add_child(actor);v.visitor=actor;actor.controls=c
 actor.avatar=Session.Avatar.new();actor.add_child(actor.avatar);actor.set_physics_process(false)
 host.visit=v
 var city=preload("res://game/yozgand/panj_market_taxi.gd").new();city.set_physics_process(false);w.add_child(city)
 host.name="RegionalRoadTraffic";city.add_child(host)
 svc=School.new();svc.name="SchoolMarketTaxis";host.add_child(svc);svc.setup(host);svc.set_physics_process(false)
 ride=Ride.new();city.add_child(ride);ride.setup(v,city,null);v.taxi_ride=ride
 c.action_requested.connect(v._action)
 actor.global_position=t.home_origin+Vector3(8,0,8)
 await ticks(3)
 var car:=Car.new();var spec:Dictionary={"model":"opel_astra_g","tint":"cabd9a","stripe":"715936","label":"ТАКСӢ","role":&"regional_school_taxi","driver_model":0,"driver_id":svc.Book.DRIVERS[0]}
 if not check(car.mount(host,{"id":2300040,"depart":0,"direction":0,"station":0.},t,spec),"actual traffic car mounts native model and physics hull"):quit(1);return
 u={"n":0,"bay":0,"track":t,"s":0.,"phase":"stand","car":car,"riders":[],"board_at":0.,"cycles":0,"stand_since":0.,"player_arrival_hold":false}
 svc.units=[u];svc.tracks=[t];svc.ranks_ready=true
 var body:AnimatableBody3D=car.body;var identity:=body.get_instance_id()
 actor.global_position=body.to_global(Vector3(1.65,0.,-.16))
 await ticks(12)
 if not check(c.context_action==ride.ACTION and ride._shown==identity and await touch(&"context") and ride.aboard,"actual production HUD/ride boards through right door"):quit(1);return
 var seat:int=ride.seat_slot
 var adult:=Rider.new()
 adult.p=Roster.data.filter(func(row):return int(row.age)>=18)[0]
 check(svc._occupied_count(u)==1 and svc._free_slot(u,adult)!=seat,"real scheduler skips the locally reserved passenger slot")
 svc._exchange(40.)
 if not check(u.phase=="outbound" and svc.dispatches==1,"finite actual dispatch accepts one real player as demand"):quit(1);return
 var distance:=0.;var error:=0.;var last:=body.global_position
 for i in 480:
  svc._run(u,.12,40.+i*.12,actor.global_position,false)
  await physics_frame
  distance+=last.distance_to(body.global_position);last=body.global_position
  error=maxf(error,actor.global_position.distance_to(body.to_global(ride.seat_point)))
  if distance>24.:break
 check(distance>24. and error<.008 and ride.aboard and car.speed>1.3,"continuous actual taxi movement away from original school rank")
 await touch(&"exit_vehicle")
 check(ride.aboard,"moving exit rejected")
 var skipped:=0.
 var station:=t.market-38.
 if not continuous:
  # Explicitly skip the long middle in the bounded fixture, retaining the
  # same real taxi, actual player, authored route and reserved seat.
  skipped=station-u.s
  u.s=station;car.s=station;car.body.global_transform=t.pose(station);car.speed=0.;car._scan=0.
  ride.set_physics_process(false);await ticks(3)
 var approach:=0.;last=body.global_position
 var steps:=15000 if continuous else 620
 for i in steps:
  var now:=160.+i*.22
  if i%4==0:svc._exchange(now)
  svc._run(u,.22 if continuous else .12,now,actor.global_position,false)
  if u.cycles>0:ride.set_physics_process(false)
  await physics_frame
  approach+=last.distance_to(body.global_position);last=body.global_position
  error=maxf(error,actor.global_position.distance_to(body.to_global(ride.seat_point)))
  if u.cycles>0:break
 if not check(u.phase=="panj_stand" and u.cycles==1 and approach>35. and car.speed<.085 and u.player_arrival_hold,"native actual mapped Panj approach, dock, player arrival held"):quit(1);return
 var side:float=ride._exit_side()
 var barrier:=blocker(body,side);await ticks(3)
 ride.set_physics_process(true);await ticks(9)
 check(ride.aboard and body.get_meta(ride.PLAYER_SLOT,-1)==seat and not ride._safe_exit(body,side,true).is_finite(),"obstructed destination curb prevents ejection")
 svc._exchange(500.)
 check(u.phase=="panj_stand" and u.player_arrival_hold,"waiting arrival cannot be redispatched with stranded passenger")
 await touch(&"exit_vehicle");check(ride.aboard,"ordinary exit tap obeys obstruction")
 barrier.queue_free();await ticks(10)
 check(not ride.aboard and actor.enabled and not actor.collision_shape.disabled and not body.has_meta(ride.PLAYER_SLOT) and not body.has_meta(ride.HOLD),"clear mapped curb auto disembarks and releases exact player seat")
 check(absf(body.to_local(actor.global_position).x)>1.1 and body.get_instance_id()==identity and not c.vehicle_mode,"outside actual same taxi, on valid curb, ordinary HUD restored")
 print("NATIVE_TAXI_ARRIVAL_METRICS departure=",distance," approach=",approach," skipped middle metres=",skipped," error=",error," seat=",seat," final=",body.to_local(actor.global_position))
 print("NATIVE_TAXI_ARRIVAL ",checks-failures,"/",checks)
 # Explicitly no persistent state from the fixture.
 w.terrain.free();quit(int(failures>0))
