extends SceneTree
const Porsche=preload("res://game/yozgand/porsche_911_gt3_rs.gd")
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Registry=preload("res://game/yozgand/district_seat_registry.gd")
const Part=preload("res://qa/porsche_partition_raw.gd")
var v:SubViewport;var c:RigidBody3D;var cam:Camera3D;var body:MeshInstance3D;var front:MeshInstance3D;var rear:MeshInstance3D;var p:Dictionary;var lensv:SubViewport;var lens:Camera3D
var fails:=0;var checks:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
 checks+=1;fails+=int(not ok);print(("PART_PASS " if ok else "PART_FAIL ")+label);return ok
func sha(img:Image)->String:
 var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(img.get_data());return h.finish().hex_encode()
func metrics(vp:SubViewport)->Dictionary:
 return {"hash":sha(vp.get_texture().get_image()),"tris":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"draws":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"shadow":vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}
func sample()->Dictionary:
 for j in 8:await process_frame;await RenderingServer.frame_post_draw
 var m:=metrics(v)
 if lensv.render_target_update_mode!=SubViewport.UPDATE_DISABLED:m.lens=metrics(lensv)
 return m
func phase(label:String,interior:bool,phone_active:bool=false)->void:
 lensv.render_target_update_mode=SubViewport.UPDATE_ALWAYS if phone_active else SubViewport.UPDATE_DISABLED
 body.show();front.hide();rear.hide();var a:=await sample();var aa:=await sample()
 ck(a==aa,label+" stable A/A "+str(a))
 var hide_rear:=interior and not phone_active and Part.new().rear_behind(cam,body,p.rear_bounds)
 body.hide();front.show();rear.visible=not hide_rear;var b:=await sample();var bb:=await sample()
 ck(b==bb,label+" stable B/B "+str(b))
 ck(a.hash==b.hash and a.shadow==b.shadow,label+" exact rendered pixels/shadows")
 if phone_active:ck(a.lens.hash==b.lens.hash and a.lens.shadow==b.lens.shadow,label+" independent lens parity")
 if hide_rear:ck(b.tris<a.tris,label+" fewer visible primitives delta="+str(a.tris-b.tris))
 else:ck(b.tris==a.tris,label+" full LOD triangle parity; extra draws="+str(b.draws-a.draws))
 body.show();front.hide();rear.hide();var again:=await sample();ck(again==a,label+" baseline restored")
 print("PART_PHASE ",label," rear_hidden=",hide_rear," base=",a," split=",b)
func gpu_block(split:bool,hide:bool)->float:
 body.visible=not split;front.visible=split;rear.visible=split and not hide
 var rid:=v.get_viewport_rid()
 for j in 5:await process_frame;await RenderingServer.frame_post_draw
 var times:Array[float]=[]
 for j in 12:
  await process_frame;await RenderingServer.frame_post_draw
  times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
 times.sort()
 return (times[5]+times[6])*.5
func paired_timing(label:String,hide:bool)->void:
 body.show();front.hide();rear.hide()
 var a:=await sample()
 body.hide();front.show();rear.visible=not hide
 var b:=await sample()
 ck(a.hash==b.hash and a.shadow==b.shadow and (b.tris<a.tris if hide else b.tris==a.tris),label+" native image/geometry parity")
 var gains:Array[float]=[];var old:Array[float]=[];var new:Array[float]=[]
 for i in 4:
  var first:=await gpu_block(i%2==1,hide)
  var second:=await gpu_block(i%2==0,hide)
  var aa:=first if i%2==0 else second
  var bb:=second if i%2==0 else first
  ck(aa>0 and bb>0,label+" positive timing samples")
  old.append(aa);new.append(bb);gains.append((aa-bb)/maxf(aa,.0001)*100.)
 print("PART_TIMING ",JSON.stringify({"site":label,"size":[v.size.x,v.size.y],"adapter":RenderingServer.get_video_adapter_name(),"baseline_gpu_ms":old,"candidate_gpu_ms":new,"gain_percent":gains,"baseline_tris":a.tris,"candidate_tris":b.tris,"baseline_draws":a.draws,"candidate_draws":b.draws}))
 body.show();front.hide();rear.hide()
 var again:=await sample();ck(a==again,label+" native A/A restored")
func cockpit(seat:int,yaw:float,look_pitch:float)->void:
 var eye:Vector3=Porsche.DRIVER_VIEW if seat==0 else Porsche.PASSENGER_VIEW
 var pitch:float=Porsche.DRIVER_PITCH if seat==0 else Porsche.PASSENGER_PITCH
 cam.transform=Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch+look_pitch),Registry.local(c,seat)+eye-Vector3(Porsche.SEATS[seat]));cam.fov=77.;cam.near=.04 if seat==0 else .075;cam.reset_physics_interpolation()
func exterior(from:Vector3)->void:
 var datum:Vector3=c.get_visual_datum_local_m()
 cam.position=datum+from;cam.look_at(c.global_transform*(datum+Vector3(0,.8,0)),c.global_basis.y);cam.fov=71.;cam.near=.075;cam.reset_physics_interpolation()
func run()->void:
 var raw_only:bool="--raw-only" in OS.get_cmdline_user_args()
 if not raw_only and not ck(RenderingServer.get_current_rendering_method()=="mobile" and Engine.get_version_info().string.begins_with("4.6.3"),"pinned Mobile"):quit(2);return
 v=SubViewport.new();v.name="ActualMobileViewport";v.size=Vector2i(640,360);v.world_3d=World3D.new();v.render_target_update_mode=SubViewport.UPDATE_ALWAYS;v.msaa_3d=Viewport.MSAA_4X;root.add_child(v)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.36,.49,.66);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=.6
 var we:=WorldEnvironment.new();we.environment=env;v.add_child(we)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-36,-35,0);sun.shadow_enabled=true;v.add_child(sun)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(150,150);ground.mesh=plane;v.add_child(ground)
 var pillar:=MeshInstance3D.new();var pole:=BoxMesh.new();pole.size=Vector3(.4,4,.4);pillar.mesh=pole;pillar.position=Vector3(2,2,-2);v.add_child(pillar)
 c=Vehicle.new();var art:=Visual.new();var store:=Store.new(true)
 if not ck(c.init_stage(Porsche.ROW,art,store),"actual fleet imported attach"):c.free();quit(2);return
 c.position=Vector3(0,c.get_spawn_origin_height_m(),0);v.add_child(c);c.freeze=true;c.set_process(false);c.set_physics_process(false);c.far_visual(false);c.set_drive_lamps(2,true);Registry.register(c,Porsche.SEATS)
 cam=Camera3D.new();c.add_child(cam);cam.current=true
 lensv=SubViewport.new();lensv.size=Vector2i(400,240);lensv.world_3d=v.world_3d;lensv.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(lensv);lens=Camera3D.new();lensv.add_child(lens);lens.position=Vector3(1,1.5,5);lens.look_at(Vector3(0,.8,0));lens.current=true
 body=c._art.porsche_body.find_child("Porsche_Body",true,false) as MeshInstance3D
 if not ck(is_instance_valid(body),"real authored body"):quit(2);return
 var splitter:=Part.new();p=splitter.build(body)
 if not ck(not p.is_empty() and p.rear_base_triangles>0,"lossless raw split and index validation"):quit(2);return
 print("PART_RAW ",p.source_bytes," => ",p.split_bytes," duplicate_vertices=",p.dup_vertices," candidate rear=",p.rear_base_triangles," exterior draw overhead=",p.extra_outdoor_draws)
 if raw_only:quit(0);return
 cockpit(0,0.,0.);await sample()
 var base_memory:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
 front=splitter.clone_draw(body,p.front,p.fm,p.aabb);rear=splitter.clone_draw(body,p.rear,p.rm,p.aabb)
 if front==null or rear==null:quit(2);return
 for side in [[front,p.fm],[rear,p.rm]]:
  for j in side[1].size():ck(side[0].get_active_material(j)==body.get_active_material(side[1][j]),"same active source material")
 cockpit(0,0.,0.);await phase("neutral driver",true)
 print("PART_MEM ",JSON.stringify({"global_baseline_bytes":base_memory,"global_coexistent_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"note":"same neutral viewport; includes retained source and split allocations, not isolated VRAM or physical device"}))
 cockpit(0,1.18,.48);await phase("rear glance",true)
 cockpit(1,0.,0.);await phase("passenger",false)
 cockpit(0,0.,0.);await phase("active phone lens rear",true,true)
 for from:Vector3 in [Vector3(0,1.8,-6),Vector3(0,1.8,6),Vector3(0,4,14),Vector3(0,6,22)]:exterior(from);await phase("outdoor "+str(from),false)
 v.size=Vector2i(2340,1080);RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
 cockpit(0,0.,0.);await paired_timing("neutral driver",Part.new().rear_behind(cam,body,p.rear_bounds))
 exterior(Vector3(0,1.8,-6));await paired_timing("outdoor front",false)
 v.size=Vector2i(640,360)
 body.show();front.queue_free();rear.queue_free();await process_frame
 c.far_visual(true);exterior(Vector3(0,8,50));var far_base:=await sample()
 c.far_visual(false);c.far_visual(true);var far_again:=await sample()
 ck(far_base==far_again and c._art.near.is_empty(),"far lifecycle exact A/A")
 print("PART_TEST ",checks-fails,"/",checks," failures=",fails)
 lensv.queue_free();v.queue_free();await process_frame;await process_frame;quit(1 if fails else 0)
