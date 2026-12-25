extends SceneTree
const TrafficSkin=preload("res://game/yozgand/panj_service_skin.gd")
const Profiles=preload("res://assets/traffic_fleet/roster.json")
const People=preload("res://game/people/roster.json")
var skin=TrafficSkin.new()
var camera:Camera3D
var world:Node3D
var body:Node3D
var out:String
func _initialize():run.call_deferred()
func cap(tag:String,eye:Vector3,at:Vector3,f:float):
 camera.position=eye;camera.look_at(at);camera.fov=f
 for _i in 3:await process_frame
 await RenderingServer.frame_post_draw
 print("W202_CAP ",tag," ",root.get_texture().get_image().save_png(out+"/"+tag+".png")," draws=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," prim=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
func run():
 out=OS.get_environment("W202_OUT");root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(960,600)
 world=Node3D.new();root.add_child(world)
 var we:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("#929caa");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("#edf1ed");e.ambient_light_energy=.86;we.environment=e;world.add_child(we)
 var l:=DirectionalLight3D.new();l.rotation_degrees=Vector3(-33,-24,0);l.light_energy=1.1;world.add_child(l)
 var k:=DirectionalLight3D.new();k.rotation_degrees=Vector3(-42,139,0);k.light_energy=.54;world.add_child(k)
 camera=Camera3D.new();world.add_child(camera);camera.make_current()
 var floor:=MeshInstance3D.new();floor.mesh=PlaneMesh.new();floor.mesh.size=Vector2(250,250);var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#44494d");floor.material_override=mat;floor.position.y=-.03;world.add_child(floor)
 body=Node3D.new();world.add_child(body)
 var which:Dictionary
 for p:Dictionary in Profiles.data.models:
  if p.model=="mercedes_c_class_w202":which=p
 var spec={"model":which.model,"traffic_profile":which,"label":"","household_driver":People.data[0],"tint":"969f9c"}
 if not skin.mount(body,null,&"regional_civilian",spec) or not skin.set_detail(true):quit(2);return
 await cap("front",Vector3(-2.8,1.46,-5.5),Vector3(0,.66,-.15),32.)
 await cap("optics",Vector3(-.92,.97,-3.79),Vector3(-.23,.61,-2.17),31.)
 await cap("rear",Vector3(2.91,1.34,5.7),Vector3(0,.72,0),32.)
 skin.set_detail(false)
 await cap("far",Vector3(-2.8,1.46,-5.5),Vector3(0,.66,-.15),32.)
 skin.retire();quit()
