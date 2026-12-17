extends SceneTree
## Run after import: godot --headless --path . --fixed-fps 60 --script res://qa/school_native_assets_test.gd
## Native packed school: geometry, material and collision checks, with a
## disposable triangle body only in the test. Runtime uses 37 simple proxies.
const Site = preload("res://assets/school/school_site.gd")
var site := Site.new()
var count := 0
var failed: Array[String] = []
var sweeps := 0
var levels := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failed.append(label)

func at(x: float, z: float, y := .14) -> Vector3:
	return site.to_global(Vector3(x, y, z))

func clear(a: Vector3, b: Vector3, label: String) -> void:
	var player := CapsuleShape3D.new()
	player.radius = .29
	player.height = 1.74
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player
	query.collision_mask = 1 | 8
	query.transform = Transform3D(Basis.IDENTITY, a + Vector3.UP * .895)
	var space := site.get_world_3d().direct_space_state
	var start := space.intersect_shape(query, 1)
	query.motion = b - a
	var travel := space.cast_motion(query)
	check(start.is_empty() and travel.size() == 2 and travel[0] == 1.0, label)
	sweeps += 1

func both(a: Vector3, b: Vector3, label: String) -> void:
	clear(a, b, label+" forward")
	clear(b, a, label+" return")

func inspect_level(near: bool) -> PackedVector3Array:
	var tag := "near" if near else "far"
	var path := "res://assets/school/orom_school_"+tag+".scn"
	check(ResourceLoader.get_dependencies(path).is_empty(), tag+" bundles all runtime dependencies")
	var body := site.get_node("School"+tag.capitalize()) as Node3D
	var faces := PackedVector3Array()
	var mats := {}
	var maps := {}
	var desks := 0
	var proxies := 0
	var normals := 0
	var rough := 0
	var instances := 0
	var visible := 0
	var axes: AABB
	var within := true
	var desk_ids := {}
	for inst: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var tr := site.global_transform.affine_inverse() * inst.global_transform
		var vertices := tr * inst.mesh.get_faces()
		faces.append_array(vertices)
		if "Double desk and two chairs" in inst.name:
			desks += 1
			var n := String(inst.name).right(2).to_int() - 1
			if n < 0 or n >= Site.DESKS.size() or desk_ids.has(n):
				within = false
			else:
				desk_ids[n] = true
				var d: Vector4 = Site.DESKS[n]
				for v in vertices:
					if v.x < d.x-.006 or v.x > d.z+.006 or v.z < d.y-.006 or v.z > d.w+.006:
						within = false
		var box := tr * inst.get_aabb()
		axes = axes.merge(box) if instances > 0 else box
		instances += inst.mesh.get_surface_count()
		if inst.visible:
			visible += inst.mesh.get_surface_count()
		for i in range(inst.mesh.get_surface_count()):
			var mat := inst.mesh.surface_get_material(i) as StandardMaterial3D
			if not mat or mat in mats: continue
			mats[mat]=true
			if mat.normal_enabled and mat.normal_texture: normals+=1
			if mat.roughness_texture: rough+=1
			for key in ["albedo_texture", "roughness_texture", "metallic_texture", "normal_texture"]:
				var texture: Texture2D = mat.get(key)
				if not texture or maps.has(texture): continue
				maps[texture] = texture.get_size()
				check(texture is PortableCompressedTexture2D and texture.get_width()>0 and texture.get_height()>0,
					tag+" native packed map "+str(maps.size()))
	for batch: MultiMeshInstance3D in body.find_children("*","MultiMeshInstance3D",true,false):
		proxies += batch.multimesh.instance_count
		visible += batch.multimesh.mesh.get_surface_count()
	check(axes.position.distance_to(Vector3(-7.5,-.244,-4.6295)) < .003, tag+" origin")
	check(axes.size.distance_to(Vector3(15,6.1815,10.6605)) < .003, tag+" silhouette")
	check(faces.size() > 0 and faces.size()/3 <= (29000 if near else 560), tag+" triangles")
	check(mats.size() == (8 if near else 1), tag+" material count")
	check(maps.size() == (10 if near else 2), tag+" distinct maps")
	check(visible <= (18 if near else 1), tag+" visible surfaces after batching")
	check(desks == (12 if near else 0) and proxies == desks, tag+" desks represented once")
	check(within, tag+" seat geometry stays inside its collision envelope")
	check(rough>0 and normals == (4 if near else 0), tag+" authored surface response")
	levels[tag]={"triangles":faces.size()/3,"surfaces_before_batch":instances,"surfaces_after_batch":visible,
		"material_count":mats.size(),"normal_materials":normals,"rough_materials":rough,"textures":maps.values(),
		"desks":desks,"desk_instances":proxies,"sha256":FileAccess.get_sha256(path),"bytes":FileAccess.get_file_as_bytes(path).size()}
	return faces

func run() -> void:
	site.position = Vector3(251,92,1530)
	site.rotation.y = PI*.5
	root.add_child(site)
	var proxies := site.get_node("SchoolCollision")
	check(proxies.get_child_count()==37, "37 permanent colliders")
	inspect_level(false)
	site.update_for_observer(at(0,5.9))
	for tick in range(2400):
		if site.has_node("SchoolNear"):break
		await process_frame
	if not site.has_node("SchoolNear"):
		printerr("School near failed to load")
		quit(1)
		return
	var visual := StaticBody3D.new()
	visual.collision_layer = 8
	visual.collision_mask = 0
	var triangles := ConcavePolygonShape3D.new()
	triangles.backface_collision = true
	triangles.set_faces(inspect_level(true))
	var shape := CollisionShape3D.new()
	shape.shape = triangles
	visual.add_child(shape)
	site.add_child(visual)
	await physics_frame
	await physics_frame
	# Local Y 0.14 + .025 keeps sweeps clear of the stone rise and floor.
	# Actual step traversal and the independent authored slope are checked by
	# school_walk_test and school_mount_test with the real movement solver.
	for x in [-.48,-.24,0.,.24,.48]:
		both(at(x,6.5),at(x,-3.1),"porch, door and central aisle %.2f" % x)
	for z in [-1.11,-1.065,1.063,1.11]:
		both(at(-5.88,z),at(4.34,z),"lengthwise school aisle %.3f" % z)
	both(at(-5.55,-3.08),at(-5.55,3.08),"rear cross aisle")
	# Stop before the physical teaching shelf: the inherited chalk trough
	# projects in front of the wall. This checks the accessible board-facing
	# aisle, not an overlap between a standing capsule and the trough.
	both(at(0.,1.08),at(6.02,1.08),"forward aisle to board approach")
	both(at(4.52,-.4),at(6.08,-.4),"teaching wall approach")
	both(at(-.48,6.15),at(.48,6.15),"mapped approach")
	check(proxies == site.get_node("SchoolCollision"),"same collision owner")
	print("SCHOOL_NATIVE ",JSON.stringify({"checks":count,"failed":failed,"sweeps":sweeps,"levels":levels}))
	site.free()
	await process_frame
	quit(0 if failed.is_empty() else 1)
