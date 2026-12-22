extends RefCounted
## The footpath is a visual surface on existing walkable terrain. No hidden
## collider, terrain edit or vehicle route is created. Building front is +Z.
const COVER := preload("res://assets/surfaces/dry_river_pebbles.jpg")
const START := 5.93
const END := 17.0
const SEGMENTS := 22
const CROSS := [-1.0,-0.71,0.0,0.71,1.0]

static func build(start := START, finish := END, base_half_width := 1.19, node_name := "SchoolFootpath") -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in SEGMENTS+1:
		var u := float(i)/SEGMENTS
		var forward := lerpf(start,finish,u)
		var middle := sin(u*PI*2.3)*.065
		var width := base_half_width+.18*pow(u,4.0)+.16*pow(1.0-u,5.0)
		for j in CROSS.size():
			var edge := float(CROSS[j])
			# Uneven wear at the sides and a soft face transition at the road.
			var wobble := .06*sin(i*3.1+j*4.7)*absf(edge)
			points.append(Vector3(middle+edge*width+wobble,.026,forward))
			var alpha := (1.0 if j>0 and j<CROSS.size()-1 else 0.0)*(1.0-smoothstep(.91,1.0,u))
			var tint := .925+.048*sin(float(i)*2.34+float(j)*3.53)
			colors.append(Color(tint,tint*.955,tint*.885,alpha*.80))
	for i in SEGMENTS:
		for j in CROSS.size()-1:
			var a := i*CROSS.size()+j
			var b := a+1
			var c := a+CROSS.size()
			var d := c+1
			for index in [a,b,d,a,d,c]:
				var at := points[index]
				st.set_normal(Vector3.UP)
				st.set_color(colors[index])
				st.set_uv(Vector2(at.x,at.z)*.58)
				st.add_vertex(at)
	var mat := StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.albedo_texture=COVER
	mat.albedo_color=Color(.70,.63,.52,1.0)
	mat.roughness=.97
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.set_material(mat)
	var path := MeshInstance3D.new()
	path.name=node_name
	path.mesh=st.commit()
	path.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return path
