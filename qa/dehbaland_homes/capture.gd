extends SceneTree
## Actual Solo visitor POV. Review camera is staged on the opposite public shoulder;
## the game clock alone is fixed to midday. No detached renderer or image effects.
var game:Node
var s:CanvasLayer
var view:SubViewport
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
 for i in n:await physics_frame
func photo(folder:String,key:String)->void:
 # The scene is already settled for twelve physics ticks. One native backbuffer read is sufficient.
 view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
 var im:=view.get_texture().get_image()
 var err:=im.save_png(folder.path_join(key+".png"))
 print("DEHB_HOUSE_VIEW ",key," ok=",err==OK," ",im.get_size()," scale=",view.scaling_3d_scale," calls=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
func set_observer(feet:Vector3,target:Vector3)->void:
 var a:CharacterBody3D=s.visitor;a.reset_motion();a.global_position=feet;a.last_safe_position=feet;s.world.set_visit_focus(feet)
 var v:=target-(feet+Vector3.UP*1.52);a.yaw=atan2(-v.x,-v.z);a.pitch=atan2(v.y,Vector2(v.x,v.z).length())
func run()->void:
 var out:=OS.get_environment("OROM_CAPTURE")
 var only:=int(OS.get_environment("OROM_ADDRESS"))
 if not DirAccess.dir_exists_absolute(out) or DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(960,540);RenderingServer.set_render_loop_enabled(false)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(6)
 game=current_scene;game.find_child("SoloButton",true,false).pressed.emit()
 for i in 2400:
  await physics_frame
  if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
 if not game.session:quit(3);return
 print("DEHB_CAPTURE session ready at tick ",Engine.get_physics_frames())
 s=game.session;view=s.viewport;s._set_clean_view(true)
 if not s.visitor.first_person:s.visitor.toggle_camera()
 var stage:Node3D=s.world.get_node_or_null("DehbalandHouseholds")
 if not stage:quit(4);return
 var clock=s.world.get_node("DistrictMarketLife").clock
 for row:Dictionary in stage.SITES.data.sites:
  var addr:=int(row.address)
  if only!=0 and only!=addr:continue
  var g:=Vector2(row.gate_xz[0],row.gate_xz[1]);var edge:=Vector2(row.road_edge_xz[0],row.road_edge_xz[1]);var inward:=edge.direction_to(g);var side:=inward.orthogonal()
  var exterior:=edge-inward*5.25+side*3.2
  var feet:=Vector3(exterior.x,s.world.visit_floor_at(exterior.x,exterior.y)+.16,exterior.y)
  var target:=Vector3(row.origin_xz[0],feet.y+(2.55 if row.storeys==2 else 1.85),row.origin_xz[1])
  print("DEHB_CAPTURE aiming at ",addr," from ",feet)
  set_observer(feet,target)
  for i in 420:
   clock.elapsed=736.-476.;await physics_frame
   if i%90==0:print("DEHB_CAPTURE loading ",addr," sample ",i," active ",stage.active.keys())
   if i>23 and stage.active.has(addr):break
  if not stage.active.has(addr):quit(5);return
  set_observer(feet,target);await ticks(12)
  print("DEHB_CAPTURE drawing ",addr)
  await photo(out,"home-%d-exterior"%addr)
 game.return_to_menu();await ticks(10);quit()
