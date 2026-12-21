extends SceneTree
## Focused GPU material verification on actual terrain and generated street surfaces.
## No NPCs, video benchmark, Android handset or real imagery implied.
const TERRAIN=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const STREETS=preload("res://assets/yozgand_real/streets.gd")
const MAP=preload("res://game/yozgand/yozgand.json")
func _initialize()->void:run.call_deferred()
func snap(id:String)->Image:
 for i in 4:await process_frame
 await RenderingServer.frame_post_draw
 var img:=root.get_texture().get_image()
 var path:=OS.get_environment("OROM_FIELD_IMAGES").path_join(id+".png")
 img.save_png(path)
 return img
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(512,288);root.scaling_3d_scale=1.
 var base:=Node3D.new();root.add_child(base)
 var terr:Node3D=TERRAIN.instantiate();terr.make_collision=false;base.add_child(terr)
 var street:=STREETS.new();base.add_child(street)
 var report:Dictionary=street.build(MAP.data.roads,MAP.data.fields,Callable(terr,"height_local"),{"north_ditch":MAP.data.north_ditch})
 var paint:ShaderMaterial=street.get_node("RoadFieldSurface").mesh.surface_get_material(0)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-50,40,0);sun.light_energy=1.2;base.add_child(sun)
 var cam:=Camera3D.new();base.add_child(cam);cam.current=true;cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=13.
 var at:=Vector2(65.,-358.);var yy:float=terr.height_local(at.x,at.y)
 cam.position=Vector3(at.x,yy+19,at.y+4.);cam.look_at(Vector3(at.x,yy,at.y),Vector3.UP)
 var dry:Image=await snap("dry");paint.set_shader_parameter("district_pavement_wetness",1.)
 var wet:Image=await snap("wet");var delta:=0;var loss:=0
 for y in dry.get_height():
  for x in dry.get_width():
   var a:=dry.get_pixel(x,y);var b:=wet.get_pixel(x,y)
   if (a.r-b.r)+(a.g-b.g)+(a.b-b.b)>.045:delta+=1
   if (b.r-a.r)+(b.g-a.g)+(b.b-a.b)>.045:loss+=1
 var legacy:bool="--baseline" in OS.get_cmdline_user_args()
 print("DRAIN_MATERIAL ",JSON.stringify({"baseline":legacy,"method":RenderingServer.get_current_rendering_method(),"wet_darker_pixels":delta,"wet_brighter_pixels":loss,"surface_count":report.surfaces}))
 base.queue_free();await process_frame
 quit(0 if (legacy and delta<10 or not legacy and delta>55) else 1)
