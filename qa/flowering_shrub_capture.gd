extends SceneTree
## Matched old/new photographs of registered clumps in the streamed map. A
## mounted inspection camera, not a fake growth/placement or phone FPS test.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const BANK=preload("res://assets/yozgand_real/foliage.gd")
var dir:=OS.get_environment("SHRUB_PROOF")
var lens:Camera3D
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
 for i in n:await process_frame;await RenderingServer.frame_post_draw
func shot(id:String)->void:
 await frames(3);var im:=root.get_texture().get_image();var err:=im.save_png(dir+"/"+id+".png")
 print("PHOTO ",id," ",im.get_size()," ",err," visible triangles ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)," draws ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
func run()->void:
 if DisplayServer.get_name()=="headless" or dir.is_empty():quit(2);return
 root.size=Vector2i(960,600);root.scaling_3d_scale=1.
 var w:=AREA.instantiate() as Node3D;root.add_child(w)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.55,.70,.83)
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color(.85,.9,1.);env.ambient_light_energy=.52
 root.world_3d.environment=env
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-26,-53,0);sun.light_color=Color(1.,.88,.70);sun.light_energy=1.05;sun.shadow_enabled=true;w.add_child(sun)
 var r:Node3D=w.corridor;var where:Vector3=r.point_at(1424.16)
 w.set_visit_focus(where);await physics_frame;await physics_frame
 lens=Camera3D.new();w.add_child(lens);lens.fov=54.;lens.far=650.;lens.make_current()
 var list:Array[MultiMeshInstance3D]=[];var nearest:=INF;var target:=Vector3.ZERO;var pose:=Transform3D.IDENTITY
 for road:Node3D in r.roads.values():
  if not is_instance_valid(road):continue
  for node:Node in road.get_children():
   if not node is MultiMeshInstance3D or not String(node.name).begins_with("Meadow_"):continue
   if not String(node.name).ends_with("_1"):continue
   list.append(node);var authored:Array=node.get_meta("VerifiedMeadowPoses")
   for row:Array in authored:
    var t:Transform3D=row[0];var p:Vector3=node.global_transform*t.origin;var dist:=p.distance_to(where)
    if dist<nearest:nearest=dist;target=p;pose=t
 if list.is_empty():push_error("No streamed shrub batches for requested camera");quit(2);return
 var bank:=BANK.new();bank._make_meshes();var old:Mesh=bank._tree(4,false);var now:Mesh=bank._near[4]
 var heading:=Vector3(where.x-target.x,0.,where.z-target.z).normalized()
 print("STATION shrub=",target," scale=",pose.basis.x.length()," focus=",where," batches=",list.size())
 for d:float in [2.1,7.0]:
  lens.global_position=target+heading*d+Vector3.UP*(.74 if d<3. else 1.65);lens.look_at(target+Vector3.UP*(.38 if d<3. else .45))
  for before:bool in [true,false]:
   for mesh in list:mesh.multimesh.mesh=old if before else now
   await shot("shrub_%s_%s"%["near" if d<3. else "verge","before" if before else "after"])
 bank.free();w.queue_free();await frames(2);quit()
