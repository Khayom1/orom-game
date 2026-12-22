extends "res://qa/yozgand_world_physics_stress.gd"
## Exercise the reported guest arrival geography through repeated stock Solo
## cold region jumps; this isolates map resources, not a network diagnosis.
const Rural=preload("res://game/rural_layout.gd")
func run()->void:
 if not check(await mount_solo(),"real stock title opens Solo"):quit(1);return
 var wg=world.west_neighborhood;var pg=world.panj_quarter
 var stop:Vector3=world.panj._ref(Rural.CHASHMASOR_SCHOOL.entrance.lerp(Rural.CHASHMASOR_SCHOOL.road_link,.45))+world.panj.global_basis*Vector3(.8,0,0)
 var west:=Vector3(-420.,0.,448.);var stable:=0;var max_load:=0
 for k in 16:
  var to_town:=k%2==0;var goal:=stop if to_town else west
  goal.y=world.visit_floor_at(goal.x,goal.z)+.12
  world.set_visit_focus.call_deferred(goal)
  actor.global_position=goal;actor.last_safe_position=goal
  var ok:=false
  for f in 1200:
   await process_frame
   if to_town:
    if world.panj.built and is_instance_valid(pg.cells) and not pg.cells.is_processing() and not wg.is_processing() and wg.active.is_empty():ok=true;break
   elif not pg.pending and not is_instance_valid(pg.cells) and not wg.is_processing() and not wg.active.is_empty():ok=true;break
  if ok:stable+=1
  var c:int=pg.cells.active.size() if is_instance_valid(pg.cells) else wg.active.size()
  max_load=maxi(max_load,c)
  await ticks(2)
 check(stable==16 and pg.loads==8 and pg.unloads==8,"eight cold region roundtrips retired and realized bounded resources")
 check(wg.failed.is_empty() and not pg.failed,"every requested map resource loaded")
 print("COLD_GEOGRAPHY ",JSON.stringify({"arrivals":stable,"peak_near_detail":max_load,"region_loads":pg.loads,"region_unloads":pg.unloads}))
 game.return_to_menu();await ticks(15);quit(1 if failures else 0)
