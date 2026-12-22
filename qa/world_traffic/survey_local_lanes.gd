extends "res://qa/yozgand_world_physics_stress.gd"
## Independent of the route compiler: sample real loaded gameplay physics on
## the admitted strips. Staging the observer loads native world/props; it does
## not change any lane. This is not evidence of a continuous player drive.
func run()->void:
 if not check(await mount_solo(),"stock Solo mounts"):quit(1);return
 var mgr=world.find_child("LocalRoadTraffic",true,false)
 if not check(is_instance_valid(mgr),"stock mount owns the local civilian dispatcher"):quit(1);return
 for _i in 800:
  if mgr.routes_ready():break
  await physics_frame
 var strips:Dictionary={}
 for spec:Dictionary in mgr.registry.values():strips[spec.track.get_instance_id()]=true
 if not check(mgr.routes_ready() and strips.size()==mgr.PATHS.data.tracks.size(),"registry finished admitting all shipped tracks"):quit(1);return
 var samples:=0;var bad_ground:=0;var blocked:=0
 var clips:Dictionary={};var first:Array=[];var per:Dictionary={}
 var checked:Dictionary={};var focus:=Vector2.INF
 var shape:=BoxShape3D.new();shape.size=Vector3(1.77,1.29,4.55)
 var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.margin=.075;q.collision_mask=1
 var space:=world.get_world_3d().direct_space_state
 for id:int in mgr.registry:
  var row:Dictionary=mgr.registry[id];var tr=row.track
  if int(row.primary)!=id:continue # two trips may share one surveyed strip
  var ground:=0;var block:=0;var steps:=0
  for i in range(0,ceili(tr.limit_m),4):
   var flat:Vector2=tr.flat(i);var pose:Transform3D=tr.pose(i)
   var signature:=str(roundi(flat.x*2))+":"+str(roundi(flat.y*2))+":"+str(roundi(pose.basis.z.x*10))+":"+str(roundi(pose.basis.z.z*10))
   if checked.has(signature):continue
   checked[signature]=true
   if focus.distance_to(flat)>74.:
    var edge:=pose*Vector3(6.,.5,0.)
    place(edge);await ticks(8);tr.heights.clear()
    pose=tr.pose(i);focus=flat
   q.transform=Transform3D(pose.basis,pose*Vector3(0,.83,0))
   var a:=space.intersect_shape(q,3)
   for col in a:
    if col.collider is not StaticBody3D:continue
    var path:=str(col.collider.get_path()).replace(str(world.get_path()),"")
    clips[path]=int(clips.get(path,0))+1;block+=1
    if first.size()<35:first.append([id,i,"static",str(flat),path])
    break
   for wheel:float in [-.68,.68]:
    var foot:=pose*Vector3(wheel,0,0)
    var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.7,foot-Vector3.UP*.56,1)
    var g:=space.intersect_ray(ray)
    if g.is_empty() or g.normal.y<.76 or absf(g.position.y-foot.y)>.41:
     ground+=1
     if first.size()<35:first.append([id,i,"ground",str(flat),str(g.get("position",null))])
   steps+=1
  per[id]=[steps,ground,block];samples+=steps;bad_ground+=ground;blocked+=block
 print("LOCAL_SURVEY ",JSON.stringify({"poses":samples,"bad_ground":bad_ground,"blocked":blocked,"per":per,"colliders":clips,"first":first}))
 check(samples>1000 and bad_ground==0 and blocked==0,"all admitted local traffic strips support tires and leave clearance")
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
