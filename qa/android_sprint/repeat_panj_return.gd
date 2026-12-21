extends SceneTree
## Repeated genuine run/return on the packed district. Weak references track
## actual retired nodes; cache counts alone are not attributed to memory leaks.
var fail:=0
var checks:=0
func _initialize()->void:call_deferred("go")
func ck(result:bool, label:String)->bool:
 checks+=1
 if not result:fail+=1;printerr("REPEAT_RETURN_FAIL ",label)
 return result
func ticks(n:int)->void:
 for i in n:await physics_frame
func place(s:Node,where:Vector3)->void:
 var pos:=Vector3(where.x,s.world.visit_floor_at(where.x,where.z)+.16,where.z)
 s.visitor.reset_motion();s.visitor.global_position=pos;s.visitor.last_safe_position=pos;s.world.set_visit_focus(pos)
func go()->void:
 if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
  printerr("Use a fresh disposable profile");quit(2);return
 root.size=Vector2i(2340,1080)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(5)
 var g=current_scene
 var results:Array=[]
 var loops:=3
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--repeats="):loops=clampi(int(arg.get_slice("=",1)),1,20)
 for i in loops:
  var solo=g.find_child("SoloButton",true,false) as Button
  if not ck(solo!=null and solo.is_visible_in_tree(),"real Solo is present for cycle "+str(i)):
   quit(2);return
  solo.pressed.emit()
  for j in 2200:
   await physics_frame
   if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
  var s=g.session
  if not ck(is_instance_valid(s) and not g._loading and s.fleet.parking_ready and s.fleet.cars.size()==4 and s.fleet.failures.is_empty(),"four genuine parked vehicles"):
   quit(2);return
  var market=s.world.get_node_or_null("DistrictMarketLife")
  if not ck(is_instance_valid(market),"real market director"):quit(2);return
  var refs:Array[WeakRef]=[weakref(s),weakref(s.world),weakref(s.visitor),weakref(s.fleet),weakref(market)]
  for car:RigidBody3D in s.fleet.cars:refs.append(weakref(car))
  market.clock.elapsed=483.-476.
  place(s,s.world.panj.approach_origin)
  for j in 650:
   await physics_frame
   if market.anchors.has(&"seller"):break
  if not ck(market.anchors.has(&"seller"),"real Panj scene was streamed"):quit(2);return
  var stalls:PackedVector3Array=market.anchors[&"seller"]
  place(s,stalls[1]+Vector3(0,0,8))
  for j in 650:
   await physics_frame
   if market.workers.has(&"seller") and not market.workers.is_empty():break
  if not ck(market.workers.has(&"seller"),"real named seller streamed"):quit(2);return
  var workers:int=market.workers.size()
  for worker in market.workers.values():
   if is_instance_valid(worker):refs.append(weakref(worker))
  await ticks(45)
  var quarter:Node3D=s.world.panj_quarter
  var loads:int=quarter.cells.loads if quarter and is_instance_valid(quarter.cells) else -1
  var have_envelope:bool=quarter and is_instance_valid(quarter.cells) and is_instance_valid(quarter.cells.envelope)
  if not ck(have_envelope,"the mapped Panj envelope was actually resident"):quit(2);return
  ck(loads>0,"at least one actual local facade page")
  if OS.get_cmdline_user_args().has("--expect-serial-pages"):
   ck(quarter.get("serial_reads")==true and quarter.cells.get("serial_reads")==true,"both mapped loaders use the headless-only serial path")
  print("PANJ_RETURN_WITNESS envelope=",have_envelope," pages_loaded=",loads," pages_live=",quarter.cells.active.size())
  var live_nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
  s._show_options(true)
  var leave:=g.find_child("ReturnDistrictTitle",true,false) as Button
  if not ck(leave!=null and leave.is_visible_in_tree(),"in-game pause menu offers return"):quit(2);return
  leave.pressed.emit()
  await ticks(100)
  var left:=0
  for item:WeakRef in refs:
   if item.get_ref()!=null:left+=1
  ck(g.session==null and g.menu.visible and g.menu.page=="home","returned to stock title")
  ck(left==0,"retired actual world/characters/cars: "+str(left)+" still live")
  var row={"cycle":i+1,"workers":workers,"tracked":refs.size(),"stale_nodes":left,"live_scope_nodes":live_nodes,
  "title_nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
  "resources_after_return":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))}
  results.append(row);print("RETURN_CYCLE ",JSON.stringify(row))
 print("PACKED_REPEAT_RETURN ",checks-fail,"/",checks," ",JSON.stringify(results))
 g.queue_free();await ticks(3);quit(1 if fail else 0)
