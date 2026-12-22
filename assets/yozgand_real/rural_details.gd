extends Node3D
## Fictional environmental storytelling. No electrical utility or private-yard survey.
## Cache four shared prop models; spatial batches, no per-prop nodes, no process or physics.
const SITES: JSON = preload("res://assets/yozgand_real/rural_sites.json")
const CELL := 96.0
const WOOD := Color("#82705c")
const DARK := Color("#534e41")
const GALV := Color("#686d69")
const GLAZE := Color("#abc7bf")
const FOL := [Color("#42583a"),Color("#60723e"),Color("#7c8650"),Color("#536c41"),Color("#78894e")]
var mat: StandardMaterial3D
var leafmat:StandardMaterial3D
var foliage_tool:SurfaceTool
var leaf_tris:=0
var st: SurfaceTool
var tris := 0
var records := {}
var cable_st := {}
var cable_counts := {}
var metrics := {}
var models := {}
var garden_positions := []
var pole_positions := []
var heights: Callable

func face(a:Vector3,b:Vector3,c:Vector3,col:Color)->void:
	var n:Vector3=(c-a).cross(b-a).normalized()
	if n.length_squared()<0.1:return
	for p in [a,b,c]:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(p)
	tris+=1

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color)->void:
	face(a,b,c,col);face(a,c,d,col)

func tube(a:Vector3,b:Vector3,r1:float,r2:float,col:Color,sides:int=5,cap:bool=false)->void:
	var d:=a.direction_to(b)
	var u:=d.cross(Vector3.FORWARD if absf(d.z)<.86 else Vector3.RIGHT).normalized()
	var v:=d.cross(u)
	for i in sides:
		var u1:Vector3=u*cos(TAU*i/sides)+v*sin(TAU*i/sides)
		var u2:Vector3=u*cos(TAU*(i+1)/sides)+v*sin(TAU*(i+1)/sides)
		quad(a+u1*r1,b+u1*r2,b+u2*r2,a+u2*r1,col.darkened(.06*float(i%3)))
		if cap:face(b,b+u2*r2,b+u1*r2,col.lightened(.055))

func box(p:Vector3,sz:Vector3,col:Color)->void:
	var q:=sz*.5
	var a:=p+Vector3(-q.x,-q.y,-q.z);var b:=p+Vector3(q.x,-q.y,-q.z)
	var c:=p+Vector3(q.x,-q.y,q.z);var d:=p+Vector3(-q.x,-q.y,q.z)
	var u:=Vector3.UP*sz.y
	quad(a,b,b+u,a+u,col)
	quad(b,c,c+u,b+u,col.darkened(.08))
	quad(c,d,d+u,c+u,col.darkened(.04))
	quad(d,a,a+u,d+u,col)
	quad(a+u,b+u,c+u,d+u,col.lightened(.04))

func new_tool()->SurfaceTool:
	var t:=SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	t.set_material(mat)
	return t

func pole(near:bool)->void:
	# Integrated timber butt, sun-grey taper and resin-dark base. Local X points across the road line.
	var base:=Vector3(.08,0,0);var top:=Vector3(0,7.7,.04)
	tube(base-Vector3.UP*.42,top,.168,.10,WOOD,7 if near else 4,true)
	box(Vector3(0,7.23,.06),Vector3(1.92,.14,.15),DARK)
	if not near:return
	tube(base-Vector3.UP*.05,base+Vector3.UP*.75,.17,.16,DARK)
	for x:float in [-.73,.73]:
		tube(Vector3(0,6.77,.07),Vector3(x,7.25,.07),.043,.04,GALV,4)
		box(Vector3(x,7.43,.06),Vector3(.066,.30,.07),GALV)
		for j in 2:
			var y:=7.46+j*.074
			tube(Vector3(x,y,.06),Vector3(x,y+.055,.06),.072,.058,GLAZE,6,true)
	tube(Vector3(0,7.72,.04),Vector3(0,7.87,.04),.065,.048,GLAZE,6,true)
	tube(base+Vector3.UP*.99,base+Vector3.UP*1.07,.168,.164,GALV,7)

func fruit(p:Vector3,tint:Color)->void:
	# Small individual opaque berries in a drooping bunch; far LOD omits them.
	var stem:=p+Vector3.UP*.085
	tube(p,stem,.009,.006,WOOD,3)
	for k in 6:
		var level:=0 if k<3 else (1 if k<5 else 2)
		var a:=k*2.39996
		var center:=p+Vector3(cos(a)*(.033 if level<2 else 0.0),-.044*level,sin(a)*(.036 if level<2 else 0.0))
		var r:=.037 if level<2 else .030
		var crown:=center+Vector3.UP*r;var tip:=center-Vector3.UP*r
		for i in 4:
			var b:=center+Vector3(cos(i*TAU/4),0,sin(i*TAU/4))*r
			var c:=center+Vector3(cos((i+1)*TAU/4),0,sin((i+1)*TAU/4))*r
			face(crown,c,b,tint.lightened(.08));face(b,c,tip,tint)

func leaf_spray(mid:Vector3,dir:Vector3,w:float,length:float,tilt:float,variant:int,tone:Color)->void:
	var e:=Vector3(-dir.z,0,dir.x).normalized()
	var axis:=(dir+Vector3.UP*tilt).normalized()
	var rel=[[-.54,0.0],[.54,0.0],[-.50,.53],[.5,.53],[-.43,1.0],[.43,1.0]]
	var pts:=[]
	var uvs:=[]
	for v in rel:
		var x:float=v[0];var z:float=v[1]
		pts.append(mid+e*w*x+axis*length*z+Vector3.UP*(sin(z*PI)*.11-z*z*.065))
		uvs.append(Vector2((variant+(.5+x*.89))*.5,.987-z*.976))
	var normal:=(Vector3.UP+dir*minf(.65,absf(tilt)*.3)).normalized()
	for i in [0,1,2,2,1,3,2,3,4,4,3,5]:
		foliage_tool.set_normal(normal);foliage_tool.set_uv(uvs[i]);foliage_tool.set_color(tone);foliage_tool.add_vertex(pts[i])
	leaf_tris+=4

func trellis(near:bool,v:int)->void:
	var rng:=RandomNumberGenerator.new();rng.seed=83528+v*91
	for x:float in [-2.15,2.15]:
		for z:float in [-1.13,1.13]:
			tube(Vector3(x, -.45,z),Vector3(x*.99,2.32,z),.080,.065,WOOD,5 if near else 3,true)
			if near:
				tube(Vector3(x,-.12,z),Vector3(x,.13,z),.16,.12,Color("#a49b86"),6,true)
				tube(Vector3(x*.99,2.12,z),Vector3(x*.99,2.22,z),.087,.086,DARK)
		tube(Vector3(x,2.23,-1.28),Vector3(x,2.26,1.3),.064,.062,WOOD,4)
	for z:float in [-1.12,1.12]:
		tube(Vector3(-2.40,2.26,z),Vector3(2.36,2.3,z),.067,.051,WOOD,4)
	if near:
		for i in 6:
			var x:float=-2.0+i*.82
			tube(Vector3(x,2.30,-1.21),Vector3(x+.08,2.32,1.2),.028,.023,WOOD,4)
	for x:float in [-1.62,1.80]:
		var a:=Vector3(x,-.13,1.04);var b:=Vector3(x-.15,.76,1.12);var c:=Vector3(x+.21,1.59,1.02);var d:=Vector3(x,2.27,.77)
		tube(a,b,.085,.066,DARK,4);tube(b,c,.066,.048,DARK,4);tube(c,d,.048,.032,DARK,4)
		if near:tube(c,Vector3(x-.49,2.22,.8),.028,.02,WOOD,4)
	# Near: a translucent-looking silhouette made from opaque, alpha-tested foliage.
	# Sun-facing canes carry leaf sprays across the training wires; loose shoots drape below the eaves.
	if near:
		for i in 8:
			var x:float=-2.1+i*.60
			var main:=Vector3(x-.1,2.29,-.99)
			tube(main,Vector3(x+.02,2.40,.21),.023,.015,DARK,3)
			tube(Vector3(x+.02,2.40,.21),Vector3(x-.09,2.34,1.16),.015,.009,WOOD,3)
			for j in 9:
				var z:float=-1.04+j*.267
				var k:=1 if j%2 else -1
				var dir:=Vector3(k*rng.randf_range(.7,1.0),0,rng.randf_range(-.82,.82)).normalized()
				var p:=Vector3(x+rng.randf_range(-.16,.16),2.39+rng.randf_range(-.09,.11),z)
				var tone:=Color("#96a866").lerp(Color("#647f4c"),rng.randf_range(.03,.92))
				leaf_spray(p,dir,rng.randf_range(.50,.79),rng.randf_range(.53,.97),rng.randf_range(-.42,.23),j%2,tone)
			for edge:float in [-1.0,1.0]:
				var p:=Vector3(x,2.36,edge*1.14)
				leaf_spray(p,Vector3(rng.randf_range(-.38,.38),0,edge).normalized(),.54,rng.randf_range(.41,.82),rng.randf_range(-1.85,-.77),i%2,Color("#88994f"))
				if (i+v)%2==0:
					var dest:=p+Vector3(.08,-.19,edge*.025)
					tube(p,dest,.009,.005,WOOD,3)
					fruit(dest,Color("#4c3d52") if v==0 else Color("#a29951"))
	else:
		for i in 6:
			for j in 3:
				if rng.randf()<.11:continue
				var x:float=-2.25+4.5*(i+.5)/6+rng.randf_range(-.12,.12);var z:float=-1.23+2.46*(j+.5)/3+rng.randf_range(-.10,.1)
				var m:=Vector3(x,2.33+rng.randf_range(.0,.13),z)
				var q:=m+Vector3(-.07,.055,.02)
				var ring:=[m+Vector3(-.65,-.08,-.28),m+Vector3(-.25,-.07,-.51),m+Vector3(.58,-.09,-.29),m+Vector3(.43,-.12,.43),m+Vector3(-.17,-.1,.57),m+Vector3(-.60,-.10,.23)]
				var col:Color=FOL[rng.randi_range(0,FOL.size()-1)]
				for k in ring.size():face(ring[k],ring[(k+1)%ring.size()],q,col)
	if near:
		# Small open harvest crate; pale slats, visible spaces, ladder-stacked corners.
		var mid:=Vector3(-1.26,.17,.24)
		box(mid+Vector3(0,-.13,0),Vector3(.70,.06,.47),WOOD)
		for x:float in [-.31,.31]:
			for z:float in [-.20,.20]:box(mid+Vector3(x,.035,z),Vector3(.044,.34,.044),DARK)
		for y:float in [-.057,.078]:
			for z:float in [-.214,.214]:box(mid+Vector3(0,y,z),Vector3(.70,.1,.026),Color("#b18e61"))
			for x:float in [-.334,.334]:box(mid+Vector3(x,y,0),Vector3(.026,.1,.45),Color("#ad8c61"))

func tool_mesh()->ArrayMesh:
	st.index()
	return st.commit()

func make(kind:String,near:bool)->ArrayMesh:
	tris=0;leaf_tris=0;st=new_tool()
	foliage_tool=SurfaceTool.new();foliage_tool.begin(Mesh.PRIMITIVE_TRIANGLES);foliage_tool.set_material(leafmat)
	if kind=="pole":pole(near)
	else:trellis(near,0 if kind=="grape_a" else 1)
	var m:=tool_mesh()
	if leaf_tris>0:
		foliage_tool.index();foliage_tool.commit(m)
	metrics[kind+("_near_tris" if near else "_far_tris")]=tris+leaf_tris
	return m

func put(kind:String,at:Vector3,angle:float)->void:
	var cell:=Vector2i(floori(at.x/CELL),floori(at.z/CELL))
	var key:=[kind,cell]
	if not records.has(key):records[key]=[]
	records[key].append(Transform3D(Basis(Vector3.UP,angle),at-cell_origin(cell)))

func cell_origin(c:Vector2i)->Vector3:return Vector3((c.x+.5)*CELL,0,(c.y+.5)*CELL)
func ground(a:Array)->Vector3:return Vector3(a[0],float(heights.call(a[0],a[1])),a[1])
func wire(a:Vector3,b:Vector3)->void:
	var center:=(a+b)*.5
	var cell:=Vector2i(floori(center.x/CELL),floori(center.z/CELL))
	var org:=cell_origin(cell)
	if not cable_st.has(cell):cable_st[cell]=new_tool();cable_counts[cell]=0
	st=cable_st[cell];tris=0
	var sag:=clampf(a.distance_to(b)*.015,.38,.82)
	for j in 5:
		var t:=float(j)/5;var f:=float(j+1)/5
		var p:=a.lerp(b,t)-Vector3.UP*(4.0*t*(1-t)*sag)-org
		var q:=a.lerp(b,f)-Vector3.UP*(4.0*f*(1-f)*sag)-org
		tube(p,q,.026,.026,Color("#494a43"),3)
	cable_counts[cell]+=tris

func safe_garden(p:Vector3,fol:Array)->bool:
	# Large crowns may overlap the outer leaves, never occupy the trellis itself.
	for f in fol:
		var kind:int=int(f[2]);var rad:=4.7 if kind<=2 else 3.4
		if Vector2(p.x,p.z).distance_squared_to(Vector2(f[0],f[1]))<rad*rad:return false
	return true

func build(elevation:Callable,fol:Array=[])->Dictionary:
	heights=elevation
	mat=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=true;mat.roughness=.96
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	leafmat=mat.duplicate() as StandardMaterial3D
	leafmat.albedo_texture=preload("res://assets/yozgand_real/rural_grape_sprigs.png")
	leafmat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR;leafmat.alpha_scissor_threshold=.38
	leafmat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sit:Dictionary=SITES.data
	var pc:=0;var sc:=0;var gc:=0
	for row in sit["pole_runs"]:
		var high:=[];var left:=[];var right:=[]
		for i in row.size():
			var p:=ground(row[i])
			var before:=ground(row[maxi(i-1,0)]);var after:=ground(row[mini(i+1,row.size()-1)])
			var h:=Vector2(after.x-before.x,after.z-before.z).normalized()
			var across:=Vector3(-h.y,0,h.x)
			# Rollouts use consistent world order for all runs; crossarms perpendicular to cable direction.
			put("pole",p,atan2(-across.z,across.x));pc+=1;pole_positions.append([p.x,p.z])
			high.append(p+Vector3.UP*7.84);left.append(p+Vector3.UP*7.57+across*.73);right.append(p+Vector3.UP*7.57-across*.73)
		for i in range(1,row.size()):
			wire(left[i-1],left[i]);wire(right[i-1],right[i]);wire(high[i-1],high[i]);sc+=1
	for group in sit["garden_sites"]:
		for candidate in group["candidates"]:
			var pos:=ground(candidate)
			if not safe_garden(pos,fol):continue
			put("grape_a" if gc%2==0 else "grape_b",pos,-deg_to_rad(group["yaw"]))
			garden_positions.append([pos.x,pos.z]);gc+=1;break
	for kind in ["pole","grape_a","grape_b"]:models[kind]=[make(kind,true),make(kind,false)]
	for key in records:
		var kind:String=key[0];var at:Vector3=cell_origin(key[1]);var rows:Array=records[key]
		for n in 2:
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=models[kind][n];mm.instance_count=rows.size()
			for i in rows.size():mm.set_instance_transform(i,rows[i])
			var node:=MultiMeshInstance3D.new();node.multimesh=mm;node.position=at;add_child(node)
			var boundary:=145.0 if kind=="pole" else 110.0
			node.visibility_range_begin=0 if n==0 else boundary
			node.visibility_range_end=boundary if n==0 else (470.0 if kind=="pole" else 370.0)
			if n==1:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for cell in cable_st:
		st=cable_st[cell]
		var node:=MeshInstance3D.new();node.mesh=tool_mesh();node.position=cell_origin(cell);node.visibility_range_end=255.0
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node)
	metrics["pole_count"]=pc;metrics["wired_spans"]=sc;metrics["garden_count"]=gc
	metrics["cable_triangles"]=sc*3*5*6;metrics["chunk_mesh_instances"]=get_child_count()
	metrics["garden_centers"]=garden_positions
	return metrics

## The central timber, not the crossarm or overhead wires.
func collect_wood_contacts(index:Node3D)->void:
	for key:Array in records:
		if key[0]!="pole":continue
		var offset:=Transform3D(Basis.IDENTITY,cell_origin(key[1]))
		for pose:Transform3D in records[key]:
			index.record(transform*offset*pose,Vector3(.08,-.35,0),Vector3(0,7.7,.04),.115)
