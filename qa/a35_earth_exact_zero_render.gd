extends SceneTree
const TERRAIN=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const BEFORE=preload("res://qa/fixtures/a35_earth_before.gdshader")
func _initialize()->void:run.call_deferred()
func shot()->Image:
 for i in 4:
  await process_frame
  await RenderingServer.frame_post_draw
 return root.get_texture().get_image()
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(1280,720);root.scaling_3d_scale=1.;root.set_meta(&"orom_ultra",true)
 var t:Node3D=TERRAIN.instantiate();t.make_collision=false;root.add_child(t)
 await process_frame
 var meshes:=t.find_children("*","MeshInstance3D",true,false)
 if meshes.is_empty():quit(2);return
 var after:ShaderMaterial=meshes[0].get_active_material(0)
 if after==null:quit(2);return
 var before:=ShaderMaterial.new();before.shader=BEFORE
 for row:Dictionary in after.shader.get_shader_uniform_list():
  var value:Variant=after.get_shader_parameter(row.name)
  if value!=null:before.set_shader_parameter(row.name,value)
 var cam:=Camera3D.new();root.add_child(cam);cam.fov=71.;cam.current=true
 var sun:=DirectionalLight3D.new();root.add_child(sun);sun.rotation_degrees=Vector3(-45.,38.,0.);sun.shadow_enabled=true
 var bad:=0
 var output:=OS.get_environment("OROM_UHD_BENCH_DIR")
 if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
 var k:=0
 for point:Vector3 in [Vector3(0.,1.3,0.),Vector3(700.,1.3,0.),Vector3(-375.,4.5,0.),Vector3(500.,180.,100.),Vector3(560.,4.5,300.)]:
  cam.position=Vector3(point.x,t.height_local(point.x,point.z)+point.y,point.z)
  cam.rotation_degrees=Vector3(-15. if point.y<10. else -55.,-30.,0.)
  for n:MeshInstance3D in meshes:n.material_override=before
  var a:Image=await shot()
  for n:MeshInstance3D in meshes:n.material_override=after
  var b:Image=await shot()
  var aa:=a.get_data();var bb:=b.get_data();var peak:=0;var changed:=0
  if aa.size()!=bb.size():bad+=1;continue
  for i in aa.size():
   var d:=absi(int(aa[i])-int(bb[i]));peak=maxi(peak,d)
   if d>1:changed+=1
  print("EARTH_AB ",point," peak_lsb=",peak," changed_gt1=",changed)
  if not output.is_empty():
   a.save_png(output.path_join("earth-"+str(k)+"-before.png"));b.save_png(output.path_join("earth-"+str(k)+"-after.png"))
  if changed>0:bad+=1
  k+=1
 t.queue_free();await process_frame
 print("EARTH_EXACT_TOTAL ",5-bad,"/5");quit(1 if bad else 0)
