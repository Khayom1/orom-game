extends SceneTree
## Small actual GPU-backend material test; native full-game software GL captures
## cover composition. No time/FPS inference from this fixture.
func _initialize()->void:run.call_deferred()
func frame()->Image:
 for i in 4:await process_frame
 await RenderingServer.frame_post_draw
 return root.get_texture().get_image()
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(256,144);root.scaling_3d_scale=1.
 var scene:=Node3D.new();root.add_child(scene);var cam:=Camera3D.new();scene.add_child(cam)
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=16;cam.near=.1;cam.far=100.
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-62,35,0);light.light_energy=1.4;scene.add_child(light)
 var m:Texture2D=preload("res://game/yozgand/settlement_cover.res")
 var gray:=preload("res://assets/yozgand_real/materials/packed_ground.webp")
 var tile:=preload("res://assets/yozgand_real/road_aggregate.webp")
 var changes:=[];var fail:=RenderingServer.get_current_rendering_method()!="mobile" and not "--permit-gl" in OS.get_cmdline_user_args()
 for item in [[Vector2(-802.42,312.34),preload("res://assets/panj_yozgand_real/terrain/earth.gdshader")],[Vector2(2923.59,5691.53),preload("res://game/yozgand/route_ground.gdshader")]]:
  var p:Vector2=item[0];var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
  for d:Vector2 in [Vector2(-20,-20),Vector2(20,-20),Vector2(-20,20),Vector2(20,-20),Vector2(20,20),Vector2(-20,20)]:
   st.set_normal(Vector3.UP);st.set_color(Color.WHITE);st.set_uv(p+d);st.add_vertex(Vector3(p.x+d.x,0,p.y+d.y))
  var mat:=ShaderMaterial.new();mat.shader=item[1]
  for k in [&"dirt_study",&"detail_image",&"actual_aggregate"]:mat.set_shader_parameter(k,gray)
  mat.set_shader_parameter("aggregate_tile",tile)
  var obj:=MeshInstance3D.new();obj.mesh=st.commit();obj.material_override=mat;scene.add_child(obj)
  cam.position=Vector3(p.x,19,p.y+.5);cam.look_at(Vector3(p.x,0,p.y),Vector3.FORWARD);cam.make_current()
  var old:Image=await frame()
  mat.set_shader_parameter("settlement_cover",m)
  var now:Image=await frame()
  var changed:=0;var mad:=0.
  for y in range(17,127,2):
   for x in range(19,236,2):
    var a:=old.get_pixel(x,y);var b:=now.get_pixel(x,y);var delta:=absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
    if delta>2./255.:changed+=1
    mad+=delta
  changes.append([changed,mad]);if changed<400:fail=true
  obj.queue_free();await process_frame
 print("NATIVE_LAND_MATERIAL ",JSON.stringify({"method":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"changed_pixels_and_magnitude":changes,"mask":[m.get_width(),m.get_height()],"failed":fail}))
 scene.queue_free();await process_frame;quit(1 if fail else 0)
