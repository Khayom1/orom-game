extends SceneTree
## Studio only. No gameplay staging, AI or vehicle motion.
func _initialize()->void:run.call_deferred()
func run()->void:
 var out:=OS.get_environment("OROM_VAN_STUDIO")
 if out.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(1080,640)
 var scene:=Node3D.new();root.add_child(scene)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("#bac4cb")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#d7e0ec");env.ambient_light_energy=.68
 var sky:=WorldEnvironment.new();sky.environment=env;scene.add_child(sky)
 var floor_node:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2.ONE*100.
 var ground:=StandardMaterial3D.new();ground.albedo_color=Color("#8c9088");plane.material=ground;floor_node.mesh=plane;floor_node.position.y=-.003;scene.add_child(floor_node)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-47,-34,0);sun.light_energy=1.22;scene.add_child(sun)
 var camera:=Camera3D.new();scene.add_child(camera);camera.fov=36.;camera.current=true
 for key in ["clinic","market"]:
  var body:Node3D=(load("res://assets/panj_service_bodies/"+key+"_near.scn") as PackedScene).instantiate()
  scene.add_child(body)
  for angle:int in [0,1]:
   var loc:=Vector3(-4.8,2.21,-6.08) if angle==0 else Vector3(4.7,2.28,6.21)
   camera.global_position=loc;camera.look_at(Vector3(0,1.0,0.))
   for i in 4:await RenderingServer.frame_post_draw
   var img:=root.get_texture().get_image();if img==null or img.is_empty():quit(2);return
   if img.save_png(out.path_join(key+str(angle)+".png"))!=OK:quit(2);return
  body.queue_free();await process_frame
 quit()
