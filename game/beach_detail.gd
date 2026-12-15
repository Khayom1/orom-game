extends Node3D
## A finite ring of tread imprints, plus small washed stones in independent
## patches. Rigid, selectable stones stay separate from this decorative shingle.
const Shore = preload("res://game/shore.gd")
const CAPACITY := 60
var prints := MultiMesh.new()
var print_material := ShaderMaterial.new()
var cursor := 0
var last_tread := Transform3D.IDENTITY
var elapsed := 0.0
var patches: Array[MultiMeshInstance3D] = []

func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.152, 0.329)
	prints.transform_format = MultiMesh.TRANSFORM_3D
	prints.use_custom_data = true
	prints.mesh = plane
	prints.instance_count = CAPACITY
	for i in CAPACITY:
		prints.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0,-30,0)))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = prints
	print_material.shader = preload("res://shaders/footprints.gdshader")
	batch.material_override = print_material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	_shingle()

func stamp(at: Vector3, yaw: float, foot: float) -> void:
	if Shore.surface(at) != &"sand" or at.y < 0.005: return
	var normal := Shore.normal(at.x, at.z)
	var forward := (Basis(Vector3.UP, yaw + foot*0.07) * Vector3.FORWARD).slide(normal).normalized()
	var basis := Basis.looking_at(forward, normal)
	var center := at + basis.x * (0.108 * foot)
	center.y = Shore.height(center.x, center.z) + 0.013
	last_tread = Transform3D(basis, center)
	prints.set_instance_transform(cursor, last_tread)
	var lifetime := lerpf(2.8, 32.0, smoothstep(0.02, 0.34, at.y))
	prints.set_instance_custom_data(cursor, Color(elapsed, lifetime, 0.93, foot))
	cursor = (cursor + 1) % CAPACITY

func advance(delta: float, rain: float) -> void:
	elapsed += delta * (1.0 + 2.7 * rain)
	print_material.set_shader_parameter("elapsed", elapsed)
	print_material.set_shader_parameter("rain", rain)

func _shingle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 74551
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.rings = 3
	mesh.radial_segments = 6
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.67
	stone.metallic_specular = 0.14
	mesh.material = stone
	var palette := [Color("695a48"), Color("9d866b"), Color("463c35"), Color("585353"), Color("bbb09a"), Color("796051")]
	for cell in range(-10, 10):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = mesh
		batch.instance_count = 140 if absi(cell) < 3 else 60
		var bar := rng.randf_range(0.04, 2.1)
		for i in batch.instance_count:
			var x := cell * 12.0 + rng.randf_range(0.0, 12.0)
			var z := Shore.waterline(x) + bar + rng.randfn(0.0, 0.40) + 0.29 * sin(x * 1.85)
			if i % 6 == 0: z += rng.randf_range(0.07, 3.8)
			var radius := rng.randf_range(0.024, 0.099)
			var shape := Vector3(radius * rng.randf_range(0.84,1.45),radius * 0.44,radius * 0.78)
			var orientation := Basis(Vector3.UP, rng.randf_range(-PI, PI)) * Basis.from_scale(shape)
			batch.set_instance_transform(i, Transform3D(orientation, Vector3(x, Shore.height(x,z)+radius*0.059, z)))
			batch.set_instance_color(i, palette[rng.randi_range(0,palette.size()-1)])
		var rocks := MultiMeshInstance3D.new()
		rocks.multimesh = batch
		rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rocks.visibility_range_end = 21.0
		add_child(rocks)
		patches.append(rocks)

func set_quality(q: int) -> void:
	for patch in patches:
		var batch := patch.multimesh
		batch.visible_instance_count = int(batch.instance_count * [0.52,0.82,1.0][q])
		patch.visibility_range_end = [13.0, 20.0, 29.0][q]
