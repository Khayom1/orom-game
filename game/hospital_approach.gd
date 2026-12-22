extends RefCounted
## Lightweight footpath overlay sampled from the already streamed terrain.
## The marker/route and physical ramp still use the exact cadastral points.
const GroundTexture := preload("res://assets/surfaces/dry_river_pebbles.jpg")
const LANE := [-1.0, -.72, 0.0, .72, 1.0]

static func _append_leg(points: Array[Vector3], at: Vector3) -> void:
	if points.is_empty():
		points.append(at)
		return
	var from: Vector3 = points.back()
	var length := from.distance_to(at)
	var steps := ceili(length / .55)
	for i in range(1,steps+1):
		points.append(from.lerp(at,float(i)/steps))

static func _rounded(route: Array[Vector3]) -> Array[Vector3]:
	var curve: Array[Vector3] = []
	if route.size()<2: return curve
	_append_leg(curve,route[0])
	for j in range(1,route.size()-1):
		var pivot := route[j]
		var approach := route[j-1]-pivot
		var exit := route[j+1]-pivot
		var radius := minf(.70,minf(approach.length(),exit.length())*.36)
		var a := pivot+approach.normalized()*radius
		var b := pivot+exit.normalized()*radius
		_append_leg(curve,a)
		for k in range(1,6):
			var t := float(k)/5.0
			curve.append(a.lerp(pivot,t).lerp(pivot.lerp(b,t),t))
	_append_leg(curve,route.back())
	return curve

static func build(route: Array[Vector3], basis_node: Node3D, height_for: Callable) -> MeshInstance3D:
	var curve := _rounded(route)
	var path := MeshInstance3D.new()
	path.name="HospitalFootpath"
	if curve.size()<2: return path
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var coords := PackedVector2Array()
	var total_m := 0.0
	for j in curve.size()-1:
		total_m+=curve[j].distance_to(curve[j+1])
	var walked := 0.0
	for i in curve.size():
		if i>0: walked+=curve[i].distance_to(curve[i-1])
		var tangent := curve[mini(i+1,curve.size()-1)]-curve[maxi(i-1,0)]
		var cross := Vector3(-tangent.z,0,tangent.x).normalized()
		# At the hospital end the forecourt paving is the walking surface,
		# not the gravel. Pad overdraw here would show through the ramp toe.
		var paint := smoothstep(0.0,1.6,walked)*smoothstep(4.4,5.1,total_m-walked)
		var width := 1.25-.32*smoothstep(total_m-2.4,total_m,walked)
		for j in LANE.size():
			var offset := float(LANE[j])
			var wiggle := .048*sin(i*2.84+j*4.72)*absf(offset)
			var p := curve[i]+cross*(width*offset+wiggle)
			p.y=float(height_for.call(p.x,p.z))+.021
			positions.append(basis_node.to_local(p))
			coords.append(Vector2(p.x,p.z)*.55)
			var tint := .95+.042*sin(i*2.53+j*2.17)
			var alpha := paint*.78 if j>0 and j<LANE.size()-1 else 0.0
			colors.append(Color(tint,tint*.96,tint*.89,alpha))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in curve.size()-1:
		for j in LANE.size()-1:
			var a := i*LANE.size()+j
			var b := a+1
			var c := a+LANE.size()
			var d := c+1
			for index in [a,b,d,a,d,c]:
				st.set_normal(Vector3.UP)
				st.set_color(colors[index])
				st.set_uv(coords[index])
				st.add_vertex(positions[index])
	var mat := StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.albedo_texture=GroundTexture
	mat.albedo_color=Color(.70,.63,.52,1.0)
	mat.roughness=.97
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.set_material(mat)
	path.mesh=st.commit()
	path.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return path
