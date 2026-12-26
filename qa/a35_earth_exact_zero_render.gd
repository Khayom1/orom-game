extends SceneTree
const TERRAIN=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const BEFORE=preload("res://qa/fixtures/a35_earth_before.gdshader")
const SETTLEMENT_CANDIDATE=preload("res://qa/fixtures/a35_settlement_candidate_earth.gdshader")
const REQUIRED=["ground_contacts","dirt_study","macro_image","detail_image","garden_cover","lane_contact","settlement_cover","frontage_walks","soil_gravel_scan"]
func _initialize()->void:run.call_deferred()
func shot()->Image:
 for i in 8:
  await process_frame
  await RenderingServer.frame_post_draw
 return root.get_texture().get_image()
func uniforms(s:Shader)->Array[String]:
 var out:Array[String]=[]
 for row:Dictionary in s.get_shader_uniform_list():
  out.append(String(row.name).trim_prefix("shader_parameter/"))
 return out
func mat_clone(a:ShaderMaterial,shader:Shader)->ShaderMaterial:
 var names:=uniforms(shader)
 var b:=ShaderMaterial.new();b.shader=shader
 for key:String in names:
  var v:Variant=a.get_shader_parameter(key)
  if v!=null:b.set_shader_parameter(key,v)
  if b.get_shader_parameter(key)!=v:
   push_error("uniform mismatch: "+key);return null
 for key:String in REQUIRED:
  if key not in names or not (a.get_shader_parameter(key) is Texture2D) or b.get_shader_parameter(key)!=a.get_shader_parameter(key):
   push_error("required real bound texture mismatch: "+key);return null
 if b.get_shader_parameter("soil_gravel_ready")!=true:
  push_error("unbound soil scan");return null
 if a.get_shader_parameter("ultra_planted")==true:
  for key:String in ["planted_beds","plant_relief"]:
   if not (b.get_shader_parameter(key) is Texture2D):push_error("unbound Ultra planting");return null
 return b
func apply_materials(meshes:Array,materials:Array)->void:
 for i in meshes.size():meshes[i].material_override=materials[i]
func compare(a:Image,b:Image,label:String,output:String)->bool:
 if a==null or b==null or a.get_size()!=b.get_size() or a.get_format()!=b.get_format() or a.get_format() not in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8]:
  printerr("EARTH_BAD_FORMAT ",label);return false
 var aa:=a.get_data();var bb:=b.get_data();var peak:=0;var changed:=0
 if aa.size()!=bb.size():return false
 for i in aa.size():
  var d:=absi(int(aa[i])-int(bb[i]));peak=maxi(peak,d)
  if d>1:changed+=1
 print("EARTH_COMPARE ",label," peak_lsb=",peak," changed_gt1=",changed)
 if not output.is_empty():
  a.save_png(output.path_join(label+"-a.png"));b.save_png(output.path_join(label+"-b.png"))
 return changed==0
const PERF_WARM_MIN:=12
const PERF_WARM_MAX:=50
const PERF_SAMPLES:=15
const PERF_PAIRS:=4
func render_frames(n:int)->void:
 for i in n:
  await process_frame
  await RenderingServer.frame_post_draw
func pipeline_count()->int:
 return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
func pctl(a:Array[float],p:float)->float:
 var sorted:=a.duplicate();sorted.sort()
 return sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]
func timing_block(meshes:Array,materials:Array,label:String)->Dictionary:
 apply_materials(meshes,materials)
 var stamp:=pipeline_count();var quiet:=0;var warmed:=0
 for i in PERF_WARM_MAX:
  await render_frames(1)
  var now:=pipeline_count()
  quiet=quiet+1 if now==stamp else 0;stamp=now;warmed+=1
  if warmed>=PERF_WARM_MIN and quiet>=4:break
 if quiet<4:return {"label":label,"valid":false,"reason":"pipelines still compiling"}
 var rid:=root.get_viewport_rid()
 var gpu:Array[float]=[];var cpu:Array[float]=[];var wall:Array[float]=[]
 var draws:Array[int]=[];var tris:Array[int]=[];var shadows:Array[int]=[]
 var last:=Time.get_ticks_usec();var start_pipelines:=pipeline_count()
 for i in PERF_SAMPLES:
  await render_frames(1)
  var tick:=Time.get_ticks_usec()
  wall.append((tick-last)*.001);last=tick
  gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
  cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
  draws.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
  tris.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
  shadows.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
 var valid:bool=pipeline_count()==start_pipelines and draws.min()==draws.max() and tris.min()==tris.max() and shadows.min()==shadows.max() and draws.min()>0 and tris.min()>0 and gpu.all(func(v:float)->bool:return is_finite(v) and v>0.) and cpu.all(func(v:float)->bool:return is_finite(v) and v>=0.)
 var result:Dictionary={"label":label,"valid":valid,"warm_frames":warmed,"frames":PERF_SAMPLES,"gpu_p50_ms":pctl(gpu,.5),"gpu_p95_ms":pctl(gpu,.95),"render_cpu_p50_ms":pctl(cpu,.5),"render_cpu_p95_ms":pctl(cpu,.95),"wall_p50_ms":pctl(wall,.5),"wall_p95_ms":pctl(wall,.95),"draws":draws[0],"triangles":tris[0],"shadow_draws":shadows[0],"pipeline_delta":pipeline_count()-start_pipelines,"raw_gpu_ms":gpu,"raw_cpu_ms":cpu,"raw_wall_ms":wall}
 print("EARTH_TIMING_BLOCK ",JSON.stringify(result));return result
func timing(t:Node3D,cam:Camera3D,meshes:Array,baseline:Array,candidate:Array,output:String)->bool:
 if RenderingServer.get_current_rendering_method()!="mobile":return false
 Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 var sizes:Array[Vector2i]=[Vector2i(2340,1080)]
 if OS.get_environment("OROM_EARTH_UHD")=="1":sizes.append(Vector2i(3840,2160))
 var records:Array[Dictionary]=[]
 var match_ultra:bool=OS.get_environment("OROM_EARTH_MATCH_ULTRA")=="1"
 if match_ultra:
  RenderingServer.directional_shadow_atlas_set_size(4096,false)
  RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
  RenderingServer.material_set_use_debanding(true)
  root.use_debanding=true
  root.anisotropic_filtering_level=Viewport.ANISOTROPY_16X
  root.mesh_lod_threshold=.65
 var views:Array[Dictionary]=[{"name":"outside-chunk-only","at":Vector3(-720.,32.,-720.),"rot":Vector3(-80.,0.,0.)},{"name":"existing-mixed-edge","at":Vector3(-480.,4.5,-120.),"rot":Vector3(-15.,-30.,0.)}]
 if OS.get_environment("OROM_EARTH_INSIDE_CONTROL")=="1":views.append({"name":"inside-garden-control","at":Vector3(-138.,18.,-109.),"rot":Vector3(-90.,0.,0.)})
 var rid:=root.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
 for size:Vector2i in sizes:
  var msaa:Viewport.MSAA=Viewport.MSAA_4X if match_ultra and size==Vector2i(2340,1080) else Viewport.MSAA_DISABLED
  var spatial:Viewport.ScreenSpaceAA=Viewport.SCREEN_SPACE_AA_SMAA if match_ultra and msaa==Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED
  if root.msaa_3d>msaa:root.msaa_3d=msaa
  root.size=size
  root.msaa_3d=msaa;root.screen_space_aa=spatial
  await render_frames(12)
  if root.msaa_3d!=msaa or root.screen_space_aa!=spatial:printerr("Native AA unavailable");return false
  if root.size!=size or not is_equal_approx(root.scaling_3d_scale,1.):printerr("Native viewport size unavailable ",size);return false
  for view:Dictionary in views:
   var at:Vector3=view.at
   cam.position=Vector3(at.x,t.height_local(at.x,at.z)+at.y,at.z);cam.rotation_degrees=view.rot
   var name:String=view.name+"-"+str(size.x)+"x"+str(size.y)
   apply_materials(meshes,baseline);var full:Image=await shot();var aa:Image=await shot()
   apply_materials(meshes,candidate);var opt:Image=await shot()
   apply_materials(meshes,baseline);var tail:Image=await shot()
   if full.get_size()!=size or opt.get_size()!=size or not compare(full,aa,name+"-native-AA","") or not compare(full,tail,name+"-native-return-AA","") or not compare(full,opt,name+"-native-parity",output):return false
   var pairs:Array[Dictionary]=[];var gpu_delta:Array[float]=[];var gpu_percent:Array[float]=[];var cpu_delta:Array[float]=[];var wins:=0
   for pair_i in PERF_PAIRS:
    var a:Dictionary={};var b:Dictionary={}
    if pair_i%2==0:
     a=await timing_block(meshes,baseline,name+"-A-"+str(pair_i));b=await timing_block(meshes,candidate,name+"-B-"+str(pair_i))
    else:
     b=await timing_block(meshes,candidate,name+"-B-"+str(pair_i));a=await timing_block(meshes,baseline,name+"-A-"+str(pair_i))
    if not a.get("valid",false) or not b.get("valid",false) or a.draws!=b.draws or a.triangles!=b.triangles or a.shadow_draws!=b.shadow_draws:
     printerr("EARTH_TIMING_INVALID ",name," pair ",pair_i);return false
    var delta:float=float(a.gpu_p50_ms)-float(b.gpu_p50_ms)
    gpu_delta.append(delta);gpu_percent.append(100.*delta/float(a.gpu_p50_ms));cpu_delta.append(float(a.render_cpu_p50_ms)-float(b.render_cpu_p50_ms))
    if delta>0.:wins+=1
    pairs.append({"order":"AB" if pair_i%2==0 else "BA","baseline":a,"candidate":b,"gpu_gain_ms":delta})
   var summary:Dictionary={"view":name,"size":[size.x,size.y],"scale":root.scaling_3d_scale,"msaa":int(root.msaa_3d),"screen_aa":int(root.screen_space_aa),"anisotropy":int(root.anisotropic_filtering_level),"debanding":root.use_debanding,"pair_gpu_gain_ms":gpu_delta,"pair_gpu_gain_percent":gpu_percent,"pair_cpu_gain_ms":cpu_delta,"median_gpu_gain_ms":pctl(gpu_delta,.5),"median_gpu_gain_percent":pctl(gpu_percent,.5),"gpu_gain_min_ms":gpu_delta.min(),"gpu_gain_max_ms":gpu_delta.max(),"faster_pairs":wins,"pairs":pairs}
   records.append(summary);print("EARTH_TIMING_SUMMARY ",JSON.stringify(summary))
 var report:Dictionary={"valid":true,"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"engine":Engine.get_version_info().string,"vsync":int(DisplayServer.window_get_vsync_mode()),"scope":"same-process alternating settlement-guard static terrain viewport samples on reported adapter; not full game FPS or Galaxy A35 hardware","records":records}
 if not output.is_empty():
  var file:=FileAccess.open(output.path_join("earth-garden-timing.json"),FileAccess.WRITE)
  if file==null:return false
  file.store_string(JSON.stringify(report,"\t"));file.close()
 print("EARTH_TIMING_VALID ",records.size());return true
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(1280,720);root.scaling_3d_scale=1.;root.set_meta(&"orom_ultra",true)
 var t:Node3D=TERRAIN.instantiate();t.make_collision=false;root.add_child(t)
 await process_frame
 var meshes:=t.find_children("*","MeshInstance3D",true,false)
 if meshes.size()!=16:push_error("Expected original sixteen terrain chunks");quit(2);return
 var afters:Array=[];var befores:Array=[];var controls:Array=[]
 var map_a:Dictionary={};var map_b:Dictionary={}
 var garden_disabled:=0
 var all_true:Array=[];var all_false:Array=[]
 var map_true:Dictionary={};var map_false:Dictionary={}
 var settlement:Array=[];var map_settlement:Dictionary={}
 var candidate_variants:=false
 for n:MeshInstance3D in meshes:
  var a:=n.get_active_material(0) as ShaderMaterial
  if a==null:quit(2);return
  var key:=a.get_instance_id()
  if not map_a.has(key):
   map_a[key]=mat_clone(a,BEFORE)
   map_b[key]=mat_clone(a,BEFORE)
   if map_a[key]==null or map_b[key]==null:quit(2);return
   if "garden_enabled" in uniforms(a.shader):
    candidate_variants=true
    map_true[key]=mat_clone(a,a.shader);map_false[key]=mat_clone(a,a.shader)
    if map_true[key]==null or map_false[key]==null:quit(2);return
    map_true[key].set_shader_parameter("garden_enabled",true)
    map_false[key].set_shader_parameter("garden_enabled",false)
  if candidate_variants:
   var bounds:=n.mesh.get_aabb()
   var end:=bounds.end
   var outside:=end.x< -360. or bounds.position.x>560. or end.z< -505. or bounds.position.z>415.
   if a.get_shader_parameter("garden_enabled")!=(not outside):push_error("wrong chunk garden flag: "+n.name);quit(2);return
   all_true.append(map_true[key]);all_false.append(map_false[key])
  if not map_settlement.has(key):
   map_settlement[key]=mat_clone(a,SETTLEMENT_CANDIDATE)
   if map_settlement[key]==null:quit(2);return
  settlement.append(map_settlement[key])
  afters.append(a);befores.append(map_a[key]);controls.append(map_b[key])
  if a.get_shader_parameter("garden_enabled")==false:garden_disabled+=1
 print("EARTH_BINDINGS ",meshes.size()," chunks; ",map_a.size()," candidate materials; garden disabled=",garden_disabled)
 if not candidate_variants or garden_disabled!=7 or map_a.size()!=2:push_error("candidate must have 7 outside and 9 full chunks");quit(2);return
 var cam:=Camera3D.new();root.add_child(cam);cam.fov=71.;cam.current=true
 var sun:=DirectionalLight3D.new();root.add_child(sun);sun.rotation_degrees=Vector3(-45.,38.,0.);sun.shadow_enabled=true
 var bad:=0;var controls_bad:=0;var all_true_bad:=0;var settlement_bad:=0
 var output:=OS.get_environment("OROM_UHD_BENCH_DIR")
 if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
 var points:Array[Vector3]=[Vector3(0.,1.3,0.),Vector3(700.,1.3,0.),Vector3(-375.,4.5,0.),Vector3(500.,180.,100.),Vector3(560.,4.5,300.),Vector3(-480.,4.5,-120.),Vector3(0.,8.,480.)]
 for k in points.size():
  var point:=points[k];var tag:="earth-"+str(k)
  cam.position=Vector3(point.x,t.height_local(point.x,point.z)+point.y,point.z)
  cam.rotation_degrees=Vector3(-15. if point.y<10. else -55.,-30.,0.)
  apply_materials(meshes,befores);var a:Image=await shot();var aa:Image=await shot()
  apply_materials(meshes,controls);var clone:Image=await shot()
  apply_materials(meshes,all_true);var full:Image=await shot()
  apply_materials(meshes,afters);var b:Image=await shot()
  apply_materials(meshes,settlement);var settlement_img:Image=await shot()
  if not compare(b,settlement_img,tag+"-settlement-AB",output):settlement_bad+=1
  apply_materials(meshes,befores);var tail:Image=await shot()
  var stable:=compare(a,aa,tag+"-same-AA","")
  var copied:=compare(a,clone,tag+"-clone-AA","")
  var bracket:=compare(a,tail,tag+"-return-AA","")
  var equivalent:=compare(a,b,tag+"-candidate-AB",output)
  if not stable or not copied or not bracket:controls_bad+=1
  if not equivalent:bad+=1
  if not compare(a,full,tag+"-all-true-AB",output):all_true_bad+=1
 # Positive efficacy control on a measured nonzero garden atlas patch.
 cam.position=Vector3(-138.,t.height_local(-138.,-109.)+18.,-109.)
 cam.rotation_degrees=Vector3(-90.,0.,0.)
 apply_materials(meshes,all_true);var on:Image=await shot()
 apply_materials(meshes,all_false);var off:Image=await shot()
 var differs:=not compare(on,off,"earth-garden-positive-control",output)
 print("EARTH_GARDEN_POSITIVE ",differs)
 print("EARTH_AA_TOTAL ",points.size()-controls_bad,"/",points.size())
 print("EARTH_ALL_TRUE_TOTAL ",points.size()-all_true_bad,"/",points.size())
 print("EARTH_EXACT_TOTAL ",points.size()-bad,"/",points.size())
 print("EARTH_SETTLEMENT_TOTAL ",points.size()-settlement_bad,"/",points.size())
 if bad==0 and controls_bad==0 and all_true_bad==0 and settlement_bad==0 and differs and OS.get_environment("OROM_EARTH_TIMING")=="1":
  sun.directional_shadow_max_distance=80.;sun.directional_shadow_split_1=.09;sun.directional_shadow_split_2=.22;sun.directional_shadow_split_3=.48;sun.directional_shadow_blend_splits=true
  if not await timing(t,cam,meshes,afters,settlement,output):bad+=1
 t.queue_free();await process_frame;quit(1 if bad or controls_bad or all_true_bad or settlement_bad or not differs else 0)
