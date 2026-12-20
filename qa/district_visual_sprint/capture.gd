extends SceneTree
## Screenshot harness only. Real menu, resident director, art and lighting.
## Fixed 60 degree review camera on legal game walk lanes; no injected scenery.
const Day=preload("res://game/yozgand/market_day.gd")
const POINTS={
 "lane":[Vector3(-145.0,1.63,-16.60),Vector3(-120.9,1.25,-19.65)],
 "fleet":[Vector3(-126.0,1.59,-18.45),Vector3(-132.9,.95,-11.85)],
 "shelter":[Vector3(12.0,1.63,-28.2),Vector3(18.55,1.86,-30.6)],
 "plaza":[Vector3(-2.3,1.64,-32.6),Vector3(3.8,1.32,-50.5)],
 "school":[Vector3(2.4,1.64,18.5),Vector3(-.4,1.65,3.1)],
 "greens-approach":[Vector3(2.55,1.63,8.34),Vector3(7.2,1.18,5.50)],
 "greens-close":[Vector3(7.64,1.63,7.05),Vector3(7.58,1.16,5.50)],
 "bread":[Vector3(-6.26,1.63,.68),Vector3(-6.27,1.11,2.49)],
 "bazaar":[Vector3(1.4,1.62,12.65),Vector3(-.8,1.12,1.2)],
 "pharmacy":[Vector3(2.3,1.65,9.8),Vector3(-.3,1.6,2.6)],
 "hospital":[Vector3(3.75,1.63,13.5),Vector3(-.15,1.5,3.2)],
 "office":[Vector3(3.1,1.63,13.3),Vector3(.3,1.56,3.8)]
}
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
 for i in n:await process_frame
func fail(msg:String)->void:printerr("SPRINT_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
 var sel:=OS.get_environment("OROM_VIEWPOINTS")
 var spots=sel.split(",",false) if not sel.is_empty() else POINTS.keys()
 var out:=OS.get_environment("OROM_CAPTURE_DIR");var qtext:=OS.get_environment("OROM_COMPARE_PROFILE")
 if not DirAccess.dir_exists_absolute(out) or not out.is_absolute_path() or DisplayServer.get_name()=="headless":fail("Existing absolute output path and displayed renderer required");return
 if FileAccess.file_exists("user://district-start.cfg"):fail("Use a fresh data home");return
 var record_size:=Vector2i(960,540) if OS.get_environment("OROM_CAPTURE_NATIVE_540")=="1" else Vector2i(1280,720)
 var profile:=2 if qtext!="ultra" else 3
 RenderingServer.set_render_loop_enabled(false)
 root.size=record_size
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
 await frames(6)
 var g=current_scene
 if g==null or not g.mobile_startup_profile:fail("Mobile profile not active");return
 g.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
 for i in 4:
  if g.quality==profile:break
  g.find_child("QualityButton",true,false).pressed.emit();await frames(2)
 if g.quality!=profile:fail("Quality could not be set");return
 g.find_child("MenuBack",true,false).pressed.emit();await frames(2)
 g.find_child("SoloButton",true,false).pressed.emit()
 var s:CanvasLayer
 for i in 3000:
  await physics_frame;s=g.session
  if is_instance_valid(s) and not g._loading and s.active() and s.fleet.parking_ready:break
 if not is_instance_valid(s) or g._loading or not s.world.build_ok or not s.fleet.parking_ready:fail("Stock Solo failed to start");return
 var view:SubViewport=s.viewport
 s._set_clean_view(true)
 var ref:=Camera3D.new();ref.fov=61.;ref.far=5200.;view.add_child(ref)
 var pad:Node3D=s.world.panj
 for key:String in spots:
  if not POINTS.has(key):fail("Unknown pose "+key);return
  var a:Vector3=POINTS[key][0];var b:Vector3=POINTS[key][1]
  var p:Vector3;var t:Vector3
  var d:Node=s.world.get_node_or_null("DistrictMarketLife")
  if is_instance_valid(d):d.clock.elapsed=float(537-Day.START)
  if key in ["fleet","lane"]:
   p=Vector3(a.x,s.world.height_local(a.x,a.z)+a.y,a.z)
   t=Vector3(b.x,s.world.height_local(b.x,b.z)+b.y,b.z)
  else:
   var dest:=pad.to_global(Vector3(-5.,.12,-32.6))
   if not pad.built:
    s.visitor.global_position=dest;s.visitor.last_safe_position=dest;s.visitor.velocity=Vector3.ZERO
    s.world.set_visit_focus(dest)
   for i in 480:
    await physics_frame
    if pad.built:break
   if not pad.built or pad.art.size()!=6:fail("Panj did not build");return
   var place:Node3D=pad if key in ["plaza","shelter"] else pad.art["bazaar" if key in ["greens-approach","greens-close","bread"] else ("public_reception" if key=="office" else key)]
   p=place.to_global(a);t=place.to_global(b)
  var back:Vector3=(p-t);back.y=0.;back=back.normalized()
  s.visitor.global_position=p-Vector3.UP*1.5+back*.8;s.visitor.last_safe_position=s.visitor.global_position;s.visitor.velocity=Vector3.ZERO
  s.world.set_visit_focus(p)
  ref.global_position=p;ref.look_at(t);ref.make_current()
  for i in 85:await physics_frame
  for i in 3:
   view.render_target_update_mode=SubViewport.UPDATE_ONCE
   await process_frame;RenderingServer.force_draw(false);await process_frame
  if view.get_camera_3d()!=ref:fail("QA camera not current");return
  var img:=view.get_texture().get_image()
  if img==null or img.is_empty() or img.save_png(out.path_join(key+".png"))!=OK:fail("Capture failed "+key);return
  var persons:Dictionary=d.workers if is_instance_valid(d) else {}
  print("SPRINT_VIEW ",JSON.stringify({"key":key,"quality":g.quality,"source":"stock menu Solo","pose":str(ref.global_transform),"fov":ref.fov,"pixels":str(img.get_size()),"scale":view.scaling_3d_scale,"msaa":view.msaa_3d,"workers":persons.keys(),"draw":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name()}))
 g.queue_free();await frames(4);quit()
