extends "res://qa/yozgand_world_physics_stress.gd"
var fleet:Node3D
var ctl:Control
var site:Node3D
var vehicle:RigidBody3D
var core:CapsuleShape3D
var visited:={}
func side_overlap()->bool:
 var q:=PhysicsShapeQueryParameters3D.new();q.shape=core;q.collision_mask=1|16;q.exclude=[actor.get_rid()]
 q.transform=actor.collision_shape.global_transform;q.transform.origin.y+=.015;q.margin=0.
 for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(q,16):
  if hit.collider==vehicle:return true
  if hit.collider.name=="HospitalCollision":
   var sh=hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
   if sh.name in [&"RailL",&"RailR"]:return true
 return false
func run()->void:
 var gap:=.46;var x:=.50
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--gap="):gap=float(arg.trim_prefix("--gap="))
  elif arg.begins_with("--dx="):x=float(arg.trim_prefix("--dx="))
 if not check(await mount_solo(),"normal title -> Solo"):quit(2);return
 fleet=game.session.fleet;ctl=game.session.visit_controls;vehicle=fleet.cars[0]
 var panj=world.panj
 var p:Vector3=fleet.door_position(vehicle,0);p.y=world.visit_floor_at(p.x,p.z)+.07
 place(p);await ticks(25)
 ctl._activate(&"context");await ticks(20)
 if not check(fleet.is_driver() and fleet.current==vehicle,"board the gray Opel using genuine stock context control"):quit(2);return
 var arrival:Vector3=panj.approach_origin;world.set_visit_focus(arrival);panj.update_focus(arrival)
 for i in 140:
  if panj.built:break
  await physics_frame
 site=panj.art.get("hospital")
 if not check(is_instance_valid(site),"actual Panj hospital built"):quit(2);return
 var rail:=site.find_child("RailR",true,false) as CollisionShape3D
 var toe:float=rail.position.z+rail.shape.size.z*.5*rail.basis.z.z
 var dims:Vector3=vehicle.get_meta("hull_dims")
 var forward:=site.global_basis.x.normalized();var cb:=Basis.looking_at(forward,Vector3.UP)
 var pc:=site.to_global(Vector3(x,0.,toe+gap+dims.x*.5))
 var excluded:Array[RID]=[actor.get_rid(),vehicle.get_rid()]
 var h=fleet._ground(Vector2(pc.x,pc.z),excluded)
 if not check(not h.is_empty(),"verified supported parking spot"):quit(2);return
 # One layout setup before release. No writes to player or car position after.
 vehicle.freeze=true;vehicle.global_transform=Transform3D(cb,h.position-cb*vehicle.get_visual_datum_local_m()+Vector3.UP*.016)
 vehicle.linear_velocity=Vector3.ZERO;vehicle.angular_velocity=Vector3.ZERO
 vehicle.resume_after_recovery(vehicle.global_position)
 ctl.keyboard_keys[KEY_SPACE]=true;await ticks(20)
 var choice:Dictionary=fleet._safe_exit(vehicle,0)
 var car0:=vehicle.global_transform
 ctl._activate(&"exit_vehicle");await ticks(24);ctl.keyboard_keys.erase(KEY_SPACE)
 if not check(not fleet.aboard and actor.enabled and not actor.collision_shape.disabled,"existing exit button returns actual grounded control"):quit(1);return
 var foot:=site.to_local(actor.global_position)
 core=actor.collision_shape.shape.duplicate();core.radius-=.025;core.height-=.05
 # Verify a real, simple pedestrian route from the door. Facing down the ramp
 # toward the clinic when between the rails; open grass/road on other sides.
 var dir:=Vector3.BACK
 if foot.z<toe+.58:
  if absf(foot.x)<.87:dir=Vector3.FORWARD
  else:dir=Vector3.RIGHT*signf(foot.x)
 var heading:=site.global_basis*dir;var beg:=actor.global_position;var maxstep:=0.;var overlap:=0;var frames:=0;var floor_samples:=0
 actor.yaw=atan2(-heading.x,-heading.z);ctl.move_vector=Vector2.UP*.78
 for i in 90:
  var prev:=actor.global_position;await physics_frame
  maxstep=maxf(maxstep,actor.global_position.distance_to(prev));frames+=1;floor_samples+=int(actor.is_on_floor())
  overlap+=int(side_overlap())
  if (actor.global_position-beg).slide(Vector3.UP).dot(heading)>.99:break
 ctl.move_vector=Vector2.ZERO;await ticks(8)
 var travelled:float=(actor.global_position-beg).slide(Vector3.UP).dot(heading)
 check(travelled>.98 and actor.is_on_floor(),"normal stick walks at least one metre out on a connected supported path")
 check(overlap==0 and maxstep<.2 and vehicle.global_transform.is_equal_approx(car0) and not rail.disabled,"no core penetration, teleport, relocated car or disappearing rail")
 print("CLINIC_DOOR ",JSON.stringify({"gap":gap,"x":x,"chosen_door":choice.get("door",-1),"standing_after_exit":str(foot),"walk_direction":str(dir),"progress_m":travelled,"frames":frames,"grounded":floor_samples,"deep_overlap":overlap,"max_step_m":maxstep,"passed":checks-failures,"checks":checks}))
 game.return_to_menu();await ticks(6);quit(int(failures>0))
