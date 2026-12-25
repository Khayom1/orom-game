extends SceneTree
# Bake genuine source PBR, tangents and indexed source-based LODs outside the game.
func _initialize()->void:
 var args:=OS.get_cmdline_user_args()
 var src:=args[0];var dst:=args[1]
 for key:String in ["can","crate"]:
  var r:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(src.path_join(key+".json")))
  var p:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array()
  for i:int in range(0,r.pos.size(),3):
   p.append(Vector3(r.pos[i],r.pos[i+1],r.pos[i+2]))
   n.append(Vector3(r.norm[i],r.norm[i+1],r.norm[i+2]))
  for i:int in range(0,r.uv.size(),2):uv.append(Vector2(r.uv[i],r.uv[i+1]))
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
  for i:int in p.size():
   st.set_normal(n[i]);st.set_uv(uv[i]);st.add_vertex(p[i])
  for i:int in r.idx:st.add_index(i)
  st.generate_tangents()
  var srcarr:=st.commit_to_arrays()
  var imp:=ImporterMesh.new();imp.add_surface(Mesh.PRIMITIVE_TRIANGLES,srcarr)
  imp.generate_lods(25.,60.,[])
  var arr:=imp.get_surface_arrays(0)
  var levels:Dictionary={};var base:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
  print(key," original ",base.size()/3," vertices ",arr[0].size())
  var last:=base.size()
  for i:int in imp.get_surface_lod_count(0):
   var idx:=imp.get_surface_lod_indices(0,i);var threshold:=imp.get_surface_lod_size(0,i)
   print("LOD ",i," ",idx.size()/3," err=",threshold)
   if key=="can" and base.size()>3*3200 and idx.size()>=3*1300:
    base=idx;last=idx.size();continue
   if idx.size()>=last*.84 or idx.size()<90:continue
   # Tip the actual renderer at pixel-scale separations, rather than keeping
   # the editor's showcase LOD for a 0.6 m object until ~50 metres.
   var lod_slot:=levels.size()
   var screen_error:float=[.004,.014,.039][lod_slot] if lod_slot<3 else threshold
   last=idx.size();levels[screen_error]=idx
  arr[Mesh.ARRAY_INDEX]=base
  var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],levels,Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
  var mat:=ORMMaterial3D.new()
  mat.cull_mode=BaseMaterial3D.CULL_BACK
  mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  mat.normal_enabled=true;mat.ao_enabled=true
  for t:String in ["diff","arm","nor_gl"]:
   var img:=Image.load_from_file(src.path_join(r.source).path_join("textures").path_join(r.source+"_"+t+"_1k.jpg"))
   if img==null or img.is_empty():push_error(t);quit(1);return
   img.generate_mipmaps(t=="nor_gl")
   var tex:=PortableCompressedTexture2D.new();tex.keep_compressed_buffer=true
   tex.set_basisu_compressor_params(1,0.)
   tex.create_from_image(img,PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL,t=="nor_gl",.96)
   if t=="arm":mat.orm_texture=tex
   if t=="diff":mat.albedo_texture=tex
   if t=="nor_gl":mat.normal_texture=tex
  mesh.surface_set_material(0,mat)
  mesh.resource_name=key+" | Poly Haven fitted source"
  var e:=ResourceSaver.save(mesh,dst.path_join(key+".res"),ResourceSaver.FLAG_COMPRESS)
  print("FINAL ",key," ",base.size()/3," lods ",levels.keys()," bounds ",mesh.get_aabb()," save ",e)
  if e!=OK:quit(1);return
 quit()
