extends SceneTree
const TERRAIN=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const BEFORE=preload("res://qa/fixtures/a35_earth_before.gdshader")
const REQUIRED=["ground_contacts","dirt_study","macro_image","detail_image","garden_cover","lane_contact","settlement_cover","frontage_walks","soil_gravel_scan"]
func _initialize()->void:run.call_deferred()
func shot()->Image:
 for i in 8:
  await process_frame
  await RenderingServer.frame_post_draw
 return root.get_texture().get_image()
func uniforms(s:Shader)->Array[String]:
 var out:Array[String]=[]
 for row:Dictionary in s.get_shader_uniform_list():
  out.append(String(row.name).trim_prefix("shader_parameter/"))
 return out
func mat_clone(a:ShaderMaterial,shader:Shader)->ShaderMaterial:
 var names:=uniforms(shader)
 var b:=ShaderMaterial.new();b.shader=shader
 for key:String in names:
  var v:Variant=a.get_shader_parameter(key)
  if v!=null:b.set_shader_parameter(key,v)
  if b.get_shader_parameter(key)!=v:
   push_error("uniform mismatch: "+key);return null
 for key:String in REQUIRED:
  if key not in names or not (a.get_shader_parameter(key) is Texture2D) or b.get_shader_parameter(key)!=a.get_shader_parameter(key):
   push_error("required real bound texture mismatch: "+key);return null
 if b.get_shader_parameter("soil_gravel_ready")!=true:
  push_error("unbound soil scan");return null
 if a.get_shader_parameter("ultra_planted")==true:
  for key:String in ["planted_beds","plant_relief"]:
   if not (b.get_shader_parameter(key) is Texture2D):push_error("unbound Ultra planting");return null
 return b
func apply_materials(meshes:Array,materials:Array)->void:
 for i in meshes.size():meshes[i].material_override=materials[i]
func compare(a:Image,b:Image,label:String,output:String)->bool:
 if a==null or b==null or a.get_size()!=b.get_size() or a.get_format()!=b.get_format() or a.get_format() not in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8]:
  printerr("EARTH_BAD_FORMAT ",label);return false
 var aa:=a.get_data();var bb:=b.get_data();var peak:=0;var changed:=0
 if aa.size()!=bb.size():return false
 for i in aa.size():
  var d:=absi(int(aa[i])-int(bb[i]));peak=maxi(peak,d)
  if d>1:changed+=1
 print("EARTH_COMPARE ",label," peak_lsb=",peak," changed_gt1=",changed)
 if not output.is_empty():
  a.save_png(output.path_join(label+"-a.png"));b.save_png(output.path_join(label+"-b.png"))
 return changed==0
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 root.size=Vector2i(1280,720);root.scaling_3d_scale=1.;root.set_meta(&"orom_ultra",true)
 var t:Node3D=TERRAIN.instantiate();t.make_collision=false;root.add_child(t)
 await process_frame
 var meshes:=t.find_children("*","MeshInstance3D",true,false)
 if meshes.size()!=16:push_error("Expected original sixteen terrain chunks");quit(2);return
 var afters:Array=[];var befores:Array=[];var controls:Array=[]
 var map_a:Dictionary={};var map_b:Dictionary={}
 var garden_disabled:=0
 var all_true:Array=[];var all_false:Array=[]
 var map_true:Dictionary={};var map_false:Dictionary={}
 var candidate_variants:=false
 for n:MeshInstance3D in meshes:
  var a:=n.get_active_material(0) as ShaderMaterial
  if a==null:quit(2);return
  var key:=a.get_instance_id()
  if not map_a.has(key):
   map_a[key]=mat_clone(a,BEFORE)
   map_b[key]=mat_clone(a,BEFORE)
   if map_a[key]==null or map_b[key]==null:quit(2);return
   if "garden_enabled" in uniforms(a.shader):
    candidate_variants=true
    map_true[key]=mat_clone(a,a.shader);map_false[key]=mat_clone(a,a.shader)
    if map_true[key]==null or map_false[key]==null:quit(2);return
    map_true[key].set_shader_parameter("garden_enabled",true)
    map_false[key].set_shader_parameter("garden_enabled",false)
  if candidate_variants:
   var bounds:=n.mesh.get_aabb()
   var end:=bounds.end
   var outside:=end.x< -360. or bounds.position.x>560. or end.z< -505. or bounds.position.z>415.
   if a.get_shader_parameter("garden_enabled")!=(not outside):push_error("wrong chunk garden flag: "+n.name);quit(2);return
   all_true.append(map_true[key]);all_false.append(map_false[key])
  afters.append(a);befores.append(map_a[key]);controls.append(map_b[key])
  if a.get_shader_parameter("garden_enabled")==false:garden_disabled+=1
 print("EARTH_BINDINGS ",meshes.size()," chunks; ",map_a.size()," candidate materials; garden disabled=",garden_disabled)
 if not candidate_variants or garden_disabled!=7 or map_a.size()!=2:push_error("candidate must have 7 outside and 9 full chunks");quit(2);return
 var cam:=Camera3D.new();root.add_child(cam);cam.fov=71.;cam.current=true
 var sun:=DirectionalLight3D.new();root.add_child(sun);sun.rotation_degrees=Vector3(-45.,38.,0.);sun.shadow_enabled=true
 var bad:=0;var controls_bad:=0;var all_true_bad:=0
 var output:=OS.get_environment("OROM_UHD_BENCH_DIR")
 if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
 var points:Array[Vector3]=[Vector3(0.,1.3,0.),Vector3(700.,1.3,0.),Vector3(-375.,4.5,0.),Vector3(500.,180.,100.),Vector3(560.,4.5,300.),Vector3(-480.,4.5,-120.),Vector3(0.,8.,480.)]
 for k in points.size():
  var point:=points[k];var tag:="earth-"+str(k)
  cam.position=Vector3(point.x,t.height_local(point.x,point.z)+point.y,point.z)
  cam.rotation_degrees=Vector3(-15. if point.y<10. else -55.,-30.,0.)
  apply_materials(meshes,befores);var a:Image=await shot();var aa:Image=await shot()
  apply_materials(meshes,controls);var clone:Image=await shot()
  apply_materials(meshes,all_true);var full:Image=await shot()
  apply_materials(meshes,afters);var b:Image=await shot()
  apply_materials(meshes,befores);var tail:Image=await shot()
  var stable:=compare(a,aa,tag+"-same-AA","")
  var copied:=compare(a,clone,tag+"-clone-AA","")
  var bracket:=compare(a,tail,tag+"-return-AA","")
  var equivalent:=compare(a,b,tag+"-candidate-AB",output)
  if not stable or not copied or not bracket:controls_bad+=1
  if not equivalent:bad+=1
  if not compare(a,full,tag+"-all-true-AB",output):all_true_bad+=1
 # Positive efficacy control on a measured nonzero garden atlas patch.
 cam.position=Vector3(-138.,t.height_local(-138.,-109.)+18.,-109.)
 cam.rotation_degrees=Vector3(-90.,0.,0.)
 apply_materials(meshes,all_true);var on:Image=await shot()
 apply_materials(meshes,all_false);var off:Image=await shot()
 var differs:=not compare(on,off,"earth-garden-positive-control",output)
 print("EARTH_GARDEN_POSITIVE ",differs)
 print("EARTH_AA_TOTAL ",points.size()-controls_bad,"/",points.size())
 print("EARTH_ALL_TRUE_TOTAL ",points.size()-all_true_bad,"/",points.size())
 print("EARTH_EXACT_TOTAL ",points.size()-bad,"/",points.size())
 t.queue_free();await process_frame;quit(1 if bad or controls_bad or all_true_bad or not differs else 0)
