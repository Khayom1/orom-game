extends SceneTree
# Compare the production wheel with its immutable authoring LOD; unrelated parts
# are not reconstructed. Every original indexed triangle corner must match.
const ART=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const BASE="res://prototypes/astra_studio/viewer/models/Astra_lod1.glb.zst"
var fails:=0
var total:=0
func ck(ok:bool,label:String):
 total+=1
 if not ok:fails+=1;push_error(label)
func _initialize():run.call_deferred()
func run():
 var art:=ART.new()
 var near:Node3D=art._premium(ART.ASTRA,"premium_near")
 var far:Node3D=art._premium(ART.ASTRA,"premium_far")
 var doc:=GLTFDocument.new();var state:=GLTFState.new()
 var data:=FileAccess.get_file_as_bytes(BASE).decompress(3157276,FileAccess.COMPRESSION_ZSTD)
 if near==null or far==null or doc.append_from_buffer(data,"res://",state)!=OK:quit(2);return
 var old:=doc.generate_scene(state) as Node3D
 var shared:Mesh
 var max_delta:=0.0;var checked:=0
 for suffix:String in ["FL","FR","RL","RR"]:
  var a:=old.find_child("Rubber195"+suffix,true,false) as MeshInstance3D
  var b:=near.find_child("Rubber195"+suffix,true,false) as MeshInstance3D
  if a==null or b==null:ck(false,"Missing wheel");continue
  ck(a.transform.is_equal_approx(b.transform),"authored wheel transform")
  ck(b.mesh.get_surface_count()==1 and a.mesh.get_surface_count()==1,"one draw surface")
  if shared==null:shared=b.mesh
  ck(shared==b.mesh,"four wheel instances share a single mesh")
  var mat:=b.mesh.surface_get_material(0) as StandardMaterial3D
  ck(mat!=null and mat.resource_name=="Astra 195-60R15 master tread","only near master tread")
  if mat==null:continue
  ck(mat.normal_enabled and mat.normal_texture!=null and mat.albedo_texture!=null,"baked normal and albedo")
  ck(mat.texture_repeat and mat.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,"repeat and mip filtering")
  if suffix=="FL":
   print("ASTRA_SAMPLER repeat=",mat.texture_repeat," filter=",mat.texture_filter," normal=",mat.normal_texture.get_size()," mipmap=",mat.normal_texture.get_image().has_mipmaps())
   ck(mat.normal_texture.get_image().has_mipmaps() and mat.albedo_texture.get_image().has_mipmaps(),"both mobile textures have mip chains")
  var oa:=a.mesh.surface_get_arrays(0);var na:=b.mesh.surface_get_arrays(0)
  var oi:PackedInt32Array=oa[Mesh.ARRAY_INDEX];var ni:PackedInt32Array=na[Mesh.ARRAY_INDEX]
  ck(oi.size()==3045 and ni.size()==oi.size(),"1015 triangles, no geometry cost")
  ck(na[Mesh.ARRAY_TEX_UV]!=null and na[Mesh.ARRAY_TANGENT]!=null,"tread coordinates and tangents exist")
  for i in mini(oi.size(),ni.size()):
   var v:Vector3=oa[Mesh.ARRAY_VERTEX][oi[i]]
   max_delta=maxf(max_delta,v.distance_to(na[Mesh.ARRAY_VERTEX][ni[i]]));checked+=1
 ck(max_delta<.00002,"no physical or visible envelope change")
 ck(near.find_child("DoorRL",true,false)!=null and near.find_child("InstrumentCluster",true,false)!=null,"doors and instrument rig preserved")
 ck(far.find_child("Rubber195FL",true,false)==null,"distant whole-car LOD unchanged")
 print("ASTRA_MASTER_TREAD ",total-fails,"/",total," corners=",checked," max_delta_m=",max_delta)
 for n in [near,far,old]:n.free()
 quit(0 if fails==0 else 1)
