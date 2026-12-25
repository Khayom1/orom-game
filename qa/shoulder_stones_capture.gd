extends SceneTree
## A/B from an actual mapped, streamed shoulder on the authored main route.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const LEGACY=preload("res://qa/shoulder_stones_legacy.gd")
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
 for i in n:await process_frame;await RenderingServer.frame_post_draw
func run()->void:
 var out:=OS.get_environment("SHRUB_PROOF")
 if out.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(960,600);root.scaling_3d_scale=1.
 var w:Node3D=AREA.instantiate();root.add_child(w);var r=w.corridor
 var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.55,.70,.83);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.85,.9,1.);e.ambient_light_energy=.52;root.world_3d.environment=e
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-26,-53,0);light.light_color=Color(1.,.88,.70);light.light_energy=1.05;light.shadow_enabled=true;w.add_child(light)
 var q:=Vector2(-50.27,1009.96);var target:=Vector3(q.x,r.base_height(q),q.y);w.set_visit_focus(target);await physics_frame;await physics_frame
 var cam:=Camera3D.new();w.add_child(cam);cam.fov=54.;cam.far=650.;cam.make_current()
 var matched:Array[Node]=w.find_children("CountryMineralGroups","MultiMeshInstance3D",true,false)
 if matched.is_empty():push_error("no live stone batches");quit(2);return
 var old=LEGACY.build();var current=r._country_stone_mesh;cam.global_position=target+Vector3(.91,1.05,1.55);cam.look_at(target+Vector3.UP*.07)
 await frames(4)
 for before in [true,false]:
  for m:MultiMeshInstance3D in matched:m.multimesh.mesh=old if before else current
  await frames(3);var im:=root.get_texture().get_image();var path:=out+"/quartz_"+("before" if before else "after")+".png";var err:=im.save_png(path)
  print("QUARTZ_PHOTO ",path," ",err," batches=",matched.size()," geometry=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)," draws=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
 w.queue_free();await frames(2);quit()
