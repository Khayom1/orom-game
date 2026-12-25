extends SceneTree
const Service=preload("res://game/yozgand/panj_service_skin.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Roster=preload("res://assets/traffic_fleet/roster.json")
const People=preload("res://game/people/roster.json")
const Seated=preload("res://game/people/seated_near.gd")
const Fit=preload("res://game/yozgand/traffic_cabin_fit.gd")
func _initialize():run.call_deferred()
func shot(path:String):
 await process_frame;await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(path)
func run():
 root.size=Vector2i(1280,720);root.scaling_3d_scale=1.0
 var scene:=Node3D.new();root.add_child(scene)
 var ambient:=WorldEnvironment.new();var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("#8c9da7");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#dbe8ef");env.ambient_light_energy=.85;ambient.environment=env;scene.add_child(ambient)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-38,-42,0);sun.light_energy=1.25;sun.shadow_enabled=true;scene.add_child(sun)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(24,24);var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#7b7570");mat.roughness=.86;plane.material=mat;ground.mesh=plane;ground.position.y=-.025;scene.add_child(ground)
 var cam:=Camera3D.new();scene.add_child(cam);cam.fov=47.;cam.make_current()
 var art:=Visual.new();var p:Dictionary=People.data.filter(func(r):return r.id=="navruz")[0]
 var output:=OS.get_environment("SEAT_CAPTURE")
 var models:Array=[{"model":"opel_astra_g"},{"model":"toyota_corolla_s_2012"}]
 for profile in Roster.data.models:
  if profile.model in ["daewoo_nexia","vaz_2107"]:models.append({"model":profile.model,"traffic_profile":profile})
 for row:Dictionary in models:
  if OS.get_environment("SEAT_CAPTURE_REP")=="1" and not row.model in ["opel_astra_g","daewoo_nexia"]:continue
  var car:=Node3D.new();scene.add_child(car)
  var skin:=Service.new();var spec:=row.duplicate();spec.merge({"label":"","driver_model":0,"driver_id":"native_capture","tint":"8b9d9f","household_driver":p})
  if not skin.mount(car,art,&"regional_native",spec) or not skin.set_detail(true):quit(1);return
  if is_instance_valid(skin.driver):skin.driver.free();skin.driver=null
  var actor:=Seated.new();car.add_child(actor);actor.setup(p,load("res://game/people/rigs/"+p.art+"_LOD1.scn") as PackedScene,false)
  actor.position=Vector3(-.341,.45,.082) if row.model=="toyota_corolla_s_2012" else Vector3(-.36,.422,.005)
  if row.has("traffic_profile"):
   var a:Array=row.traffic_profile.driver_base;actor.position=Vector3(a[0],a[1],a[2])+Vector3(0,.46,.46)
   if row.model=="daewoo_nexia":actor.position+=Vector3(0,-.045,.06)
  actor.rotation.y=PI;actor.freeze_cabin_pose()
  cam.global_position=Vector3(-4.3,.63,-.8);cam.look_at(Vector3(0,.53,0),Vector3.UP)
  await shot(output+"/"+row.model+"_old.png")
  Fit.fit_driver(car,actor.rig,row.model)
  await shot(output+"/"+row.model+"_new.png")
  cam.global_position=Vector3(-2.3,1.54,-.25);cam.look_at(Vector3(-.32,.95,0),Vector3.UP)
  await shot(output+"/"+row.model+"_close.png")
  skin.retire();car.queue_free();await process_frame
 print("NATIVE_TRAFFIC_CABIN_CAPTURE complete ",root.size," scale=",root.scaling_3d_scale)
 quit()
