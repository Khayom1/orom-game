extends "res://qa/yozgand_world_physics_stress.gd"
## Real title -> Solo -> streamed H22. Ordinary held mobile-stick walk only
## after a grounded staging position in a clear room. Not a user's save.
var home:Node3D
var hud:Control
var peak_step:=0.
var unsupported:=0
var peak_idle:=0
var side_contacts:Dictionary={}
func aim(v:Vector3)->void:
 var d:=home.global_basis*v
 actor.yaw=atan2(-d.x,-d.z)
 hud.move_vector=Vector2.UP*.70
func trial(offset:float,side:float,level:float,cz:float,seconds:int,angle:=0.)->Dictionary:
 var start:=Vector3(.97-side*(.97 if angle!=0. else .75),level+.09,cz+offset)
 var w:=home.to_global(start);place(w);hud.move_vector=Vector2.ZERO;await ticks(15)
 var p0:=home.to_local(actor.global_position)
 var idle:=0;peak_idle=0;peak_step=0.;unsupported=0;side_contacts.clear()
 var origin_side:=(p0.x-.97)*side
 var crossed:=false;var center_at_cross:=INF
 for i in seconds:
  var prev:=actor.global_position;var before:=home.to_local(prev)
  aim(Vector3(side,0.,angle));await physics_frame
  var here:=home.to_local(actor.global_position)
  if (before.x-.97)*side<0. and (here.x-.97)*side>=0.:
   crossed=true;center_at_cross=absf(here.z-cz)
  var moved:=actor.global_position.distance_to(prev);peak_step=maxf(peak_step,moved)
  unsupported+=int(not actor.is_on_floor())
  idle=idle+1 if moved<.001 else 0;peak_idle=maxi(peak_idle,idle)
  for k in actor.get_slide_collision_count():
   var col:=actor.get_slide_collision(k)
   if absf(col.get_normal().y)>.35:continue
   var s:=col.get_collider_shape() as Node
   if s!=null:side_contacts[s.name]=true
  if (here.x-.97)*side>.60:break
 hud.move_vector=Vector2.ZERO;await ticks(5)
 var end:=home.to_local(actor.global_position)
 return {"angle":angle,"offset":offset,"direction":side,"floor":level,"crossed":crossed,"end":str(end),"advance":(end.x-p0.x)*side,"stage_behind":origin_side<-.64,"cross_error":center_at_cross if crossed else -1.,"largest_step":peak_step,"air":unsupported,"max_idle":peak_idle,"sides":side_contacts.keys()}
func aligned_contract()->bool:
 if not home.has_method("walkable_portal_hint"):return false
 var seen:=0
 for opening:Array in home.PORTALS:
  var mid:Vector3=opening[2];var n:Vector3=Vector3.BACK if opening[3] else Vector3.RIGHT
  var t:Vector3=Vector3.RIGHT if opening[3] else Vector3.BACK
  for i in 2:
   var shape:=home.get_node_or_null("Static/Box%d"%int(opening[i])) as CollisionShape3D
   if shape==null or shape.disabled or not shape.shape is BoxShape3D:return false
   var half:Vector3=(shape.shape as BoxShape3D).size*.5
   var sgn:=signf((shape.position-mid).dot(t))
   var edge:Vector3=shape.position-t*sgn*half.dot(t)
   if absf((edge-mid).dot(t)-sgn*.67)>.002:return false
   for side:float in [-1.,1.]:
    var raw:=n*side
    var foot:=mid-n*side*.358+t*sgn*.78
    var dir:Vector3=home.global_basis*raw
    var v:Vector3=home.walkable_portal_hint(shape,home.to_global(foot),dir)
    if v.dot(-sgn*(home.global_basis*t))<.999 or absf(v.y)>.001:return false
    for guard:Vector3 in [mid-n*side*.358+t*sgn*.22,mid-n*side*.358+t*sgn*1.20,foot+Vector3.UP*.4]:
     if home.walkable_portal_hint(shape,home.to_global(guard),dir)!=Vector3.ZERO:return false
    if home.walkable_portal_hint(shape,home.to_global(foot),-dir)!=Vector3.ZERO:return false
    seen+=1
 return seen==52
func run()->void:
 if not check(await mount_solo(),"ordinary native title-to-Solo startup"):quit(2);return
 var stage=world.get_node("DehbalandHouseholds");hud=game.session.visit_controls
 var at:=Vector2(-389.,462.)
 place(Vector3(at.x,world.visit_floor_at(at.x,at.y)+.13,at.y))
 for i in 720:
  if stage.active.has(146):break
  await physics_frame
 if not check(stage.active.has(146),"actual №146 streaming in verified road intersection"):quit(2);return
 home=stage.active[146].get_node("NativeHome");await ticks(15)
 var stock:bool="--stock-jamb" in OS.get_cmdline_user_args()
 var metadata_only:bool="--jamb-metadata-only" in OS.get_cmdline_user_args()
 if not stock:check(aligned_contract(),"52 real wall-side contracts across 13 openings, both floors, room and hall; actual hull endpoints plus plain-wall/reverse/clear-center guards")
 for level:float in [0.,3.16]:
  var cz:=3.20 if level==0. else 4.00
  for side:float in [1.,-1.]:
   for off:float in [0.,.80,.905,1.13]:
    var row:=await trial(off,side,level,cz,110)
    print("H22_HELD ",JSON.stringify(row))
    check(row.stage_behind and row.air==0 and row.largest_step<.13,"supported continuous stock physical movement")
    if off<.05:check(row.crossed and row.advance>1.25,"pass down center without sideways help")
    elif off>1.:check(not row.crossed and row.max_idle>50,"deliberate push into wall outside the jamb remains blocked")
    elif stock or metadata_only:check(not row.crossed and row.max_idle>=50 and not row.sides.is_empty(),"stock unassisted side of portal catches held input")
    else:check(row.crossed and row.advance>1.25 and row.cross_error<=.40 and not row.sides.is_empty(),"genuine solid jamb touched; then cross its open throat without user turning or moving a collider")
   var oblique:=await trial(.754,side,level,cz,160,.254)
   print("H22_OBLIQUE ",JSON.stringify(oblique))
   check(not oblique.crossed if stock or metadata_only else oblique.crossed and oblique.advance>1.50 and oblique.cross_error<=.40 and oblique.largest_step<.13 and oblique.air==0,"screenshot-heading approach tested with outward joystick component")
 print("H22_JAMB_RESULT ",checks-failures,"/",checks)
 game.return_to_menu();await ticks(8);quit(int(failures>0))
