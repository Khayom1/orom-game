extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
 await process_frame;await process_frame
 game=current_scene
 var solo:=game.find_child("SoloButton",true,false) as Button
 var y:=game.find_child("SpawnYozgand",true,false) as Button
 if not check(solo!=null and y!=null,"stock Solo + Yozgand selection"):quit(2);return
 y.button_pressed=true;await process_frame;solo.pressed.emit()
 var deadline=Time.get_ticks_msec()+180000
 while Time.get_ticks_msec()<deadline:
  if is_instance_valid(game.session) and not game._loading and game.mount_stage=="ready":break
  await process_frame
 if not check(is_instance_valid(game.session) and not game._loading and game.mount_stage=="ready","stock Solo"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var svc=world.find_child("SchoolMarketTaxis",true,false)
 for n in 550:
  if svc!=null and svc.tracks.size()==2:break
  await physics_frame
 if not check(svc!=null and svc.tracks.size()==2,"native regional route built"):quit(1);return
 var road=svc.reg
 road.set_physics_process(false);svc.set_physics_process(false)
 var bus=road.get_node_or_null("SchoolMinibusService");if bus:bus.set_physics_process(false)
 var local=road.get_node_or_null("LocalRoadTraffic")
 if local:local.set_physics_process(false)
 print("REGIONAL ",road.route.outbound.limit_m," wide ",road.route.outbound.wide_first," ",road.route.outbound.wide_last)
 var active_bus=road.get_node_or_null("SchoolMinibusService")
 if active_bus:active_bus.set_physics_process(false)
 var track=svc.Track.new();track.build(road,-1,3)
 var town=world.panj
 var base:Vector3=track.town_curb+Vector3(track.town_curb.x-track.town_origin.x,0,track.town_curb.z-track.town_origin.z).normalized()*.52
 var p:Vector3=town.to_global(Vector3(-18.0,0,-27.0))
 place(Vector3(p.x,world.visit_floor_at(p.x,p.z)+.08,p.z));await ticks(45)
 var g:=AStarGrid2D.new();g.region=Rect2i(0,0,36,135);g.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES;g.update()
 var query:=PhysicsShapeQueryParameters3D.new();query.shape=svc.d._shape;query.collision_mask=1
 var origin:=Vector2(-24.,-46.);var delta:=.30
 var clear:=0;var blocked:=0;var cells:Array=[]
 for z in range(g.region.size.y):
  for x in range(g.region.size.x):
   var cell=Vector2i(x,z)
   var spot:=origin+Vector2(x,z)*delta
   # Keep the network off the through road and on the actual western sidewalk.
   var good:bool=spot.x<=-14.2 and walk_open(svc.d,town,spot,query)
   g.set_point_solid(cell,not good)
   cells.append([x,z,good])
   if good:clear+=1
   else:blocked+=1
 print("SIDEWALK_GRID ",clear," clear ",blocked," blocked")
 var starts:Array=[]
 var pose:Transform3D=track.pose(track.market)
 for slot in 6:
  var door:Vector3=town.to_local(base)
  starts.append(Vector2(door.x-.15,door.z-(.50+slot*.62)))
 var common:=Vector2(-16.0,-19.0)
 var end:=Vector2(-21.9,-42.)
 var scell:=Vector2i(roundi((common.x-origin.x)/delta),roundi((common.y-origin.y)/delta))
 var ecell:=Vector2i(roundi((end.x-origin.x)/delta),roundi((end.y-origin.y)/delta))
 var raw=g.get_id_path(scell,ecell)
 print("GRID_START ",common," clear ",walk_open(svc.d,town,common,query)," end ",end," clear ",walk_open(svc.d,town,end,query)," route_cells=",raw.size()," starts=",starts)
 if raw.is_empty():check(false,"no static route");quit(3);return
 var points:Array[Vector2]=[common]
 for cell:Vector2i in raw:points.append(origin+Vector2(cell.x,cell.y)*delta)
 points.append(end)
 var sparse:Array[Vector2]=[points[0]];var at:=0
 while at<points.size()-1:
  var best:=at+1
  for j in range(points.size()-1,at,-1):
   if walk_segment(svc.d,town,points[at],points[j],query):
    best=j;break
  sparse.append(points[best]);at=best
 print("NATIVE_VALIDATED_SCHOOL_PATH ",sparse)
 var ok:=true
 var segments:=0
 for start:Vector2 in starts:
  var prev:=start
  for q:Vector2 in sparse:
   var safe:=walk_segment(svc.d,town,prev,q,query)
   if not safe:print("UNSAFE_SEGMENT ",prev," -> ",q);ok=false
   segments+=1;prev=q
 check(ok,"all six real door queues connect to school gate through static corridor")
 var door:Vector3=town.to_local(base)
 var door_xy:=Vector2(door.x,door.z)
 for start:Vector2 in starts:
  var safe:=walk_segment(svc.d,town,door_xy,start,query)
  if not safe:print("UNSAFE_DOOR_QUEUE ",door_xy," -> ",start);ok=false
  segments+=1
 check(ok,"six actual curb-to-door and school paths clear in both directions")
 var out:=OS.get_environment("SCHOOL_GRID_OUT")
 if not out.is_empty():
  var f:=FileAccess.open(out.path_join("school-footway-static-grid.json"),FileAccess.WRITE)
  if f:f.store_string(JSON.stringify({"origin":[origin.x,origin.y],"step":delta,"dims":[g.region.size.x,g.region.size.y],"cells":cells,"sparse":sparse.map(func(v):return [v.x,v.y]),"starts":starts.map(func(v):return [v.x,v.y]),"door":[door.x,door.z],"safe":ok}))
 print("PATH_SEGMENTS ",segments," safe=",ok)
 game.return_to_menu();await ticks(8);quit(int(failures>0))
func walk_open(d:Node3D,town:Node3D,q:Vector2,query:PhysicsShapeQueryParameters3D)->bool:
 var pt:Vector3=town.to_global(Vector3(q.x,0,q.y))
 var feet:Vector3=d.foot(pt,false)
 if not feet.is_finite():return false
 query.transform=Transform3D(Basis.IDENTITY,feet+Vector3.UP*.908)
 return world.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
func walk_segment(d:Node3D,town:Node3D,a:Vector2,b:Vector2,query:PhysicsShapeQueryParameters3D)->bool:
 var n:=maxi(1,ceili(a.distance_to(b)/.18))
 for i in range(n+1):
  var q:=a.lerp(b,float(i)/n)
  if q.x>-14.2 or not walk_open(d,town,q,query):return false
 return true
