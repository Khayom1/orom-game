extends SceneTree
## Explicit lifecycle QA: request ordinary return_to_menu while shells are partially
## built. No fake ready flag and no fast-forward. This is teardown, not a new UI.
var fails:=0
var tested:=0
func _initialize()->void:go.call_deferred()
func ck(ok:bool,why:String)->bool:
 tested+=1
 if not ok:fails+=1;printerr("FAIL ",why)
 else:print("PASS ",why)
 return ok
func frames(n:int)->void:
 for i in n:await process_frame
func touch(g:Node)->bool:
 var b:=g.find_child("SoloButton",true,false) as BaseButton
 if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
 for down in [true,false]:
  var ev:=InputEventScreenTouch.new();ev.index=1;ev.pressed=down
  ev.position=root.get_final_transform()*b.get_global_rect().get_center()
  Input.parse_input_event(ev);Input.flush_buffered_events();await frames(2)
 return true
func go()->void:
 if FileAccess.file_exists("user://district-start.cfg"):printerr("Use a fresh isolated QA profile");quit(3);return
 root.size=Vector2i(1280,720)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
 var g:=current_scene;var app_id:=g.get_instance_id()
 if not ck(await touch(g),"first Solo opens via actual touch"):quit(1);return
 var observed:Array[WeakRef]=[];var count:=-1
 var deadline:=Time.get_ticks_msec()+85000
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if not is_instance_valid(g.session) or not is_instance_valid(g.session.world):continue
  var w:Node=g.session.world
  if w.build_stage!="exteriors":continue
  var layer:=w.get_node_or_null("ExteriorOnlyBuildings")
  if not layer:continue
  count=layer.get_child_count()
  if count<=0 or count>=128:continue
  if not ck(g._loading and not g.session.active() and not g.lan._mounted,"partial terrain did not admit player/network"):quit(1);return
  observed=[weakref(g.session),weakref(w),weakref(layer),weakref(layer.get_child(0))]
  g.return_to_menu();break
 if not ck(count>0 and count<128 and observed.size()==4,"cancelled during genuine partial exterior geometry"):quit(1);return
 await frames(20)
 var retired:=0
 for r:WeakRef in observed:
  if r.get_ref()==null:retired+=1
 if not ck(retired==4 and not g._loading and not is_instance_valid(g.session) and g.get_instance_id()==app_id,"old partial geometry fully retired to same title"):quit(1);return
 if not ck(await touch(g),"ordinary Solo reopens at same actual title"):quit(1);return
 deadline=Time.get_ticks_msec()+85000
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if is_instance_valid(g.session) and not g._loading and g.session.active() and g.session.fleet.parking_ready:break
 if not ck(is_instance_valid(g.session) and g.mount_stage=="ready" and not g._loading,"unmodified readiness barrier passed after restart"):quit(1);return
 var new_layer:Node=g.session.world.get_node("ExteriorOnlyBuildings")
 ck(int(new_layer._stats.buildings)==279 and int(new_layer._stats.cells)==128 and g.session.fleet.cars.size()==4,"all 279 buildings, 128 cells and four cars arrive on restart")
 g.return_to_menu();await frames(20)
 print("SHELL_CANCEL ",tested-fails,"/",tested," cancelled_after_cells=",count);quit(1 if fails else 0)
