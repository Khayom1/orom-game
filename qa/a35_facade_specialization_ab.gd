extends SceneTree
## Static QA only. Original runtime shader and all materials remain untouched.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const LIGHT=preload("res://game/yozgand/visit_lighting.gd")
const PANJ=preload("res://game/yozgand/panj-quarter.json")
const WEST=preload("res://game/yozgand/west-neighborhood.json")
const CENTER=preload("res://game/yozgand/yozgand.json")
const PATH="res://assets/yozgand_real/exterior.gdshader"
const FLAGS:Dictionary={"architecture_filter_v2":true,"fitted_roof_skin":false,"panj_architecture_pbr":false,"panj_surface_finish":false}
class Viewer extends Node3D:
 var camera:=Camera3D.new()
 func _ready():add_child(camera)
var vp:SubViewport
var entries:Array[Dictionary]=[]
var variants:Dictionary={}
var materials:Dictionary={}
func _initialize()->void:work.call_deferred()
func row_of(tab:Array,id:String)->Dictionary:
 for r:Dictionary in tab:
  if r.id==id:return r
 return {}
func clone(a:ShaderMaterial,specialize:bool)->ShaderMaterial:
 var shader:=a.shader
 if specialize:
  var key:="";var code:=shader.code
  for flag:String in FLAGS:
   var fallback:bool=FLAGS[flag];var raw:Variant=a.get_shader_parameter(flag)
   if raw!=null and not raw is bool:return null
   var enabled:bool=fallback if raw==null else bool(raw)
   var decl:="uniform bool %s = %s;"%[flag,"true" if fallback else "false"]
   if code.count(decl)!=1:push_error("facade template drift: "+flag);return null
   code=code.replace(decl,"const bool %s = %s;"%[flag,"true" if enabled else "false"])
   key+="1" if enabled else "0"
  if not variants.has(key):
   var s:=Shader.new();s.code=code;variants[key]=s
  shader=variants[key]
 var b:=ShaderMaterial.new();b.shader=shader;b.render_priority=a.render_priority;b.next_pass=a.next_pass
 for row:Dictionary in b.shader.get_shader_uniform_list():
  var name:=String(row.name).trim_prefix("shader_parameter/")
  if specialize and name in FLAGS:push_error("flag not static: "+name);return null
  var v:Variant=a.get_shader_parameter(name)
  if v!=null:b.set_shader_parameter(name,v)
  if b.get_shader_parameter(name)!=v:push_error("facade uniform mismatch: "+name);return null
 return b
func pair(a:ShaderMaterial)->Array:
 var id:=a.get_instance_id()
 if not materials.has(id):
  var control:=clone(a,false);var candidate:=clone(a,true)
  if control==null or candidate==null:return []
  materials[id]=[a,control,candidate]
 return materials[id]
func isolate(area:Node)->Node3D:
 # Only preserve actual mesh instances using the authored shader. The first
 # full-world A/A was unstable (animated surrounding scene); this fixture
 # tests the material in isolation, not whole-world rendering performance.
 var isolated:=Node3D.new();vp.add_child(isolated)
 var sources:=area.find_children("*","MeshInstance3D",true,false)
 for n:MeshInstance3D in sources:
  if not n.is_visible_in_tree() or n.mesh==null:continue
  var matched:=false
  for slot:int in n.mesh.get_surface_count():
   var a:=n.get_active_material(slot) as ShaderMaterial
   if a!=null and a.shader!=null and a.shader.resource_path==PATH:matched=true;break
  if not matched:continue
  var copy:=n.duplicate(0) as MeshInstance3D
  if copy==null:continue
  isolated.add_child(copy);copy.global_transform=n.global_transform
  copy.process_mode=Node.PROCESS_MODE_DISABLED
 return isolated
func collect(area:Node)->bool:
 for n:MeshInstance3D in area.find_children("*","MeshInstance3D",true,false):
  if n.mesh==null:continue
  if n.material_override!=null:
   var o:=n.material_override as ShaderMaterial
   if o!=null and o.shader!=null and o.shader.resource_path==PATH:
    var p:=pair(o)
    if p.is_empty():return false
    entries.append({"node":n,"slot":-1,"initial":o,"pair":p})
   continue
  for slot:int in n.mesh.get_surface_count():
   var a:=n.get_active_material(slot) as ShaderMaterial
   if a==null or a.shader==null or a.shader.resource_path!=PATH:continue
   var p:=pair(a)
   if p.is_empty():return false
   entries.append({"node":n,"slot":slot,"initial":n.get_surface_override_material(slot),"pair":p})
 print("FACADE_BOUND ",entries.size()," slots ",materials.size()," original materials ",variants.size()," shader variants; keys ",variants.keys())
 return not entries.is_empty() and not variants.is_empty()
func apply(which:int)->void:
 for e:Dictionary in entries:
  var n:MeshInstance3D=e.node
  var m:Material=e.initial if which<0 else e.pair[which]
  if e.slot<0:n.material_override=m
  else:n.set_surface_override_material(e.slot,m)
func frames(n:int)->void:
 for i in n:
  await process_frame
  await RenderingServer.frame_post_draw
func capture()->Image:
 await frames(12)
 return vp.get_texture().get_image()
func compare(a:Image,b:Image,tag:String,folder:String)->bool:
 if a==null or b==null or a.get_size()!=vp.size or b.get_size()!=vp.size or a.get_format()!=b.get_format():return false
 var x:=a.get_data();var y:=b.get_data()
 if x.size()!=y.size():return false
 var peak:=0;var changed:=0
 for i in x.size():
  var d:=absi(int(x[i])-int(y[i]));peak=maxi(peak,d)
  if d>1:changed+=1
 print("FACADE_COMPARE ",tag," peak_lsb=",peak," changed_gt1=",changed)
 if not folder.is_empty():
  a.save_png(folder.path_join(tag+"-a.png"));b.save_png(folder.path_join(tag+"-b.png"))
 return changed==0
func pipeline_count()->int:
 return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
func block(which:int,tag:String)->Dictionary:
 apply(which)
 var stamp:=pipeline_count();var quiet:=0
 for i in 50:
  await frames(1)
  var now:=pipeline_count()
  quiet=quiet+1 if stamp==now else 0;stamp=now
  if i>=11 and quiet>=4:break
 if quiet<4:return {"valid":false}
 var gpu:Array[float]=[];var cpu:Array[float]=[];var draws:Array[int]=[];var tris:Array[int]=[];var shadows:Array[int]=[]
 var rid:=vp.get_viewport_rid()
 for i in 15:
  await frames(1)
  gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
  cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
  draws.append(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
  tris.append(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
  shadows.append(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
 var valid:bool=stamp==pipeline_count() and draws.min()==draws.max() and tris.min()==tris.max() and shadows.min()==shadows.max() and draws.min()>0 and tris.min()>0 and gpu.all(func(v:float)->bool:return is_finite(v) and v>0.) and cpu.all(func(v:float)->bool:return is_finite(v) and v>=0.)
 var sorted:=gpu.duplicate();sorted.sort()
 var result:Dictionary={"valid":valid,"tag":tag,"raw_gpu_ms":gpu,"raw_cpu_ms":cpu,"gpu_p50_ms":sorted[7],"gpu_p95_ms":sorted[14],"draws":draws[0],"triangles":tris[0],"shadow_draws":shadows[0]}
 print("FACADE_BLOCK ",JSON.stringify(result));return result
func work()->void:
 if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":quit(2);return
 var folder:=OS.get_environment("OROM_FACADE_DIR");var site:=OS.get_environment("OROM_FACADE_SITE")
 if folder.is_empty() or site not in ["panj","yozgand","west"]:quit(2);return
 DirAccess.make_dir_recursive_absolute(folder)
 RenderingServer.set_render_loop_enabled(false)
 Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 vp=SubViewport.new();vp.size=Vector2i(2340,1080);vp.own_world_3d=true;vp.scaling_3d_scale=1.;vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
 vp.msaa_3d=Viewport.MSAA_4X;vp.anisotropic_filtering_level=Viewport.ANISOTROPY_16X;vp.mesh_lod_threshold=.65;vp.use_debanding=true;vp.set_meta(&"orom_ultra",true)
 RenderingServer.directional_shadow_atlas_set_size(4096,false)
 RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
 RenderingServer.material_set_use_debanding(true)
 root.add_child(vp)
 var area:=AREA.instantiate();vp.add_child(area)
 for i in 1800:
  if area.build_ok:break
  await process_frame
 if not area.build_ok:printerr("District not built");quit(3);return
 var env:=WorldEnvironment.new();var e:=Environment.new();var sky:=Sky.new();sky.sky_material=ProceduralSkyMaterial.new()
 e.sky=sky;e.background_mode=Environment.BG_SKY;env.environment=e;vp.add_child(env)
 var sun:=DirectionalLight3D.new();sun.shadow_enabled=true;sun.directional_shadow_max_distance=80.;sun.directional_shadow_split_1=.09;sun.directional_shadow_split_2=.22;sun.directional_shadow_split_3=.48;sun.directional_shadow_blend_splits=true;vp.add_child(sun)
 var viewer:=Viewer.new();vp.add_child(viewer);viewer.camera.make_current();viewer.camera.fov=53.
 var ui:=Control.new();root.add_child(ui);var light:=LIGHT.new();ui.add_child(light)
 if not light.setup(vp,ui,viewer,null,true):quit(4);return
 var samples:Array=[["panj",PANJ.data.buildings,"pr:1c8200bc84d588",6.8,1.95],["yozgand",CENTER.data.buildings,"049f5939745882",7.3,1.95],["west",WEST.data.buildings,"wr:00190931a2f85b",7.3,2.0]]
 for sam:Array in samples:
  if sam[0]!=site:continue
  var r:=row_of(sam[1],sam[2]);if r.is_empty():quit(6);return
  var ctr:=Vector3(r.center[0],0,r.center[1]);ctr.y=area.visit_floor_at(ctr.x,ctr.z)
  var best:=-1.;var edge:=Vector2.ZERO;var end:=Vector2.ZERO
  for i in r.footprint.size():
   var a:=Vector2(r.footprint[i][0],r.footprint[i][1]);var j:int=(i+1)%r.footprint.size()
   var b:=Vector2(r.footprint[j][0],r.footprint[j][1])
   if a.distance_to(b)>best:best=a.distance_to(b);edge=a;end=b
  var farv:=(end-edge).normalized();var t:=Vector3(farv.x,0,farv.y)
  var mid:=Vector3((end.x+edge.x)*.5,ctr.y,(end.y+edge.y)*.5);var n:=(mid-ctr).normalized()
  var camera_pos:=mid+n*float(sam[3])+t*(best*.44)
  if site=="west":camera_pos=ctr+t*(best*.5+8.)+n*9.
  camera_pos.y=area.visit_floor_at(camera_pos.x,camera_pos.z)+float(sam[4])
  viewer.camera.global_position=camera_pos;viewer.camera.look_at(ctr+Vector3.UP*1.7);viewer.camera.force_update_transform()
  area.set_visit_focus(camera_pos)
  var deadline:=Time.get_ticks_msec()+180000
  var waited:=0
  while Time.get_ticks_msec()<deadline:
   await process_frame;waited+=1
   if waited>=160 and (site!="panj" or is_instance_valid(area.panj_quarter.cells)) and (site!="west" or not area.west_neighborhood.active.is_empty()):break
  if (site=="panj" and not is_instance_valid(area.panj_quarter.cells)) or (site=="west" and area.west_neighborhood.active.is_empty()):printerr("FACADE_SITE_NOT_STREAMED ",site);quit(3);return
  var isolated:=isolate(area)
  area.process_mode=Node.PROCESS_MODE_DISABLED;light.process_mode=Node.PROCESS_MODE_DISABLED
  area.hide()
  # Fixed color/ambient environment: no moving cloud or vegetation passes.
  e.background_mode=Environment.BG_COLOR;e.background_color=Color(.36,.49,.66);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.92,.95,1.);e.ambient_light_energy=.6;e.ambient_light_sky_contribution=0.
  sun.rotation_degrees=Vector3(-45.,38.,0.)
  if not collect(isolated):quit(5);return
  vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  RenderingServer.set_render_loop_enabled(true)
  RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),true)
  var original:Image=await capture();var aa:Image=await capture()
  isolated.hide();var empty:Image=await capture();isolated.show()
  if original.get_data()==empty.get_data():printerr("FACADE_EMPTY_POSITIVE_CONTROL");quit(1);return
  print("FACADE_POSITIVE_VISIBLE ",site)
  var shown:Image=await capture()
  if not compare(original,shown,site+"-hide-return-AA",folder):quit(1);return
  apply(1);var copied:Image=await capture()
  apply(2);var candidate:Image=await capture()
  apply(-1);var returned:Image=await capture()
  if not compare(original,aa,site+"-same-AA",folder) or not compare(original,copied,site+"-clone-AA",folder) or not compare(original,returned,site+"-return-AA",folder) or not compare(original,candidate,site+"-candidate-AB",folder):quit(1);return
  var gains:Array[float]=[];var percents:Array[float]=[]
  for j in 4:
   var a:Dictionary;var b:Dictionary
   if j%2==0:a=await block(1,"A"+str(j));b=await block(2,"B"+str(j))
   else:b=await block(2,"B"+str(j));a=await block(1,"A"+str(j))
   if not a.get("valid",false) or not b.get("valid",false) or a.draws!=b.draws or a.triangles!=b.triangles or a.shadow_draws!=b.shadow_draws:quit(1);return
   var gain:float=float(a.gpu_p50_ms)-float(b.gpu_p50_ms)
   gains.append(gain);percents.append(100.*gain/float(a.gpu_p50_ms))
  print("FACADE_TIMING ",JSON.stringify({"site":site,"size":[vp.size.x,vp.size.y],"msaa":int(vp.msaa_3d),"scale":vp.scaling_3d_scale,"paired_gpu_gain_ms":gains,"paired_percent":percents,"adapter":RenderingServer.get_video_adapter_name()}))
  apply(-1);await frames(12)
  print("FACADE_EXACT ",site," 5/5")
 vp.queue_free();ui.queue_free();await process_frame;await process_frame;quit()
