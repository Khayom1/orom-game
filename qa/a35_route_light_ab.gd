extends SceneTree
## Isolated actual route surface, static real geometry and original bindings.
## Test-only optimization; no runtime shader, texture or lighting changes.
const Route=preload("res://game/yozgand/route_corridor.gd")
const DATA=preload("res://game/yozgand/route.json")
const DEM=preload("res://game/yozgand/corridor-dem.json")
const SIZE:=Vector2i(2340,1080)
var vp:SubViewport
var route:Node3D
var road:Array[MeshInstance3D]=[]
var old:ShaderMaterial
var candidate:ShaderMaterial
var cam:Camera3D
var sun:DirectionalLight3D
var spot:SpotLight3D
var shadow_wall:MeshInstance3D
var env:Environment
var count:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,msg:String)->bool:
 count+=1;bad+=int(not ok);print(("ROUTE_LIGHT_PASS " if ok else "ROUTE_LIGHT_FAIL ")+msg);return ok
func frames(n:int)->void:
 for i in n:await process_frame;await RenderingServer.frame_post_draw
func hash_img()->String:
 await frames(8)
 var img:=vp.get_texture().get_image()
 if img==null or img.get_size()!=SIZE:return ""
 var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(img.get_data());return h.finish().hex_encode()
func set_mat(m:ShaderMaterial)->void:
 for n in road:n.material_override=m
func metrics()->Dictionary:
 return {"draws":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"tris":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"shadows":vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)}
func bench(m:ShaderMaterial)->Dictionary:
 set_mat(m);await frames(10)
 var times:Array[float]=[];var initial:=metrics()
 for i in 12:
  await frames(1)
  var t:=RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
  if not is_finite(t) or t<=0. or initial!=metrics():return {}
  times.append(t)
 times.sort();return {"median":.5*(times[5]+times[6]),"draw":initial}
func phase(label:String)->void:
 set_mat(old);var a:=await hash_img();var base:=metrics();var aa:=await hash_img()
 set_mat(candidate);var b:=await hash_img();var bb:=await hash_img();var cand:=metrics()
 set_mat(old);var returned:=await hash_img()
 print("ROUTE_LIGHT_TRACE ",label," aa=",a," ",aa," return=",returned," b=",b," bb=",bb," metrics=",base," ",cand)
 ck(not a.is_empty() and a==aa and a==returned,label+" A/A restored")
 ck(a==b and b==bb and base==cand,label+" exact pixel SHA + draws/tris/shadows")
 if a.is_empty() or a!=b or a!=aa or a!=returned or b!=bb or base!=cand:return
 var x:Array[float]=[];var y:Array[float]=[]
 for i in 3:
  var first:=await bench(old if i%2==0 else candidate)
  var second:=await bench(candidate if i%2==0 else old)
  if not ck(not first.is_empty() and not second.is_empty() and first.draw==second.draw,label+" stable paired GPU sample"):return
  x.append(first.median if i%2==0 else second.median);y.append(second.median if i%2==0 else first.median)
 print("ROUTE_LIGHT_TIMING ",JSON.stringify({"label":label,"size":[SIZE.x,SIZE.y],"msaa":int(vp.msaa_3d),"adapter":RenderingServer.get_video_adapter_name(),"base_ms":x,"candidate_ms":y,"metrics":base}))
# Same-camera 16:9 pixel-work sweep; the 4x MSAA profile does not change.
func matched_block(size:Vector2i,label:String)->Dictionary:
 vp.size=size
 await frames(10)
 var texture:=vp.get_texture().get_image()
 if not ck(texture!=null and texture.get_size()==size and vp.size==size and vp.msaa_3d==Viewport.MSAA_4X and vp.scaling_3d_scale==1.,label+" exact extent, same AA/scale"):return {}
 var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(texture.get_data())
 var digest:=h.finish().hex_encode()
 var m:=metrics();var times:Array[float]=[]
 for j in 8:
  await frames(1)
  var t:=RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
  if not is_finite(t) or t<=0. or metrics()!=m:return {}
  times.append(t)
 times.sort()
 return {"size":[size.x,size.y],"gpu_ms":times,"median":.5*(times[3]+times[4]),"metrics":m,"sha":digest,"aa":int(vp.msaa_3d)}
func matched_sweep()->void:
 set_mat(old)
 var initial_cam:=cam.global_transform
 var initial_fov:=cam.fov
 var a:=await matched_block(Vector2i(1920,1080),"1920 A")
 var b:=await matched_block(Vector2i(3840,2160),"3840 B")
 var again:=await matched_block(Vector2i(1920,1080),"1920 return A")
 if not ck(not a.is_empty() and not b.is_empty() and not again.is_empty(),"matched blocks all measured"):return
 ck(a.sha==again.sha and a.metrics==b.metrics and a.metrics==again.metrics and a.aa==b.aa and a.aa==again.aa and cam.global_transform==initial_cam and cam.fov==initial_fov,"matched 16:9 camera, draw counts, restored pixels")
 print("MATCHED_GPU_SWEEP ",JSON.stringify({"adapter":RenderingServer.get_video_adapter_name(),"A":a,"B":b,"A_return":again,"scope":"isolated actual surface, not handset FPS"}))
 vp.size=SIZE
 await frames(8)
func run()->void:
 if not ck(Engine.get_version_info().string.begins_with("4.6.3") and RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless","pinned Mobile Vulkan"):quit(2);return
 vp=SubViewport.new();vp.size=SIZE;vp.own_world_3d=true;vp.msaa_3d=Viewport.MSAA_4X;vp.anisotropic_filtering_level=Viewport.ANISOTROPY_16X;vp.scaling_3d_scale=1.;vp.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(vp)
 RenderingServer.set_render_loop_enabled(false)
 route=Route.new();vp.add_child(route)
 if not ck(route.setup(DATA.data,Callable(),[],DEM.data),"real route samples and authored materials"):quit(2);return
 var p:Vector3=route.point_at(3300.);var ahead:Vector3=route.point_at(3315.);var direction:Vector3=(ahead-p).normalized()
 for i in route.cell_ranges.size():
  var range:Vector2i=route.cell_ranges[i]
  if route.station[range.y]<3180. or route.station[range.x]>3500.:continue
  var piece:MeshInstance3D=route._make_road(i)
  if piece!=null:
   var copy:=MeshInstance3D.new()
   copy.mesh=piece.mesh;copy.cast_shadow=piece.cast_shadow
   copy.visibility_range_begin=piece.visibility_range_begin;copy.visibility_range_end=piece.visibility_range_end
   vp.add_child(copy);copy.global_transform=piece.global_transform
   copy.process_mode=Node.PROCESS_MODE_DISABLED;road.append(copy)
 if not ck(road.size()>=2,"actual authored route cells"):quit(2);return
 old=route.road_mat
 var code:=old.shader.code
 var anchor:="\tfloat n_v = clamp(dot(NORMAL, VIEW), 0.0, 1.0);"
 if not ck(code.count(anchor)==1 and code.strip_edges().ends_with("}"),"exact original light function"):quit(2);return
 code=code.replace(anchor,"\tif (ATTENUATION != 0.0 && n_l != 0.0) {\n"+anchor)
 code=code.strip_edges().left(-1)+"\t}\n}\n"
 var sh:=Shader.new();sh.code=code;candidate=ShaderMaterial.new();candidate.shader=sh
 for uniform:Dictionary in old.shader.get_shader_uniform_list():
  var name:=String(uniform.name).trim_prefix("shader_parameter/")
  var value:Variant=old.get_shader_parameter(name)
  if value!=null:candidate.set_shader_parameter(name,value)
  if not ck(candidate.get_shader_parameter(name)==value,"unchanged binding "+name):quit(2);return
 env=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.36,.49,.66);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=.35
 var we:=WorldEnvironment.new();we.environment=env;vp.add_child(we)
 sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-36,-35,0);sun.shadow_enabled=true;vp.add_child(sun)
 cam=Camera3D.new();vp.add_child(cam);cam.current=true;cam.fov=62.;cam.position=p+Vector3.UP*1.62;cam.look_at(ahead+Vector3.UP*.15)
 spot=SpotLight3D.new();spot.light_energy=8.;spot.spot_range=45.;spot.spot_angle=40.;spot.position=p+Vector3.UP*.7+direction*1.5;spot.shadow_enabled=true;vp.add_child(spot);spot.look_at(ahead+Vector3.UP*.15)
 shadow_wall=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(1.6,2.7,1.6);shadow_wall.mesh=box;shadow_wall.position=p+direction*6.+Vector3.UP*1.35;vp.add_child(shadow_wall)
 route.process_mode=Node.PROCESS_MODE_DISABLED;route.hide();spot.hide();shadow_wall.hide();vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;RenderingServer.set_render_loop_enabled(true);RenderingServer.directional_shadow_atlas_set_size(4096,false);RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),true)
 set_mat(old);var visible:=await hash_img()
 for m in road:m.hide()
 var hidden:=await hash_img()
 for m in road:m.show()
 if not ck(visible!=hidden and not visible.is_empty(),"visible route positive control"):quit(2);return
 await phase("day direct")
 shadow_wall.show();await phase("day with shadow")
 sun.hide();spot.show();env.ambient_light_energy=.07;env.background_color=Color(.03,.04,.08)
 old.set_shader_parameter("district_pavement_wetness",1.);candidate.set_shader_parameter("district_pavement_wetness",1.)
 await phase("wet headlamp and shadow")
 await matched_sweep()
 print("ROUTE_LIGHT_TOTAL ",count-bad,"/",count," failures=",bad)
 vp.queue_free();await process_frame;await process_frame;quit(1 if bad else 0)
