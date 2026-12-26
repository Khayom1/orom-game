extends SceneTree
## Real Mobile reflection bank and imported building assets. This small fixed
## viewport isolates allocation/pixels; it is not a device FPS benchmark.
const Bank=preload("res://game/yozgand/district_reflection_bank.gd")
const KEY="rendering/reflections/reflection_atlas/reflection_count"
const HOUSE="res://assets/panj_housing/H01/house.glb"
const SECOND_HOUSE="res://assets/panj_housing/H03/house.glb"
class Site extends Node3D:
 var built:=true
class Land extends Node3D:
 var panj:Site
 func arrival_marker()->Vector3:return Vector3.ZERO
var v:SubViewport
var bank
var camera:Camera3D
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
 if not ok:failures+=1
 print("REFLECT_AB_CHECK ",label," ",ok)
func asset(parent:Node3D,path:String,p:Vector3)->void:
 var scene:=load(path) as PackedScene
 var model:=scene.instantiate() as Node3D
 parent.add_child(model);model.position=p
func ground(parent:Node3D,p:Vector3)->void:
 var n:=MeshInstance3D.new();var m:=PlaneMesh.new();m.size=Vector2(60,60);n.mesh=m
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.4,.36,.28);mat.roughness=.7
 n.material_override=mat;parent.add_child(n);n.position=p+Vector3(0,-.35,0)
func witness(parent:Node3D,p:Vector3,rough:float)->void:
 var n:=MeshInstance3D.new();var m:=SphereMesh.new();m.radius=.78;m.height=1.56;m.radial_segments=48;m.rings=24;n.mesh=m
 var mat:=StandardMaterial3D.new();mat.metallic=1.;mat.roughness=rough;mat.albedo_color=Color(.85,.85,.85)
 n.material_override=mat;parent.add_child(n);n.position=p
func pose(at:Vector3)->void:
 camera.transform=Transform3D(Basis.looking_at(Vector3(0,1.3,0)-Vector3(0,2.6,7),Vector3.UP),at+Vector3(0,2.6,7))
func frames(n:int,at:=Vector3.INF,period:=-1)->void:
 for i in n:
  if at.is_finite():bank.tick(at,period,0.,.1,0.)
  await process_frame
  await RenderingServer.frame_post_draw
func shot(label:String)->PackedByteArray:
 var im:=v.get_texture().get_image()
 if im==null or im.is_empty():ck(false,label+"_image");return PackedByteArray()
 ck(true,label+"_image")
 var output:=OS.get_environment("OROM_REFLECTION_OUTPUT")
 if not output.is_empty():
  ck(im.save_png(output.path_join(label+".png"))==OK,label+"_png")
 print("REFLECT_AB_TRANSFORM ",label," camera=",camera.global_transform," probe=",bank.probe.global_transform if is_instance_valid(bank.probe) else "none")
 var raw:=im.get_data();var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(raw)
 print("REFLECT_AB_PIXEL ",label," ",h.finish().hex_encode()," TEX_BYTES=",int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))," VRAM_BYTES=",int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
 return raw
func live(expected:int)->bool:
 return is_instance_valid(bank.probe) and bank.captures==expected and bank.get_child_count()==1 and bank.probe.intensity>.999 and bank.probe.update_mode==ReflectionProbe.UPDATE_ONCE
func run()->void:
 if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":quit(2);return
 var args:=OS.get_cmdline_user_args();var count:=int(args[0]) if args.size()>0 else 4
 if count!=4 and count!=1:quit(2);return
 ProjectSettings.set_setting(KEY,count)
 ck(int(ProjectSettings.get_setting_with_override(KEY))==count,"atlas_count")
 v=SubViewport.new();v.size=Vector2i(640,360);v.world_3d=World3D.new();v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 root.add_child(v)
 var e:=WorldEnvironment.new();e.environment=Environment.new();e.environment.background_mode=Environment.BG_COLOR;e.environment.background_color=Color(.24,.34,.49);e.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.environment.ambient_light_color=Color(.9,.93,1.);e.environment.ambient_light_energy=.6;e.environment.ambient_light_sky_contribution=0.
 v.add_child(e)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-47,-35,0);sun.shadow_enabled=true;sun.directional_shadow_max_distance=70.
 v.add_child(sun)
 var land:=Land.new();v.add_child(land)
 var path:=Node3D.new();path.name="RoadsFieldsAndRills";land.add_child(path)
 ground(path,Vector3.ZERO);asset(path,HOUSE,Vector3(0,0,20));asset(path,SECOND_HOUSE,Vector3(0,0,-25))
 land.panj=Site.new();land.panj.name="PanjCivicArrival";land.panj.position=Vector3(400,0,400);land.add_child(land.panj)
 var realm:=Node3D.new();realm.name="PanjPublicRealm";land.panj.add_child(realm)
 var pp:=Vector3(29.25,0,-86.2);var panj:=land.panj.to_global(pp)
 ground(realm,pp);asset(realm,SECOND_HOUSE,pp+Vector3(0,0,25));asset(realm,HOUSE,pp+Vector3(0,0,-20))
 for at:Vector3 in [Vector3.ZERO,panj]:
  witness(land,at+Vector3(-.88,1.3,0),.05);witness(land,at+Vector3(.88,1.3,0),.38)
 bank=Bank.new();land.add_child(bank);bank.setup(land)
 camera=Camera3D.new();v.add_child(camera);camera.current=true;camera.fov=51.
 pose(Vector3.ZERO);await frames(12)
 var village_base:=shot("village_base")
 await frames(36,Vector3.ZERO,0)
 ck(live(1),"village_probe")
 var village_active:=shot("village_active");await frames(2,Vector3.ZERO,0)
 ck(village_active==shot("village_repeat") and village_active!=village_base,"village_stable_and_real_reflection")
 await frames(13,Vector3.ZERO,-1)
 ck(bank.probe==null and bank.get_child_count()==0 and village_base==shot("village_retired"),"retire_restores_village")
 await frames(12)
 ck(village_base==shot("village_same_site_base"),"same_site_base")
 await frames(36,Vector3.ZERO,0)
 ck(live(2) and village_active==shot("village_same_site_recreated"),"same_site_recreate_exact")
 await frames(13,Vector3.ZERO,-1)
 ck(bank.probe==null and bank.get_child_count()==0 and village_base==shot("village_same_site_retired"),"same_site_retired")
 pose(panj);await frames(12)
 var panj_base:=shot("panj_base")
 await frames(36,panj,2)
 ck(live(3),"panj_probe")
 var panj_active:=shot("panj_active");await frames(2,panj,2)
 ck(panj_active==shot("panj_repeat") and panj_active!=panj_base,"panj_stable_and_real_reflection")
 await frames(13,panj,-1)
 ck(bank.probe==null and bank.get_child_count()==0 and panj_base==shot("panj_retired"),"retire_restores_panj")
 pose(Vector3.ZERO);await frames(12)
 ck(village_base==shot("village_revisit_base"),"revisit_base_exact")
 await frames(36,Vector3.ZERO,0)
 var revisit:=shot("village_revisit")
 await frames(12,Vector3.ZERO,0)
 ck(live(4) and revisit==shot("village_revisit_repeat") and village_active==revisit,"recreated_index_same_pixels")
 print("REFLECT_AB_DONE count=",count," failures=",failures," captures=",bank.captures)
 bank.clear();await frames(12);v.queue_free();await process_frame;await RenderingServer.frame_post_draw;await process_frame;quit(1 if failures else 0)
