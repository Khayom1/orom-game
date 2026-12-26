extends SceneTree
## Non-release comparison harness. Actual rendered frames; not headless or
## MovieMaker. Software Vulkan desktop results never certify Galaxy A35.
const SIZES:=[Vector2i(2340,1080),Vector2i(3840,2160)]
const WARM_FRAMES:=10
const SAMPLE_FRAMES:=30
var samples:Array[Dictionary]=[]
var failures:=0
var g:Node
var s:CanvasLayer
var output:=""
func _initialize()->void:run.call_deferred()
func check(ok:bool,msg:String)->bool:
 print("UHD_BENCH ","PASS " if ok else "FAIL ",msg)
 if not ok:failures+=1
 return ok
func frames(n:int)->void:
 for i in n:
  await process_frame
  await RenderingServer.frame_post_draw
func tap(id:String)->bool:
 var b:=g.find_child(id,true,false) as Button
 if not is_instance_valid(b) or not b.is_visible_in_tree():return false
 b.pressed.emit();await process_frame;return true
func quantile(values:Array[float],p:float)->float:
 var sorted:=values.duplicate();sorted.sort()
 return sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]
func sample(label:String,size:Vector2i)->bool:
 root.size=size
 var v:SubViewport=s.viewport
 for i in 12:
  await frames(1)
  if v.size==size:break
 if not check(v.size==size and is_equal_approx(v.scaling_3d_scale,1.),"actual native render target "+label+" "+str(size)):return false
 var rid:=v.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
 await frames(WARM_FRAMES)
 var raw:Array[float]=[];var gpu:Array[float]=[];var cpu:Array[float]=[];var process_ms:Array[float]=[];var physics_ms:Array[float]=[]
 var primitives:Array[float]=[];var draws:Array[float]=[];var shadow:Array[float]=[]
 var start:=Time.get_ticks_usec();var last:=start
 for i in SAMPLE_FRAMES:
  await frames(1)
  var now:=Time.get_ticks_usec()
  raw.append((now-last)*.001);last=now
  gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid));cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
  process_ms.append(1000.*Performance.get_monitor(Performance.TIME_PROCESS));physics_ms.append(1000.*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
  primitives.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
  draws.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
  shadow.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
 var elapsed:=float(last-start)*.000001
 var on_budget:=0
 for f:float in raw:
  if f<=1000./60.:on_budget+=1
 var row:Dictionary={"scene":label,"render_width":v.size.x,"render_height":v.size.y,"scale":v.scaling_3d_scale,"msaa":int(v.msaa_3d),"smaa":v.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA,"frames":raw.size(),"seconds":elapsed,"fps":raw.size()/elapsed,"frame_p50_ms":quantile(raw,.5),"frame_p95_ms":quantile(raw,.95),"frame_p99_ms":quantile(raw,.99),"frame_max_ms":raw.max(),"frames_60_budget":on_budget,"gpu_p50_ms":quantile(gpu,.5),"gpu_p95_ms":quantile(gpu,.95),"render_cpu_p95_ms":quantile(cpu,.95),"script_process_p95_ms":quantile(process_ms,.95),"physics_p95_ms":quantile(physics_ms,.95),"median_primitives":quantile(primitives,.5),"median_draws":quantile(draws,.5),"median_shadow_draws":quantile(shadow,.5),"raw_frame_ms":raw,"raw_gpu_ms":gpu,"raw_physics_ms":physics_ms}
 var image:=v.get_texture().get_image();var name:=label+"-"+str(size.x)+"x"+str(size.y)+".png"
 var ok:bool=image!=null and image.get_size()==size and image.save_png(output.path_join(name))==OK
 check(ok,"real rendered image "+name)
 row.image=name;row.image_sha256=FileAccess.get_sha256(output.path_join(name)) if ok else ""
 samples.append(row);print("UHD_BENCH_SAMPLE ",JSON.stringify(row))
 return ok
func run()->void:
 output=OS.get_environment("OROM_UHD_BENCH_DIR")
 if output.is_empty() or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":printerr("Actual Mobile rendering display required");quit(2);return
 DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1280,720)
 Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
 for i in 120:
  await process_frame
  if is_instance_valid(current_scene):break
 g=current_scene
 if not check(is_instance_valid(g),"production district title"):quit(2);return
 await tap("SettingsButton")
 for i in 4:
  if g.quality==3:break
  await tap("QualityButton")
 if not check(g.quality==3,"explicit Ultra, no quality reduction"):quit(2);return
 await tap("MenuBack")
 var scene:="yozgand" if OS.get_environment("OROM_UHD_SCENE")=="yozgand" else "panj"
 var spawn_button:=g.find_child("SpawnYozgand" if scene=="yozgand" else "SpawnPanj",true,false) as Button
 if not check(is_instance_valid(spawn_button) and spawn_button.is_visible_in_tree() and spawn_button.toggle_mode,"actual start-location control"):quit(2);return
 # Setting the actual toggle emits toggled; emitting pressed alone never
 # invokes the production solo_start callback.
 spawn_button.button_pressed=true
 await process_frame
 if not check(str(g.menu.solo_start)==scene,"actual selected location "+scene):quit(2);return
 if not await tap("SoloButton"):quit(2);return
 var deadline:=Time.get_ticks_msec()+360000
 var heartbeat:=0
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if is_instance_valid(g.session) and not g._loading and g.mount_stage=="ready":break
  var now:=Time.get_ticks_msec()
  if now>=heartbeat:
   heartbeat=now+5000
   print("UHD_WAIT ms=",now," stage=",g.mount_stage," process=",Engine.get_process_frames()," physics=",Engine.get_physics_frames()," drawn=",Engine.get_frames_drawn()," session=",is_instance_valid(g.session))
 s=g.session
 if not check(is_instance_valid(s) and not g._loading and g.mount_stage=="ready","actual district mounted"):quit(2);return
 var intended:Vector3=s.world.get_node("VisitSpawn").global_position if scene=="yozgand" else s.world.panj.to_global(preload("res://game/yozgand/bmw_m5_cs.gd").PLAYER_START)
 var actual:Vector3=s.visitor.global_position
 var distance:=Vector2(actual.x-intended.x,actual.z-intended.z).length()
 if not check(distance<=30.,"verified actual "+scene+" spawn at "+str(actual)+" distance="+str(distance)):quit(2);return
 s._set_clean_view(true)
 for size:Vector2i in SIZES:
  await sample(scene,size)
 var result:Dictionary={"os":OS.get_name(),"model":OS.get_model_name(),"adapter":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().string,"source_commit":OS.get_environment("GITHUB_SHA"),"scope":"Desktop or cloud real Vulkan render comparison, not physical A35 certification; no 60 FPS acceptance inferred","verified_spawn":scene,"spawn_actual_xyz":[actual.x,actual.y,actual.z],"spawn_distance_m":distance,"samples":samples,"failures":failures}
 var file:=FileAccess.open(output.path_join(scene+"-render.json"),FileAccess.WRITE)
 if file!=null:file.store_string(JSON.stringify(result,"\t")+"\n");file.close()
 g.return_to_menu();await process_frame;g.queue_free();for i in 12:await process_frame
 print("UHD_BENCH_COMPLETE ",samples.size()," samples; failures=",failures)
 quit(1 if failures else 0)
