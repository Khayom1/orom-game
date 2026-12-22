extends SceneTree
## Cold native/packed resource validation; run after normal project import.
func _initialize() -> void:
	_verify.call_deferred()

func _verify() -> void:
	var passed := true
	var files := 0
	for kind in ["pharmacy"]:
		for lod in ["near","far"]:
			var p := "res://assets/storefronts/%s_%s.scn" % [kind,lod]
			var close: bool = lod=="near"
			if not ResourceLoader.get_dependencies(p).is_empty():
				push_error("Unexpected external dependency: "+p)
				passed = false
			if FileAccess.file_exists(p.replace(".scn",".glb")):
				push_error("Shipping directory contains unneeded authoring files: "+p)
				passed = false
			var scene := ResourceLoader.load(p,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
			if scene == null:
				passed = false
				continue
			var node := scene.instantiate()
			root.add_child(node)
			var surfaces := 0
			var maps := 0
			for inst: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
				for i in inst.mesh.get_surface_count():
					var mat := inst.get_active_material(i) as StandardMaterial3D
					surfaces += 1
					if mat == null:
						passed = false
						continue
					if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
						var expected := 896 if close else 384
						maps += 1
						passed = check_map(mat.albedo_texture,expected,p) and passed
						if close:
							if not mat.normal_enabled:
								passed=false
							maps += 2
							passed = check_map(mat.normal_texture,384,p) and check_map(mat.roughness_texture,128,p) and passed
					else:
						passed = close and mat.albedo_texture == null and passed
			passed = surfaces == (2 if close else 1) and maps == (3 if close else 1) and passed
			node.queue_free()
			files += 1
			print("%s surfaces=%d mapped=%d bytes=%d" % [p,surfaces,maps,FileAccess.get_file_as_bytes(p).size()])
	print("Portable storefront pack cold load: ",files," scenes; ", "PASS" if passed else "FAIL")
	quit(0 if passed and files==2 else 1)

func check_map(tex: Texture2D, dimension: int, path: String) -> bool:
	if tex == null or tex.get_width() != dimension or tex.get_height()!=dimension:
		push_error("Missing texture pixels in "+path)
		return false
	var px := tex.get_image()
	if px == null or px.is_empty() or not px.has_mipmaps():
		push_error("Missing image or mipmaps in "+path)
		return false
	return true
