extends SceneTree
## Actual full-scene clear-air correction with retained weather/light control.
const Scene=preload("res://game/main.tscn")
const Previous=preload("res://qa/fixtures/atmosphere_bdcf3b.gd")
const Climate=preload("res://game/climate.gd")
const SOURCES:=["game/atmosphere.gd","qa/fixtures/atmosphere_bdcf3b.gd","game/world_stream.gd","game/shore.gd","game/village_layout.gd","game/rural_layout.gd","shaders/rural_terrain.gdshader","shaders/terrain.gdshader","shaders/lake_sky.gdshaderinc","shaders/panorama.gdshader","shaders/water.gdshader","qa/coast_haze_capture.gd"]
var game:Node3D
var lens:Camera3D
var old:Node3D
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var files:Array[String]=[]
var source_before:Dictionary={}
var started:=0
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
 checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count:int)->void:
 for i in count:await process_frame;await RenderingServer.frame_post_draw
func source_hashes()->Dictionary:
 var result:Dictionary={}
 for file in SOURCES:result[file]=FileAccess.get_sha256("res://"+file)
 return result
func photo(label:String)->Image:
 await frames(12)
 var row:={"label":label,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),"fog_color":str(game.world_environment.environment.fog_light_color),"fog_density":game.world_environment.environment.fog_density}
 var image:=root.get_texture().get_image()
 var name:="res://build/coast-haze-"+label+".png"
 image.save_png(name);files.append(name);samples.append(row)
 print("HAZE_FRAME ",JSON.stringify(row));return image
func difference(a:Image,b:Image)->Dictionary:
 var first:=a.get_data();var second:=b.get_data();var maximum:=0;var changed:=0;var sum:=0.0
 for i in first.size():
  var d:=absi(int(first[i])-int(second[i]));maximum=maxi(maximum,d);sum+=d
  if d>0:changed+=1
 return {"maximum_channel_delta":maximum,"mean_channel_delta":sum/first.size(),"changed_channels":changed}
func optical()->Dictionary:
 var env:Environment=game.world_environment.environment
 return {"density":env.fog_density,"height":env.fog_height,"height_density":env.fog_height_density,"mode":env.fog_mode,"aerial":env.fog_aerial_perspective,"sun":game.sun.light_energy,"sun_color":str(game.sun.light_color),"sun_transform":str(game.sun.global_transform),"exposure":env.tonemap_exposure,"ambient_energy":env.ambient_light_energy,"ambient_color":str(env.ambient_light_color),"reflection_source":env.reflected_light_source}
func apply(state:Dictionary,current:bool)->void:
 old.visible=not current;game.atmosphere.visible=current
 if current:game.atmosphere.apply(state,lens.global_position,0.0,false)
 else:old.apply(state,lens.global_position,0.0,false)
func run()->void:
 started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
 check("actual Mobile renderer required",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
 if not checks[-1].passed:quit(1);return
 source_before=source_hashes()
 game=Scene.instantiate();game.inspection=true;root.add_child(game)
 game.frame_sampling_active=false;game.controls.hud_visible=false
 game.climate.elapsed_seconds=(8.5-Climate.START_HOUR)*60;game.clock_seconds=8.5*60;game._update_climate(0)
 game.player.position=Vector3(-1.237796,-1.402327,-10.9451)
 game.player.set_physics_process(false);game.player.visible=false
 game._update_rural_observers()
 lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=640;game.add_child(lens)
 lens.position=Vector3(-1.237796,.249066,-10.9451);lens.rotation=Vector3(-.12,PI*.5,0);lens.make_current()
 RenderingServer.set_render_loop_enabled(false)
 var deadline:=Time.get_ticks_msec()+45000
 while Time.get_ticks_msec()<deadline:
  var state:Dictionary=game.world_stream.diagnostics()
  if state.backdrop_ready and not state.worker_active and not state.finalizing and state.queued_cells==0:break
  await process_frame
 var ready:Dictionary=game.world_stream.diagnostics()
 check("actual streamed terrain finished before comparison",ready.backdrop_ready and not ready.worker_active and not ready.finalizing and ready.queued_cells==0)
 game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0
 old=Previous.new();game.add_child(old)
 old.setup(game.world_environment.environment,game.sun,game.sky_material,game.water_material,game.terrain_material)
 old.drift=game.atmosphere.drift;old.drops_clock=game.atmosphere.drops_clock
 RenderingServer.set_render_loop_enabled(true)
 for row in [{"name":"far-day","hour":8.5,"coast":false},{"name":"coast-day","hour":8.5,"coast":true},{"name":"rain","hour":12.5,"coast":true},{"name":"fog","hour":53.5,"coast":true},{"name":"night","hour":23.0,"coast":false}]:
  if row.coast:
   lens.position=Vector3(4,2.2,9);lens.look_at(Vector3(-80,8,18))
  else:
   lens.position=Vector3(-1.237796,.249066,-10.9451);lens.rotation=Vector3(-.12,PI*.5,0)
  var state:=Climate.sample(row.hour)
  game.climate.elapsed_seconds=(row.hour-Climate.START_HOUR)*60;game.clock_seconds=row.hour*60;game._update_climate(0)
  old.drift=game.atmosphere.drift;old.drops_clock=game.atmosphere.drops_clock
  apply(state,false);var before_optical:=optical();var before:=await photo(row.name+"-before")
  apply(state,true);var after_optical:=optical();var after:=await photo(row.name+"-after")
  var delta:=difference(before,after)
  var a:Dictionary=samples[-2];var b:Dictionary=samples[-1]
  check(row.name+" retains sun ambient exposure fog density and camera optics",before_optical==after_optical)
  check(row.name+" adds no draw primitive texture or buffer resource",a.draw_calls==b.draw_calls and a.primitives==b.primitives and a.texture_bytes==b.texture_bytes and a.buffer_bytes==b.buffer_bytes,{"before":a,"after":b})
  if row.name in ["rain","fog","night"]:
   check(row.name+" actual rendered visibility is unchanged",int(delta.maximum_channel_delta)<=1,delta)
  else:check(row.name+" actual clear-haze image changes",float(delta.mean_channel_delta)>.05,delta)
 check("all eleven relevant source files unchanged through capture",source_before==source_hashes())
 var passed:=checks.all(func(row):return row.passed)
 var result:={"passed":passed,"checks":checks,"samples":samples,"files":files,"source_hashes":source_before,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Actual matched full scene. Only retained/current atmospheric tint differs. Fixed image capture is not a real-time FPS benchmark; software renderer is not Galaxy A35.","elapsed_seconds":(Time.get_ticks_msec()-started)/1000.0}
 FileAccess.open("res://build/coast-haze-render.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
 Engine.time_scale=1;game.queue_free()
 for i in 10:await physics_frame
 print("OROM_COAST_HAZE_RENDER_OK" if passed else "OROM_COAST_HAZE_RENDER_FAILED");quit(0 if passed else 1)
