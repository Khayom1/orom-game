extends SceneTree
const SOURCE=preload("res://assets/vegetation_photographic/grass_medium_01_atlas.webp")
func _initialize():run.call_deferred()
func run():
 RenderingServer.set_render_loop_enabled(false);root.size=Vector2i(512,512)
 var view:=SubViewport.new();view.size=root.size;view.own_world_3d=true;view.transparent_bg=true;view.msaa_3d=Viewport.MSAA_4X;root.add_child(view)
 var scene:=Node3D.new();view.add_child(scene)
 var shader:=Shader.new()
 shader.code="shader_type spatial; render_mode unshaded,cull_disabled,alpha_to_coverage;uniform sampler2D scan:source_color,filter_linear_mipmap_anisotropic,repeat_disable;void fragment(){vec4 s=texture(scan,UV);ALBEDO=s.rgb;ALPHA=s.a;ALPHA_SCISSOR_THRESHOLD=.30;ALPHA_ANTIALIASING_EDGE=.15;ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(scan,0));}"
 var mat:=ShaderMaterial.new();mat.shader=shader;mat.set_shader_parameter("scan",SOURCE)
 var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.near=.02;cam.far=15.;scene.add_child(cam);cam.make_current()
 var n:=MeshInstance3D.new();n.material_override=mat;scene.add_child(n)
 var names=["meadow_grass","verge_grass","seed_grass","cut_grass"]
 var out:=OS.get_environment("GRASS_OUT")
 var bounds:Dictionary={}
 for name in names:
  n.mesh=load("res://assets/vegetation_photographic/"+name+".res")
  var aabb:=n.mesh.get_aabb();var center:=aabb.get_center();var side:=maxf(aabb.size.x,maxf(aabb.size.y,aabb.size.z))*1.12
  cam.size=side;bounds[name]={"side":side,"center":center.y}
  for axis in 2:
   cam.position=center+([Vector3.FORWARD,Vector3.RIGHT][axis])*3.;cam.look_at(center)
   for j in 3:
    view.render_target_update_mode=SubViewport.UPDATE_ONCE;RenderingServer.force_draw(false);await process_frame
   var im:=view.get_texture().get_image()
   print("PORTRAIT39 ",name," axis=",axis," alpha=",im.detect_alpha()," size=",side," save=",im.save_png(out.path_join(name+str(axis)+".png")))
 var f:=FileAccess.open(out.path_join("bounds.json"),FileAccess.WRITE);f.store_string(JSON.stringify(bounds));quit()
