extends SceneTree
## Original authored reed-work; one static opaque surface, baked only in development.
var st := SurfaceTool.new()
func strip(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color) -> void:
	for p in [a,b,c,a,c,d]:
		st.set_color(col)
		st.add_vertex(p)
func cane(a: Vector3,b: Vector3,r: float,sides: int,col: Color) -> void:
	var axis: Vector3 = (b-a).normalized()
	var right: Vector3 = axis.cross(Vector3.FORWARD if absf(axis.z)<.92 else Vector3.UP).normalized()*r
	var up: Vector3 = axis.cross(right)
	for i in sides:
		var t:=TAU*i/sides
		var u:=TAU*(i+1)/sides
		var f:= cos(t)*right+sin(t)*up
		var g:= cos(u)*right+sin(u)*up
		strip(a+g,a+f,b+f,b+g,col)
func _initialize()->void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Left side: suspended under the shop veranda directly above the three produce stands.
	# Right side: the shorter roll stays furled at the outer beam above walking height.
	var twine:=Color("#755a3d")
	var wood:=Color("#976d43")
	for bay in 2:
		var a:float=[-4.97,2.72][bay]
		var b:float=[-1.89,4.88][bay]
		var z:float=[3.12,4.02][bay]
		var top:=2.49
		var count:int=[33,5][bay]
		var pitch:=.028
		cane(Vector3(a-.04,top,z),Vector3(b+.04,top,z),.028,7,wood)
		# Slight natural bow, variation in split cane widths, and a faded woven border.
		for i in count:
			var c:=Color("#b48b53").lerp(Color("#ddbd7d"),(.5+.5*sin(float(i)*4.33))*.8)
			if bay==0 and (i==4 or i==26 or i==28):c=Color("#8f5641")
			var y:=top-.025-i*pitch
			for j in 4:
				var t:=float(j)*.25
				var u:=float(j+1)*.25
				var p:=Vector3(lerpf(a,b,t),y-.027*sin(t*PI),z+.006*sin(i*.88+t*TAU))
				var q:=Vector3(lerpf(a,b,u),y-.027*sin(u*PI),z+.006*sin(i*.88+u*TAU))
				var edge:=Vector3(0,-.0245,.003)
				strip(p,p+edge,q+edge,q,c)
		var roll_y:=top-.023-count*pitch
		var roll_r:float=[.046,.075][bay]
		cane(Vector3(a,roll_y,z),Vector3(b,roll_y,z),roll_r,10,wood)
		for f in [.05,.28,.52,.76,.94]:
			var x:=lerpf(a,b,float(f))
			var h:=.027*sin(float(f)*PI)
			# Cord laces show on the face, loop around the roller and stop at the beam.
			cane(Vector3(x,top+.112,z+.013),Vector3(x,roll_y-h,z+roll_r+.002),.009,5,twine)
			cane(Vector3(x,roll_y-h,z+roll_r+.002),Vector3(x,roll_y-h-.035,z),.009,5,twine)
			cane(Vector3(x,roll_y-h-.035,z),Vector3(x,top+.11,z-.018),.009,5,twine)
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.roughness=.94
	st.set_material(m)
	st.generate_normals()
	st.index()
	var mesh:=st.commit()
	mesh.resource_name="Hand-tied shop veranda sunshades"
	var out:="res://assets/panj_yozgand/shop/veranda_shades.res"
	var err:=ResourceSaver.save(mesh,out,ResourceSaver.FLAG_COMPRESS)
	print("SHADE_BAKE ",mesh.get_faces().size()/3," triangles ", mesh.get_aabb(), " error ",err)
	quit(0 if err==OK else 1)
