extends Node3D
## Opt-in, two authored gate fixtures for the west-lane neighborhood. These are
## game addresses, not real residents or mapped street luminaires.
const MATERIAL=preload("gate_night_cues.gdshader")
# Pillar collider dimensions verified against H32 Hull192 and H15 Hull107;
# the third coordinate is the front plaster plane of the native enclosure.
const PINS:=[{
	"home":138,"name":"H32","eye":1.745,"pier":Vector3(2.72,0.,-21.87),"span":Vector2(.410,.400),
	"front":Vector3.FORWARD,"incoming_side":Vector3.LEFT
},{
	"home":131,"name":"H15","eye":1.704,"pier":Vector3(-1.84,0.,18.38),"span":Vector2(.540,.400),
	"front":Vector3.BACK,"incoming_side":Vector3.RIGHT
}]
var placements:Array[Dictionary]=[]
var _s:SurfaceTool
var _home_frame:=Transform3D.IDENTITY
var mesh_node:MeshInstance3D

func _ready()->void:
	_mount.call_deferred()

func _mount()->void:
	var root:Node3D=get_parent()
	if not is_instance_valid(root) or not root.build_ok or not is_instance_valid(root.family_layer):
		return
	var houses:Dictionary=root.family_layer.houses
	for q:Dictionary in PINS:
		if not houses.has(q.home) or not String(houses[q.home].name).ends_with(q.name):
			return # Fail closed if an address or piers are ever replaced.
	_s=SurfaceTool.new()
	_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat:=ShaderMaterial.new();mat.shader=MATERIAL
	_s.set_material(mat)
	for q:Dictionary in PINS:
		var house:Node3D=houses[q.home]
		_home_frame=house.transform
		var pier:Vector3=q.pier
		var n:Vector3=q.front
		var edge:Vector3=q.incoming_side
		var plate1:Vector3=pier+n*(q.span.y*.5+.007)+Vector3.UP*float(q.eye)
		var plate2:Vector3=pier+edge*(q.span.x*.5+.007)+Vector3.UP*float(q.eye)
		_plate(plate1,n,int(q.home))
		_plate(plate2,edge,int(q.home))
		_lens(plate2+Vector3.UP*.268,edge)
		placements.append({"home":q.home,"wall_face":_home_frame*plate1,"visible_face":_home_frame*plate2,
			"front":_home_frame.basis*n,"approach_face":_home_frame.basis*edge})
	_s.index()
	mesh_node=MeshInstance3D.new()
	mesh_node.name="EnamelAndThresholdMarkers"
	mesh_node.mesh=_s.commit()
	mesh_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_node.visibility_range_end=120.
	mesh_node.visibility_range_end_margin=8.
	add_child(mesh_node)

func _plate(c:Vector3,n:Vector3,address:int)->void:
	var t:=Vector3.UP.cross(n)
	_box(c+n*.009,n,.324,.195,.018,Color("#303d3a"),.09)
	_panel(c+n*.020,n,.307,.177,Color("#a0a291"),.55)
	_panel(c+n*.021,n,.292,.154,Color("#234351"),.08)
	# Stencil-shaped hand-painted marks, drawn as small strip polygons.
	for i in 3:
		var center:=c+t*(float(i-1)*.085)+n*.024
		_digit(center,n,int(str(address)[i]))
	for side:float in [-1.,1.]:
		for y:float in [-.063,.063]:
			_panel(c+t*(side*.132)+Vector3.UP*y+n*.025,n,.007,.007,Color("#817760"),.12)

func _digit(c:Vector3,n:Vector3,number:int)->void:
	var strokes:=[Vector4(-.029,.048,.029,.048),Vector4(-.029,0.,.029,0.),Vector4(-.029,-.048,.029,-.048),
		Vector4(-.028,.045,-.028,.004),Vector4(.028,.045,.028,.004),Vector4(-.028,-.004,-.028,-.045),Vector4(.028,-.004,.028,-.045)]
	var pigment:=Color("#e8dfb9")
	if number==1:
		for leg in [Vector4(-.023,.029,0.,.047),Vector4(0.,.047,0.,-.046),Vector4(-.024,-.046,.025,-.046)]:
			_stroke(c,n,leg,.012,pigment)
		return
	for id:int in ([0,1,2,4,6] if number==3 else range(7)):
		_stroke(c,n,strokes[id],.012,pigment)

func _stroke(c:Vector3,n:Vector3,se:Vector4,width:float,col:Color)->void:
	var t:=Vector3.UP.cross(n)
	var a:=c+t*se.x+Vector3.UP*se.y
	var b:=c+t*se.z+Vector3.UP*se.w
	var off:=(b-a).normalized().cross(n)*width*.5
	_quad(a-off,b-off,b+off,a+off,n,col,.67)

func _lens(c:Vector3,n:Vector3)->void:
	# Tiny warm threshold lamp, mechanically hooded rather than a floating bloom.
	_box(c+n*.018,n,.136,.157,.055,Color("#33382e"),.11)
	_box(c+n*.038+Vector3.UP*.083,n,.160,.031,.086,Color("#645143"),.09)
	_panel(c+n*.048-Vector3.UP*.021,n,.087,.064,Color("#a87431"),.95)
	_box(c+n*.051+Vector3.UP*.011,n,.095,.014,.019,Color("#46372d"),.09)

func _panel(c:Vector3,n:Vector3,w:float,h:float,col:Color,style:float)->void:
	var t:=Vector3.UP.cross(n)*w*.5
	var u:=Vector3.UP*h*.5
	_quad(c-t-u,c+t-u,c+t+u,c-t+u,n,col,style)

func _box(c:Vector3,n:Vector3,w:float,h:float,d:float,col:Color,style:float)->void:
	var t:=Vector3.UP.cross(n)*w*.5
	var u:=Vector3.UP*h*.5
	var front:=n*d*.5
	var a:=c-t-u+front;var b:=c+t-u+front;var cc:=c+t+u+front;var dd:=c-t+u+front
	_quad(a,b,cc,dd,n,col,style)
	_quad(a-front*2.,a,dd,dd-front*2.,-t.normalized(),col.darkened(.17),style)
	_quad(b,b-front*2.,cc-front*2.,cc,t.normalized(),col.darkened(.10),style)
	_quad(dd,cc,cc-front*2.,dd-front*2.,Vector3.UP,col.lightened(.25),style)
	_quad(b,a,a-front*2.,b-front*2.,Vector3.DOWN,col.darkened(.20),style)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,col:Color,style:float)->void:
	var q:=[a,b,c,d]
	var uv:=[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
	for i:int in [0,2,1,0,3,2]:
		_s.set_normal(_home_frame.basis*n)
		_s.set_uv(uv[i])
		_s.set_color(Color(col.r,col.g,col.b,style))
		_s.add_vertex(_home_frame*q[i])
