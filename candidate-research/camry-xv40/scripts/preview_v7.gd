extends SceneTree
var cam:=Camera3D.new()
var stage:=Node3D.new()
var path:=OS.get_environment("CAMRY_PROOF")
func _initialize():begin.call_deferred()
func shot(name_:String,pos:Vector3,look:Vector3,fov_:float):
 cam.global_position=pos;cam.look_at(look);cam.fov=fov_;cam.make_current()
 for i in 2:await process_frame
 await RenderingServer.frame_post_draw
 var err:=root.get_texture().get_image().save_png(path+"/"+name_+".png")
 print("CAMRY_SHOT ",name_," ",err)
func begin():
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1220,720)
 root.add_child(stage)
 var we:=WorldEnvironment.new();we.environment=Environment.new();var env:=we.environment
 env.background_mode=Environment.BG_SKY;env.sky=Sky.new()
 var m:=ProceduralSkyMaterial.new();m.sky_top_color=Color(.42,.55,.72);m.sky_horizon_color=Color(.84,.86,.87);m.ground_horizon_color=Color(.66,.66,.65);m.ground_bottom_color=Color(.17,.16,.15)
 env.sky.sky_material=m;env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY;env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
 stage.add_child(we)
 var floor_:=MeshInstance3D.new();var mesh:=PlaneMesh.new();mesh.size=Vector2(200,200);floor_.mesh=mesh;var gm:=StandardMaterial3D.new();gm.albedo_color=Color(.38,.39,.39);floor_.set_surface_override_material(0,gm);stage.add_child(floor_)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-44,-38,0);sun.light_energy=1.65;sun.shadow_enabled=true;stage.add_child(sun);stage.add_child(cam)
 var d:=GLTFDocument.new();var s:=GLTFState.new();var raw:=FileAccess.get_file_as_bytes(path+"/Toyota-Camry-XV40-candidate.glb")
 if d.append_from_buffer(raw,"",s)!=OK:quit(3);return
 var car:=d.generate_scene(s) as Node3D;stage.add_child(car)
 await shot("native_front",Vector3(-5.0,1.90,-6.8),Vector3(0,.73,.1),25.)
 await shot("native_side",Vector3(-8.1,1.30,.03),Vector3(0,.73,.07),25.)
 await shot("native_rear",Vector3(5.15,1.98,6.90),Vector3(0,.73,.1),25.)
 await shot("native_head_on",Vector3(0,1.55,-8.2),Vector3(0,.74,-.6),25.)
 await shot("native_top",Vector3(-4.1,5.4,-6.10),Vector3(0,.76,.0),28.)
 await shot("native_cabin",Vector3(-.40,1.12,-.083),Vector3(-.36,.91,-.95),75.)
 await shot("native_cabin_center",Vector3(.02,1.15,-.065),Vector3(0,.85,-.88),74.)
 await shot("native_distance",Vector3(-14,3.4,-23),Vector3(0,.7,0),50.)
 await shot("native_front_detail",Vector3(-2.2,1.23,-3.65),Vector3(-.25,.66,-1.96),47.)
 await shot("native_rear_detail",Vector3(2.0,1.4,3.9),Vector3(.20,.76,2.05),45.)
 await shot("native_dashboard_detail",Vector3(-.24,1.24,-.00),Vector3(-.30,.91,-.65),70.)
 quit(0)
