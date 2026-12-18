extends RefCounted
## Original metre-scale geometry. Static details are merged per material and
## per moving assembly so a board, stitch or hinge never needs a draw call.
# Always used by the active Panj public realm. Deck and slate are only
# requested by the older coast/settlement world; keep them lazy so an
# Android district export need not ship those untouched texture files.
const CEDAR = preload("res://assets/surfaces/japanese_cedar_planks.jpg")
const LEGACY_TEXTURES := {
	"deck": "res://assets/surfaces/wood_floor_deck.jpg",
	"slate": "res://assets/surfaces/roof_slates_02.jpg"
}
var cached_mesh: ArrayMesh
var bake_path := ""
var batches := {}
var materials := {}

func material(kind: String) -> StandardMaterial3D:
	if materials.has(kind): return materials[kind]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.79
	mat.metallic_specular = 0.24
	if kind=="cedar":
		mat.albedo_texture=CEDAR
	elif kind in LEGACY_TEXTURES:
		var texture_path:String=LEGACY_TEXTURES[kind]
		if ResourceLoader.exists(texture_path,"Texture2D"):
			mat.albedo_texture=load(texture_path) as Texture2D
	if mat.albedo_texture!=null:
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match kind:
		"plaster":
			mat.albedo_texture=preload("res://assets/rural/plaster.tres")
			mat.normal_enabled=true
			mat.normal_texture=preload("res://assets/rural/plaster_normal.tres")
			mat.normal_scale=.22;mat.roughness=.92;mat.metallic_specular=.16
		"stone":
			mat.albedo_texture=preload("res://assets/surfaces/dry_river_pebbles.jpg")
			mat.normal_enabled=true
			mat.normal_texture=preload("res://assets/surfaces/dry_river_pebbles_normal.jpg")
			mat.normal_scale=.25;mat.roughness=.91
		"metal":
			mat.metallic = 0.65
			mat.roughness = 0.245
			mat.metallic_specular = 0.53
		"paint":
			mat.metallic = 0.36
			mat.roughness = 0.23
			mat.metallic_specular = 0.39
		"glass":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.125
			mat.metallic = 0.22
			mat.metallic_specular = 0.57
		"glow", "red", "lamps":
			mat.emission_enabled = true
			mat.emission = Color("ffba68") if kind == "glow" else (Color("ff2511") if kind == "red" else Color("fff4de"))
			mat.emission_energy_multiplier = 0.15
		"rubber":
			mat.roughness = 0.92
		"leather":
			mat.roughness = 0.53
	materials[kind] = mat
	return mat

func _tool(kind: String) -> SurfaceTool:
	if not batches.has(kind):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(material(kind))
		batches[kind] = tool
	return batches[kind]

func _vert(st: SurfaceTool, p: Vector3, uv: Vector2, n: Vector3, pigment: Color) -> void:
	st.set_uv(uv)
	st.set_color(pigment)
	st.set_normal(n)
	st.add_vertex(p)

# Clockwise faces as viewed from outside, all dimensions are full sizes.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, kind := "matte", repeats := Vector2.ONE) -> void:
	if cached_mesh!=null: return
	var st := _tool(kind)
	var n := (c-a).cross(b-a).normalized()
	var pigment := tint.srgb_to_linear()
	_vert(st,a,Vector2(0,repeats.y),n,pigment)
	_vert(st,b,Vector2.ZERO,n,pigment)
	_vert(st,c,Vector2(repeats.x,0),n,pigment)
	_vert(st,a,Vector2(0,repeats.y),n,pigment)
	_vert(st,c,Vector2(repeats.x,0),n,pigment)
	_vert(st,d,repeats,n,pigment)

func triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color, kind := "matte") -> void:
	if cached_mesh!=null: return
	var st := _tool(kind)
	var n := (c-a).cross(b-a).normalized()
	var pigment := tint.srgb_to_linear()
	_vert(st,a,Vector2(0,1),n,pigment)
	_vert(st,b,Vector2(0.5,0),n,pigment)
	_vert(st,c,Vector2(1,1),n,pigment)

func panel(center: Vector3, u: Vector3, v: Vector3, tint: Color, kind := "matte") -> void:
	if cached_mesh!=null: return
	var tile := 2.25 if kind != "slate" else 3.1
	quad(center-u-v, center-u+v, center+u+v, center+u-v, tint, kind, Vector2(u.length(),v.length())*2.0/tile)

func box(at: Vector3, size: Vector3, tint: Color, kind := "matte", orientation := Basis.IDENTITY) -> void:
	if cached_mesh!=null: return
	var x := orientation.x * size.x * 0.5
	var y := orientation.y * size.y * 0.5
	var z := orientation.z * size.z * 0.5
	panel(at+z, x, y, tint, kind)
	panel(at-z,-x, y, tint, kind)
	panel(at+x,-z, y, tint, kind)
	panel(at-x, z, y, tint, kind)
	panel(at+y, x,-z, tint, kind)
	panel(at-y, x, z, tint, kind)

func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color, kind := "matte") -> void:
	if cached_mesh!=null: return
	if a.is_equal_approx(b): return
	var up := Vector3.UP if absf((b-a).normalized().y)<0.99 else Vector3.FORWARD
	var axis := Basis.looking_at(a-b, up)
	box((a+b)*0.5, Vector3(width,depth,a.distance_to(b)), tint, kind, axis)

func rod(a: Vector3, b: Vector3, radius: float, color: Color, kind := "matte", sides := 8, tip := -1.0) -> void:
	if cached_mesh!=null: return
	if tip < 0.0: tip = radius
	if a.is_equal_approx(b): return
	var axis := (b-a).normalized()
	var tangent := axis.cross(Vector3.UP if absf(axis.y)<0.98 else Vector3.RIGHT).normalized()
	var last := tangent
	for i in range(1,sides+1):
		var next := tangent.rotated(axis, TAU*float(i)/sides)
		quad(a+last*radius,b+last*tip,b+next*tip,a+next*radius,color,kind)
		triangle(a,a+last*radius,a+next*radius,color,kind)
		triangle(b,b+next*tip,b+last*tip,color,kind)
		last = next

# Rounded cuboid with soft normals for upholstery and painted bodywork. The
# flat area is a single quad on each side, bevel detail is confined to the rim.
func soft_box(at: Vector3, size: Vector3, radius: float, tint: Color, kind := "matte", orientation := Basis.IDENTITY) -> void:
	if cached_mesh!=null: return
	var r := minf(radius, minf(size.x,minf(size.y,size.z))*0.495)
	var half := size * 0.5
	var core := half - Vector3.ONE*r
	var st := _tool(kind)
	var pigment := tint.srgb_to_linear()
	for axis in 3:
		var u := (axis+1)%3
		var v := (axis+2)%3
		var pu := [-half[u], -core[u], core[u], half[u]]
		var pv := [-half[v], -core[v], core[v], half[v]]
		for side in [-1.0,1.0]:
			for i in 3:
				for j in 3:
					for corner in [0,1,2,0,2,3]:
						var p := Vector3.ZERO
						p[axis] = half[axis]*side
						p[u] = pu[i+1 if corner >= 2 else i] * side
						p[v] = pv[j+1 if corner in [1,2] else j]
						var center := p.clamp(-core,core)
						var norm := (p-center).normalized()
						_vert(st,at + orientation*(center+norm*r),Vector2(p[u],-p[v]),orientation*norm,pigment)

func finish(parent: Node3D, title: String, distance := 0.0, shadow := true) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.name = title
	var geometry := cached_mesh if cached_mesh!=null else ArrayMesh.new()
	for kind in batches:
		var st: SurfaceTool = batches[kind]
		st.index()
		st.commit(geometry)
		geometry.surface_set_name(geometry.get_surface_count()-1,kind)
	result.mesh=geometry
	if cached_mesh!=null:
		# Shared vertex/index buffers; per-site live materials retain weather/light state.
		for i in geometry.get_surface_count():
			var kind:=geometry.surface_get_name(i)
			if materials.has(kind): result.set_surface_override_material(i,materials[kind])
	if not bake_path.is_empty():
		DirAccess.make_dir_recursive_absolute(bake_path.get_base_dir())
		var status:=ResourceSaver.save(geometry,bake_path,ResourceSaver.FLAG_COMPRESS)
		if status!=OK: push_error("Cannot bake settlement mesh: "+bake_path)
	result.mesh = geometry
	result.visibility_range_end = distance
	if not shadow:
		result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(result)
	batches.clear()
	return result

static func collider(body: CollisionObject3D, at: Vector3, size: Vector3, rotation := Basis.IDENTITY) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.transform = Transform3D(rotation, at)
	col.shape = shape
	body.add_child(col)
	return col

static func sign_text(parent: Node3D, at: Vector3, text: String, size: float, color: Color, facing := PI) -> Label3D:
	var plate := Label3D.new()
	plate.position = at
	plate.rotation.y = facing
	plate.text = text
	plate.font_size = 54
	plate.pixel_size = size/54.0
	plate.modulate = color
	plate.outline_size = 0
	plate.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	plate.double_sided = false
	plate.shaded = true
	plate.visibility_range_end = 22.0
	parent.add_child(plate)
	return plate
