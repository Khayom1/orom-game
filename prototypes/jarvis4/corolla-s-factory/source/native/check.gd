extends SceneTree

var mesh_count := 0
var triangle_count := 0
var aggregate := AABB()
var root_import: Node3D

func scan(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		var world_box: AABB = node.global_transform * node.get_aabb()
		aggregate = world_box if mesh_count == 0 else aggregate.merge(world_box)
		mesh_count += 1
		for i in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(i)
			if arrays.size() == 0:
				continue
			if arrays[Mesh.ARRAY_INDEX] != null:
				triangle_count += arrays[Mesh.ARRAY_INDEX].size() / 3
			elif arrays[Mesh.ARRAY_VERTEX] != null:
				triangle_count += arrays[Mesh.ARRAY_VERTEX].size() / 3
	for c in node.get_children():
		scan(c)

func _initialize() -> void:
	call_deferred("run_check")

func run_check() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected one explicit exact GLB path")
		quit(2)
		return
	var d := GLTFDocument.new()
	var s := GLTFState.new()
	var err := d.append_from_file(args[0], s)
	if err != OK:
		printerr("GLTF import error ", err)
		quit(3)
		return
	root_import = d.generate_scene(s)
	if root_import == null:
		printerr("Scene generation failed")
		quit(4)
		return
	root.add_child(root_import)
	scan(root_import)
	var z := aggregate.size.z
	var y := aggregate.size.y
	var x := aggregate.size.x
	var plausible := mesh_count > 5 and triangle_count > 1000 and x > 1.6 and x < 2.2 and y > 1.3 and y < 1.65 and z > 4.4 and z < 4.8
	print(JSON.stringify({"model":args[0].get_file(),"engine": Engine.get_version_info().get("string"),"mesh_instances":mesh_count,"triangle_count":triangle_count,"width_with_mirrors":x,"height":y,"length":z,"axis_origin":[aggregate.position.x,aggregate.position.y,aggregate.position.z],"isolated_only":true,"plausible_metre_scale":plausible}))
	quit(0 if plausible else 5)
