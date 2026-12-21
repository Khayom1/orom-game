extends "res://qa/yozgand_world_physics_stress.gd"
var site:Node3D
var car:RigidBody3D
var rail:CollisionShape3D
var ctl:Control
var core:CapsuleShape3D
var wedge_ticks:=0
var contacts:Dictionary={}
var worst:=0.
var overlap_ticks:=0
var blocker_path:Dictionary={}
var target_pos:Vector3
var near_pin_s:=0.
var narrowest:=100.
var path_points:Array=[]
var physical_pos:Vector3
var gap:=.46;var dx:=.21;var dz:=.15
# Inspect just the side blockers; ignore floor/walkable contact.
func overlap()->bool:
 var q:=PhysicsShapeQueryParameters3D.new()
 if core==null:
  core=actor.collision_shape.shape.duplicate();core.radius-=.025;core.height-=.05
 q.shape=core;q.collision_mask=1|16;q.exclude=[actor.get_rid()]
 # 25mm-inset physical core excludes 1–2mm contact tolerances; no obstacles are disabled.
 q.transform=actor.collision_shape.global_transform;q.transform.origin.y+=.015;q.margin=0.
 var space:=actor.get_world_3d().direct_space_state
 for hit:Dictionary in space.intersect_shape(q,16):
  if hit.collider==car:return true
  if hit.collider==rail.get_parent() and hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))==rail:return true
 return false
func step_local(direction:Vector3,ticknum:int)->void:
 var heading:=site.global_basis*direction.normalized()
 actor.yaw=atan2(-heading.x,-heading.z);ctl.move_vector=Vector2.UP*.78
 var previous:=actor.global_position
 await physics_frame
 var step_m:=actor.global_position.distance_to(previous)
 worst=maxf(worst,step_m)
 if ticknum%12==0:path_points.append([ticknum,str(site.to_local(actor.global_position)),step_m])
 if ticknum>=2 and step_m<.006:wedge_ticks+=1
 if overlap():overlap_ticks+=1
 for j in actor.get_slide_collision_count():
  var collision:=actor.get_slide_collision(j);var body:=collision.get_collider() as Node
  var shape:=collision.get_collider_shape() as Node
  if not is_instance_valid(body) or not is_instance_valid(shape):continue
  contacts[str(shape.name)]=true
  if collision.get_normal().y<.55:blocker_path[str(body.name)+"/"+str(shape.name)]=true
 if actor.get("_pinch_left")!=null and float(actor.get("_pinch_left"))>0.:near_pin_s+=1./60.
func run()->void:
 var kind:="hospital"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--kind="):kind=arg.trim_prefix("--kind=")
  if arg.begins_with("--gap="):gap=float(arg.trim_prefix("--gap="))
  if arg.begins_with("--dx="):dx=float(arg.trim_prefix("--dx="))
  if arg.begins_with("--dz="):dz=float(arg.trim_prefix("--dz="))
 if not check(await mount_solo(),"title to Solo"):quit(2);return
 var panj=world.panj;ctl=game.session.visit_controls
 var arrival:Vector3=panj.approach_origin
 place(arrival+Vector3.UP*.1)
 for i in 300:
  if panj.built:break
  await physics_frame
 await ticks(8)
 site=panj.art.get(kind)
 if not check(is_instance_valid(site),"named actual Panj "+kind+" art mounted"):quit(2);return
 rail=site.find_child("RailR",true,false)
 if not check(is_instance_valid(rail) and not rail.disabled,"right ramp rail solid"):quit(2);return
 var cap:=rail.shape as BoxShape3D
 var toe:float=rail.position.z+cap.size.z*.5*rail.basis.z.z
 var rx:float=rail.position.x
 var fleet=game.session.fleet;car=fleet.cars[0];var carid:=car.get_instance_id()
 var dims:Vector3=car.get_meta("hull_dims")
 # Gray driver's side faces the rail ends; front points across ramp toward +X.
 var forward:=site.global_basis.x.normalized();var cb:=Basis.looking_at(forward,Vector3.UP)
 var pc:=site.to_global(Vector3(rx-.66,0.,toe+gap+dims.x*.5))
 var excluded:Array[RID]=[actor.get_rid(),car.get_rid()]
 var h=fleet._ground(Vector2(pc.x,pc.z),excluded)
 if h.is_empty():print("CLINIC_NO_GROUND");quit(2);return
 car.freeze=true;car.global_transform=Transform3D(cb,h.position-cb*car.get_visual_datum_local_m()+Vector3.UP*.016)
 var car0:=car.global_transform
 # Begin on open grass at the front quarter, not inside a pin or rail even
 # for the narrower gaps. All later walker positions come from normal controls.
 var start:=site.to_global(Vector3(rx+2.3,0.,toe+dx))
 start.y=world.visit_floor_at(start.x,start.z)+.08
 place(start);await ticks(20)
 if not check(not overlap() and actor.is_on_floor(),"start grounded without Opel/rail overlap"):quit(2);return
 var pre:=site.to_local(actor.global_position);var furthest:=pre.x;var idle_run:=0;var max_idle:=0
 var stuck_at:=Vector3.INF;var escapes:=0;var max_escape:=0.;var escaped_on_tick:=-1;var wedge_tick:=-1
 for i in 200:
  var before:=actor.global_position
  await step_local(Vector3(-1.,0.,dz),i)
  var now:=site.to_local(actor.global_position)
  furthest=minf(furthest,now.x)
  var gap_t:=now.distance_to(site.to_local(before))
  if gap_t<.006:idle_run+=1
  else:idle_run=0
  max_idle=maxi(max_idle,idle_run)
  if idle_run>=10 and not stuck_at.is_finite():stuck_at=now;wedge_tick=i
  if stuck_at.is_finite():
   max_escape=maxf(max_escape,Vector2(now.x-stuck_at.x,now.z-stuck_at.z).length())
   if max_escape>.285:escapes+=1;escaped_on_tick=i;break
  if gap>=.58 and now.x<rx-1.35:break
 var deepest:=site.to_local(actor.global_position)
 ctl.move_vector=Vector2.ZERO;await ticks(8)
 var release:=site.to_local(actor.global_position)
 var is_stock:bool="--expect-stock" in OS.get_cmdline_user_args()
 if absf(gap-.46)<.01:
  check(blocker_path.has("HospitalCollision/RailR") and "LowerCollision" in contacts,"real Opel and right hospital rail actually contacted during approach")
  check(wedge_tick>=0 and (max_escape<.03 and max_idle>=100 if is_stock else escaped_on_tick>wedge_tick and escaped_on_tick-wedge_tick<82 and max_escape>.285),"stock wedge held as reported" if is_stock else "held approach gets a native supported step out after a transient two-body pinch")
 elif gap<.40:
  check(blocker_path.size()==1 and max_escape<.03,"single solid car stays solid and does not inject lateral nudges")
 elif gap>.58:
  check(furthest<rx-1.30 and near_pin_s==0.,"a walkable opening stays freely traversable without assist")
 # From inside a walkable interval, use the open ramp. From a squeeze,
 # reverse and walk toward the open front quarter. Do not solve
 # by moving, despawning or disabling the car, rail, capsule or their layers.
 for i in 240:
  var exit_heading:=Vector3.FORWARD if gap>=.58 else Vector3(1.,0.,-.12)
  await step_local(exit_heading,300+i)
  var foot:=site.to_local(actor.global_position)
  if (foot.z<toe-1.2 if gap>=.58 else foot.x>rx+2.4):break
 ctl.move_vector=Vector2.ZERO;await ticks(12)
 var end:=site.to_local(actor.global_position)
 check((end.z<toe-1.18 if gap>=.58 else end.x>rx+2.1) and actor.is_on_floor(),"walk up the ramp through the clear opening" if gap>=.58 else "walk back into open grass under normal character physics")
 check(worst<.22 and overlap_ticks==0,"continuous collision-safe movement without warping or ghosting through either dominant obstacle")
 check(car.global_transform.is_equal_approx(car0) and car.get_instance_id()==carid and not rail.disabled,"original Opel remains parked and rail remains solid")
 print("CLINIC_CLEARANCE ",JSON.stringify({"site":kind,"rail":str(rail.get_path()),"toe":toe,"rail_x":rx,"gap":gap,"actor_radius":actor.collision_shape.shape.radius,"car_local":str(site.to_local(car.global_position)),"start":str(pre),"after_push":str(deepest),"after_release":str(release),"after_reverse":str(end),"longest_idle_press_ticks":max_idle,"furthest_x":furthest,"natural_escape_samples":escapes,"held_escape_m":max_escape,"wedge_tick":wedge_tick,"escaped_at":escaped_on_tick,"protected_motion_seconds":near_pin_s,"overlap_ticks":overlap_ticks,"peak_step_m":worst,"contacts":contacts.keys(),"blocking_contacts":blocker_path.keys(),"passed":checks-failures,"checks":checks,"trajectory":path_points}))
 game.return_to_menu();await ticks(6);quit(int(failures>0))
