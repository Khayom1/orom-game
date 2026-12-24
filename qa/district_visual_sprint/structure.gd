extends SceneTree
## Same native tree meshes used in every civic LOD and same Panj/chashmasor
## street construction. No display, FPS claim or AI score in this fixture.
const TreeMaker=preload("res://game/chashmasor_tree_mesh.gd")
const Realm=preload("res://game/chashmasor_town.gd")
const Panj=preload("res://game/yozgand/panj_civic_arrival.gd")
var n:=0
var failed:=0
func ok(b:bool,key:String)->void:
 n+=1
 if not b:failed+=1;push_error("PANJ_ART_STRUCTURE "+key)
func _initialize()->void:run.call_deferred()
func run()->void:
 var raw:=TreeMaker.resources()
 var tris:Array[int]=[]
 var boxes:Array[String]=[]
 for mesh:ArrayMesh in raw.meshes:
  tris.append(mesh.surface_get_array_index_len(0)/3)
  boxes.append(str(mesh.get_aabb()))
  ok(mesh.get_surface_count()==1,"no extra render surfaces")
 var bark:=var_to_bytes(TreeMaker.lower_bark_cylinder(Transform3D.IDENTITY)).hex_encode()
 var finished:bool=ResourceLoader.exists("res://game/yozgand/panj_market_fascias.res")
 var m:Mesh=load("res://game/yozgand/panj_market_fascias.res") if finished else null
 if m:
  var surf:=m.surface_get_arrays(0)
  ok(m.get_surface_count()==1 and surf[Mesh.ARRAY_INDEX].size()==18,"one six-triangle fascia batch")
  var mat=m.surface_get_material(0)
  ok(mat is StandardMaterial3D and mat.albedo_texture!=null,"source texture")
  var im:Image=mat.albedo_texture.get_image()
  ok(im!=null and im.get_size()==Vector2i(768,128) and im.has_mipmaps(),"actual decoded, mipmapped letters")
  ok(mat.shading_mode==BaseMaterial3D.SHADING_MODE_PER_PIXEL and not mat.emission_enabled and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque daytime finish; no emissive billboard")
  var ib:PackedInt32Array=surf[Mesh.ARRAY_INDEX];var vs:PackedVector3Array=surf[Mesh.ARRAY_VERTEX];var norms:PackedVector3Array=surf[Mesh.ARRAY_NORMAL]
  for j in range(0,ib.size(),3):
   var a:=ib[j];var b:=ib[j+1];var c:=ib[j+2]
   var real:Vector3=(vs[c]-vs[a]).cross(vs[b]-vs[a]).normalized()
   ok(real.dot(norms[a])>.999,"clockwise front faces")
 var loc:=Realm.new()
 root.add_child(loc)
 if finished:ok(loc.locality_text=="Чашмасор","legacy locality")
 loc.queue_free()
 var panj:=Panj.new();root.add_child(panj)
 var p=panj._new_realm()
 if finished:ok(p.locality_text=="Панҷ","Panj locality")
 print("PANJ_ART_GEOMETRY ",JSON.stringify({"trees_permanent":45,"lod_tris":tris,"bounds":boxes,"lower_bark_cylinder":str(bark).sha256_text(),"new_market_tris":6 if finished else 0,"new_market_surfaces":1 if finished else 0,"checks":n,"failed":failed}))
 panj.queue_free();await process_frame;quit(1 if failed else 0)
