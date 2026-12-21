extends "res://qa/yozgand_world_physics_stress.gd"
## A SINGLE staging pose at the village school, then ordinary visitor directional input only,
## via the real mapped street shoulder and six fictional gates to the locality marker.
const PATH=[[[-183.55,347.56],0],[[-184.89,350.8],0],[[-201.63,343.86],0],[[-207.87,341.28],0],[[-208.51,341.04],0],[[-216.74,339.96],0],[[-219.1,340.33],0],[[-243.92,343.36],0],[[-253.9,347.86],0],[[-256.0,348.78],0],[[-292.4573,364.95],145],[[-321.88,378.0],0],[[-390.26,408.49],0],[[-395.12,411.25],0],[[-398.38,412.72],0],[[-401.4,414.06],0],[[-406.9,415.86],0],[[-428.95,425.68],0],[[-430.24,426.17],0],[[-430.16,431.28],0],[[-429.51,433.4],0],[[-413.9445,471.4431],146],[[-406.0,490.86],0],[[-381.15,551.4],0],[[-379.49,554.03],0],[[-363.29,547.56],0],[[-330.7011,534.5517],143],[[-296.4,520.86],0],[[-271.2653,510.8156],142],[[-268.4782,509.7018],144],[[-232.69,495.4],0],[[-207.2948,485.0298],141],[[-203.72,483.57],0]]
const SITES=preload("res://world/dehbaland/house_sites.json")
var distance:=0.;var frames:=0;var supported:=0;var peak:=0.;var count:=0;var seen:=[]
## Same stock-game walk with the school branch present. Measure physical
## NPC contact every walking tick; occupied chairs are separate render slots.
var director:Node3D
var stage:Node3D
var market:Node3D
var probe:=CapsuleShape3D.new()
var query:=PhysicsShapeQueryParameters3D.new()
var checks_at_frames:=0
var pair_samples:=0
var home_samples:=0
var overlap_count:=0
var skips_at_homes:=0
var duplicates:=0
var close_school:={}
var seen_trips:={}
var appeared:={}
var min_capsule_margin:=INF
var house_rings:Array[PackedVector2Array]=[]

func observe_people()->void:
 checks_at_frames+=1
 var player_shape:CapsuleShape3D=actor.collision_shape.shape
 probe.radius=player_shape.radius-.008
 probe.height=player_shape.height-.016
 query.transform=actor.collision_shape.global_transform
 for hit:Dictionary in actor.get_world_3d().direct_space_state.intersect_shape(query,8):
  if hit.collider is CharacterBody3D:
   overlap_count+=1
   if overlap_count<6:printerr("DEHB_COMPOSED_CONTACT ",hit.collider.name," ",actor.global_position)
 var seats:Dictionary=director.village_school.occupied_seats()
 var center:Vector3=actor.collision_shape.global_position
 var vertical:=player_shape.height*.5-player_shape.radius
 for id:String in director.walkers:
  var body:CharacterBody3D=director.walkers[id]
  if not is_instance_valid(body) or not is_instance_valid(body.capsule):continue
  if seats.has(id):duplicates+=1
  appeared[id]=true;pair_samples+=1
  var feet:Vector3=body.global_position
  var point:=xy(feet)
  for polygon:PackedVector2Array in house_rings:
   home_samples+=1
   if Geometry2D.is_point_in_polygon(point,polygon):skips_at_homes+=1
  var other:CapsuleShape3D=body.capsule.shape
  var anchor:Vector3=body.capsule.global_position
  var rise:=maxf(0.,absf(center.y-anchor.y)-vertical-(other.height*.5-other.radius))
  var dz:=xy(center).distance_to(xy(anchor))
  min_capsule_margin=minf(min_capsule_margin,Vector2(dz,rise).length()-player_shape.radius-other.radius)
  if director.village_motion.trips.has(id):
   seen_trips[id]=true
   if dz<10.:close_school[id]=true

func xy(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func xv(p:Array)->Vector2:return Vector2(p[0],p[1])
func walk_points(route:Array)->Dictionary:
 var hud=game.session.visit_controls
 var walked:=0.;var prev:=actor.global_position;var peak:=0.;var grounded:=0;var frames:=0;var largest_gap:=0.;var index:=0
 for v:Vector2 in route:
  var budget:=ceili(xy(actor.global_position).distance_to(v)*48.)+42
  for i in budget:
   var now:=actor.global_position;var delta2:=v-xy(now)
   if delta2.length()<.16:break
   actor.yaw=atan2(-delta2.x,-delta2.y)
   hud.move_vector=Vector2.UP
   await physics_frame
   observe_people()
   walked+=xy(prev).distance_to(xy(actor.global_position));peak=maxf(peak,prev.distance_to(actor.global_position));prev=actor.global_position
   grounded+=int(actor.is_on_floor());frames+=1
  hud.move_vector=Vector2.ZERO
  var gap:=xy(actor.global_position).distance_to(v)
  largest_gap=maxf(largest_gap,gap)
  if gap>.27:break
  index+=1
 return {"walked_xz":walked,"targets":route.size(),"passed":index,"distance_from_last_target":largest_gap,"ticks":frames,"grounded":grounded,"worst_step":peak,"stop":[actor.global_position.x,actor.global_position.y,actor.global_position.z]}

func travel(route:Array,tag:String)->bool:
 var res:Dictionary=await walk_points(route);distance+=float(res.walked_xz);frames+=int(res.ticks);supported+=int(res.grounded);peak=maxf(peak,float(res.worst_step));count+=int(res.passed)
 var passed:bool=res.passed==route.size() and res.grounded==res.ticks and res.worst_step<=.20
 if not passed:print("DEHB_TOUR_INTERRUPTED ",tag," ",JSON.stringify(res))
 return passed
func run()->void:
 if not check(await mount_solo(),"native Solo touch"):quit(1);return
 stage=world.get_node("DehbalandHouseholds")
 market=world.get_node("DistrictMarketLife")
 director=market.get_node("DistrictResidents")
 if not check(director.village_school.bound and director.village_school.age_counts==[11,10],"unchanged 21 canonical school pupils and trainers"):quit(1);return
 for row:Dictionary in SITES.data.sites:
  var ring:=PackedVector2Array()
  for p:Array in row.corners:ring.append(xv(p))
  house_rings.append(ring)
 query.shape=probe;query.collision_mask=4;query.exclude=[actor.get_rid()]
 var first:=xv(PATH[0][0]);place(Vector3(first.x,world.visit_floor_at(first.x,first.y)+.12,first.y))
 var dismissal_fixture:bool="--dismissal" in OS.get_cmdline_user_args()
 market.clock.elapsed=(718.3 if dismissal_fixture else 539.0)-market.clock.START
 await ticks(65)
 var seated:Dictionary=director.village_school.occupied_seats()
 if not check(seated.size()==21,"actual seated 21 before continuous trip"):quit(1);return
 if dismissal_fixture:
  var shoulder:=xv(PATH[1][0]);var course:=shoulder-first
  actor.yaw=atan2(course.x,course.y)
  for i in 2900:
   await physics_frame
   observe_people()
  if not check(seen_trips.size()>1 and close_school.size()>0,"multiple actual dismissal trips including a pupil within 10 metres before tour"):quit(1);return
 for entry:Array in PATH.slice(1):
  var at:=xv(entry[0]);var id:=int(entry[1])
  if not await travel([at],"shoulder %s"%str(at)):quit(1);return
  if id==0:continue
  for i in 500:
   if stage.active.has(id):break
   await physics_frame
  if not check(stage.active.has(id),"ordinary streaming before arrival at "+str(id)):quit(1);return
  var row:Dictionary
  for item:Dictionary in SITES.data.sites:
   if int(item.address)==id:row=item;break
  var house:Node3D=stage.active[id].get_node("NativeHome");var gp:=xy(house.get_node(row.anchors.gate).global_position);var door:=xy(house.get_node(row.anchors.front).global_position);var edge:=xv(row.road_edge_xz)
  var ahead:=edge.direction_to(gp);var inside:=door.direction_to(xy(house.global_position))
  var outer:=edge-ahead*.40;var nearest_yard:=gp+ahead*1.2;var porch:=door-inside*1.25;var inside_home:=door+inside*1.15
  var outbound:=[outer,gp,nearest_yard,porch,door,inside_home];var back:=[door,porch,nearest_yard,gp,outer,at]
  if not await travel(outbound,"arrival "+str(id)) or not await travel(back,"departure "+str(id)):quit(1);return
  seen.append(id);print("DEHB_TOUR_GATE ",id," cumulative_metres=",distance)
 check(seen==[145,146,143,142,144,141] and count>96 and frames==supported and peak<=.2,"one continuous walk from school through all six yards/rooms without teleports")
 check(overlap_count==0 and min_capsule_margin>=-.008,"no player penetration into a live pedestrian capsule")
 check(skips_at_homes==0 and duplicates==0 and pair_samples>100,"no NPC centres on six fictional plots or duplicated in school and road; nonempty sampled populations")
 print("DEHB_COMPOSED_PEOPLE ",JSON.stringify({"dismissal":dismissal_fixture,"shape_probes":checks_at_frames,"pupil_trips":seen_trips.size(),"near_pupils_under_10m":close_school.size(),"distinct_walkers":appeared.size(),"observed_walker_pairs":pair_samples,"yard_point_tests":home_samples,"npc_yard_hits":skips_at_homes,"npc_player_contacts":overlap_count,"npc_duplicate_seat_walker":duplicates,"minimum_capsule_surface_gap_m":min_capsule_margin,"radius_tolerance_m":.008}))
 print("DEHB_SIX_TOUR ",JSON.stringify({"visits":seen,"one_initial_setup":true,"in_trip_teleports":0,"physical_xz_m":distance,"physics_ticks":frames,"grounded":supported,"worst_step":peak,"passed_waypoints":count,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(25);quit(1 if failures else 0)
