extends SceneTree
const ART=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const BATCH=preload("res://game/yozgand/fleet/runtime/stage/urban_finish_batch.gd")
const ST=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const COND=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const ROSTER=preload("res://game/yozgand/district_fleet_roster.json")
var out=OS.get_environment("ASTRA_RT")
func _initialize():run.call_deferred()
func run():
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1100,650)
 root.scaling_3d_scale=1.0
 var scene:=Node3D.new();root.add_child(scene)
 var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color(.42,.51,.64);env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color.WHITE;env.environment.ambient_light_energy=.85;scene.add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-44,-38,0);sun.light_energy=1.1;scene.add_child(sun)
 var cam:=Camera3D.new();scene.add_child(cam);cam.near=.04;cam.fov=27.;cam.make_current()
 var row:Dictionary
 for r:Dictionary in ROSTER.data.vehicles:
  if r.model_key==ART.ASTRA:row=r;break
 for version in ["before","after"]:
  var art:=ART.new()
  if version=="before":
   # Load the exact prior GLBs via the production parser and prepopulate its
   # cache with the production batches and tread preparation, not new art.
   for n in [1,2]:
    var role:="premium_near" if n==1 else "premium_far"
    var gd:=GLTFDocument.new();var state:=GLTFState.new()
    if gd.append_from_buffer(FileAccess.get_file_as_bytes(out+"/base"+str(n)+".glb"),"res://",state)!=OK:quit(2);return
    var instance:=gd.generate_scene(state) as Node3D
    BATCH.apply(instance)
    if n==1:art._fit_astra_master_tread(instance)
    var pack:=PackedScene.new()
    if pack.pack(instance)!=OK:quit(2);return
    instance.free();art._cache[ART.ASTRA+"/"+role]=pack
  var car:=ST.new()
  if not car.init_stage(row,art,COND.new()):quit(3);return
  scene.add_child(car);car.freeze=true
  car.position.y=car.get_spawn_origin_height_m()
  for tier in [false,true]:
   car.far_visual(tier)
   cam.position=Vector3(-4.8,1.72,-6.35) if not tier else Vector3(-32,7.5,-53)
   cam.look_at(Vector3(0,.70,0))
   for _i in 4:await process_frame
   await RenderingServer.frame_post_draw
   print("ASTRA_RUNTIME ",JSON.stringify({"version":version,"tier":"far" if tier else "near","draws":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"triangles":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"scale":root.scaling_3d_scale,"device":RenderingServer.get_video_adapter_name(),"car":car.model_key}))
   root.get_texture().get_image().save_png(out+"/"+version+("-far.png" if tier else "-near.png"))
  car.free();await process_frame
 scene.free();quit()
