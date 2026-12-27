extends SceneTree
const Split=preload("res://qa/porsche_partition_raw.gd")
const Market=preload("res://assets/bazaar/bazaar_near.glb")
var split:=Split.new()
var v:SubViewport
var cam:Camera3D
var body:MeshInstance3D
var parts:Array[MeshInstance3D]=[]
var fails:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
 checks+=1;fails+=int(not ok);print("MARKET_PART ","PASS " if ok else "FAIL ",label);return ok
func bucket(p:PackedVector3Array,a:int,b:int,c:int)->int:
 var x0:=minf(p[a].x,minf(p[b].x,p[c].x));var x1:=maxf(p[a].x,maxf(p[b].x,p[c].x))
 var z0:=minf(p[a].z,minf(p[b].z,p[c].z));var z1:=maxf(p[a].z,maxf(p[b].z,p[c].z))
 var x:=0 if x1<-.8 else (1 if x0>.8 else -1)
 var z:=0 if z1<-.8 else (1 if z0>.8 else -1)
 return 4 if x<0 or z<0 else x*2+z
func partition()->bool:
 if not ck(body.mesh is ArrayMesh and body.mesh.get_surface_count()==1 and body.skin==null and body.mesh.get_blend_shape_count()==0 and body.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"source mesh, shadow and skin"):return false
 var mat:=body.get_active_material(0) as StandardMaterial3D
 if not ck(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and body.material_overlay==null,"opaque original source mat"):return false
 var source:=body.mesh as ArrayMesh
 var raw:Array=source.get("_surfaces")
 var d:Dictionary=raw[0];var n:int=d.vertex_count;var fmt:int=d.format
 if not ck(d.primitive==Mesh.PRIMITIVE_TRIANGLES and bool(fmt&Mesh.ARRAY_FORMAT_INDEX) and not bool(fmt&(Mesh.ARRAY_FORMAT_BONES|Mesh.ARRAY_FORMAT_WEIGHTS)),"indexed unskinned triangles"):return false
 var xyz:PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 var stride:=RenderingServer.mesh_surface_get_format_index_stride(fmt,n)
 var source_levels:Array=[split.decode(d.index_data,stride,n)]
 var lods:Array=d.get("lods",[])
 if lods.size()%2!=0:return false
 for j:int in range(1,lods.size(),2):source_levels.append(split.decode(lods[j],stride,n))
 var groups:Array=[[],[],[],[],[]]
 for ids:PackedInt32Array in source_levels:
  if ids.is_empty():return false
  var bins:Array=[]
  for k in 5:bins.append(PackedInt32Array())
  for j:int in range(0,ids.size(),3):
   var k:=bucket(xyz,ids[j],ids[j+1],ids[j+2]);var bin:PackedInt32Array=bins[k]
   bin.append(ids[j]);bin.append(ids[j+1]);bin.append(ids[j+2]);bins[k]=bin
  for k in 5:groups[k].append(bins[k])
 var all_recs:Array=[];var total:=0;var bytes_after:=0
 # A strict cell must support every original LOD in monotonic order. Move
 # unsupported cells' complete per-LOD lists back into remainder, never
 # invent or replace a missing LOD, and reject if remainder is not valid.
 var merged:Array[int]=[]
 for k in 4:
  var ls:Array=groups[k];var eligible:bool=not ls[0].is_empty()
  for j in range(1,ls.size()):eligible=eligible and not ls[j].is_empty() and ls[j].size()<ls[j-1].size()
  if not eligible:
   for j in ls.size():
    var remain:PackedInt32Array=groups[4][j];remain.append_array(ls[j]);groups[4][j]=remain
   merged.append(k);continue
 for k in 5:
  if k in merged:continue
  var levels:Array=groups[k]
  if not ck(not levels[0].is_empty(),"base group "+str(k)):return false
  for j in range(1,levels.size()):
   if not ck(not levels[j].is_empty() and levels[j].size()<levels[j-1].size(),"strict retained LOD "+str([k,j])):return false
  var q:Dictionary=split.compact(d,levels)
  if not ck(not q.is_empty(),"raw compaction "+str(k)):return false
  var m:=ArrayMesh.new();m.set("_surfaces",[q.raw])
  if not ck(m.get("_surfaces")==[q.raw] and split.decoded_equal(source,m,[0],{0:q.used}),"exact raw + decoded attrs "+str(k)):return false
  var remap_stride:=RenderingServer.mesh_surface_get_format_index_stride(fmt,q.used.size())
  var enc:Array=[q.raw.index_data];var new_lods:Array=q.raw.get("lods",[])
  for j:int in range(1,new_lods.size(),2):enc.append(new_lods[j])
  for j in enc.size():
   var back:PackedInt32Array=split.decode(enc[j],remap_stride,q.used.size())
   for i in back.size():back[i]=q.used[back[i]]
   if not ck(back==levels[j],"every original indexed triangle "+str([k,j])):return false
  var box:=AABB(xyz[q.used[0]],Vector3.ZERO)
  for id:int in q.used:box=box.expand(xyz[id])
  all_recs.append({"mesh":m,"aabb":box.grow(.005),"tris":levels[0].size()/3,"vertices":q.used.size(),"group":k})
  total+=levels[0].size();bytes_after+=split.raw_bytes(q.raw)
 if not ck(total==source_levels[0].size() and all_recs.size()>1,"all triangles and >1 useful groups"):return false
 for rec:Dictionary in all_recs:
  var item:=split.clone_draw(body,rec.mesh,[0],rec.aabb)
  if not ck(item!=null and item.get_active_material(0)==mat,"same actual source material"):return false
  item.name="QAExactMarketCell%d"%rec.group;item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parts.append(item)
 print("MARKET_RAW ",JSON.stringify({"base_tris":total/3,"source_raw_bytes":split.raw_bytes(d),"split_raw_bytes":bytes_after,"groups":all_recs.map(func(r):return [r.group,r.tris,r.vertices]),"lod_levels":source_levels.size(),"merged":merged}))
 return true
func mode(candidate:bool)->void:
 body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if candidate else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
 for part in parts:part.visible=candidate
func frames(n:int)->void:
 for j in n:await process_frame;await RenderingServer.frame_post_draw
func capture()->Dictionary:
 await frames(6)
 var img:=v.get_texture().get_image()
 if img==null or img.get_size()!=v.size:return {}
 var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(img.get_data())
 return {"hash":h.finish().hex_encode(),"draws":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"tris":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"shadow":v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"shadow_draws":v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)}
func parity(label:String)->bool:
 mode(false);var a:=await capture();var aa:=await capture()
 mode(true);var b:=await capture();var bb:=await capture()
 mode(false);var tail:=await capture()
 var ok:bool=not a.is_empty() and not b.is_empty() and a==aa and a==tail and b==bb and a.hash==b.hash and a.shadow==b.shadow and a.shadow_draws==b.shadow_draws
 print("MARKET_VIEW ",label," base ",a," split ",b)
 return ck(ok,label+" exact framebuffer and shadow / A-A-B-B-A")
func median(a:Array[float])->float:
 a.sort();return a[int(a.size()/2)]
func block(candidate:bool)->Dictionary:
 mode(candidate);await frames(8)
 var rid:=v.get_viewport_rid();var gpu:Array[float]=[];var cpu:Array[float]=[];var wall:Array[float]=[]
 var last:=Time.get_ticks_usec()
 for j in 12:
  await frames(1);var now:=Time.get_ticks_usec();wall.append((now-last)*.001);last=now
  gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid));cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
 return {"gpu":median(gpu),"cpu":median(cpu),"wall":median(wall)}
func timed(label:String)->void:
 var rows:Array=[]
 for i in 3:
  var first:=await block(i%2==1);var second:=await block(i%2==0)
  var a:Dictionary=first if i%2==0 else second;var b:Dictionary=second if i%2==0 else first
  ck(a.gpu>0 and b.gpu>0 and a.wall>0 and b.wall>0,label+" valid pair")
  rows.append([a,b])
 print("MARKET_TIMING ",JSON.stringify({"view":label,"size":str(v.size),"pairs":rows,"adapter":RenderingServer.get_video_adapter_name()}))
 mode(false)
func run()->void:
 var raw_only:bool="--raw-only" in OS.get_cmdline_user_args()
 if not raw_only and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile" or not Engine.get_version_info().string.begins_with("4.6.3")):quit(2);return
 Engine.max_fps=0
 if not raw_only:DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 v=SubViewport.new();v.name="NativeMarketViewport";v.world_3d=World3D.new();v.size=Vector2i(640,360);v.scaling_3d_scale=1.;v.mesh_lod_threshold=.65;v.msaa_3d=Viewport.MSAA_4X;v.anisotropic_filtering_level=Viewport.ANISOTROPY_16X;v.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(v)
 var art:=Market.instantiate() as Node3D;v.add_child(art)
 body=art as MeshInstance3D if art is MeshInstance3D else art.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
 if not ck(is_instance_valid(body) and partition(),"exact imported compressed attributes/base+all LODs"):quit(2);return
 if raw_only:print("MARKET_RAW_ONLY ",checks-fails,"/",checks);v.queue_free();await process_frame;quit(int(fails>0));return
 RenderingServer.directional_shadow_atlas_set_size(4096,false);RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.36,.49,.66);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=.64
 var we:=WorldEnvironment.new();we.environment=env;v.add_child(we)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-24,-82,0);sun.shadow_enabled=true;sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS;sun.directional_shadow_blend_splits=true;v.add_child(sun)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(150,150);ground.mesh=plane;ground.position.y=-.06;v.add_child(ground)
 cam=Camera3D.new();cam.fov=71.;cam.near=.075;cam.far=1500.;v.add_child(cam);cam.current=true
 var eyes:Array[Vector3]=[Vector3(0,1.65,0),Vector3(0,1.65,8.6),Vector3(0,1.65,-8.6),Vector3(11.5,1.65,0),Vector3(-11.5,1.65,0),Vector3(4.94,1.65,3.3),Vector3(-4.94,1.65,-3.3),Vector3(0,1.65,40),Vector3(0,7,16)]
 for eye:Vector3 in eyes:
  for yaw in [0,90,180,270]:
   cam.position=eye;cam.rotation_degrees=Vector3(0,yaw,0);cam.reset_physics_interpolation();await parity(str([eye,yaw]))
 if fails==0:
  v.size=Vector2i(2340,1080);RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
  for pose:Array in [[Vector3(0,1.65,0),0],[Vector3(4.94,1.65,3.3),90],[Vector3(0,1.65,-8.6),180],[Vector3(0,1.65,29),0]]:
   cam.position=pose[0];cam.rotation_degrees=Vector3(0,pose[1],0);cam.reset_physics_interpolation()
   if await parity(str(pose)+" native 1080p"):await timed(str(pose))
 print("MARKET_PART_RESULT ",checks-fails,"/",checks," failures=",fails)
 v.queue_free();await process_frame;await process_frame;quit(int(fails>0))
