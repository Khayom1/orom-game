extends RefCounted
## A small visual batch for H02's level hall and the elder's furnished room.
## Existing furniture positions, portals, glazing, support and physics stay put.
const FINISH := preload("res://assets/panj_housing/H02/h02_ordinary_finish.gdshader")
const INDIGO := Color("#63848b")
const LINEN := Color("#aebbab")
const CEDAR := Color("#8c6749")
const WALNUT := Color("#77553f")
const PLASTER := Color("#c6b39b")
const FLOORBOARD := Color("#b6a48c")
const LAMP := Color("#ccb786")

var vertex := PackedVector3Array()
var normal := PackedVector3Array()
var uv := PackedVector2Array()
var kind := PackedVector2Array()
var color := PackedColorArray()
var indices := PackedInt32Array()

static func build() -> MeshInstance3D:
	var source := new()
	source._hall()
	source._elder()
	source._workday_cubby()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = source.vertex
	a[Mesh.ARRAY_NORMAL] = source.normal
	a[Mesh.ARRAY_TEX_UV] = source.uv
	a[Mesh.ARRAY_TEX_UV2] = source.kind
	a[Mesh.ARRAY_COLOR] = source.color
	a[Mesh.ARRAY_INDEX] = source.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new()
	mat.shader = FINISH
	var instance := MeshInstance3D.new()
	instance.name = &"H02ElderAndEntryFinish"
	instance.mesh = mesh
	instance.material_override = mat
	instance.visibility_range_end = 29.0
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return instance

func _hall() -> void:
	# Retain the authored patterned runner and unfurnished corridor.
	# The surface-height threshold is a paint/finish only, not a step.
	_top(-.572,.572,-5.140,-4.825,.005,Color("#978873"),3.0)
	for x in [-.843,.843]:
		# Keep every doorway and the entrance leaf completely clear.
		for span in [Vector2(-3.985,-3.716),Vector2(-2.341,-.449),Vector2(.84,2.621),Vector2(3.96,5.019)]:
			_box(Vector3(x,.072,(span.x+span.y)*.5),Vector3(.021,.119,span.y-span.x),CEDAR,3.0)
			_box(Vector3(x,.132,(span.x+span.y)*.5),Vector3(.025,.013,span.y-span.x),WALNUT,3.0)
			# Lighter low lime dado contrasts the original dark wood jambs.
			# Its visible plane is just 5 mm inside the stock wall plane.
			var z0: float = span.x if x>0.0 else span.y
			var z1: float = span.y if x>0.0 else span.x
			var face_x := .845 if x>0.0 else -.845
			_quad(Vector3(face_x,.126,z0),Vector3(face_x,.126,z1),
				Vector3(face_x,.846,z1),Vector3(face_x,.846,z0),PLASTER,4.0)
			_box(Vector3(x,.846,(span.x+span.y)*.5),Vector3(.018,.032,span.y-span.x),CEDAR,3.0)

	# Contrast at the elder door, lying right on the existing jamb face.
	for z in [2.625,3.939]:
		_box(Vector3(-.816,.522,z),Vector3(.022,.962,.060),CEDAR.lightened(.13),3.0)
	# Subdued end-panel and sill below the existing clear window; no storage
	# where the level hall terminates or a doorway needs maneuvering space.
	_quad(Vector3(.820,.128,5.054),Vector3(-.821,.128,5.054),Vector3(-.821,.822,5.054),Vector3(.820,.822,5.054),PLASTER,4.0)
	_box(Vector3(0,.837,5.047),Vector3(1.639,.032,.031),CEDAR,3.0)

func _elder() -> void:
	# Wide, matte bedroom boards are flush with the original slab. Preserve
	# the bare door opening and the level passage to the adjacent washroom.
	_top(-5.047,-.977,1.791,5.052,.006,FLOORBOARD,1.0)
	# A shaped quilt remains on the original single bed. The fold follows the
	# top of its exact blanket area and does not change the width of the aisle.
	_quilt(-4.466,-3.474,3.028,4.271,.605,INDIGO,2.0,8,8,.013)
	_quad(Vector3(-3.476,.573,3.023),Vector3(-4.464,.573,3.023),
		Vector3(-4.464,.606,3.023),Vector3(-3.476,.606,3.023),INDIGO.darkened(.07),2.0)
	_quilt(-4.307,-3.633,4.477,4.789,.724,LINEN,2.0,5,4,.017)
	# The original high-backed armchair gets a dressed insert, inside its
	# original arms and foot print rather than another loose chair or a rug.
	_quilt(-2.240,-1.820,4.212,4.589,.515,Color("#96836c"),2.0,5,5,.033)
	_quad(Vector3(-1.814,.568,4.611),Vector3(-2.246,.568,4.611),
		Vector3(-2.246,1.020,4.611),Vector3(-1.814,1.020,4.611),LINEN,2.0)
	# Wood edge where the older resident already reaches; everything is
	# attached to the stock bedside table / reachable shelf, not the walkway.
	_top(-3.408,-2.831,4.373,4.888,.495,CEDAR,3.0)
	_box(Vector3(-3.15,.504,4.434),Vector3(.225,.017,.107),WALNUT,3.0)
	_top(-3.245,-3.052,4.391,4.477,.514,LAMP.darkened(.12),2.0)
	_box(Vector3(-3.15,.519,4.381),Vector3(.048,.014,.015),Color("#a89b72"),5.0)
	_spectacles(Vector3(-3.15,.528,4.430))
	_top(-5.035,-4.585,1.804,2.553,.804,CEDAR,3.0)
	_box(Vector3(-4.807,.829,2.416),Vector3(.124,.044,.152),Color("#786657"),3.0)
	# Reflected daylight expressed by a shallow trowelled lining only below
	# the original two windows. Sill and glazing remain separate and usable.
	_quad(Vector3(-5.055,.12,5.035),Vector3(-5.055,.12,1.789),
		Vector3(-5.055,.875,1.789),Vector3(-5.055,.875,5.035),PLASTER,4.0)
	_quad(Vector3(-.996,.12,5.053),Vector3(-5.037,.12,5.053),
		Vector3(-5.037,.798,5.053),Vector3(-.996,.798,5.053),PLASTER,4.0)
	_box(Vector3(-5.044,.802,3.444),Vector3(.021,.028,3.19),CEDAR,3.0)
	_box(Vector3(-3.019,.802,5.035),Vector3(4.032,.029,.026),CEDAR,3.0)
	# Rear aperture at (-2.94, z=5.20); its existing cedar sill top
	# is 0.955 m. No facet in the glazing or outside the stock sill.
	_top(-3.748,-2.132,5.063,5.131,.958,CEDAR,3.0)

func _workday_cubby() -> void:
	# The existing indoor storage belongs to Shirin, a health worker. Add
	# simple covered fabric and the handle of a work bag, no personal papers
	# or clinical equipment in the family home.
	_top(1.144,1.656,-4.500,-4.113,1.485,CEDAR,3.0)
	_box(Vector3(1.427,1.507,-4.31),Vector3(.223,.043,.204),Color("#7f938b"),2.0)
	_box(Vector3(1.431,1.525,-4.403),Vector3(.210,.017,.035),Color("#adb2a2"),2.0)
	_box(Vector3(1.381,.448,-4.678),Vector3(.153,.018,.020),WALNUT,3.0)
	for x in [1.311,1.452]:
		_box(Vector3(x,.423,-4.674),Vector3(.019,.060,.021),WALNUT,3.0)

func _spectacles(o:Vector3) -> void:
	var dark := Color("#625344")
	for side in [-1.0,1.0]:
		var c := o + Vector3(side*.049,0,0)
		for j in 8:
			var a := TAU*float(j)/8.0
			var b := TAU*float(j+1)/8.0
			var a0 := Vector3(.044*cos(a),0,.022*sin(a))
			var b0 := Vector3(.044*cos(b),0,.022*sin(b))
			_quad(c+a0,c+a0*.76,c+b0*.76,c+b0,dark,5.0)
		_box(c+Vector3(side*.043,.002,.018),Vector3(.007,.006,.042),dark,5.0)
	_box(o+Vector3(0,0,.004),Vector3(.021,.005,.006),dark,5.0)

func _quilt(x0:float,x1:float,z0:float,z1:float,y:float,tint:Color,k:float,nx:int,nz:int,amp:float) -> void:
	var start := vertex.size()
	for j in nz+1:
		var v := float(j)/float(nz)
		for i in nx+1:
			var u := float(i)/float(nx)
			var soft := sin(PI*u)*sin(PI*v)
			var h := amp * soft * (.62 + .38*sin(u*2.5*PI+v*PI))
			vertex.append(Vector3(lerpf(x0,x1,u),y+h,lerpf(z0,z1,v)))
			normal.append(Vector3(-.07*cos(u*2.5*PI)*soft,1,-.045*cos(v*PI)*soft).normalized())
			uv.append(Vector2(u,v))
			kind.append(Vector2(k,0))
			color.append(tint.srgb_to_linear())
	for j in nz:
		for i in nx:
			var a := start + j*(nx+1)+i
			var b := a+(nx+1)
			indices.append_array([a,b+1,b,a,a+1,b+1])

func _top(x0:float,x1:float,z0:float,z1:float,y:float,tint:Color,k:float) -> void:
	_quad(Vector3(x0,y,z1),Vector3(x1,y,z1),Vector3(x1,y,z0),Vector3(x0,y,z0),tint,k)

func _box(pos:Vector3,dim:Vector3,tint:Color,k:float) -> void:
	var a := pos-dim*.5
	var b := pos+dim*.5
	var h := [Vector3(a.x,a.y,a.z),Vector3(b.x,a.y,a.z),Vector3(b.x,b.y,a.z),Vector3(a.x,b.y,a.z),
		Vector3(a.x,a.y,b.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z)]
	for f in [[3,2,1,0],[4,5,6,7],[0,4,7,3],[1,2,6,5],[2,3,7,6],[0,1,5,4]]:
		_quad(h[f[0]],h[f[1]],h[f[2]],h[f[3]],tint,k)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color,k:float) -> void:
	var start := vertex.size()
	var norm := (b-a).cross(c-a).normalized()
	vertex.append_array([a,b,c,d])
	uv.append_array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	for j in 4:
		normal.append(norm)
		kind.append(Vector2(k,0))
		color.append(tint.srgb_to_linear())
	indices.append_array([start,start+2,start+1,start,start+3,start+2])
