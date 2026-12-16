extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Usage: godot --headless --path <scratch> --script verify_import.gd -- <absolute asset dir>")
		quit(2)
		return
	var dir := DirAccess.open(args[0])
	if dir == null:
		printerr("Could not open asset directory")
		quit(2)
		return
	var num := 0
	for file in dir.get_files():
		if file.ends_with(".glb"):
			if not check_file(args[0].path_join(file)):
				quit(1)
				return
			num += 1
	if num != 6:
		printerr("Expected 6 GLB files; found ", num)
		quit(1)
		return
	print("Imported 6/6 GLB files; all single-surface, grounded, and correct tier textures.")
	quit(0)

func mesh_nodes(node: Node, found: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		found.append(node)
	for child in node.get_children():
		mesh_nodes(child, found)

func check_file(path: String) -> bool:
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	if document.append_from_file(path, state) != OK:
		printerr("Could not load ", path)
		return false
	var scene := document.generate_scene(state)
	if scene == null:
		printerr("Could not generate scene ", path)
		return false
	var nodes: Array[MeshInstance3D] = []
	mesh_nodes(scene, nodes)
	var passed := false
	if nodes.size() == 1:
		var mesh := nodes[0].mesh
		if mesh != null and mesh.get_surface_count() == 1:
			var box := mesh.get_aabb()
			var mat := mesh.surface_get_material(0) as StandardMaterial3D
			if mat != null and absf(box.position.y) < 0.001 and box.size.y > 0.1:
				passed = (mat.albedo_texture != null) == path.ends_with("_near.glb")
	if passed:
		print("OK ", path.get_file())
	else:
		printerr("Incorrect imported mesh, bottom pivot, or texture tier: ", path)
	scene.free()
	return passed

