extends "res://qa/yozgand_world_physics_stress.gd"
const SIGHT=preload("res://game/yozgand/regional_traffic_visibility.gd")
const FRAMES=1440
# Fixed locations selected on the old public road network. Same physical
# observation, game time, duration and camera controls for every release.
func run()->void:
 var zone:="panj";var minute:=780.
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--zone="):zone=arg.trim_prefix("--zone=")
  if arg.begins_with("--minute="):minute=float(arg.trim_prefix("--minute="))
 if not check(await mount_solo(),"actual title/touch -> Solo"):quit(1);return
 var reg=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
 var loc=world.find_child("LocalRoadTraffic",true,false)
 for i in 1000:
  if reg.route.ready and (loc.routes_ready() if loc.has_method("routes_ready") else loc.registry.size()>=loc.PATHS.data.tracks.size()):break
  await physics_frame
 if not check(reg.route.ready and loc.registry.size()>=26,"normal Solo traffic planners have initialized"):quit(1);return
 var p:=Vector3(3049.14,0.,5505.)
 if zone=="village":p=Vector3(-435.13,0.,435.)
 if zone=="trunk":
  var po:Transform3D=reg.route.outbound.pose(3600.);p=po.origin+po.basis.x*5.
 world.set_visit_focus(p);p.y=world.visit_floor_at(p.x,p.z)+.075
 place(p);reg.clock.elapsed=minute-reg.clock.START
 var roster:Array=[]
 for a in game.session.fleet.cars.slice(0,4):roster.append(a.get_instance_id())
 var all_ids:Dictionary={};var dist:Dictionary={};var prev:Dictionary={};var carframes:=0;var activeframes:=0;var seen_frames:=0;var seen_carframes:=0
 var peak:=0;var peak_view:=0;var peak_motion:=0;var nonempty:=0;var peak_detail:=0
 var overlap:=0;var min_gap:=100000.;var visible_drop:=0;var visible_birth:=0
 var by_type:Dictionary={};var by_type_peak={"local":0,"trunk":0};var samples:=0
 for tick in FRAMES:
  if tick>=90:game.session.visit_controls.look_delta.x=2.38
  await physics_frame
  var curs:Dictionary={};var moving:=0;var shown:=0;var near_detail:=0;var cars:Array=[]
  for m in [reg,loc]:
   var group:String="local" if m==loc else "trunk"
   by_type_peak[group]=maxi(by_type_peak[group],m.live.size())
   for k in m.live:
    var car=m.live[k]
    var id:int=car.body.get_instance_id()
    var pose:Transform3D=car.body.global_transform;var pos:=pose.origin
    var here:bool=SIGHT.observed(game.session,world,pos)
    var gap:=p.distance_to(pos)
    curs[id]={"p":pos,"seen":here,"near":gap<140.}
    cars.append(car);near_detail+=int(car.skin.near_model)
    if not all_ids.has(id):
     all_ids[id]=1;by_type[group]=int(by_type.get(group,0))+1;dist[id]=0.
     if tick>1 and here:visible_birth+=1
    if prev.has(id):
     var dx:float=prev[id].p.distance_to(pos)
     dist[id]+=dx
     if dx>.012 and gap<150.:
      moving+=1
      if here:shown+=1
  for id in prev:
   if not curs.has(id) and prev[id].near and prev[id].seen:visible_drop+=1
  for i in cars.size():
   for j in range(i+1,cars.size()):
    var a=cars[i];var b=cars[j]
    var center:float=a.body.global_position.distance_to(b.body.global_position)
    min_gap=minf(min_gap,center)
    if center<6.3 and absf(a.body.global_position.y-b.body.global_position.y)<1.25 and overlaps(a,b):overlap+=1
  prev=curs;peak=maxi(peak,cars.size());peak_motion=maxi(peak_motion,moving);peak_view=maxi(peak_view,shown);peak_detail=maxi(peak_detail,near_detail)
  activeframes+=int(moving>0);carframes+=moving;samples+=1
  seen_carframes+=shown;seen_frames+=int(shown>0);nonempty+=int(not cars.is_empty())
 var after:Array=[]
 for a in game.session.fleet.cars.slice(0,4):after.append(a.get_instance_id())
 var moving_ids:=0;var meters:=0.
 for id in dist:
  meters+=float(dist[id]);moving_ids+=int(dist[id]>2.)
 check(after==roster and roster.size()==4 and game.session.fleet.original_roster_intact(),"four owner cars unchanged; optional existing Panj BMW may stream naturally")
 check(visible_drop==0 and visible_birth==0,"no nearby observed retirement or camera-visible entry in the window")
 check(overlap==0,"no sampled interpenetration of traffic hull footprints")
 print("DENSITY ",JSON.stringify({"zone":zone,"minute":minute,"frames":samples,"peak_bodies":peak,"peak_moving_near":peak_motion,"peak_moving_in_frustum":peak_view,"body_ids":all_ids.size(),"moving_ids_2m":moving_ids,"peak_high_detail":peak_detail,"moving_car_frames":carframes,"in_frustum_moving_car_frames":seen_carframes,"with_any_moving":activeframes,"any_motion_in_frustum":seen_frames,"aggregate_motion_m":meters,"nearest_pair_m":min_gap if min_gap<100000. else -1.,"hull_overlap_pairframes":overlap,"pops_in":visible_birth,"pops_out":visible_drop,"by_type_count":by_type,"by_type_peak":by_type_peak,"actor_shift_m":p.distance_to(actor.global_position),"passes":checks-failures,"checks":checks}))
 game.return_to_menu();await ticks(8);quit(int(failures>0))
func overlaps(a,b)->bool:
 var ax:Vector3=a.body.global_basis.x;var az:Vector3=a.body.global_basis.z
 var bx:Vector3=b.body.global_basis.x;var bz:Vector3=b.body.global_basis.z
 var sa:Vector3=a._shape.size*.5;var sb:Vector3=b._shape.size*.5
 var difference:Vector3=a.body.global_position-b.body.global_position
 for axis:Vector3 in [ax,az,bx,bz]:
  axis.y=0.;axis=axis.normalized()
  if absf(difference.dot(axis))>=absf(ax.dot(axis))*sa.x+absf(az.dot(axis))*sa.z+absf(bx.dot(axis))*sb.x+absf(bz.dot(axis))*sb.z-.04:return false
 return true
