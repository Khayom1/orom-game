extends SceneTree
const KIT=preload("res://assets/yozgand_real/exterior_kit.gd")
const LIGHT=preload("res://game/yozgand/visit_lighting.gd")
class CameraOwner extends Node3D:
 var camera:Camera3D
func _initialize():run.call_deferred()
func datum(_x:float,_z:float)->float:return 0.
func capture(v:SubViewport,file:String)->void:
 for i in 3:
  v.render_target_update_mode=SubViewport.UPDATE_ONCE
  RenderingServer.force_draw(false)
 var im:=v.get_texture().get_image()
 if im!=null and not im.is_empty():
  print("SOURCE_DOOR_CAPTURE ",file," saved=",im.save_png(file)," resolution=",v.size," scale=",v.scaling_3d_scale," calls=",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," triangles=",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
func run():
 RenderingServer.set_render_loop_enabled(false)
 var v:=SubViewport.new();v.name="ArchitectureFixture";v.size=Vector2i(1280,720);v.world_3d=World3D.new();root.add_child(v)
 var env_node:=WorldEnvironment.new();var env:=Environment.new();var sky:=Sky.new();var sm:=ProceduralSkyMaterial.new()
 sm.sky_top_color=Color("#5289ba");sm.sky_horizon_color=Color("#d0e0e4");sm.ground_horizon_color=sm.sky_horizon_color
 sky.sky_material=sm;env.sky=sky;env.background_mode=Environment.BG_SKY;env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY;env.ambient_light_energy=.64;env_node.environment=env
 v.add_child(env_node)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-29.,-112.,0.);sun.light_energy=1.01;sun.light_color=Color("#ffebcc");sun.shadow_enabled=true;sun.directional_shadow_max_distance=80.;v.add_child(sun)
 var owner:=CameraOwner.new();v.add_child(owner);owner.camera=Camera3D.new();owner.add_child(owner.camera);owner.camera.make_current()
 var ui:=Control.new();root.add_child(ui);var lighting:=LIGHT.new();ui.add_child(lighting)
 if not lighting.setup(v,ui,owner,null,true):printerr("light failed");quit(2);return
 var record:Dictionary={}
 for r in (load("res://game/yozgand/panj-quarter.json") as JSON).data.buildings:
  if r.id=="pr:1c8200bc84d588":record=r;break
 if record.is_empty():quit(3);return
 var kits:Array=[]
 for version in 2:
  var k:=KIT.new();k.regional_architecture=true;k.real_door_assets=true;v.add_child(k)
  var report:Dictionary=await k.build([record],datum,[],{},false)
  k._mat.set_shader_parameter("architecture_filter_v2",version==1)
  if version==0:
   var im:Image=k._mat.get_shader_parameter("plaster_study").get_image()
   im.clear_mipmaps()
   k._mat.set_shader_parameter("plaster_study",ImageTexture.create_from_image(im))
  kits.append(k);k.visible=false
  print("SOURCE_DOOR_FIXTURE version=",version," ",JSON.stringify(report))
 var aperture:=Vector3.ZERO;var normal:=Vector3.ZERO;var found:=0
 # Find the first fitted source module centroid, then its outward-facing leaf normal.
 for cell in kits[1].get_children():
  var a:Array=cell.get_node("FacadeNear").mesh.surface_get_arrays(0)
  var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
  var active:=false
  for i:int in vs.size():
   if uv[i].x==24.0625:
    active=true;aperture+=vs[i]+cell.position;found+=1
   elif active:break
  if found==0:continue
  aperture/=float(found)
  var nc:=Vector3.ZERO
  for i:int in vs.size():
   if uv[i].x==24.0625:
    var q:Vector3=a[Mesh.ARRAY_NORMAL][i]
    if absf(q.y)<.25:nc+=Vector3(q.x,0,q.z)
  var outward:=aperture-Vector3(record.center[0],aperture.y,record.center[1])
  normal=nc.normalized()
  if normal.dot(outward)<0:normal=-normal
  if nc.length()<1.:normal=outward.normalized()
  break
 if found==0 or normal.length()<.9:printerr("source door not found");quit(4);return
 var origin:=Vector3(record.center[0],-.03,record.center[1])
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(60,60);ground.mesh=plane;ground.position=origin
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#9c9280");mat.roughness=.92;ground.material_override=mat;v.add_child(ground)
 var cam:=owner.camera;cam.fov=52.
 var t:=normal.cross(Vector3.UP)
 print("SOURCE_DOOR_FIXTURE aperture=",aperture," normal=",normal," source_vertices=",found)
 for pose in [1,2]:
  var focus:=aperture if pose==0 else Vector3(origin.x,1.55,origin.z)+normal*2.
  cam.global_position=aperture+normal*2.5+t*.68+Vector3.UP*.17 if pose==0 else focus+normal*(8. if pose==1 else 20.)+t*5.0+Vector3.UP*.35
  cam.look_at(focus);cam.force_update_transform()
  for version in 2:
   kits[0].visible=version==0;kits[1].visible=version==1
   for i in 3:await process_frame
   capture(v,OS.get_environment("OROM_FIXTURE_DIR")+"/material-fixture-"+str(pose)+"-"+str(version)+".png")
 quit()
