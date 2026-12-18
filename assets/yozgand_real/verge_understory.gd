extends Node3D
## Original understory placed beyond travelled paths using the district's actual
## road/house clearance index. Static render-only details; not crops or a census.
const CELL := 48.0
const MAT = preload("verge_understory.gdshader")

func _blade(surface:SurfaceTool, root:Vector3, a:float, h:float, w:float, lean:float, color:Color)->void:
	var axis:=Vector3(cos(a),0.,sin(a))
	var side:=Vector3(-axis.z,0.,axis.x)
	var bend:=root+axis*lean*.45+Vector3.UP*h*.57
	var tip:=root+axis*lean+Vector3.UP*h
	var left:=root-side*w;var right:=root+side*w
	var mid_l:=bend-side*w*.48;var mid_r:=bend+side*w*.48
	for v:Vector3 in [left,right,mid_r,left,mid_r,mid_l,mid_l,mid_r,tip]:
		var factor:=clampf((v.y-root.y)/h,0.,1.)
		surface.set_normal((Vector3.UP*.83+axis*.22).normalized())
		surface.set_color(color.lerp(color.lightened(.16),factor))
		surface.add_vertex(v)

func _grass_mesh(seed:int)->ArrayMesh:
	var rr:=RandomNumberGenerator.new();rr.seed=seed
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hues:=[Color(.45,.44,.24),Color(.50,.46,.29),Color(.39,.43,.23),Color(.56,.49,.31)]
	for i in 14:
		var a:=rr.randf()*TAU
		var d:=rr.randf_range(.012,.22)
		var rp:=Vector3(cos(a)*d,-.033,sin(a)*d)
		var h:=rr.randf_range(.12,.41)*(1.-d*1.0)
		_blade(st,rp,a+rr.randf_range(-1.1,1.1),h,rr.randf_range(.014,.026),rr.randf_range(.04,.30),hues[i%hues.size()])
	var mesh:=st.commit()
	var mat:=ShaderMaterial.new();mat.shader=MAT;mesh.surface_set_material(0,mat)
	return mesh

func _xz(v:Variant)->Vector2:
	return v if v is Vector2 else Vector2(float(v[0]),float(v[1]))

func build(roads:Array,elevation:Callable,safe_plant:Callable)->int:
	if not elevation.is_valid() or not safe_plant.is_valid():return 0
	var sums:Dictionary={}
	var taken:Dictionary={}
	var total:=0
	var variants:=[_grass_mesh(3001),_grass_mesh(3002),_grass_mesh(3003)]
	for road:Dictionary in roads:
		var kind:String=str(road.get("kind",""))
		if kind in ["footway","pedestrian","path"]:continue
		var points:Variant=road.get("points",[])
		if points.size()<2:continue
		var rng:=RandomNumberGenerator.new()
		rng.seed=934121+str(road.get("id","")).hash()
		var half:=maxf(.7,float(road.get("width_m",3.0))*.5)
		for i in range(1,points.size()):
			var a:=_xz(points[i-1]);var b:=_xz(points[i]);var len:=a.distance_to(b)
			if len<2.:continue
			var heading:=a.direction_to(b)
			var side:=Vector2(-heading.y,heading.x)
			var t:=rng.randf_range(.8,3.8)
			while t<len:
				for signv in [-1.,1.]:
					var n:Vector2=side*float(signv)
					var join:=a+heading*t
					var broad:=sin(join.x*.043+join.y*.013)*.5+sin(join.y*.082-join.x*.009)*.5
					# Small colonies grouped along the margin rather than a planted fence.
					if rng.randf()>.57+.30*broad:continue
					for k in rng.randi_range(2,5):
						var p:Vector2=join+heading*rng.randf_range(-2.1,2.1)+n*(half+rng.randf_range(1.9,5.7))
						if total>=1600 or not safe_plant.call(p,3):continue
						var spacing:=Vector2i(floori(p.x/.86),floori(p.y/.86))
						if taken.has(spacing):continue
						taken[spacing]=true
						var y:float=elevation.call(p.x,p.y)
						if not is_finite(y):continue
						var key:=Vector3i(floori(p.x/CELL),floori(p.y/CELL),rng.randi_range(0,2))
						var local:=Vector3(p.x-float(key.x)*CELL,y,p.y-float(key.y)*CELL)
						var f:=rng.randf_range(.78,1.45)
						var basis:=Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(f,rng.randf_range(.83,1.33),f))
						if not sums.has(key):sums[key]=[]
						sums[key].append(Transform3D(basis,local))
						total+=1
				t+=rng.randf_range(4.1,8.9)
	for key:Vector3i in sums:
		var bunch:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=variants[key.z]
		mm.instance_count=sums[key].size()
		for i in mm.instance_count:mm.set_instance_transform(i,sums[key][i])
		bunch.multimesh=mm
		bunch.position=Vector3(float(key.x)*CELL,0.,float(key.y)*CELL)
		bunch.visibility_range_end=116.
		bunch.visibility_range_end_margin=8.
		bunch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bunch)
	return total
