extends SceneTree
## Actual main-scene views, explicitly staged inspection locations.
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
func _initialize() -> void:run.call_deferred()
func frames(count:int) -> void:
 for i in count:await process_frame;await RenderingServer.frame_post_draw
func check(label:String,passed:bool,detail:Variant="") -> void:
 checks.append({"test":label,"passed":passed,"detail":detail});print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func place(at:Vector3,eye:Vector3,target:Vector3) -> bool:
 game.player.set_physics_process(false);game.player.position=at;game.player.reset_motion();game._update_rural_observers()
 lens.global_position=eye;lens.look_at(target);lens.make_current()
 var until:=Time.get_ticks_msec()+30000
 while not game.world_stream.is_area_ready(at,10) and Time.get_ticks_msec()<until:await frames(1)
 if not game.world_stream.is_area_ready(at,10):return false
 game.player.position.y=Layout.height(at.x,at.z)+.05;game.player.set_physics_process(true);game.player.enabled=true
 await frames(12);return true
func capture(id:String) -> void:
 await frames(2)
 var photo:=root.get_texture().get_image()
 check("actual native view saved: "+id,photo!=null and not photo.is_empty() and photo.save_png("res://build/rural-water-"+id+".png")==OK)
func run() -> void:
 if DisplayServer.get_name()=="headless":push_error("Water capture requires real rendering");quit(2);return
 root.size=Vector2i(1280,720);game=Scene.instantiate();game.inspection=true;root.add_child(game)
 game.settings.adaptive=false;game.settings.quality=1;game._apply_settings();game.controls.hud_visible=false;game.frame_sampling_active=false
 game.climate.elapsed_seconds=(15.8-game.Climate.START_HOUR)*60;game._update_climate(0)
 lens=Camera3D.new();lens.fov=61;lens.far=850;game.add_child(lens)
 var creek:=Vector3(420,84.08,1472.5)
 var ready:=await place(creek,Vector3(425,87.5,1477),Vector3(419,84.5,1470))
 check("rendered player stands in actual elevated creek collision",ready and game.player.is_on_floor() and game.player.in_water,{"feet":game.player.position,"water":game.player.water_level})
 var stone:RigidBody3D=game.stones.get_child(0);stone.pick_up();stone.release(Transform3D(Basis.IDENTITY,Vector3(420,84.8,1472.5)),Vector3(-.6,-.6,-8))
 var until:=Time.get_ticks_msec()+8000
 while stone.skips==0 and not stone.submerged and Time.get_ticks_msec()<until:await frames(1)
 check("rendered water responds to a physical stone release",stone.skips>0 and game.ripple_count>0,{"skips":stone.skips,"ripples":game.ripple_count})
 await capture("creek")
 ready=await place(Layout.BRIDGES[1].center+Vector3(8,0,0),Vector3(-65,23,393),Layout.BRIDGES[1].center+Vector3.DOWN*1.0)
 game.player.visible=false
 check("lower crossing is rendered from the real streamed world",ready and game.rural_world.get_node_or_null("Bridge_lower")!=null)
 await capture("lower-bridge")
 ready=await place(Vector3(238,.2,-8),Vector3(249,4.0,5),Vector3(234,0,-24))
 check("stream mouth opens continuously into the actual existing lake",ready and Layout.water_height(234,-24)==0 and Layout.height(234,-24)<-.25)
 await capture("mouth")
 var ok:=checks.all(func(row):return row.passed)
 var file:=FileAccess.open("res://build/rural-water-render.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":ok,"checks":checks,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Actual main scene; staged camera cuts, physical water/stone; no physical Android or audio-quality claim"},"\t"));file.close()
 game.queue_free();await frames(14);print("OROM_RURAL_WATER_RENDER_"+("OK" if ok else "FAIL"));quit(0 if ok else 1)
