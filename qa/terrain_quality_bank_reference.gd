extends RefCounted
## Exact original mesh functions from d3bf3bcb4d3e16728cd85087c41b1dae89dc6108 game/rural_banks.gd.
static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,uv_a:=Vector2.ZERO,uv_b:=Vector2.ZERO,uv_c:=Vector2.ZERO) -> void:
	var normal:Vector3=(c-a).cross(b-a).normalized()
	for pair in [[a,uv_a],[b,uv_b],[c,uv_c]]:
		st.set_normal(normal);st.set_color(color);st.set_uv(pair[1]);st.add_vertex(pair[0])

static func _make_reeds() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in 9:
		var angle:=leaf*2.399963;var direction:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-direction.z,0,direction.x)
		var height:=.63+.035*(leaf%5)
		var root:=direction*(.025+.009*(leaf%3))
		for part in 3:
			var t0:=float(part)/3;var t1:=float(part+1)/3
			var a:=root+direction*(t0*t0*.25)+Vector3.UP*(height*(t0-.15*t0*t0))
			var b:=root+direction*(t1*t1*.25)+Vector3.UP*(height*(t1-.15*t1*t1))
			var w0:=.022*(1.0-t0)+.006*sin(t0*PI);var w1:=.022*(1.0-t1)+.006*sin(t1*PI)
			var color:=Color(t1*t1,.08,.8,1)
			_triangle(st,a-side*w0,b-side*w1,b+side*w1,color,Vector2(0,t0),Vector2(0,t1),Vector2(1,t1))
			_triangle(st,a-side*w0,b+side*w1,a+side*w0,color,Vector2(0,t0),Vector2(1,t1),Vector2(1,t0))
	for stem in 2:
		var p:=Vector3(cos(stem*2.5)*.055,0,sin(stem*2.5)*.055)
		var top:=p+Vector3(.045,.78+stem*.045,.025)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			_triangle(st,p-axis*.008,top-axis*.006,top+axis*.006,Color(.9,.18,.9,1))
			_triangle(st,p-axis*.008,top+axis*.006,p+axis*.008,Color(.9,.18,.9,1))
		for side in 5:
			var a:=TAU*side/5;var b:=TAU*(side+1)/5
			var u:=Vector3(cos(a),0,sin(a))*.018;var v:=Vector3(cos(b),0,sin(b))*.018
			_triangle(st,top+u,top+Vector3.UP*.095,top+v,Color(1,1,1,1))
			_triangle(st,top+u,top+v,top-Vector3.UP*.025,Color(1,1,1,1))
	return st.commit()

static func _make_pebbles() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pebble in 3:
		var center:Vector3=[Vector3(-.10,.026,.055),Vector3(.07,.019,-.09),Vector3(.18,.033,.13)][pebble]
		var scale:Vector3=[Vector3(.13,.061,.097),Vector3(.069,.045,.057),Vector3(.11,.075,.078)][pebble]
		for lat in 3:
			var phi0:=PI*lat/3;var phi1:=PI*(lat+1)/3
			for side in 8:
				var a:=TAU*side/8;var b:=TAU*(side+1)/8
				var p:=center+Vector3(cos(a)*sin(phi0),cos(phi0),sin(a)*sin(phi0))*scale
				var q:=center+Vector3(cos(b)*sin(phi0),cos(phi0),sin(b)*sin(phi0))*scale
				var r:=center+Vector3(cos(a)*sin(phi1),cos(phi1),sin(a)*sin(phi1))*scale
				var s:=center+Vector3(cos(b)*sin(phi1),cos(phi1),sin(b)*sin(phi1))*scale
				var tone:=Color.WHITE.darkened(.035*pebble)
				if lat>0:_triangle(st,p,r,q,tone)
				if lat<2:_triangle(st,q,r,s,tone)
	return st.commit()
