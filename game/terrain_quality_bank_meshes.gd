extends RefCounted
## Authored, deterministic cosmetic bank geometry. No placement or physics authority.
## Preserve the original single-surface budgets: 82 rush and 96 pebble triangles.
## Rush UV.y carries height (0..1), or 3 for a rigid seed head. Instance COLOR
## multiplies vertex COLOR in Godot, so it cannot safely carry categorical tags.
const REED_TRIANGLES:=82
const PEBBLE_TRIANGLES:=96

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,uv_a:=Vector2.ZERO,uv_b:=Vector2.ZERO,uv_c:=Vector2.ZERO) -> void:
	var normal:Vector3=(c-a).cross(b-a).normalized()
	for pair in [[a,uv_a],[b,uv_b],[c,uv_c]]:
		st.set_normal(normal);st.set_color(color);st.set_uv(pair[1]);st.add_vertex(pair[0])

static func reeds() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in 9:
		var angle:=leaf*2.399963+.13*sin(float(leaf)*1.7)
		var direction:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-direction.z,0,direction.x)
		var height:=.57+.032*((leaf*4)%7)
		var lean:=.17+.023*((leaf*5)%7)
		var width:=.015+.0015*(leaf%4)
		var root:=direction*(.024+.008*(leaf%3))
		for part in 3:
			var t0:=float(part)/3;var t1:=float(part+1)/3
			var a:=root+direction*(t0*t0*lean)+side*(sin(t0*PI)*.012*sin(float(leaf)))+Vector3.UP*(height*(t0-.15*t0*t0))
			var b:=root+direction*(t1*t1*lean)+side*(sin(t1*PI)*.012*sin(float(leaf)))+Vector3.UP*(height*(t1-.15*t1*t1))
			# A narrow finite tip retains both original triangles without a zero-area face.
			var w0:=lerpf(width,.0012,t0)+.004*sin(t0*PI)
			var w1:=lerpf(width,.0012,t1)+.004*sin(t1*PI)
			_triangle(st,a-side*w0,b-side*w1,b+side*w1,Color.WHITE,Vector2(0,t0),Vector2(0,t1),Vector2(1,t1))
			_triangle(st,a-side*w0,b+side*w1,a+side*w0,Color.WHITE,Vector2(0,t0),Vector2(1,t1),Vector2(1,t0))
	for stem in 2:
		var p:=Vector3(cos(stem*2.5)*.055,0,sin(stem*2.5)*.055)
		var top:=p+Vector3(.045,.78+stem*.045,.025)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			_triangle(st,p-axis*.008,top-axis*.006,top+axis*.006,Color.WHITE,Vector2(0,0),Vector2(0,1),Vector2(1,1))
			_triangle(st,p-axis*.008,top+axis*.006,p+axis*.008,Color.WHITE,Vector2(0,0),Vector2(1,1),Vector2(1,0))
		for side in 5:
			var a:=TAU*side/5;var b:=TAU*(side+1)/5
			var u:=Vector3(cos(a),0,sin(a))*.018;var v:=Vector3(cos(b),0,sin(b))*.018
			# The whole head bends with the stem tip, including its lower cap.
			_triangle(st,top+u,top+Vector3.UP*.095,top+v,Color.WHITE,Vector2(0,3),Vector2(.5,3),Vector2(1,3))
			_triangle(st,top+u,top+v,top-Vector3.UP*.025,Color.WHITE,Vector2(0,3),Vector2(1,3),Vector2(.5,3))
	return st.commit()

static func _stone_vertex(center:Vector3,scale:Vector3,lat:int,side:int,pebble:int) -> Vector3:
	if lat==0:return center+Vector3(0,scale.y*.94,0)
	if lat==3:return center-Vector3(0,scale.y,0)
	var phi:=PI*lat/3
	var angle:=TAU*side/8+float(pebble)*.37
	var radial:=1.0+.075*sin(angle*3+pebble*1.7)+.035*cos(angle*5-pebble)
	var ring:=sin(phi)
	# Slightly asymmetric, embedded cobbles with the original two latitude rings.
	var x:=(cos(angle)*radial+.055*sin(angle*2+pebble))*ring
	var z:=(sin(angle)*radial+.035*cos(angle*3-pebble))*ring
	var y:=cos(phi)+.045*sin(angle*3+pebble)*ring
	return center+Vector3(x,y,z)*scale

static func pebbles() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pebble in 3:
		var center:Vector3=[Vector3(-.10,.026,.055),Vector3(.07,.019,-.09),Vector3(.18,.033,.13)][pebble]
		var scale:Vector3=[Vector3(.13,.061,.097),Vector3(.069,.045,.057),Vector3(.11,.075,.078)][pebble]
		# Reuse one bounded 4x8 ring table while emitting the same 32 faces.
		# This removes repeated trigonometry without a persistent cache/buffer.
		var rings:Array[PackedVector3Array]=[]
		for lat in 4:
			var ring:=PackedVector3Array()
			for side in 8:ring.append(_stone_vertex(center,scale,lat,side,pebble))
			rings.append(ring)
		for lat in 3:
			for side in 8:
				var p:Vector3=rings[lat][side]
				var q:Vector3=rings[lat][(side+1)%8]
				var r:Vector3=rings[lat+1][side]
				var s:Vector3=rings[lat+1][(side+1)%8]
				var tone:=Color.WHITE.darkened(.035*pebble)
				if lat>0:_triangle(st,p,r,q,tone)
				if lat<2:_triangle(st,q,r,s,tone)
	return st.commit()
