extends RefCounted
## Derived source meshes carry their original artist texture charts. One
## shared PBR surface per existing street-court cell, no per-prop draw loops.
const MESHES:Dictionary={
 "bench":preload("bench.res"),
 "pot":preload("pot.res"),
 "crate":preload("crate.res"),
 "box":preload("box.res")}
const LOD_BANK:JSON=preload("lod_indices.json")
const DIFF:Texture2D=preload("diff.res")
const NORMAL:Texture2D=preload("nor_gl.res")
const ARM:Texture2D=preload("arm.res")
var _mesh_cache:Dictionary={}
var _mat:=StandardMaterial3D.new()
var _p:=PackedVector3Array()
var _n:=PackedVector3Array()
var _uv:=PackedVector2Array()
var _ix:=PackedInt32Array()
var _lod_near:=PackedInt32Array()
var _lod_far:=PackedInt32Array()
var _origin:=Vector3.ZERO
var records:Array[Dictionary]=[]
func _init()->void:
 _mat.albedo_texture=DIFF
 _mat.normal_enabled=true;_mat.normal_texture=NORMAL;_mat.normal_scale=1.
 _mat.ao_enabled=true;_mat.ao_texture=ARM;_mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
 _mat.roughness_texture=ARM;_mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
 _mat.metallic=1.;_mat.metallic_texture=ARM;_mat.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_BLUE
 _mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 _mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 for k:String in MESHES:_mesh_cache[k]=MESHES[k].surface_get_arrays(0)
func begin(origin:Vector3)->void:
 _origin=origin;_p.clear();_n.clear();_uv.clear();_ix.clear();_lod_near.clear();_lod_far.clear()
func add(kind:String,pose:Transform3D,scale:Vector3)->void:
 var arr:Array=_mesh_cache[kind]
 var p:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
 var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
 var u:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
 var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
 var start:=_p.size()
 for i in p.size():
  _p.append(pose*(p[i]*scale)-_origin)
  _n.append((pose.basis*(n[i]/scale)).normalized())
 _uv.append_array(u)
 for i in ix:_ix.append(i+start)
 for i in LOD_BANK.data[kind][0]:_lod_near.append(int(i)+start)
 for i in LOD_BANK.data[kind][1]:_lod_far.append(int(i)+start)
 records.append({"kind":kind,"pose":pose,"scale":scale,"triangles":ix.size()/3})
func finish()->ArrayMesh:
 if _ix.is_empty():return null
 var st:=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 st.set_material(_mat)
 for i in _p.size():
  st.set_normal(_n[i]);st.set_uv(_uv[i]);st.add_vertex(_p[i])
 for i in _ix:st.add_index(i)
 st.generate_tangents()
 var arr:=st.commit_to_arrays()
 var mesh:=ArrayMesh.new()
 # Prebaked asset index levels retain every original vertex/UV in the
 # near mesh. Smaller source props become handfuls of pixels before LOD.
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{.045:_lod_near,.12:_lod_far},Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
 mesh.surface_set_material(0,_mat)
 return mesh
