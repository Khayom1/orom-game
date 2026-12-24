extends SceneTree
const BASE="res://assets/yozgand_real/anatomical_trees/"
var out:String
func _initialize():run.call_deferred()
func run():
 out=OS.get_environment("TREE39_OUT")
 if out=="" or DisplayServer.get_name()=="headless":quit(2);return
 var name:=OS.get_environment("TREE39_SHADOW_NAME");if name.is_empty():name="fruit"
 var bank=load(BASE+"shadow_bank.gd")
 var mainmat:=ShaderMaterial.new();mainmat.shader=load(BASE+"anatomical_tree.gdshader")
 var tex:Texture2D=load(BASE+"tree_texture.res");mainmat.set_shader_parameter("tree_atlas",tex)
 var view:=SubViewport.new();view.size=Vector2i(1280,720);view.own_world_3d=true
 view.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(view)
 var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("#92b5d2")
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color("#e4eadb");env.environment.ambient_light_energy=.64
 view.add_child(env)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-24,-82,0);light.light_energy=1.01;light.shadow_enabled=true;light.directional_shadow_max_distance=72.
 view.add_child(light)
 print("LIGHT_TO ",light.global_basis.z)
 var g:=MeshInstance3D.new();g.mesh=PlaneMesh.new();g.mesh.size=Vector2(100,100);var ground:=StandardMaterial3D.new()
 ground.albedo_color=Color("#9f9f7f");ground.roughness=1.;g.material_override=ground;view.add_child(g)
 var hi:=MeshInstance3D.new();hi.mesh=load(BASE+name+"_near.res");hi.material_override=mainmat
 var data:Dictionary=bank.proxy_for(hi.mesh,Transform3D.IDENTITY,light)
 if data.is_empty():quit(1);return
 var shade:=MeshInstance3D.new();shade.mesh=data.mesh;shade.custom_aabb=data.bounds
 view.add_child(hi);view.add_child(shade)
 shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
 var cam:=Camera3D.new();cam.fov=58;cam.far=180;view.add_child(cam);cam.make_current()
 for yaw:float in [6.08,1.2]:
  var scalev:=Vector3(.95,.9025,.95) if yaw>2. else Vector3(.97,1.06,.91)
  var basis:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,.10 if yaw<2. else 0.)
  var tf:=Transform3D(basis.scaled_local(scalev),Vector3.ZERO)
  print("LOCAL SUN ELEVATION ",name," ",yaw," ",rad_to_deg(asin((tf.basis.inverse()*light.global_basis.z).normalized().y)))
  hi.transform=tf;shade.transform=tf;var height:float=hi.mesh.get_aabb().size.y;var f:=maxf(1.,height/4.53)
  cam.position=Vector3(8.,7.6,9.8)*f;cam.look_at(Vector3(3.1,1.3,0.)*f)
  for mode in ["none","true","proxy"]:
   hi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mode=="true" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   shade.visible=mode=="proxy"
   for i in 2:
    view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
   var img:=view.get_texture().get_image()
   img.save_png(out.path_join(name+"_"+str(yaw)+"_"+mode+".png"))
   print("SHADOW_NATIVE ",name," ",yaw," ",mode," v=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," s=",view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
 view.queue_free();await process_frame;quit()
