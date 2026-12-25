extends SceneTree
## Verify the shared native source resource; no scripted LOD switching or
## collider is attached to the mesh. Run graphical for engine mipmap coverage.
const BANK=preload("res://assets/yozgand_real/foliage.gd")
const SHRUB=preload("res://assets/flowering_shrub/shrub.res")
const ALBEDO=preload("res://assets/flowering_shrub/leaf.webp")
const VIEWS=preload("res://assets/flowering_shrub/views.webp")
var pass_count:=0;var fails:=0
func ck(ok:bool,note:String)->void:
 if ok:pass_count+=1
 else:fails+=1;push_error(note)
func _initialize()->void:run.call_deferred()
func run()->void:
 var b:=BANK.new();b._make_meshes()
 ck(b._mat==null and b._leaf_material==null and b._near_tree_material==null and b._near_herb_material==null,"active bank does not allocate any legacy materials")
 ck(b._near[4]==SHRUB,"active species bank uses the imported real flowering shrub")
 ck(SHRUB.get_surface_count()==1 and SHRUB.surface_get_array_index_len(0)==2874*3,"one instanced surface / authored triangle budget")
 var a=SHRUB.surface_get_arrays(0);var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var u:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var k:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2];var index:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 var flower_tris:=0;var near_roots:=0;var max_radius:=0.;var sampled_uv:Dictionary={}
 for t in range(0,index.size(),3):
  var first:=index[t];var tagged:bool=k[first].x>.5
  if tagged:flower_tris+=1
  var consistent:=true
  for j in 3:
   var v:=index[t+j];var pt:=p[v]
   consistent=consistent and pt.is_finite() and (k[v].x>.5)==tagged and u[v].is_finite()
   if pt.y<.03:near_roots+=1
   max_radius=maxf(max_radius,Vector2(pt.x,pt.z).length())
   if not tagged:sampled_uv[Vector2i(u[v]*100.)]=true
  ck(consistent,"triangle attributes finite / source head or leaf consistently tagged")
 ck(flower_tris==84 and sampled_uv.size()>150,"21 spatially distinct crossed photo flower heads and real source leaf UV")
 ck(near_roots>20 and max_radius<.96 and SHRUB.get_aabb().size.y>1.,"root contacts and existing named clearance preserved")
 var mat=SHRUB.surface_get_material(0)
 ck(mat.get_shader_parameter("leaf_atlas")==ALBEDO and mat.get_shader_parameter("capture_atlas")==VIEWS,"original leaf and capture textures actually referenced")
 ck(ALBEDO.get_size()==Vector2(2048,2048) and VIEWS.get_size()==Vector2(512,768),"texture sizes")
 if DisplayServer.get_name()!="headless":
  ck(ALBEDO.get_image().has_mipmaps() and VIEWS.get_image().has_mipmaps(),"two native mipmap chains")
 var d:Dictionary=SHRUB.get("_surfaces")[0]
 var lods:Array=d.get("lods",[]);print("BAKED_LOD ",str(lods.size()))
 ck(lods.size()==4 and is_equal_approx(lods[0],.012) and is_equal_approx(lods[2],.037),"two natively serialized LOD thresholds")
 if lods.size()==4:
  ck(lods[1].size()==1673*3*2 and lods[3].size()==4*3*2,"LOD triangle totals and 16-bit index encoding")
 print("NATIVE_FLOWERING_SHRUB ",JSON.stringify({"pass":pass_count,"fail":fails,"leaf_UV_bins":sampled_uv.size(),"root_vertices_sampled":near_roots,"radius":max_radius,"head_triangles":flower_tris,"LOD":[2874,1673,4]}))
 b.free();quit(1 if fails else 0)
