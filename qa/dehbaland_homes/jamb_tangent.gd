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
 for i in 1:
  var offset:=.512
  for side:float in [1.,-1.]:
   var row:=await trial(offset,side,0.,3.2,155,.254)
   print("GRID ",JSON.stringify(row))
   check(row.crossed and row.advance>1.55 and row.air==0 and row.largest_step<.13 and not row.sides.is_empty(),"known band-seam approach exits on foot without a jump or lost support")
 print("H22_TANGENT_RESULT ",checks-failures,"/",checks);game.return_to_menu();await ticks(5);quit(int(failures>0))
