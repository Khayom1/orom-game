extends SceneTree
## Storefront author GLBs import to clean, self-contained OROM native scenes.
## Usage: godot --headless --path . --script res://pack.gd -- [basis|lossless|lossy]
func _initialize() -> void:
	cook.call_deferred()

func texture(incoming: Texture2D, codec: int, role: String) -> Texture2D:
	if incoming == null:
		return null
	var image := incoming.get_image()
	var normal := role=="normal_texture"
	if image == null or image.is_empty():
		push_error("No source pixels in "+incoming.resource_path)
		return null
	if image.is_compressed():
		if image.decompress() != OK:
			push_error("Texture cannot be decoded "+incoming.resource_path)
			return null
	var from := image.get_width()
	var size := from
	if normal:
		size = 384
	elif role == "albedo_texture":
		size=896 if from>=1024 else 384
	else:
		size=128
	if from!=size:
		image.clear_mipmaps()
		image.resize(size,size,Image.INTERPOLATE_LANCZOS)
	if not image.has_mipmaps():
		image.generate_mipmaps(normal)
	# Alpha channel is supplied by material and the pane's vertices, not the texture.
	image.convert(Image.FORMAT_RGB8)
	var new_texture := PortableCompressedTexture2D.new()
	new_texture.set_keep_compressed_buffer(true)
	new_texture.create_from_image(image,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS if normal else codec,normal,.86)
	if new_texture.get_width() < 1:
		push_error("Texture encoding produced an empty texture")
		return null
	new_texture.resource_name=incoming.resource_name
	return new_texture

func cook() -> void:
	ProjectSettings.set_setting("compression/formats/zstd/compression_level", 17)
	var argv := OS.get_cmdline_user_args()
	var mode := argv[0] if not argv.is_empty() else "basis"
	var codec := PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL
	if mode == "lossless":
		codec=PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS
	elif mode == "lossy":
		codec=PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY
	var loc := "res://optimized/"+mode
	DirAccess.make_dir_recursive_absolute(loc)
	var originals := []
	for id in ["grocery_near","grocery_far","pharmacy_near","pharmacy_far"]:
		var source := load("res://assets/storefronts/"+id+".glb") as PackedScene
		if source == null:
			push_error("No imported asset "+id)
			quit(1)
			return
		var node := source.instantiate() as Node3D
		originals.append(node)
		root.add_child(node)
		var caches := {}
		var mats := {}
		var meshes: Array = node.find_children("*","MeshInstance3D",true,false)
		if node is MeshInstance3D:
			meshes.append(node)
		var triangles := 0
		for inst: MeshInstance3D in meshes:
			var mesh := inst.mesh
			assert(mesh is ArrayMesh)
			for surface in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surface)
				triangles += len(arrays[Mesh.ARRAY_INDEX])/3
				var material := mesh.surface_get_material(surface) as StandardMaterial3D
				if material == null:
					push_error("Unexpected imported surface material: "+id)
					quit(1)
					return
				var key := material.get_instance_id()
				if not mats.has(key):
					var converted: StandardMaterial3D = material.duplicate()
					if converted.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						converted.albedo_texture = null
						mats[key]=converted
						mesh.surface_set_material(surface,converted)
						continue
					for prop in ["albedo_texture","normal_texture","metallic_texture","roughness_texture","ao_texture","emission_texture"]:
						var source_texture: Texture2D = material.get(prop)
						if source_texture == null: continue
						var texture_id: int=source_texture.get_instance_id()
						if not caches.has(texture_id):
							caches[texture_id] = texture(source_texture,codec,prop)
							if caches[texture_id] == null:
								quit(2)
								return
						converted.set(prop,caches[texture_id])
					mats[key]=converted
				mesh.surface_set_material(surface,mats[key])
		# Do not retain GLB paths or external image references in the packed scene.
		node.scene_file_path=""
		var packed := PackedScene.new()
		if packed.pack(node) != OK or ResourceSaver.save(packed,loc+"/"+id+".scn",ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK:
			push_error("Could not write "+id)
			quit(1)
			return
		print(id," triangles=",triangles," textures=",caches.size()," bytes=",FileAccess.get_file_as_bytes(loc+"/"+id+".scn").size()," deps=",ResourceLoader.get_dependencies(loc+"/"+id+".scn"))
	for node: Node3D in originals:
		node.queue_free()
	await process_frame
	quit()
