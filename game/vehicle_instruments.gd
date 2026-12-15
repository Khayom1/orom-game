extends Node3D
## Original calibrated physical dials. Four opaque draws at <=8m, shared static
## geometry/atlas, no SubViewport, processing callback, collision or telemetry.
const ATLAS = preload("res://assets/vehicles/instruments/dial_faces.svg")
const CENTRES := [Vector3(-0.59,0.62,-0.4705),Vector3(-0.39,0.62,-0.4705)]
const SPEED_MAX_KPH := 120.0
const RPM_MAX := 6000.0
const START_DEGREES := 215.0
const SWEEP_DEGREES := 250.0
const FACE_RADIUS := 0.0600
const SEGMENTS := 48
const MAX_DISTANCE := 8.0
static var _faces_mesh: ArrayMesh
static var _bezels_mesh: ArrayMesh
static var _needle_mesh: ArrayMesh
static var _bezel_material: StandardMaterial3D
var speed_needle: MeshInstance3D
var rpm_needle: MeshInstance3D
var faces: MeshInstance3D
var bezels: MeshInstance3D
var _face_material: StandardMaterial3D
var _needle_material: StandardMaterial3D
var _illumination := -1.0
var speed_kph := 0.0
var rpm := 0.0

static func needle_angle(value: float, maximum: float) -> float:
	# Mesh tip starts on+Y; SVG scale angles start on+X. Its250deg sweep and
	# endpoint are shared with the generated markings, including reverse speed.
	return deg_to_rad(START_DEGREES-90.0-clampf(value/maximum,0.0,1.0)*SWEEP_DEGREES)

static func _mesh(vertices: PackedVector3Array, normals: PackedVector3Array, uv: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

static func _prepare_meshes() -> void:
	if _faces_mesh != null: return
	var vertices:=PackedVector3Array();var normals:=PackedVector3Array()
	var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	for dial in 2:
		var first:=vertices.size()
		vertices.append(CENTRES[dial]);normals.append(Vector3.BACK);uv.append(Vector2(0.25+0.5*dial,0.5))
		for i in SEGMENTS:
			var a:=TAU*i/SEGMENTS;var unit:=Vector2(cos(a),sin(a))
			vertices.append(CENTRES[dial]+Vector3(unit.x,unit.y,0)*FACE_RADIUS)
			normals.append(Vector3.BACK)
			uv.append(Vector2(0.25+0.5*dial+unit.x*0.25,0.5-unit.y*0.5))
		for i in SEGMENTS: indices.append_array(PackedInt32Array([first,first+1+(i+1)%SEGMENTS,first+1+i]))
	_faces_mesh=_mesh(vertices,normals,uv,indices)
	vertices=PackedVector3Array();normals=PackedVector3Array();uv=PackedVector2Array();indices=PackedInt32Array()
	for centre in CENTRES:
		var first:=vertices.size()
		# A six-sided cross-section around48 azimuth samples gives a small
		# rounded manufactured lip instead of another flat coarse polygon.
		for i in SEGMENTS:
			var a:=TAU*i/SEGMENTS;var radial:=Vector3(cos(a),sin(a),0)
			for j in 6:
				var b:=TAU*j/6;var normal:=radial*cos(b)+Vector3.BACK*sin(b)
				vertices.append(centre+radial*0.0615+normal*0.002+Vector3.BACK*0.001)
				normals.append(normal);uv.append(Vector2.ZERO)
		for i in SEGMENTS:
			for j in 6:
				var a:=first+i*6+j;var b:=first+((i+1)%SEGMENTS)*6+j
				var c:=first+((i+1)%SEGMENTS)*6+(j+1)%6;var d:=first+i*6+(j+1)%6
				indices.append_array(PackedInt32Array([a,c,b,a,d,c]))
		var hub:=vertices.size()
		vertices.append(centre+Vector3.BACK*0.003);normals.append(Vector3.BACK);uv.append(Vector2.ZERO)
		for i in 24:
			var a:=TAU*i/24
			vertices.append(centre+Vector3(cos(a)*0.0045,sin(a)*0.0045,0.003))
			normals.append(Vector3.BACK);uv.append(Vector2.ZERO)
		for i in 24:indices.append_array(PackedInt32Array([hub,hub+1+(i+1)%24,hub+1+i]))
	_bezels_mesh=_mesh(vertices,normals,uv,indices)
	# A real pivoted, tapered pointer with a short counterweight; unlike the old
	# centred box, its visible long end always indicates the calibrated reading.
	vertices=PackedVector3Array([Vector3(-0.0017,-0.012,0),Vector3(0.0017,-0.012,0),Vector3(0.0014,0.007,0),Vector3(0,0.0485,0),Vector3(-0.0014,0.007,0)])
	normals=PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK])
	uv=PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	_needle_mesh=_mesh(vertices,normals,uv,PackedInt32Array([0,2,1,0,4,2,4,3,2]))
	_bezel_material=StandardMaterial3D.new()
	_bezel_material.albedo_color=Color("42494a")
	_bezel_material.metallic=0.32
	_bezel_material.roughness=0.60
	_bezel_material.cull_mode=BaseMaterial3D.CULL_DISABLED

func _visual(title: String, mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=title;node.mesh=mesh;node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=MAX_DISTANCE
	add_child(node)
	return node

func _ready() -> void:
	_prepare_meshes()
	_face_material=StandardMaterial3D.new()
	_face_material.albedo_texture=ATLAS
	_face_material.roughness=0.92
	_face_material.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
	_face_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	_face_material.emission_enabled=true
	_face_material.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
	_face_material.emission_texture=ATLAS
	_face_material.emission=Color.WHITE
	_needle_material=StandardMaterial3D.new()
	_needle_material.albedo_color=Color("d28567")
	_needle_material.roughness=0.78
	_needle_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	_needle_material.emission_enabled=true
	_needle_material.emission=Color("b96e50")
	faces=_visual("PrintedDialFaces",_faces_mesh,_face_material)
	bezels=_visual("RoundedBezelsAndHubs",_bezels_mesh,_bezel_material)
	speed_needle=_visual("SpeedPointer",_needle_mesh,_needle_material)
	rpm_needle=_visual("RPMPointer",_needle_mesh,_needle_material)
	# Keep the assembly behind both wheel controls and silver spoke fronts;
	# 1.5 mm separation is sufficient for the pointer without a floating hub.
	speed_needle.position=CENTRES[0]+Vector3.BACK*0.0015
	rpm_needle.position=CENTRES[1]+Vector3.BACK*0.0015
	set_readings(0,0,false,false)

func set_readings(speed_metres_per_second: float, engine_rpm: float, engine_on: bool, lamps_on: bool) -> void:
	# This is display-only. It cannot change motion, engine/audio, gears, save
	# state, network state, controls or occupancy. No invented sensor values.
	speed_kph=clampf(absf(speed_metres_per_second)*3.6,0.0,SPEED_MAX_KPH) if is_finite(speed_metres_per_second) else 0.0
	rpm=clampf(engine_rpm,0.0,RPM_MAX) if engine_on and is_finite(engine_rpm) else 0.0
	speed_needle.rotation.z=needle_angle(speed_kph,SPEED_MAX_KPH)
	rpm_needle.rotation.z=needle_angle(rpm,RPM_MAX)
	var illumination:=0.32 if lamps_on else (0.045 if engine_on else 0.0)
	if not is_equal_approx(illumination,_illumination):
		_illumination=illumination
		_face_material.emission_energy_multiplier=illumination
		_needle_material.emission_energy_multiplier=illumination*0.40

func diagnostics() -> Dictionary:
	var triangles:=0
	for visual in [faces,bezels,speed_needle,rpm_needle]:
		triangles+=int(visual.mesh.surface_get_array_index_len(0)/3)
	return {"speed_kph":speed_kph,"rpm":rpm,"speed_angle":speed_needle.rotation.z,"rpm_angle":rpm_needle.rotation.z,"illumination":_illumination,"mesh_instances":4,"material_surfaces":4,"triangles":triangles,"atlas_size":Vector2i(ATLAS.get_width(),ATLAS.get_height()),"max_distance":MAX_DISTANCE,"shadow_passes":0,"subviewports":0}
