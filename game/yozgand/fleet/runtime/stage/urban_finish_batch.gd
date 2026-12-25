extends RefCounted
## Batch only opaque, constant-colour metal/roughness surfaces inside an intact rigid
## pivot of the original verified vehicle asset. Textures, glass, paint, lamps
## and special cabin/scripted surfaces stay authored. No transforms, moving parts,
## indices, normals, original AABBs or collision are simplified.
# The approved constants/material/rig audit applies only to these verified authored GLBs.
# On asset reauthoring the original renderer is used until the new car is revalidated.
const VERIFIED = {
 "b4fdd40fc6ba9e073fad9d2336fd1640e54a022477100a5b5c4a75730b05c235":true,
 "ff1259382111d113de0eef531fb97ff651ab5e9711c59bb0c80833fe0457e962":true,
 "685e69c61de6c422607a79db6fab29a5e963dc7e54fa25d3178296e717f676e4":true,
 "8e186f4114055ac77d066025fddd71c742dd04e443cb3dd77ef944f66188f665":true,
}
const SURFACE=preload("./urban_finish_batch.gdshader")
const SPECIAL=["Enamel","Dipped","Stop","EXT | Optical reflector","EXT | Ruby lens","EXT | Textured black bumper polymer","EXT | Magnetic gray metallic clearcoat","Cabin · upper","Cabin · leather","Cockpit Grained vinyl","Cockpit Leather"]
static func _eligible(m:StandardMaterial3D)->bool:
 if m==null or m.resource_name in SPECIAL or m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or m.cull_mode!=BaseMaterial3D.CULL_DISABLED or m.shading_mode!=BaseMaterial3D.SHADING_MODE_PER_PIXEL or m.vertex_color_use_as_albedo or m.next_pass!=null or m.render_priority!=0:return false
 for i in BaseMaterial3D.FEATURE_MAX:
  if i!=BaseMaterial3D.FEATURE_CLEARCOAT and m.get_feature(i):return false
 for i in BaseMaterial3D.TEXTURE_MAX:
  if m.get_texture(i)!=null:return false
 return true
static func apply(car:Node3D)->void:
 for geo:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
  if geo.mesh is ArrayMesh and geo.mesh.get_surface_count()>=3 and geo.skin==null and not geo.name in [&"Corolla_LowBeam_Emitter_L",&"Corolla_LowBeam_Emitter_R"]:
   _combine(geo)
static func _combine(geo:MeshInstance3D)->void:
 var source:=geo.mesh as ArrayMesh
 if source.get_blend_shape_count()!=0 or source.shadow_mesh!=null:return
 var keep:Array[int]=[];var take:Array[int]=[]
 var native:Variant=source.get("_surfaces")
 if not native is Array or native.size()!=source.get_surface_count():return
 var raw:Array=native
 for i in source.get_surface_count():
  if raw[i].has("lods") or raw[i].has("bone_aabbs"):return
  var m=source.surface_get_material(i) as StandardMaterial3D
  if source.surface_get_primitive_type(i)==Mesh.PRIMITIVE_TRIANGLES and _eligible(m):take.append(i)
  else:keep.append(i)
 if take.size()<3 or take.size()>32:return
 var out:=ArrayMesh.new()
 var kept:Array=[]
 for i in keep:
  # Copy unaltered renderer bytes, including any compression or UV quantisation.
  kept.append(raw[i])
 if not kept.is_empty():out.set("_surfaces",kept)
 if out.get_surface_count()!=keep.size():return
 var v:=PackedVector3Array();var n:=PackedVector3Array()
 var uv:=PackedVector2Array();var ix:=PackedInt32Array()
 var s:=PackedVector4Array();s.resize(32)
 var l:=s.duplicate();var f:=s.duplicate();var c:=s.duplicate()
 for j in take.size():
  var i:int=take[j]
  var ar:=source.surface_get_arrays(i)
  var pv:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
  if pv.is_empty() or normals.size()!=pv.size():return
  var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
  var offset:=v.size()
  if ids.is_empty():
   for k in pv.size():ix.append(offset+k)
  else:
   for k in ids:ix.append(offset+k)
  v.append_array(pv);n.append_array(normals)
  var slots:=PackedVector2Array();slots.resize(pv.size());slots.fill(Vector2(float(j),0.));uv.append_array(slots)
  var m:StandardMaterial3D=source.surface_get_material(i)
  var col:=m.albedo_color;var lin:=col.srgb_to_linear()
  s[j]=Vector4(col.r,col.g,col.b,col.a);l[j]=Vector4(lin.r,lin.g,lin.b,lin.a)
  f[j]=Vector4(m.metallic,m.roughness,m.metallic_specular,m.clearcoat if m.clearcoat_enabled else 0.)
  c[j]=Vector4(m.clearcoat_roughness,0.,0.,0.)
 var attrs:=[];attrs.resize(Mesh.ARRAY_MAX)
 attrs[Mesh.ARRAY_VERTEX]=v;attrs[Mesh.ARRAY_NORMAL]=n;attrs[Mesh.ARRAY_TEX_UV]=uv;attrs[Mesh.ARRAY_INDEX]=ix
 var slot:=out.get_surface_count();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,attrs)
 var mat:=ShaderMaterial.new();mat.shader=SURFACE
 for pair in [["srgb_tint",s],["linear_tint",l],["finish",f],["coat",c]]:mat.set_shader_parameter(pair[0],pair[1])
 out.surface_set_material(slot,mat);out.custom_aabb=source.custom_aabb if source.custom_aabb!=AABB() else source.get_aabb();geo.mesh=out
