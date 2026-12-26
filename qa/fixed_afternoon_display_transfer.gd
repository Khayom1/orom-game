extends SceneTree
## Actual production controller. Scene-independent lifecycle audit; full-world
## native camera evidence is separate and does not claim mobile FPS.
const LIGHT=preload("res://game/yozgand/visit_lighting.gd")
class Viewer extends Node3D:
 var camera:=Camera3D.new()
 func _ready():add_child(camera)
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,title:String):
 checks+=1
 if not ok:failures+=1;printerr("DISPLAY_TRANSFER_FAIL ",title)
 else:print("DISPLAY_TRANSFER_PASS ",title)
func create(fixed:bool)->Dictionary:
 var v:=SubViewport.new();v.own_world_3d=true;v.size=Vector2i(1280,720);v.scaling_3d_scale=1.;root.add_child(v)
 var env:=Environment.new();var sky:=Sky.new();var colors:=ProceduralSkyMaterial.new();colors.sky_top_color=Color(.26,.48,.72);colors.sky_horizon_color=Color(.77,.86,.90);colors.ground_horizon_color=colors.sky_horizon_color;sky.sky_material=colors;env.sky=sky;env.background_mode=Environment.BG_SKY
 var w:=WorldEnvironment.new();w.environment=env;v.add_child(w)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-54,115,0);sun.directional_shadow_max_distance=64.;sun.shadow_enabled=true;v.add_child(sun)
 var avatar:=Viewer.new();v.add_child(avatar);avatar.camera.make_current()
 var ui:=Control.new();root.add_child(ui);var light:=LIGHT.new();ui.add_child(light)
 ck(light.setup(v,ui,avatar,null,fixed),"production controller attached")
 return {"v":v,"env":env,"sun":sun,"light":light,"ui":ui}
func grade_ok(e:Environment)->bool:
 return e.tonemap_mode==Environment.TONE_MAPPER_REINHARDT and is_equal_approx(e.tonemap_exposure,1.13) and is_equal_approx(e.tonemap_white,2.)
func run():
 var d:=create(true);var e:Environment=d.env;var sun:DirectionalLight3D=d.sun;var light:Node=d.light;var dir:=sun.global_basis.z.normalized();var sky:Sky=e.sky;var mat:Material=sky.sky_material;var range:=sun.directional_shadow_max_distance;var mode:=sun.directional_shadow_mode;var opacity:=sun.shadow_opacity
 ck(grade_ok(e),"fixed 17:00 has calibrated highlight shoulder")
 ck(d.v.scaling_3d_scale==1. and d.v.size==Vector2i(1280,720),"native pixels untouched")
 ck(sun.shadow_enabled and is_equal_approx(range,64.) and absf(rad_to_deg(asin(dir.y))-24.)<.001 and dir.x<-.8,"sun and existing shadow settings unchanged")
 ck(sun.directional_shadow_blend_splits,"fixed 17:00 smooths cascade boundaries without extending range")
 ck(not e.glow_enabled and not e.ssr_enabled and not e.ssil_enabled and not e.sdfgi_enabled,"no new desktop effects or glow")
 for i in 20:light._apply_fixed_afternoon()
 ck(grade_ok(e) and e.sky==sky and sky.sky_material==mat,"idempotent fixed grade leaves IBL resource intact")
 e.tonemap_mode=Environment.TONE_MAPPER_LINEAR;e.tonemap_exposure=1.;e.tonemap_white=1.;sun.directional_shadow_blend_splits=false
 light.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
 ck(grade_ok(e) and e.sky==sky and sky.sky_material==mat and sun.directional_shadow_mode==mode and is_equal_approx(sun.shadow_opacity,opacity) and sun.directional_shadow_blend_splits,"resume restores grade without changing sky or shadow profile")
 light.set_mode(2)
 ck(light.mode==0 and sun.global_basis.z.normalized().distance_to(dir)<.00001 and grade_ok(e),"fixed session still refuses contrary night switch")
 var m:=create(false)
 ck(m.env.tonemap_mode==Environment.TONE_MAPPER_LINEAR and is_equal_approx(m.env.tonemap_exposure,1.) and is_equal_approx(m.env.tonemap_white,1.),"standalone day and clock mode retained")
 m.light.set_mode(1);m.light.set_mode(2)
 ck(m.env.tonemap_mode==Environment.TONE_MAPPER_LINEAR and m.light.mode==2,"legacy dusk/night art not regraded")
 d.v.queue_free();d.ui.queue_free();m.v.queue_free();m.ui.queue_free();await process_frame
 print("DISPLAY_TRANSFER ",checks-failures,"/",checks," native scale1.0; not handset FPS")
 quit(1 if failures else 0)
