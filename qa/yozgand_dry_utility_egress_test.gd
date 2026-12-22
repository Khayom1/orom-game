extends "res://qa/yozgand_sidearm_touch_test.gd"
var actor:CharacterBody3D
var utility:Node3D
func ticks(n:int)->void:
 for i in n:await physics_frame
func in_local()->Vector3:return utility.to_local(actor.global_position)
func steer(dest:Vector3,strength:=.83)->bool:
 var w:=utility.to_global(dest)-actor.global_position
 w.y=0.
 if w.length()<.09:c.move_vector=Vector2.ZERO;return true
 actor.yaw=atan2(-w.x,-w.z)
 c.move_vector=Vector2.UP*clampf(w.length()*1.35,.20,strength)
 return false
func walk(dest:Vector3,label:String,frames_limit:=310)->bool:
 var init:=in_local()
 var prev:=init
 var halt:=0
 for i in frames_limit:
  if steer(dest):
   await ticks(5);print("UTILITY_WALK ",label," from=",init," to=",in_local()," grounds=",actor.is_on_floor());return true
  await physics_frame
  var p:=in_local()
  halt=halt+1 if p.distance_to(prev)<.004 else 0
  if halt>70:break
  prev=p
 c.move_vector=Vector2.ZERO;await ticks(6)
 print("UTILITY_WALK_HOLD ",label," from=",init," at=",in_local()," target=",dest)
 return false
func leap(dest:Vector3,label:String,strength:=1.0)->Vector3:
 var init:=in_local();var hi:=init.y;var no_floor:=0;var tick_x:=99.
 steer(dest,strength)
 if not touch(&"jump"):return init
 for i in 86:
  await physics_frame
  var p:=in_local()
  hi=maxf(hi,p.y)
  if not actor.is_on_floor():no_floor+=1
  if p.x < -1.29:tick_x=minf(tick_x,float(i))
  steer(dest,strength)
  if no_floor>9 and actor.is_on_floor() and i>=37:break
 c.move_vector=Vector2.ZERO;await ticks(8)
 print("UTILITY_JUMP ",label," from=",init," to=",in_local()," high_y=",hi," air_ticks=",no_floor," crossed_cage_tick=",tick_x," target=",dest)
 return in_local()
func untouched_fence()->bool:
 var original:=utility.get_node_or_null("Static") as StaticBody3D
 var fence:=original.get_node_or_null("Hull9") as CollisionShape3D
 var space:=actor.get_world_3d().direct_space_state
 var row:=PhysicsRayQueryParameters3D.create(utility.to_global(Vector3(.35,1.23,.25)),utility.to_global(Vector3(-2.1,1.23,.25)),1,[actor.get_rid()])
 var hit:=space.intersect_ray(row)
 return hit.get("collider")==original and original.shape_owner_get_owner(original.shape_find_owner(int(hit.shape)))==fence

func finish_case()->void:
 print("UTILITY_EGRESS ",checks-failures,"/",checks)
 await finish()

func run()->void:
 root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
 await frames(5);game=current_scene
 if not check(await title_button("SoloButton") and await mount(),"native stock Solo"):await finish_case();return
 actor=s.visitor;utility=s.world.get_node("CivicDestinations/water")
 var stock:bool="--expect-stock-trap" in OS.get_cmdline_user_args()
 var original:=utility.get_node("Static") as StaticBody3D
 var aid:=original.get_node_or_null("DryUtilityReturnFoothold") as CollisionShape3D
 var visual:=original.get_node_or_null("DryUtilityReturnConcrete") as MeshInstance3D
 if not check((aid==null and visual==null) if stock else (aid!=null and visual!=null and aid.position==visual.position and (aid.shape as BoxShape3D).size==(visual.mesh as BoxMesh).size),"concrete aid visual/hull match; stock negative has neither"):
  await finish_case();return
 var pos:=utility.to_global(Vector3(19.1,0,-3.0));pos.y=s.world.visit_floor_at(pos.x,pos.z)+.06
 actor.reset_motion();actor.global_position=pos;actor.last_safe_position=pos
 s.world.set_visit_focus(pos);await ticks(31)
 await walk(Vector3(8.97,0,-3.0),"public gate enters utility courtyard")
 await walk(Vector3(.71,0,-3.0),"public use point approach")
 await walk(Vector3(.23,0,-5.04),"stock access to trough-side small bollard")
 var state:=await leap(Vector3(-.69,0.,-5.04),"real jump from public pad onto .23m bollard",.75)
 if state.y<.16:
  await walk(Vector3(-.12,0,-5.04),"closer public bollard approach")
  state=await leap(Vector3(-.69,0,-5.04),"closer bollard attempt",.60)
 if state.y>.15:
  state=await leap(Vector3(-.16,0,-4.29),"real jump onto existing concrete trough",.92)
 else:state=await leap(Vector3(-.12,0,-4.29),"ground jump onto trough",1.)
 if state.y>.65:
  await walk(Vector3(-.28,0,-4.18),"align along broad top")
  state=await leap(Vector3(-1.82,0,-4.15),"cross dry restricted fence from public-side trough",1.)
 if state.x < -1.10 and state.y > 1.15:
  await walk(Vector3(-1.84,0,-4.13),"ordinary next step down inside the dry service cage")
  state=in_local()
 if not check(state.x< -1.33 and state.x> -10.32 and state.z> -6.80 and state.z<3.07,"actual public-origin native jumps enter original sealed dry yard"):
  await finish_case();return
 print("UTILITY_INSIDE condition=true actor=",state)
 check(untouched_fence(),"original wire collider/shape still blocks the direct public ray")
 if stock:
  await walk(Vector3(-1.44,0,-4.15),"attempt nearest natural reverse exit")
  var east:=await leap(Vector3(1.25,0,-4.15),"repeat normal jump back out",1.)
  await walk(Vector3(-1.75,0,-6.60),"north exterior wall line")
  var north:=await leap(Vector3(-1.79,0,-8.12),"north jump wall",1.)
  await walk(Vector3(-1.76,0,2.94),"south exterior wall line")
  var south:=await leap(Vector3(-1.76,0,4.35),"south jump wall",1.)
  await walk(Vector3(-4.07,0,1.82),"internal shed apron around marked cage")
  await walk(Vector3(-9.99,0,2.51),"west panel inside approach")
  var west:=await leap(Vector3(-11.70,0,2.51),"west jump wall",1.)
  check(east.x< -1.29 and north.z> -6.94 and south.z<3.19 and west.x> -10.44,"usual return and reasonable alternatives still leave stock player inside")
  await finish_case();return
 var reached_inner:=await walk(Vector3(-3.05,0,-4.17),"real walk away from foothold onto dry interior ground",190)
 # The normal .75m drop takes a fraction of a second after leaving the
 # support. See a new actual floor contact before requesting escape.
 for i in 28:
  if actor.is_on_floor() and in_local().y<.15:break
  await physics_frame
 if not check(reached_inner and in_local().x< -2.8 and in_local().y<.15 and actor.is_on_floor(),"escape starts grounded deep inside, not merely on the entry support"):
  await finish_case();return
 await walk(Vector3(-2.74,0,-4.15),"approach visibly from inside",150)
 var up:=await leap(Vector3(-1.72,0,-4.15),"normal jump onto interior concrete foothold",.90)
 var space:=actor.get_world_3d().direct_space_state
 var at:=actor.global_position
 var floor:=space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.06,at-Vector3.UP*.16,1,[actor.get_rid()]))
 if not check(actor.is_on_floor() and up.y>.68 and up.y<.80 and floor.get("collider")==original and original.shape_owner_get_owner(original.shape_find_owner(int(floor.shape)))==aid,"native capsule stands on actual foothold body/shape"):
  await finish_case();return
 await walk(Vector3(-1.47,0,-4.15),"align from inside near original fence edge",140)
 var escaped:=await leap(Vector3(-.08,0,-4.16),"normal outward jump to existing public trough",1.)
 if not check(escaped.x>-.76,"ordinary outward travel crosses same intact fence and reaches public side"):
  await finish_case();return
 var public_ok:=await walk(Vector3(1.35,0,-4.12),"walk off original trough onto public pad",180)
 public_ok=(await walk(Vector3(8.97,0,-3.),"return along frontage",280)) and public_ok
 public_ok=(await walk(Vector3(19.1,0,-3.),"walk freely out through stock public gate",360)) and public_ok
 check(public_ok and in_local().x>18.8 and actor.is_on_floor() and untouched_fence(),"public gate and ordinary footing remain usable after natural escape")
 await finish_case()
