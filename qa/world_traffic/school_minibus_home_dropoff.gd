extends "res://qa/yozgand_world_physics_stress.gd"
## Screen the actual new shoulder route and each actual pupil's gate path.
const Bus=preload("res://game/yozgand/school_minibus_service.gd")
const Catalog=preload("res://game/yozgand/road_vehicle_catalog.gd")
func run()->void:
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(1);return
 var button:Button
 for i in 600:
  await physics_frame
  game=current_scene
  if is_instance_valid(game):
   button=game.find_child("SoloButton",true,false) as Button
   if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:break
 if not check(is_instance_valid(button),"stock Solo control"):quit(2);return
 button.pressed.emit()
 var limit:=Time.get_ticks_msec()+180000
 while Time.get_ticks_msec()<limit:
  await physics_frame
  if mounted():break
 if not check(mounted(),"stock Solo world"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var svc=world.find_child("SchoolMinibusService",true,false)
 for i in 600:
  if svc.track!=null:break
  await physics_frame
 if not check(svc.track!=null and svc.track.child_drop_station>svc.track.market,"new map-specific stop admitted"):quit(1);return
 svc.set_physics_process(false);svc.reg.set_physics_process(false)
 check(svc.track.child_drop_stops.size()==3,"three map-specific stops admitted")
 var box:=BoxShape3D.new();box.size=Catalog.vector(svc.profile.hull)
 var hull:=PhysicsShapeQueryParameters3D.new();hull.shape=box;hull.collision_mask=1;hull.margin=.075
 var space:=world.get_world_3d().direct_space_state
 for record:Dictionary in svc.track.child_drop_stops:
  var stop:float=record.station
  var point:Vector3=svc.track.point(stop)
  place(Vector3(point.x,world.visit_floor_at(point.x,point.z)+.1,point.z));await ticks(25)
  var bad_hull:=0;var bad_wheel:=0;var samples:=0;var bad_sweep:=0
  var previous:=Transform3D.IDENTITY
  for i in range(-140,141):
   var pose:Transform3D=svc.track.pose(stop+i*.25)
   hull.transform=Transform3D(pose.basis,pose*Catalog.vector(svc.profile.hull_center));hull.motion=Vector3.ZERO
   samples+=1
   if not space.intersect_shape(hull,1).is_empty():bad_hull+=1
   if i>-140:
    hull.transform=previous;hull.motion=pose*Catalog.vector(svc.profile.hull_center)-previous.origin
    var motion:=space.cast_motion(hull)
    if motion.size()>0 and motion[0]<.995:bad_sweep+=1
    hull.motion=Vector3.ZERO
   previous=Transform3D(pose.basis,pose*Catalog.vector(svc.profile.hull_center))
   for axle:float in [svc.profile.front_axle_z,svc.profile.rear_axle_z]:
    var half:float=float(svc.profile.get("rear_track_m",svc.profile.track_m) if axle==svc.profile.rear_axle_z else svc.profile.track_m)*.5
    for w:float in [-half,half]:
     var foot:=pose*Vector3(w,0,axle)
     var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.7,foot-Vector3.UP*.56,1))
     if hit.is_empty() or hit.normal.y<.76 or absf(hit.position.y-foot.y)>.41:bad_wheel+=1
  print("HOME_DROP_HULL ",record.addresses," station=",stop," samples=",samples," contacts=",bad_hull," sweep=",bad_sweep," wheel_fail=",bad_wheel)
  check(bad_hull==0 and bad_sweep==0 and bad_wheel==0,"full actual Sprinter swept shoulder and four-wheel support "+str(record.addresses))
 var count:=0
 var capsule:=CapsuleShape3D.new();capsule.radius=.255
 var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule;q.collision_mask=1;q.margin=.035
 for id:String in svc.PUPILS:
  var row:Dictionary=svc.d.rows[id]
  var path:=PackedVector3Array()
  for record:Dictionary in svc.track.child_drop_stops:
   if int(row.address) in record.addresses:path=Bus.child_drop_path(row,record.door);break
  if path.size()<2:continue
  count+=1
  capsule.height=1.22+(int(row.age)-7)*.045
  var dist:=0.;var bad:=0;var n_samples:=0
  for k in range(1,path.size()):
   var from:Vector3=path[k-1];var to:Vector3=path[k]
   var midpoint:Vector3=from.lerp(to,.5)
   place(Vector3(midpoint.x,world.visit_floor_at(midpoint.x,midpoint.z)+.1,midpoint.z));await ticks(5)
   var length:=from.slide(Vector3.UP).distance_to(to.slide(Vector3.UP));dist+=length
   var n:=maxi(1,ceili(length/.12))
   for j in range(n+1):
    var at:Vector3=from.lerp(to,float(j)/n)
    var foot:Vector3=svc.d.foot(at,false);n_samples+=1
    if not foot.is_finite():bad+=1;continue
    q.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*(capsule.height*.5+.04))
    if not space.intersect_shape(q,1).is_empty():
     bad+=1
     if bad<=5:print("HOME_WALK_CONTACT ",id," at ",at," segment ",k)
  print("HOME_DROP_CHILD ",id," address=",row.address," walk_m=",dist," samples=",n_samples," bad=",bad)
  check(bad==0,"actual child-sized path clears native static obstacles "+id)
  check(dist<180.,"shorter walk to mapped home "+id)
 check(count==5,"five actual pupils use additional near-home stops")
 game.return_to_menu();await ticks(8);quit(int(failures>0))
