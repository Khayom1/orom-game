extends Node3D
## Original understory placed beyond travelled paths using the district's actual
## road/house clearance index. Static render-only details; not crops or a census.
const BANKS = preload("res://assets/yozgand_real/wall_root_ecology.gd")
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

func _seed(surface:SurfaceTool,p:Vector3,h:float,a:float,w:float,col:Color)->void:
	var sides:=[Vector3(cos(a),0,sin(a)),Vector3(sin(a),0,-cos(a))]
	for side:Vector3 in sides:
		var lo:=p-side*w*.38
		var hi:=p+Vector3.UP*h
		var ml:=p+Vector3.UP*h*.43-side*w
		var mr:=p+Vector3.UP*h*.43+side*w
		for v:Vector3 in [lo,ml,mr,ml,hi,mr]:
			surface.set_normal((Vector3.UP*.64+side*.22).normalized())
			surface.set_color(col.lerp(col.lightened(.15),clampf((v.y-p.y)/h,0.,1.)))
			surface.add_vertex(v)

func _grass_mesh(seed:int)->ArrayMesh:
	var rr:=RandomNumberGenerator.new();rr.seed=seed
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Mixed low bitter herbs and dried seed-head grasses, not uniform spikes.
	var hues:=[Color(.35,.38,.19),Color(.43,.42,.23),Color(.30,.37,.19),Color(.53,.46,.26)]
	var brush:=seed%3==0
	for i in 24:
		var a:=rr.randf()*TAU
		var d:=rr.randf_range(.018,.32)
		var rp:=Vector3(cos(a)*d,-.035,sin(a)*d)
		var h:=rr.randf_range(.19,.61)*(1.-d*.92)
		var w:=rr.randf_range(.012,.028)*(1.5 if brush else 1.)
		var lean:=rr.randf_range(.08,.38)
		var pigment:Color=hues[i%hues.size()]
		_blade(st,rp,a+rr.randf_range(-.70,.70),h,w,lean,pigment)
	for i in (8 if brush else 5):
		var a:=rr.randf()*TAU
		var d:=rr.randf_range(.10,.28)
		var rp:=Vector3(cos(a)*d,-.035,sin(a)*d)
		var h:=rr.randf_range(.33,.66)
		var lean:=rr.randf_range(.05,.13)
		var dir:=Vector3(cos(a),0.,sin(a))
		_blade(st,rp,a,h,.013,lean,hues[1])
		var head:=rp+Vector3.UP*h*.89+dir*lean
		var husk:=Color(.54,.47,.28).lerp(Color(.64,.54,.32),rr.randf())
		_seed(st,head,rr.randf_range(.07,.135),a,.024 if brush else .017,husk)
	var mesh:=st.commit()
	# Include the tiny (<= 2.8 cm world) gust envelope even at a frustum edge;
	# original vertices and actual instance placements remain bit-identical.
	mesh.custom_aabb=mesh.get_aabb().grow(.045)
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
					for k in rng.randi_range(3,6):
						var p:Vector2=join+heading*rng.randf_range(-2.1,2.1)+n*(half+rng.randf_range(1.75,5.8))
						if total>=2080 or not safe_plant.call(p,3):continue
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
				t+=rng.randf_range(3.6,8.2)
	for key:Vector3i in sums:
		var bunch:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=variants[key.z]
		mm.instance_count=sums[key].size()
		for i in mm.instance_count:mm.set_instance_transform(i,sums[key][i])
		bunch.multimesh=mm
		bunch.position=Vector3(float(key.x)*CELL,0.,float(key.y)*CELL)
		bunch.visibility_range_end=116.
		bunch.visibility_range_end_margin=8.
		bunch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(bunch)
	# These protected wall bases are independent of ordinary roadside grass.
	if is_inside_tree() and bool(get_viewport().get_meta(&"orom_ultra",false)):
		var bank := BANKS.new()
		bank.name = "ProtectedWallHerbs"
		add_child(bank)
		bank.build(roads,elevation,safe_plant)
	return total
