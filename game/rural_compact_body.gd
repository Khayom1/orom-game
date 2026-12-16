extends RefCounted
## OROM original two-box «Лола» and three-box «Сафо». No imported silhouettes,
## meshes or textures. Build one batch per articulated part, cached by model.
const Templates=preload("res://game/fleet_art_templates.gd")
const TRIM := Color("232c33")
const RUBBER := Color("191c21")
const RIM := Color("a6afb3")
const VINYL := Color("3e484c")
const FABRIC := Color("756c63")
const IVORY := Color("fff3d7")
const RED := Color("bd3024")
const AMBER := Color("ea8e35")
static var _cache: Dictionary = {}
static var _parts: Dictionary = {}
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _root: Node3D
var _prefix: String
var _pivot := Vector3.ZERO
var _color: Color
var _small: bool
var _front: float
var _back: float
var _roof: float
var _span: float
var _radius: float
var _axles: Array[Vector3]

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if normal.length_squared()<.99: return
	for vertex: Vector3 in [a,b,c]:
		_vertices.append(vertex-_pivot)
		_normals.append(normal)
		_colors.append(color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a,b,c,color)
	_tri(c,d,a,color)

func _box(center: Vector3, extent: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var x := basis.x*extent.x*.5
	var y := basis.y*extent.y*.5
	var z := basis.z*extent.z*.5
	_quad(center-x-y+z,center-x+y+z,center+x+y+z,center+x-y+z,color)
	_quad(center+x-y-z,center+x+y-z,center-x+y-z,center-x-y-z,color)
	_quad(center-x+y+z,center-x+y-z,center+x+y-z,center+x+y+z,color)
	_quad(center-x-y-z,center-x-y+z,center+x-y+z,center+x-y-z,color)
	_quad(center+x-y+z,center+x+y+z,center+x+y-z,center+x-y-z,color)
	_quad(center-x-y-z,center-x+y-z,center-x+y+z,center-x-y+z,color)

func _bar(a: Vector3,b: Vector3,width: float,depth: float,color: Color) -> void:
	var along := (b-a).normalized()
	var across := Vector3.RIGHT if absf(along.x)<.95 else Vector3.UP
	var up := along.cross(across).normalized()
	_box((a+b)*.5,Vector3(width,depth,a.distance_to(b)),color,Basis(up.cross(along),up,along))

func _finish(node_name: String, material_name := "", glass := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.position = _pivot
	_root.add_child(instance)
	# Only painted panels vary by finish. Neutral assemblies also share
	# their resources across all colours within a class.
	var painted := node_name in ["Body","Hood","Tailgate","DoorFL","DoorFR","DoorRL","DoorRR"]
	var key := (_prefix if painted else _prefix.left(2))+node_name
	if not _cache.has(key):
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var material := StandardMaterial3D.new()
		material.resource_name = material_name
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = .48
		if glass:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.roughness = .15
		mesh.surface_set_material(0,material)
		_cache[key] = mesh
	instance.mesh = _cache[key]
	_vertices.clear()
	_normals.clear()
	_colors.clear()
	_pivot = Vector3.ZERO
	return instance

func _wheel() -> void:
	# Rotationally symmetric shoulder, sidewall, rim and hubcap. Both sides
	# share one mesh; no resource or draw per spoke.
	for k in 20:
		var a := TAU*k/20
		var b := TAU*(k+1)/20
		var u := Vector3(0,sin(a),cos(a))*_radius
		var v := Vector3(0,sin(b),cos(b))*_radius
		var x := Vector3(.079,0,0)
		_quad(u-x,v-x,v+x,u+x,RUBBER)
		for side: float in [-1.,1.]:
			var shoulder := x*side
			var lip := Vector3(.099*side,0,0)
			_quad(shoulder+u,shoulder+v,lip+v*.935,lip+u*.935,TRIM)
			_quad(lip+u*.935,lip+v*.935,lip+v*.63,lip+u*.63,RUBBER)
			_quad(lip+u*.63,lip+v*.63,lip+v*.57,lip+u*.57,RIM)
			_tri(lip,lip+u*.57,lip+v*.57,VINYL)
	for k in (6 if _small else 8):
		var a := TAU*k/(6 if _small else 8)
		var direction := Vector3(0,sin(a),cos(a))
		for side: float in [-1.,1.]:
			_box(Vector3(.105*side,0,0)+direction*.095,Vector3(.012,.037,.175),RIM,Basis(Vector3.RIGHT,-a))
	for side: float in [-1.,1.]:
		_box(Vector3(.115*side,0,0),Vector3(.012,.075,.075),TRIM)
	var first := _finish("WheelFL")
	for title in ["WheelFR","WheelRL","WheelRR"]:
		var copy := MeshInstance3D.new()
		copy.name = title
		copy.mesh = first.mesh
		_root.add_child(copy)

func _shell() -> void:
	# Make room for the actual tyres, including full steering lock.
	_box(Vector3(0,-.137,0),Vector3(1.13,.25,_back-_front-.14),TRIM)
	_box(Vector3(0,-.265,.005),Vector3(1.67,.075,1.72),TRIM)
	for sign_x: float in [-1.,1.]:
		var x := sign_x*.837
		for axle: float in [_axles[0].z,_axles[2].z]:
			var edge: float = _front if axle<0.0 else _back
			var top: float = .295 if axle<0.0 else .365
			var width := _radius+.084
			for n in 12:
				var a := PI*n/12
				var b := PI*(n+1)/12
				var p := Vector3(x,-.18+sin(a)*width,axle+cos(a)*width)
				var q := Vector3(x,-.18+sin(b)*width,axle+cos(b)*width)
				_quad(q,p,Vector3(x,top,p.z),Vector3(x,top,q.z),_color)
				_bar(p,q,.038,.034,TRIM)
			var limb := axle+signf(axle)*width
			_box(Vector3(x*.95,.058,(limb+edge)*.5),Vector3(.104,.465,absf(limb-edge)),_color)
		_box(Vector3(x*.98,-.215,0),Vector3(.078,.075,1.81),_color)
		_bar(Vector3(x,.31,-.891),Vector3(.686*sign_x,_roof,-.263),.085,.086,_color)
		_bar(Vector3(x,.31,.132),Vector3(.7*sign_x,_roof,.132),.063,.082,TRIM)
		_bar(Vector3(x,.31,1.29),Vector3(.69*sign_x,_roof,_span),.14,.15,_color)
		_quad(Vector3(x,.23,1.105),Vector3(x,.34,_back-.04),Vector3(.68*sign_x,_roof,_span),Vector3(.708*sign_x,.91,1.013),_color)
		_box(Vector3(x*.92,.278,(1.12+_back)*.5),Vector3(.148,.173,_back-1.12),_color)
	# Rounded-crown roof built as five longitudinal facets.
	for n in 6:
		var x1 := (n-3)*.236
		var x2 := (n-2)*.236
		var y1 := _roof+.038*(1.0-pow(x1/.708,2))
		var y2 := _roof+.038*(1.0-pow(x2/.708,2))
		_quad(Vector3(x1,y1,-.29),Vector3(x1,y1,_span+.028),
			Vector3(x2,y2,_span+.028),Vector3(x2,y2,-.29),_color)
	for z: float in [_front,_back]:
		_box(Vector3(0,.028,z),Vector3(1.646,.347,.111),_color)
		_box(Vector3(0,-.08,z+.058*signf(z)),Vector3(1.52,.099,.043),TRIM)
		_box(Vector3(0,.036,z+.061*signf(z)),Vector3(.398,.105,.019),IVORY)
		for side: float in [-1.,1.]:
			_box(Vector3(side*.655,-.088,z+.086*signf(z)),Vector3(.095,.038,.021),RIM)
	_box(Vector3(0,.222,_front+.018),Vector3(1.64,.128,.083),TRIM)
	for i in 3:
		_box(Vector3(0,.18+i*.041,_front-.038),Vector3(.71,.014,.031),RIM)
	_box(Vector3(0,.217,_back-.008),Vector3(1.63,.162,.091),_color)
	_box(Vector3(0,.032,(_front-.9)*.5),Vector3(1.1,.215,-_front-.925),VINYL)
	for i in 4:
		_box(Vector3(-.3+i*.173,.17,-1.365),Vector3(.135,.085,.381),TRIM)
	if not _small:
		_box(Vector3(0,.33,1.473),Vector3(1.455,.067,.257),TRIM)
	_finish("Body")
	for side: float in [-1.,1.]:
		_box(Vector3(side*.59,.223,_front-.042),Vector3(.414,.112,.048),IVORY)
	_finish("FrontLights","Clear lamp reflector")
	for side: float in [-1.,1.]:
		_box(Vector3(side*.615,.248,_back+.052),Vector3(.373,.115,.042),RED)
	_finish("RearLights","Red lamp")
	var glass := Color(.24,.39,.49,.185)
	_quad(Vector3(-.81,.333,-.889),Vector3(-.69,_roof,-.269),Vector3(.69,_roof,-.269),Vector3(.81,.333,-.889),glass)
	if not _small:
		_quad(Vector3(-.684,_roof,_span),Vector3(-.805,.35,1.55),Vector3(.805,.35,1.55),Vector3(.684,_roof,_span),glass)
	_finish("SafetyGlass","",true)

func _cabin() -> void:
	_box(Vector3(0,.378,-.715),Vector3(1.56,.285,.251),VINYL)
	_box(Vector3(0,.496,-.686),Vector3(1.577,.087,.249),TRIM)
	_box(Vector3(-.392,.579,-.662),Vector3(.429,.16,.116),TRIM)
	_box(Vector3(0,.36,-.58),Vector3(.211,.197,.035),RUBBER)
	_box(Vector3(0,.386,-.551),Vector3(.154,.061,.024),Color("6b8786"))
	for i in 5:
		_box(Vector3(-.08+.04*i,.307,-.554),Vector3(.019,.018,.023),RIM)
	_box(Vector3(0,-.033,-.12),Vector3(.173,.227,.72),VINYL)
	_bar(Vector3(0,.08,-.24),Vector3(0,.244,-.206),.033,.035,TRIM)
	_box(Vector3(0,.24,-.206),Vector3(.06,.06,.05),TRIM)
	for side: float in [-1.,1.]:
		for row in 2:
			var z := .077+.824*row
			var x := side*.39
			_box(Vector3(x,.037,z),Vector3(.557,.142,.492),FABRIC)
			_box(Vector3(x,.342,z+.22),Vector3(.559,.604,.117),FABRIC,Basis(Vector3.RIGHT,.10))
			_box(Vector3(x,.704,z+.266),Vector3(.32,.158,.122),VINYL)
			for line in 4:
				_box(Vector3(x-.144+.096*line,.36,z+.151),Vector3(.019,.43,.017),VINYL,Basis(Vector3.RIGHT,.10))
		_box(Vector3(side*.512,.218,_front-.073),Vector3(.051,.12,.025),AMBER)
		_box(Vector3(side*.512,.25,_back+.079),Vector3(.055,.094,.019),AMBER)
	_finish("Cabin")
	_pivot = Vector3(-.39,.59,-.467)
	for n in 24:
		var t := TAU*n/24
		var p := _pivot+Vector3(cos(t),sin(t),0)*.176
		var q := _pivot+Vector3(cos(t+TAU/24),sin(t+TAU/24),0)*.176
		_bar(p,q,.03,.03,TRIM)
		if n in [0,12,18]: _bar(_pivot,p,.036,.043,VINYL)
	_box(_pivot,Vector3(.123,.083,.064),TRIM)
	_finish("Steering")
	for side: float in [-1.,1.]:
		_pivot = Vector3(.383*side,.368,-.885)
		_bar(_pivot,_pivot+Vector3(.106,.159,.135),.014,.014,TRIM)
		_bar(_pivot+Vector3(.106,.159,.135),_pivot+Vector3(.215,.357,.327),.024,.015,TRIM)
		_finish("WiperL" if side<0 else "WiperR")

func _panels(pivots: Array[Vector3]) -> void:
	for index in 4:
		_pivot = pivots[index]
		var side := signf(_pivot.x)
		var front := index<2
		var start := _pivot.z
		var end := .111 if front else 1.075
		var top_start := -.252 if front else .16
		var top_end := .096 if front else _span-.105
		var x := _pivot.x
		var a := Vector3(x,.32,start)
		var b := Vector3(x,.32,end)
		var c := Vector3(.699*side,_roof-.025,top_end)
		var d := Vector3(.699*side,_roof-.025,top_start)
		# Relief notch around the rear tyre, and an open side window for cabin visibility.
		var near := Vector3(x,-.173,start)
		var far := Vector3(x,-.173,end if front else .827)
		_quad(near,far,Vector3(x,.32,far.z),a,_color)
		if not front:
			_quad(Vector3(x,-.173,.827),Vector3(x,.203,end),b,Vector3(x,.32,.827),_color)
		_bar(a,b,.045,.055,TRIM)
		_bar(b,c,.045,.041,TRIM)
		_bar(c,d,.044,.044,TRIM)
		_bar(d,a,.048,.041,TRIM)
		_box(Vector3(x+side*.019,.198,end-.145),Vector3(.033,.036,.146),RIM)
		_box(Vector3(x+side*.01,.066,(start+end)*.5),Vector3(.025,.025,end-start),VINYL)
		if front:
			_box(Vector3(side*.911,.385,start+.091),Vector3(.19,.115,.104),_color)
			_box(Vector3(side*.913,.386,start+.145),Vector3(.151,.082,.009),RIM)
		_finish(["DoorFL","DoorFR","DoorRL","DoorRR"][index])
	_pivot = pivots[4]
	_box(Vector3(0,.292,(_front-.899)*.5),Vector3(1.556,.064,-_front-.899),_color)
	for side: float in [-1.,1.]:
		_box(Vector3(side*.568,.325,(_front-.899)*.5),Vector3(.03,.009,-_front-.96),_color.lightened(.09))
	_finish("Hood")
	_pivot = pivots[5]
	if _small:
		_box(Vector3(0,.344,_back-.039),Vector3(1.469,.179,.084),_color)
		_box(_pivot,Vector3(1.444,.067,.097),_color)
		for side: float in [-1.,1.]:
			_bar(Vector3(side*.682,_roof,_span),Vector3(side*.71,.395,_back-.036),.077,.072,_color)
		_finish("Tailgate")
		_pivot = pivots[5]
		_quad(Vector3(-.672,_roof,_span),Vector3(-.7,.39,_back-.047),Vector3(.7,.39,_back-.047),
			Vector3(.672,_roof,_span),Color(.25,.37,.44,.27))
		var glass := _finish("RearGlass","",true)
		glass.reparent(_root.get_node("Tailgate"),false)
		glass.position = Vector3.ZERO
	else:
		_box(Vector3(0,.378,(_back+1.535)*.5),Vector3(1.535,.084,_back-1.535),_color)
		_box(Vector3(0,.312,_back-.026),Vector3(1.43,.12,.076),_color)
		_finish("Tailgate")

func build(parent: Node3D, small: bool, color: Color, axles: Array[Vector3],
		radius: float, pivots: Array[Vector3], front: float, back: float, roof: float, span: float) -> void:
	if Templates.adopted_compact(parent.get_parent(),parent,"hatchback" if small else "sedan"):return
	build_original(parent,small,color,axles,radius,pivots,front,back,roof,span)

func build_original(parent:Node3D,small:bool,color:Color,axles:Array[Vector3],
		radius:float,pivots:Array[Vector3],front:float,back:float,roof:float,span:float)->void:
	_root = parent
	_small = small
	_color = color
	_axles = axles
	_radius = radius
	_front = front
	_back = back
	_roof = roof
	_span = span
	_prefix = ("h/" if small else "s/")+color.to_html(false)+"/"
	# Reuse immutable geometry, not live nodes/hinges or per-car emission.
	if _parts.has(_prefix):
		for part in _parts[_prefix]:
			var instance := MeshInstance3D.new()
			instance.name = part[0]
			instance.mesh = part[1]
			instance.position = part[2]
			var container := parent.get_node("Tailgate") if part[0]==&"RearGlass" else parent
			container.add_child(instance)
		return
	_shell()
	_panels(pivots)
	_cabin()
	_wheel()
	var parts := []
	for node in parent.find_children("*","MeshInstance3D",true,false):
		parts.append([node.name,node.mesh,node.position])
	_parts[_prefix] = parts
