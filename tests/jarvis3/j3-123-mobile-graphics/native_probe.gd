extends SceneTree
const Preview = preload("res://preview.tscn")
const Chunk = preload("res://chunk_builder.gd")
var counter := 0
var failures := 0
var observed := {}

func _initialize() -> void:
	call_deferred("run")

func require(ok: bool, detail: String) -> void:
	counter += 1
	if not ok:
		failures += 1
		if failures < 16: push_error(detail)

func check_batches(stage: Node3D, full: bool, expected: int) -> void:
	var group_count: int = stage.active_models.get_child_count()
	require(group_count + 1 == expected, "chunk node count")
	var selection: Array = stage.source_plan.full if full else stage.source_plan.mixed
	var spots := 0
	var active_idx := 0
	var native_buffer_floats := 0
	var headless_transform_unobserved := 0
	for g in selection:
		if g.model == "ground":
			continue
		var current := stage.active_models.get_child(active_idx) as MultiMeshInstance3D
		active_idx += 1
		require(current != null, "missing actual MultiMeshInstance3D")
		if current == null:
			continue
		var m := current.multimesh
		var mesh_aabb := m.mesh.get_aabb()
		spots += m.instance_count
		require(m.instance_count == g.entries.size(), "counts differ")
		require(m.mesh.get_surface_count() == 1, "exact source meshes one surface")
		require(current.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "unexpected shadow pass")
		require(not m.use_colors and not m.use_custom_data, "village chunk payload expanded")
		require(m.custom_aabb.size.length() > 0.1, "culled with empty/degenerate bounds")
		var intended_wire := PackedFloat32Array()
		for j in g.entries.size():
			var row: Dictionary = g.entries[j]
			var s: float = row.scale
			var t := Transform3D(Basis.from_scale(Vector3.ONE * s),Vector3(row.origin[0],row.origin[1],row.origin[2]))
			intended_wire.append_array(PackedFloat32Array([s,0.0,0.0,t.origin.x,
				0.0,s,0.0,t.origin.y,0.0,0.0,s,t.origin.z]))
			if DisplayServer.get_name() == "headless":
				headless_transform_unobserved += 1
			else:
				require(m.get_instance_transform(j).is_equal_approx(t), "native renderer transformed index differs")
			var intended := (t * mesh_aabb).grow(Chunk.WIND_MARGIN_M * s)
			var held := m.custom_aabb.grow(0.0001)
			for k in range(8):
				require(held.has_point(intended.get_endpoint(k)), "AABB omits deformed bound")
		native_buffer_floats += intended_wire.size()
		require(current.get_meta("static_source_buffer_sha256","") == Chunk.source_digest(intended_wire),
			"packed CPU matrix handed to MultiMesh differs")
	require(native_buffer_floats == 398 * 12, "native buffer size")
	observed["headless_gpu_transform_readback_not_claimed"] = int(observed.get("headless_gpu_transform_readback_not_claimed",0)) + headless_transform_unobserved
	require(spots == 398, "mixed and full must each retain 398 non-ground instances")
	observed["full_chunk_nodes_with_floor" if full else "mixed_chunk_nodes_with_floor"]=group_count+1

func input_press(node: Node3D, key: int) -> void:
	var click := InputEventKey.new()
	click.keycode=key
	click.pressed=true
	node._unhandled_key_input(click)

func run() -> void:
	var stage := Preview.instantiate()
	stage.play=false
	root.add_child(stage)
	require(stage.meshes.size() == 9 and stage.materials.size() == 3, "exact models or wind profile count")
	require(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "mobile", "mobile project override lost")
	require(not stage.key_light.shadow_enabled, "nonzero lighting shadow budget")
	require(stage.air.environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "unexpected ambient source")
	require(not stage.air.environment.fog_enabled and not stage.air.environment.volumetric_fog_enabled, "default fog budget")
	require(root.get_camera_3d() != null, "no native camera")
	check_batches(stage,false,83)
	input_press(stage,KEY_B)
	require(not stage.is_batched and stage.active_models.get_child_count()==398, "solo control does not preserve identities")
	observed["solo_mesh_nodes_with_floor"]=stage.active_models.get_child_count()+1
	var selection: Array=stage.source_plan.mixed
	var node_idx := 0
	for group in selection:
		if group.model == "ground": continue
		for row in group.entries:
			var node := stage.active_models.get_child(node_idx) as MeshInstance3D
			node_idx += 1
			require(node.mesh == stage.meshes[group.model], "solo mesh differs from pinned chunk")
			require(node.position.is_equal_approx(Vector3(row.origin[0],row.origin[1],row.origin[2])), "solo transform differs")
	input_press(stage,KEY_B)
	input_press(stage,KEY_L)
	check_batches(stage,true,79)
	input_press(stage,KEY_F)
	require(stage.with_fog and stage.air.environment.fog_enabled and not stage.air.environment.volumetric_fog_enabled,
		"explicit nonvolumetric fog toggle")
	require(is_equal_approx(stage.air.environment.fog_density,.075), "native exact original fog density")
	require(not stage.key_light.shadow_enabled, "fog toggle introduced shadows")
	observed["native_fog_density"]=stage.air.environment.fog_density
	var m: Mesh=stage.meshes["courtyard_facade"]
	require(Chunk.make(m,[]) == null, "empty chunk admitted")
	require(Chunk.make(m,[{"id":1,"origin":[0,0,0],"scale":0.0}]) == null, "zero scale admitted")
	require(Chunk.make(m,[{"id":1,"origin":[0,0,0],"scale":NAN}]) == null, "malformed scale admitted")
	require(Chunk.make(m,[{"id":1.3,"origin":[0,0,0],"scale":1.0}]) == null, "fractional ID admitted")
	require(Chunk.make(m,[{"id":1,"origin":[0,257,0],"scale":1.0}]) == null, "out-of-bounds origin admitted")
	require(Chunk.make(m,[{"id":1,"origin":[0,0,0],"scale":1.0},{"id":1,"origin":[1,0,0],"scale":1.0}]) == null, "duplicate ID admitted")
	var too_many: Array=[]
	for idx in range(65):
		too_many.append({"id":idx,"origin":[0,0,0],"scale":1.})
	require(Chunk.make(m,too_many)==null, "oversize cell admitted")
	var sample := Transform3D(Basis.from_euler(Vector3(0.38,0.2,-0.51)), Vector3(1.9,2.1,3.5))
	var rows := Chunk.pack_transforms([sample])
	var point := Vector3(0.4,-0.6,1.7)
	var out := Vector3(Vector3(rows[0], rows[1], rows[2]).dot(point) + rows[3],
		Vector3(rows[4], rows[5], rows[6]).dot(point) + rows[7],
		Vector3(rows[8], rows[9], rows[10]).dot(point) + rows[11])
	require(out.is_equal_approx(sample * point), "nonaligned 3D transform matrix wire order")
	print("OROM_NATIVE_CHUNK_AUDIT "+JSON.stringify({"engine":Engine.get_version_info().string,"driver":DisplayServer.get_name(),
		"method":RenderingServer.get_current_rendering_method(),"checks":counter,"failures":failures,
		"observed":observed,"scope":"isolated Godot assets, MultiMesh transforms/bounds/controls; not rendering or timing"}))
	quit(0 if failures==0 else 1)
