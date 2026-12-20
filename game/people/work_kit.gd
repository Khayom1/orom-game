extends RefCounted
## Shared, single-surface props. Shapes are rendered geometry only, not physics
## props, UI, gameplay pickups or duplicated texture uploads.
static var meshes:Dictionary={}
static func kind(p:Dictionary)->String:
	if p.category=="student":return "exercise"
	match String(p.role):
		"teaching":return "lesson"
		"health_service","clinic_admin":return "clinic"
		"public_reception":return "desk"
		"orchard_work","gardening","food_processing","baker":return "basket"
		"shop_work","cold_storage","water_service","transport","minibus_service":return "ledger"
	return ""
static func tri(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color)->void:
	var n:=(b-a).cross(c-a).normalized()
	for v:Vector3 in [a,c,b]:
		s.set_color(color.srgb_to_linear());s.set_normal(n);s.add_vertex(v)
static func quad(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color)->void:
	tri(s,a,b,c,col);tri(s,a,c,d,col)
static func prism(s:SurfaceTool,n:int,lo:float,hi:float,origin:Vector3,height:float,tint:Color)->void:
	for i in n:
		var a:=TAU*i/n;var b:=TAU*(i+1)/n
		var v:=Vector3(cos(a),0,sin(a));var w:=Vector3(cos(b),0,sin(b))
		var u:=origin+Vector3.UP*height
		quad(s,origin+lo*v,u+hi*v,u+hi*w,origin+lo*w,tint)
		tri(s,u,u+hi*w,u+hi*v,tint.lightened(.08));tri(s,origin,origin+lo*v,origin+lo*w,tint.darkened(.1))
static func box(s:SurfaceTool,center:Vector3,size:Vector3,col:Color)->void:
	var m:=BoxMesh.new();m.size=size;var a:=m.surface_get_arrays(0)
	var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	for ix:int in a[Mesh.ARRAY_INDEX]:
		s.set_color(col.srgb_to_linear());s.set_normal(normals[ix]);s.add_vertex(vs[ix]+center)
static func get_mesh(k:String)->ArrayMesh:
	if meshes.has(k):return meshes[k]
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=.88;mat.cull_mode=BaseMaterial3D.CULL_DISABLED;s.set_material(mat)
	if k=="basket":
		var wheat:=Color("#977146")
		# Woven rims and a single arched handle, fruit visible between the rim
		# and the carrier's fingers (the hand origin lies at the top of the arch).
		prism(s,12,.106,.156,Vector3(0,-.252,0),.126,wheat)
		for i in 3:prism(s,12,.116+.015*i,.120+.015*i,Vector3(0,-.228+.040*i,0),.009,wheat.darkened(.16))
		for ix in 10:
			var a:=PI*ix/10.;var b:=PI*(ix+1)/10.
			var p:=Vector3(cos(a)*.142,-.122+sin(a)*.125,0)
			var q:=Vector3(cos(b)*.142,-.122+sin(b)*.125,0)
			quad(s,p+Vector3(0,0,-.010),p+Vector3(0,0,.010),q+Vector3(0,0,.010),q+Vector3(0,0,-.010),wheat.lightened(.11))
		for ix in 7:
			var a:=TAU*ix/7.;var p:=Vector3(cos(a)*.085,-.137,sin(a)*.085)
			var fruit:=Color("#94703d") if ix%2 else Color("#a4543e")
			prism(s,7,.018,.036,p,.024,fruit);prism(s,7,.036,.017,p+Vector3.UP*.024,.022,fruit.lightened(.14))
	else:
		var cover:=Color("#435c69")
		match k:
			"exercise":cover=Color("#698769")
			"lesson":cover=Color("#6f4737")
			"clinic":cover=Color("#558078")
			"desk":cover=Color("#56667b")
			"ledger":cover=Color("#82704d")
		var size:=Vector3(.127,.008,.192) if k=="exercise" else Vector3(.171,.008,.238)
		var off:=Vector3(0,0,size.z*.36)
		box(s,off+Vector3.DOWN*.008,size,cover.darkened(.14))
		box(s,off+Vector3.UP*.002,size*Vector3(.965,2.2,.966),Color("#d9d2b7"))
		box(s,off+Vector3.UP*.014,size,cover)
		box(s,off+Vector3(-size.x*.43,.020,0),Vector3(.012,.004,.202 if k!="exercise" else .163),cover.lightened(.26))
		box(s,off+Vector3(.019,.020,.022),Vector3(.054,.002,.029),Color("#cabf9b"))
		if k in ["clinic","desk"]:
			box(s,off+Vector3(0,.022,size.z*.42),Vector3(.075,.009,.024),Color("#939287"))
	s.index();var out:=s.commit();meshes[k]=out;return out
