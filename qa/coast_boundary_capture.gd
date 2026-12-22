extends SceneTree
## Matched actual Mobile frames isolate streamed-coast geometry/material only.
const Scene=preload("res://game/main.tscn")
const BeforeStream=preload("res://qa/fixtures/world_stream_bdcf3b.gd")
const BeforeShader=preload("res://qa/fixtures/rural_terrain_bdcf3b.gdshader")
const Rural=preload("res://game/rural_layout.gd")
var game:Node3D
var lens:Camera3D
var pairs:Array[Dictionary]=[]
var checks:Array[Dictionary]=[]
var files:Array[String]=[]
var began:=0
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
 checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(count:int)->void:
 for i in count:await process_frame;await RenderingServer.frame_post_draw
func take(label:String)->void:
 await frames(5)
 var name:="res://build/coast-boundary-"+label+".png"
 var frame:=root.get_texture().get_image()
 check("actual rendered "+label,not frame.is_empty() and frame.get_size()==Vector2i(1280,720))
 frame.save_png(name);files.append(name)
func old_mesh(rect:Rect2,lod:int,backdrop:bool)->ArrayMesh:
 var data:Dictionary=BeforeStream.MeshBuilder.build({"cell":Vector2i(-1,-1),"rect":rect,"lod":lod,"physics":false,"visible":true,"backdrop":backdrop,"serial":1,"height":Rural.height})
 var result:=ArrayMesh.new();result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays)
 return result
func add_pair(node:MeshInstance3D,rect:Rect2,lod:int,backdrop:bool)->void:
 var old:ShaderMaterial=node.material_override.duplicate()
 old.shader=BeforeShader
 pairs.append({"node":node,"after":node.mesh,"before":old_mesh(rect,lod,backdrop),"material_after":node.material_override,"material_before":old})
func select(after:bool)->void:
 for pair in pairs:
  pair.node.mesh=pair.after if after else pair.before
  pair.node.material_override=pair.material_after if after else pair.material_before
func run()->void:
 began=Time.get_ticks_msec();root.size=Vector2i(1280,720)
 check("actual Mobile renderer required",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
 if not checks[-1].passed:quit(1);return
 game=Scene.instantiate();game.inspection=true;root.add_child(game)
 game.frame_sampling_active=false;game.controls.hud_visible=false
 game.climate.elapsed_seconds=(8.5-game.Climate.START_HOUR)*60;game.clock_seconds=8.5*60;game._update_climate(0)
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
 check("same actual world waits for completed visible terrain",ready.backdrop_ready and not ready.worker_active and not ready.finalizing and ready.queued_cells==0,ready)
 game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0
 for key:Vector2i in game.world_stream._cells:
  var item:Dictionary=game.world_stream._cells[key]
  if item.visual.visible:add_pair(item.visual,game.world_stream._cell_rect(key),int(item.lod),false)
 add_pair(game.world_stream._backdrop.get_child(0),Rural.BOUNDS,3,true)
 check("actual detail and single horizon have matched baseline resources",pairs.size()>40,pairs.size())
 var eye:=lens.global_transform
 var light:float=game.sun.light_energy
 var fog:bool=game.world_environment.environment.fog_enabled
 RenderingServer.set_render_loop_enabled(true)
 select(false);await take("water-before")
 select(true);await take("water-after")
 check("camera light and fog remain equal in product pair",lens.global_transform==eye and game.sun.light_energy==light and game.world_environment.environment.fog_enabled==fog)
 # A separately labelled diagnostic distinguishes actual geometry/albedo from
 # atmosphere. It is never accepted as the product correction.
 game.world_environment.environment.fog_enabled=false
 await take("water-no-fog-diagnostic")
 game.world_environment.environment.fog_enabled=fog
 var passed:=checks.all(func(row):return row.passed)
 var report:={"passed":passed,"checks":checks,"files":files,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Matched actual full scene, fixed water eye and lighting. Before swaps only exact bdcf3b stream-builder arrays and shader. No-fog image is diagnostic only, not a product fix. No timing/FPS inference.","elapsed_seconds":(Time.get_ticks_msec()-began)/1000.0}
 FileAccess.open("res://build/coast-boundary-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 pairs.clear();Engine.time_scale=1;game.queue_free()
 for i in 10:await physics_frame
 print("OROM_COAST_BOUNDARY_RENDER_OK" if passed else "OROM_COAST_BOUNDARY_RENDER_FAILED");quit(0 if passed else 1)
