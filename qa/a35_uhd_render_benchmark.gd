extends SceneTree
## Non-release comparison harness. Actual rendered frames; not headless or
## MovieMaker. Software Vulkan desktop results never certify Galaxy A35.
const SIZES:=[Vector2i(2340,1080),Vector2i(1920,1080),Vector2i(3840,2160),Vector2i(2340,1080)]
const WARM_FRAMES:=10
const MAX_WARM_FRAMES:=40
func pipeline_count()->int:
 return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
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
 if b.disabled:return false
 var scroll:=g.find_child("MobileMenuScroll",true,false) as ScrollContainer
 if is_instance_valid(scroll) and scroll.is_ancestor_of(b):
  scroll.ensure_control_visible(b);await process_frame
  if not scroll.get_global_rect().has_point(b.get_global_rect().get_center()):return false
 for down:bool in [true,false]:
  var event:=InputEventScreenTouch.new();event.index=2;event.pressed=down;event.position=root.get_final_transform()*b.get_global_rect().get_center()
  Input.parse_input_event(event);Input.flush_buffered_events();await process_frame
 await process_frame
 return true
func quantile(values:Array[float],p:float)->float:
 var sorted:=values.duplicate();sorted.sort()
 return sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]
func sample(label:String,size:Vector2i,sequence:int)->bool:
 root.size=size
 var v:SubViewport=s.viewport
 for i in 12:
  await frames(1)
  if v.size==size:break
 if not check(v.size==size and is_equal_approx(v.scaling_3d_scale,1.) and bool(v.get_meta(&"orom_ultra",false)),"actual native Ultra target "+label+" "+str(size)):return false
 var expected_aa:=Viewport.MSAA_4X if size.x*size.y<=2592000 else (Viewport.MSAA_2X if size.x*size.y<=3686400 else Viewport.MSAA_DISABLED)
 if not check(v.msaa_3d==expected_aa and v.screen_space_aa==(Viewport.SCREEN_SPACE_AA_SMAA if expected_aa==Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED),"stock size-dependent AA (not matched AA) "+str(sequence)):return false
 var begin_aa:=v.msaa_3d;var begin_post:=v.screen_space_aa;var begin_lod:=v.mesh_lod_threshold
 var rid:=v.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
 var warm_start:=pipeline_count();var last_pipeline:=warm_start;var quiet:=0;var warm:=0
 for i in MAX_WARM_FRAMES:
  await frames(1);warm+=1
  var now_pipeline:=pipeline_count()
  quiet=quiet+1 if now_pipeline==last_pipeline else 0;last_pipeline=now_pipeline
  if warm>=WARM_FRAMES and quiet>=4:break
 var quality_stable:=true;var sample_pipeline_start:=pipeline_count()
 var raw:Array[float]=[];var gpu:Array[float]=[];var cpu:Array[float]=[];var process_ms:Array[float]=[];var physics_ms:Array[float]=[]
 var primitives:Array[float]=[];var draws:Array[float]=[];var shadow:Array[float]=[]
 var start:=Time.get_ticks_usec();var last:=start
 for i in SAMPLE_FRAMES:
  await frames(1)
  var now:=Time.get_ticks_usec()
  quality_stable=quality_stable and v.size==size and v.scaling_3d_scale==1. and v.msaa_3d==begin_aa and v.screen_space_aa==begin_post and v.mesh_lod_threshold==begin_lod
  raw.append((now-last)*.001);last=now
  gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid));cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
  process_ms.append(1000.*Performance.get_monitor(Performance.TIME_PROCESS));physics_ms.append(1000.*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
  primitives.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
  draws.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
  shadow.append(float(v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
 if not check(quality_stable,"fixed native quality every measured frame"):return false
 if not check(gpu.min()>0. and is_finite(gpu.max()) and raw.min()>0. and is_finite(raw.max()) and primitives.min()>0. and draws.min()>0.,"valid measured GPU and nonempty live rendered frames"):return false
 var elapsed:=float(last-start)*.000001
 var on_budget:=0
 for f:float in raw:
  if f<=1000./60.:on_budget+=1
 var row:Dictionary={"scene":label,"sequence":sequence,"engine_max_fps":Engine.max_fps,"render_width":v.size.x,"render_height":v.size.y,"scale":v.scaling_3d_scale,"msaa":int(v.msaa_3d),"smaa":v.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA,"warm_frames":warm,"pipeline_warm_delta":last_pipeline-warm_start,"pipeline_warm_quiet":quiet,"pipeline_sample_delta":pipeline_count()-sample_pipeline_start,"frames":raw.size(),"seconds":elapsed,"fps":raw.size()/elapsed,"frame_p50_ms":quantile(raw,.5),"frame_p95_ms":quantile(raw,.95),"frame_p99_ms":quantile(raw,.99),"frame_max_ms":raw.max(),"frames_60_budget":on_budget,"gpu_p50_ms":quantile(gpu,.5),"gpu_p95_ms":quantile(gpu,.95),"render_cpu_p95_ms":quantile(cpu,.95),"script_process_p95_ms":quantile(process_ms,.95),"physics_p95_ms":quantile(physics_ms,.95),"median_primitives":quantile(primitives,.5),"median_draws":quantile(draws,.5),"median_shadow_draws":quantile(shadow,.5),"raw_frame_ms":raw,"raw_gpu_ms":gpu,"raw_physics_ms":physics_ms}
 var image:=v.get_texture().get_image();var name:=label+"-"+str(sequence)+"-"+str(size.x)+"x"+str(size.y)+".png"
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
 if not check(g.mobile_startup_profile,"stock Android startup policy active") or not await tap("SettingsButton"):quit(2);return
 for i in 4:
  if g.quality==3:break
  if not await tap("QualityButton"):quit(2);return
 if not check(g.quality==3,"explicit Ultra, no quality reduction"):quit(2);return
 if g.ultra_smaa and not await tap("UltraAaButton"):quit(2);return
 if not check(not g.ultra_smaa,"stock MSAA preference selected") or not await tap("MenuBack"):quit(2);return
 var spawn_button:="SpawnYozgand" if OS.get_environment("OROM_UHD_SCENE")=="yozgand" else "SpawnPanj"
 if not await tap(spawn_button):quit(2);return
 if not check(String(g.menu.solo_start)==("yozgand" if spawn_button=="SpawnYozgand" else "panj"),"actual selected spawn"):quit(2);return
 if not await tap("SoloButton"):quit(2);return
 var deadline:=Time.get_ticks_msec()+420000
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if is_instance_valid(g.session) and not g._loading and g.mount_stage=="ready":break
 s=g.session
 if not check(is_instance_valid(s) and g.mount_stage=="ready" and not g._loading and is_instance_valid(s.world) and is_instance_valid(s.visitor) and s.lan_role.is_empty(),"actual live Solo district mounted"):quit(2);return
 var scene:="yozgand" if OS.get_environment("OROM_UHD_SCENE")=="yozgand" else "panj"
 # Retain actual live population, controls and simulation. Do not freeze the
 # scene or claim an image-parity comparison for different live times/AA.
 for i:int in SIZES.size():
  if not await sample(scene,SIZES[i],i):break
 check(samples.size()==SIZES.size(),"all four runs captured")
 var result:Dictionary={"os":OS.get_name(),"model":OS.get_model_name(),"adapter":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().string,"source_commit":OS.get_environment("GITHUB_SHA"),"scope":"Full stock live scene software/desktop measurements; 4K stock policy uses SMAA instead of 4x MSAA. Different live frames, not exact A/B. Not handset certification; no 60 FPS acceptance inferred","samples":samples,"failures":failures}
 var file:=FileAccess.open(output.path_join(scene+"-render.json"),FileAccess.WRITE)
 if file!=null:file.store_string(JSON.stringify(result,"\t")+"\n");file.close()
 g.return_to_menu();await process_frame;g.queue_free();for i in 12:await process_frame
 print("UHD_BENCH_COMPLETE ",samples.size()," samples; failures=",failures)
 quit(1 if failures else 0)
