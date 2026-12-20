extends SceneTree
# Fixed optical review of the original trading structure, not a full district shot.
const Region=preload("res://game/yozgand/region_atmosphere.gd")
func _initialize():run.call_deferred()
func run():
 var out:=OS.get_environment("MARKET_OUT")
 root.size=Vector2i(768,432);root.scaling_3d_scale=1.;RenderingServer.set_render_loop_enabled(false)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-46,-35,0);sun.shadow_enabled=true;sun.directional_shadow_max_distance=32;sun.light_energy=.91;sun.light_color=Color("#fff6e5");root.add_child(sun)
 var env:=Environment.new();env.background_mode=Environment.BG_SKY;env.sky=Sky.new();var sky:=ProceduralSkyMaterial.new();env.sky.sky_material=sky;sky.sky_top_color=Color("#5893be");sky.sky_horizon_color=Color("#c6d5d8");sky.ground_horizon_color=Color("#a3a992")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#c1ccd3");env.ambient_light_energy=.43;env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
 var scene:=WorldEnvironment.new();scene.environment=env;root.add_child(scene);var rg:=Region.new();rg.apply(env,sky,sun,0)
 var art=load("res://assets/bazaar/bazaar_near.glb").instantiate();root.add_child(art)
 var cam:=Camera3D.new();cam.fov=61;root.add_child(cam);cam.make_current()
 # 1.63m eye, three legal pathways: greens front approach, back bread row, adjacent fruit unchanged.
 var spots=[["greens-approach",Vector3(2.55,1.63,8.34),Vector3(7.2,1.18,5.5)],["greens-close",Vector3(7.64,1.63,7.05),Vector3(7.58,1.16,5.5)],["vegetables",Vector3(4.2,1.63,7.55),Vector3(4.16,1.12,5.52)],["bread",Vector3(-6.26,1.63,.68),Vector3(-6.27,1.11,2.49)],["pomegranate-control",Vector3(-4.0,1.63,7.22),Vector3(-3.85,1.13,5.51)]]
 for row in spots:
  cam.global_position=row[1];cam.look_at(row[2])
  for t in 3:await process_frame;RenderingServer.force_draw(false)
  await process_frame
  var im=root.get_texture().get_image()
  if im==null or im.is_empty() or im.save_png(out.path_join(row[0]+".png"))!=OK:quit(3);return
  print("MARKET_MERCH ",JSON.stringify({"name":row[0],"pose":str(cam.global_transform),"method":RenderingServer.get_current_rendering_method(),"size":str(im.get_size()),"scale":root.scaling_3d_scale,"calls":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}))
 art.queue_free();scene.queue_free();sun.queue_free();cam.queue_free();await process_frame;await process_frame;quit()
