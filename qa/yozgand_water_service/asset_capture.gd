extends SceneTree
# A *single* existing, unchanged village service scene; no municipal survey or in-game character injected here.
const Atmosphere=preload("res://game/yozgand/region_atmosphere.gd")
const Water=preload("res://assets/panj_yozgand/water/water.tscn")
func _initialize():run.call_deferred()
func run():
 var dest:=OS.get_environment("WATER_PROOF_DIR")
 if not DirAccess.dir_exists_absolute(dest):quit(2);return
 root.size=Vector2i(480,270);root.scaling_3d_scale=1.;RenderingServer.set_render_loop_enabled(false)
 var pad:=Water.instantiate() as Node3D;root.add_child(pad)
 var e:=Environment.new();e.background_mode=Environment.BG_SKY;e.sky=Sky.new();var sky:=ProceduralSkyMaterial.new();e.sky.sky_material=sky;sky.sky_top_color=Color("#5893be");sky.sky_horizon_color=Color("#c6d5d8");sky.ground_horizon_color=Color("#a3a992")
 e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("#c1ccd3");e.ambient_light_energy=.43;e.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
 var env:=WorldEnvironment.new();env.environment=e;root.add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-48,152,0);sun.shadow_enabled=true;sun.directional_shadow_max_distance=25;sun.light_energy=.91;sun.light_color=Color("#fff6e5");root.add_child(sun)
 var reg:=Atmosphere.new();reg.apply(e,sky,sun,0)
 var cam:=Camera3D.new();cam.fov=59.;root.add_child(cam);cam.make_current()
 var spots=[["entry",Vector3(15.55,1.63,-3.75),Vector3(10.7,1.46,-4.32)],["pad",Vector3(4.65,1.63,-1.64),Vector3(.33,.93,-2.79)],["taps",Vector3(1.67,1.55,-2.13),Vector3(.31,.93,-2.89)],["dry-control",Vector3(-.20,1.61,5.95),Vector3(-6.05,1.20,-6.32)]]
 for row in spots:
  cam.global_position=row[1];cam.look_at(row[2])
  for n in 3:await process_frame;RenderingServer.force_draw(false)
  await process_frame
  var im=root.get_texture().get_image()
  if im==null or im.is_empty() or im.save_png(dest.path_join(row[0]+".png"))!=OK:quit(3);return
  print("WATER_VIEW ",JSON.stringify({"key":row[0],"pose":str(cam.global_transform),"resolution":str(im.get_size()),"scale":root.scaling_3d_scale,"draws":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method()}))
 cam.clear_current(false);env.environment=null;root.world_3d.environment=null
 e.sky=null;sky=null;e=null;reg=null
 pad.queue_free();env.queue_free();cam.queue_free();sun.queue_free()
 RenderingServer.set_render_loop_enabled(true)
 for tick in 4:await process_frame;RenderingServer.force_draw(false)
 quit()
