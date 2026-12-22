extends SceneTree
# Offline pipeline, Godot 4.6.3. Saves self-contained native PackedScene.
func _initialize() -> void:
	run.call_deferred()

var cache := {}
var packed_images := []
var item_id: String
var use_hospital: bool
var rootdir: String
var bounced: Texture2D
var occlusion: Texture2D
var detail: bool

func bake_texture(src: Image,role: String, label: String) -> Texture2D:
	var img:Image=src.duplicate()
	if img.is_compressed(): assert(img.decompress()==OK)
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	var normal:=role=="normal_texture"
	var lightmap:=role=="ambient" or role=="lamp"
	var quality:=.87
	var size:=img.get_width()
	if role=="lamp":
		size=576 if use_hospital else 448
		quality=.81
	elif role=="ambient":
		quality=.90
	elif normal:
		size=224 if label.contains("Mineral") else 192
	elif role=="albedo_texture":
		if size>1400:
			if img.get_height()>=size: size=1408
			else: size=1152
		elif size>1056: size=1152
		elif size<=512: size=352
		if not detail: size=640
		if label.contains("Enamel"): quality=.91
	elif role=="roughness_texture" or role=="metallic_texture":
		size=128
	if size!=img.get_width(): img.resize(size,roundi(float(img.get_height())*size/img.get_width()),Image.INTERPOLATE_LANCZOS)
	assert(img.generate_mipmaps(normal)==OK)
	var dst:=PortableCompressedTexture2D.new()
	dst.set_keep_compressed_buffer(true)
	dst.resource_name=label
	var mode:=PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS if normal else PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY
	dst.create_from_image(img,mode,normal,quality)
	assert(dst.get_width()>0)
	print("texture ",label," ",role," ",img.get_width(),"x",img.get_height()," decoded=",img.get_data_size()," bytes")
	packed_images.append({"role":role,"label": label,"size":str(img.get_size()),"decoded_bytes":img.get_data_size()})
	return dst

func convert_material(source:StandardMaterial3D,lighting:bool) -> StandardMaterial3D:
	var mat:=source.duplicate() as StandardMaterial3D
	for role in ["albedo_texture","normal_texture","metallic_texture","roughness_texture","ao_texture","emission_texture"]:
		var tex:Texture2D=source.get(role)
		if not tex:continue
		var key:=tex.get_instance_id()
		if not cache.has(key):
			cache[key]=bake_texture(tex.get_image(),role,source.resource_name+" "+str(tex.resource_name))
		mat.set(role,cache[key])
	if lighting:
		mat.ao_enabled=true
		mat.ao_texture=occlusion
		mat.ao_on_uv2=true
		mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect=.95
		mat.emission_enabled=true
		mat.emission_on_uv2=true
		mat.emission_texture=bounced
		mat.emission=Color("ffe4bd")
		mat.emission_energy_multiplier=.094
		mat.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
		if mat.resource_name.contains("Mineral"):
			mat.normal_scale=.68
		if mat.resource_name.contains("Chashmasor") or mat.resource_name.contains("Public hall"):
			mat.roughness=.72
			mat.metallic_specular=.27
	if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
		mat.roughness=.26
		mat.metallic_specular=.65
	if mat.albedo_texture!=null:
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat

func cook(inpath:String, output:String) -> void:
	cache.clear()
	packed_images.clear()
	var gltf:=GLTFDocument.new()
	var state:=GLTFState.new()
	state.handle_binary_image=GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
	assert(gltf.append_from_file(inpath,state)==OK)
	var incoming:=gltf.generate_scene(state) as Node3D
	assert(incoming!=null)
	root.add_child(incoming)
	var localdir:=rootdir.path_join(item_id).path_join("out")
	if detail:
		occlusion=bake_texture(Image.load_from_file(localdir.path_join("ambient.png")),"ambient","Civic contacts")
		bounced=bake_texture(Image.load_from_file(localdir.path_join("lamp.png")),"lamp","Warm reflected luminance")
	var meshes:=incoming.find_children("*","MeshInstance3D",true,false)
	if incoming is MeshInstance3D: meshes.append(incoming)
	var reduced:={}
	var triangles:=0
	var vertices:=0
	var surface_count:=0
	var materials:={}
	for inst:MeshInstance3D in meshes:
		var xf:=inst.global_transform
		assert(xf.basis.is_equal_approx(Basis.IDENTITY))
		for surface in inst.mesh.get_surface_count():
			surface_count+=1
			var arrays:=inst.mesh.surface_get_arrays(surface)
			var mat:=inst.mesh.surface_get_material(surface) as StandardMaterial3D
			assert(mat!=null)
			var name:=mat.resource_name
			var key:=name
			if not reduced.has(key):
				reduced[key]=[]
				materials[key]=convert_material(mat,detail and arrays[Mesh.ARRAY_TEX_UV2]!=null)
			var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			for j in len(v): v[j]+=xf.origin
			arrays[Mesh.ARRAY_VERTEX]=v
			vertices+=len(v)
			triangles+=len(arrays[Mesh.ARRAY_INDEX])/3
			reduced[key].append(arrays)
	var result:=Node3D.new()
	result.name=item_id.capitalize()
	var source_surfaces:=0
	for k:String in reduced:
		var arrays:Array=reduced[k][0]
		var count:int=len(arrays[0])
		for j in range(1,len(reduced[k])):
			var a:Array=reduced[k][j]
			for slot in range(Mesh.ARRAY_MAX):
				if a[slot]==null:
					assert(arrays[slot]==null)
					continue
				if slot==Mesh.ARRAY_INDEX:
					for z in len(a[slot]):a[slot][z]+=count
				arrays[slot].append_array(a[slot])
			count+=len(a[0])
		var mesh:=ArrayMesh.new()
		var flags:=Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},flags)
		mesh.surface_set_material(0,materials[k])
		var inst:=MeshInstance3D.new()
		inst.mesh=mesh
		inst.name=k.validate_node_name()
		result.add_child(inst)
		inst.owner=result
		source_surfaces+=1
	var packed:=PackedScene.new()
	assert(packed.pack(result)==OK)
	assert(ResourceSaver.save(packed,output,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)==OK)
	var deps:=ResourceLoader.get_dependencies(output)
	assert(deps.is_empty())
	var stats:={"triangles":triangles,"vertices":vertices,"surfaces_in":surface_count,"surfaces_out":source_surfaces,"bytes":FileAccess.get_file_as_bytes(output).size(),"sha256":FileAccess.get_sha256(output),"textures":packed_images,"dependencies":deps}
	print("SCENE ",output," ",JSON.stringify(stats))
	var f:=FileAccess.open(output+".json",FileAccess.WRITE)
	f.store_string(JSON.stringify(stats,"  "))
	f.close()
	incoming.free()
	result.free()

func run() -> void:
	ProjectSettings.set_setting("compression/formats/zstd/compression_level",17)
	var args:=OS.get_cmdline_user_args()
	rootdir=args[0]
	item_id=args[1]
	use_hospital=item_id=="hospital"
	var loc:=rootdir.path_join("out").path_join(item_id)
	DirAccess.make_dir_recursive_absolute(loc)
	for phase in ["near","far"]:
		detail=phase=="near"
		var name:String=("hospital" if use_hospital else "office")+"-"+phase
		var path:=rootdir.path_join(item_id).path_join("out").path_join(name+".glb")
		if not FileAccess.file_exists(path):
			assert(not detail)
			path=rootdir.path_join("base/assets").path_join(item_id).path_join(item_id+"_far.glb")
		cook(path,loc.path_join(item_id+"_"+phase+".scn"))
	await process_frame
	quit()
