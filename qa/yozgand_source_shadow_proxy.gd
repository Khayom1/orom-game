extends SceneTree
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const SHADOW=preload("res://assets/yozgand_real/anatomical_trees/shadow_bank.gd")
const BASE="res://assets/yozgand_real/anatomical_trees/"
var tests:=0
var failed:=0
func check(okay:bool,description:String):
 tests+=1
 if not okay:failed+=1;push_error(description)
func _initialize():run.call_deferred()
func run():
 var view:=SubViewport.new();root.add_child(view)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-24,-82,0);sun.shadow_enabled=true;view.add_child(sun)
 for name:String in SHADOW.NAMES:
  var k:int=SHADOW.NAMES.find(name)
  var high:=load(BASE+name+"_near.res") as ArrayMesh
  var native:=Transform3D(Basis(Vector3.UP,6.08).scaled_local(Vector3(.95,.9025,.95)),Vector3.ZERO)
  var sloped:=Transform3D((Basis(Vector3.UP,1.2)*Basis(Vector3.RIGHT,.10)).scaled_local(Vector3(.97,1.06,.91)),Vector3.ZERO)
  for pose:Transform3D in [native,sloped]:
   var data:=SHADOW.proxy_for(high,pose,sun)
   check(not data.is_empty(),name+" supported source")
   if not data.is_empty():
    var mesh:ArrayMesh=data.mesh
    var mask:Texture2D=load(SHADOW.MASKS[k])
    var actual:Rect2i=Rect2i(Vector2i.ZERO,mask.get_size())
    check(mesh.get_surface_count()==2 and mesh.surface_get_array_index_len(0)==1204*3 and mesh.surface_get_array_len(1)==6*3,name+" exact real trunk + projected triangles")
    check(actual.size==Vector2i(3072,1728) and mask.get_image().get_format()==Image.FORMAT_L8 and mask.get_image().has_mipmaps(),name+" packed true source full mask")
    check(data.bounds.has_point(SHADOW.CENTERS[k]),name+" conservative center")
  sun.rotation_degrees=Vector3(-50,-82,0)
  check(SHADOW.proxy_for(high,native,sun).is_empty(),name+" unverified time fallback")
  sun.rotation_degrees=Vector3(-24,-82,0)
  check(SHADOW.proxy_for(high,Transform3D(Basis(Vector3.BACK,1.),Vector3.ZERO),sun).is_empty(),name+" unsupported local elevation fallback")
  check(SHADOW.proxy_for(high,native,null).is_empty(),name+" missing sun fallback")
 var batch:=MultiMeshInstance3D.new();var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
 mm.mesh=ART.medium(2);mm.instance_count=1;mm.set_instance_transform(0,Transform3D.IDENTITY);mm.set_instance_color(0,Color.WHITE)
 batch.multimesh=mm;batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON;view.add_child(batch)
 var poses:Array[Transform3D]=[Transform3D.IDENTITY]
 ART.register_close(batch,2,poses,PackedColorArray([Color.WHITE]))
 await process_frame;await process_frame
 var manager:Node3D=view.get_meta(&"orom_tree_close_detail");manager.set_process(false);manager.update_at(Vector3(0,1.6,0))
 check(manager.diagnostics().active==1,"actual close manager promoted")
 var high_slot:=manager.get_child(0) as MultiMeshInstance3D
 var proxy:=high_slot.get_node_or_null("SourceTreeShadow") as MeshInstance3D
 check(is_instance_valid(proxy),"source proxy actual child")
 if is_instance_valid(proxy):
  check(high_slot.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and proxy.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and proxy.visible,"proxy only shadows, high actual artwork remains visible")
  check(high_slot.multimesh.mesh==ART.high(2) and proxy.global_transform==high_slot.global_transform,"high art and actual authored pose unchanged")
  sun.rotation_degrees=Vector3(-36,-82,0);manager._update_shadows()
  check(not proxy.visible and high_slot.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"fallback actual source shadow restored")
  sun.rotation_degrees=Vector3(-24,-82,0);manager._update_shadows()
  check(proxy.visible and high_slot.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"fixed sun again shadows only")
  var other:=DirectionalLight3D.new();other.shadow_enabled=true;view.add_child(other);manager._update_shadows()
  check(not proxy.visible and high_slot.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"second shadow light falls back")
  other.queue_free();await process_frame
  manager._update_shadows()
  check(proxy.visible,"proxy restored when secondary light removed")
 manager.update_at(Vector3(100,1.6,100));await process_frame
 check(manager.diagnostics().active==0 ,"close slot removed on leave")
 print("SOURCE_TREE_SHADOWS ",tests-failed,"/",tests)
 view.queue_free();await process_frame;quit(0 if failed==0 else 1)
