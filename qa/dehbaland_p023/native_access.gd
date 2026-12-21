extends "res://qa/yozgand_world_physics_stress.gd"
## One staged observer start on the ordinary road. Enter, visit all three
## private rooms, bath, kitchen and common seat, return to road, no warps.
const SITE:=preload("res://world/dehbaland_p023/site.json")
const ROUTES:Dictionary={"entry":[[2.45,-8.1],[2.25,-0.8],[0.0,-0.8]],"elder_room":[[0.0,-0.8],[-1.55,0.6],[-1.7,2.5]],"older_pupil":[[0.0,-0.8],[0.4,0.8],[0.65,2.5]],"younger_pupil":[[0.0,-0.8],[2.8,0.55],[2.85,0.8],[3.0,2.5]],"bath":[[0.0,-0.8],[-1.4,-2.4],[-2.3,-2.4]],"kitchen":[[0.0,-0.8],[-2.5,-0.2]],"living_seat":[[0.0,-0.8],[1.05,-1.65]]}
var walked:=0.
var grounded:=0
var counted:=0
var checked_points:=0
var worst_step:=0.
func xz(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func pair(p:Array)->Vector2:return Vector2(p[0],p[1])
func route_home(home:Node3D,points:Array)->Array[Vector2]:
 var out:Array[Vector2]=[]
 for p:Array in points:out.append(xz(home.to_global(Vector3(p[0],0.,p[1]))))
 return out
func walk(points:Array[Vector2],tag:String)->bool:
 var hud=game.session.visit_controls
 for aim:Vector2 in points:
  var prior:=actor.global_position
  var until:=ceili(xz(prior).distance_to(aim)*49.)+42
  for i in until:
   var rest:=aim-xz(actor.global_position)
   if rest.length()<.124:break
   actor.yaw=atan2(-rest.x,-rest.y)
   hud.move_vector=Vector2.UP
   await physics_frame
   var at:=actor.global_position
   worst_step=maxf(worst_step,prior.distance_to(at))
   walked+=xz(prior).distance_to(xz(at))
   grounded+=int(actor.is_on_floor())
   counted+=1;prior=at
  hud.move_vector=Vector2.ZERO
  if xz(actor.global_position).distance_to(aim)>.23:
   printerr("H23_BLOCKED ",tag," actual=",actor.global_position," target=",aim)
   return false
  checked_points+=1
 return true
func cast_own(model:Node3D,a:Vector3,b:Vector3)->bool:
 var q:=PhysicsRayQueryParameters3D.create(model.to_global(a),model.to_global(b),1,[actor.get_rid()])
 var hit:Dictionary=actor.get_world_3d().direct_space_state.intersect_ray(q)
 return not hit.is_empty() and model.is_ancestor_of(hit.collider)
func run()->void:
 if not check(await mount_solo(),"normal title touch Solo"):quit(1);return
 var a:Node3D=world.get_node_or_null("DehbalandAddress147")
 var existing:Node3D=world.get_node("DehbalandHouseholds")
 if not check(is_instance_valid(a) and a.active==null and a.loads==0,"address is not eagerly loaded at the spawn"):quit(1);return
 check(existing.SITES.data.sites.size()==6 and world.family_layer.houses.size()==20 and game.session.fleet.cars.size()==4,"six accepted homes, original Yozgand and four cars unchanged")
 var gate:=pair(SITE.data.gate_xz);var edge:=pair(SITE.data.road_edge_xz)
 var start:=edge-edge.direction_to(gate)*.48
 place(Vector3(start.x,world.visit_floor_at(start.x,start.y)+.12,start.y));await ticks(38)
 if not check(a.error.is_empty() and is_instance_valid(a.active) and a.physics_awake and a.loads==1,"single physical H23 builds on approach"):quit(1);return
 var art:Node3D=a.active.get_node("NativeHome")
 var model:Node3D=art.get_node("RecoveredP023Geometry")
 check(a.active.get_meta("fictional_game_address")==147 and a.active.get_meta("orom_resident_ids")==PackedStringArray(["p023_n01","p023_n02","p023_n03"]),"canonical household metadata only, no duplicated actors")
 var primitives:=0;var bodies:int=a.active.find_children("*","CollisionShape3D",true,false).size()
 for m:MeshInstance3D in a.active.find_children("*","MeshInstance3D",true,false):
  for i in m.mesh.get_surface_count():
   var indexed:int=m.mesh.surface_get_array_index_len(i)
   var count:int=indexed if indexed>0 else m.mesh.surface_get_array_len(i)
   primitives+=int(count/3.)
 check(primitives>0 and primitives<=4400 and bodies<=49,"bounded original-shell and native collision/approach geometry")
 var privacy:=cast_own(model,Vector3(-1.6,1.1,2.22),Vector3(-.64,1.1,2.22)) and cast_own(model,Vector3(.6,1.1,2.22),Vector3(1.7,1.1,2.22))
 check(privacy,"two actual solid partitions separate three bedrooms")
 var beds:=0
 for p:Vector3 in art.bed_centers:
  beds+=int(cast_own(model,p+Vector3.UP*.82,p+Vector3.UP*.20))
 check(beds==3,"three individually supported native beds")
 var sweep:Dictionary=ROUTES
 var first:=route_home(model,sweep.entry)
 var approach:Array[Vector2]=[edge,gate]
 approach.append_array(first)
 if not check(await walk(approach,"road-gate-ramp-hall"),"ordinary shoulder enters house"):quit(1);return
 var room_checks:=0
 for which:String in ["elder_room","older_pupil","younger_pupil","bath","kitchen","living_seat"]:
  var path:=route_home(model,sweep[which])
  var back:=path.duplicate();back.reverse()
  if not check((await walk(path,which)) and (await walk(back,which+" return")),"common hall reaches independent "+which):quit(1);return
  room_checks+=1
 first.reverse();first.append(gate);first.append(edge);first.append(start)
 check(await walk(first,"return to public shoulder"),"return to ordinary road without repositioning")
 check(room_checks==6 and counted>500 and counted==grounded and worst_step<.2,"walk stays grounded with no hops, rigid obstruction or teleport")
 print("H23_NATIVE ",JSON.stringify({"addresses":[147],"new_households":0,"linked_people":a.canonical_members.size(),"fixed_spawn_count":1,"grounded":grounded,"ticks":counted,"peak_step_m":worst_step,"metres":walked,"waypoints":checked_points,"surfaces_triangles":primitives,"colliders":bodies,"room_routes":room_checks}))
 game.return_to_menu();await ticks(27)
 check(not is_instance_valid(a),"ordinary exit retires the new scene")
 print("H23_NATIVE_CHECKS ",checks-failures,"/",checks)
 quit(1 if failures else 0)
