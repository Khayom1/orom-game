extends RefCounted
## One shared lit surface per archetype; original geometry, no outside assets.
var t:SurfaceTool
var mat:StandardMaterial3D
const CONCRETE=Color("#a5a198")
const WASH=Color("#dbd6c7")
const IRON=Color("#55585a")
const BOLT=Color("#9b9d9a")
const WOOD=Color("#695f50")
const CERAMIC=Color("#7b9189")
const CABLE=Color("#434445")
func _init()->void:
	mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=true
	mat.roughness=.77;mat.metallic_specular=.33
func begin()->void:
	t=SurfaceTool.new();t.begin(Mesh.PRIMITIVE_TRIANGLES);t.set_material(mat)
func finish()->ArrayMesh:
	t.index()
	return t.commit()
func tri(a:Vector3,b:Vector3,c:Vector3,n:Vector3,col:Color)->void:
	if (b-a).cross(c-a).dot(n)>0.:
		var tmp:=b;b=c;c=tmp
	for p:Vector3 in [a,b,c]:
		t.set_normal(n);t.set_color(col);t.add_vertex(p)
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,col:Color)->void:
	tri(a,b,c,n,col);tri(a,c,d,n,col)
func box(c:Vector3,size:Vector3,col:Color)->void:
	var h:=size*.5
	for axis in 3:
		var j:=(axis+1)%3;var k:=(axis+2)%3
		for s:float in [-1.,1.]:
			var nn:=Vector3.ZERO;nn[axis]=s
			var b:=c+nn*h[axis]
			var v:=Vector3.ZERO;v[j]=h[j]
			var w:=Vector3.ZERO;w[k]=h[k]
			quad(b-v-w,b+v-w,b+v+w,b-v+w,nn,col)
func rod(a:Vector3,b:Vector3,r0:float,r1:float,col:Color,n:int=8)->void:
	var act:Vector3=(b-a).normalized()
	var u:Vector3=act.cross(Vector3.FORWARD if absf(act.z)<.85 else Vector3.RIGHT).normalized()
	var v:Vector3=act.cross(u)
	for i in n:
		var p:=u*cos(TAU*i/n)+v*sin(TAU*i/n)
		var q:=u*cos(TAU*(i+1)/n)+v*sin(TAU*(i+1)/n)
		var c:=col.darkened(.028 if i%3==0 else .0)
		var normal:=((p+q)*.5+act*((r0-r1)/a.distance_to(b))).normalized()
		quad(a+r0*p,a+r0*q,b+r1*q,b+r1*p,normal,c)
		tri(b+r1*p,b+r1*q,b,act,c)
		tri(a+r0*p,a,a+r0*q,-act,c)
func pin(x:float)->void:
	rod(Vector3(x,9.31,0),Vector3(x,9.87,0),.032,.029,BOLT,6)
	for j in 3:
		var y:=9.46+.11*j
		rod(Vector3(x,y,0),Vector3(x,y+.055,0),.105,.064,CERAMIC,10)
		rod(Vector3(x,y+.055,0),Vector3(x,y+.105,0),.062,.058,CERAMIC,9)
	rod(Vector3(x,9.8,0),Vector3(x,9.89,0),.062,.055,CERAMIC,8)
func pole(unit:bool)->ArrayMesh:
	begin()
	# Concrete butt and octagonal taper, pale lime-painted lower portion,
	# weathered crests, galvanised bands, hazard enamel and inspection plate.
	rod(Vector3(0,-.22,0),Vector3(0,.13,0),.33,.30,Color("#9a9687"),8)
	rod(Vector3(0,.12,0),Vector3(0,1.46,0),.216,.198,WASH)
	rod(Vector3(0,1.46,0),Vector3(0,9.36,0),.198,.123,CONCRETE)
	for y:float in [1.465,8.34,9.06]:
		var r:=lerpf(.199,.125,(y-1.46)/7.9)+.009
		rod(Vector3(0,y,0),Vector3(0,y+.046,0),r,r,IRON)
	box(Vector3(.0,2.68,.18),Vector3(.154,.183,.014),Color("#ccab50"))
	tri(Vector3(-.055,2.653,.190),Vector3(.055,2.653,.190),Vector3(0,2.739,.190),Vector3.BACK,IRON)
	box(Vector3(.0,2.37,.187),Vector3(.108,.092,.017),Color("#3a464b"))
	# Paired steel channels and braces are silhouetted from either direction.
	for z:float in [-.115,.115]:
		box(Vector3(0,9.275,z),Vector3(2.58,.125,.084),IRON)
		rod(Vector3(.04,8.38,z),Vector3(1.01,9.24,z),.037,.037,IRON,5)
		rod(Vector3(-.04,8.38,z),Vector3(-1.01,9.24,z),.037,.037,IRON,5)
	for x:float in [-1.12,0.,1.12]:
		box(Vector3(x,9.33,0),Vector3(.162,.05,.35),BOLT);pin(x)
	if unit:
		# Fictional local distribution apparatus; geometric cooling fins,
		# porcelain terminals and an enclosure. Nothing interactive/electrical.
		box(Vector3(.37,4.92,0),Vector3(.78,.14,.87),IRON)
		rod(Vector3(.13,4.13,0),Vector3(.72,4.87,0),.055,.055,IRON)
		box(Vector3(.65,5.48,0),Vector3(.72,1.02,.71),Color("#767e70"))
		box(Vector3(.65,6.0,0),Vector3(.83,.08,.82),Color("#687264"))
		for j in 9:
			box(Vector3(.37+.07*j,5.48,.398),Vector3(.033,.82,.12),Color("#646f64"))
		for z:float in [-.24,0.,.24]:
			rod(Vector3(.64,6.02,z),Vector3(.64,6.24,z),.068,.043,CERAMIC,8)
			rod(Vector3(.64,6.24,z),Vector3(.33,7.02,z),.023,.023,CABLE,4)
			rod(Vector3(.33,7.02,z),Vector3(.14,8.25,z),.023,.023,CABLE,4)
	return finish()
func wire()->ArrayMesh:
	# Unit span along local Z; transforms shear upwards for unequal pole
	# heights. Cross section uses X/Y only, so it never stretches with span.
	begin()
	const STEPS:=12
	const RAD:=.023
	for i in STEPS:
		var u:=float(i)/STEPS;var v:=float(i+1)/STEPS
		var a:=Vector3(0,-4.*u*(1.-u),u);var b:=Vector3(0,-4.*v*(1.-v),v)
		for k in 6:
			var na:=Vector3(cos(TAU*k/6),sin(TAU*k/6),0)
			var nb:=Vector3(cos(TAU*(k+1)/6),sin(TAU*(k+1)/6),0)
			quad(a+na*RAD,a+nb*RAD,b+nb*RAD,b+na*RAD,(na+nb).normalized(),CABLE)
	return finish()
