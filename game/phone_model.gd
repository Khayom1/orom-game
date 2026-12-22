extends RefCounted
## Original blue handset, inspired by the owner's A35 proportions. No Samsung
## assets, logos, trade dress artwork or specification text are copied.
const Model = preload("res://game/model.gd")
const SIZE := Vector3(0.0780,0.1617,0.0082)
const SCREEN := Vector2(0.0695,0.1495)
# Wrist in the authored digit solver’s frame. Residents keep their original prop grip.
const GRIP_OFFSET := Vector3(0.100,-0.025,-0.035)
const FRONT_LENS := Vector3(0, .0688, .005)
const REAR_LENS := Vector3(-.023, .055, -.008)
const LAYER := 1 << 19

# Pivot around the opposing thumb, retaining the solved lengths and contact
# surface of each finger. In the portrait player pose the heel of the palm
# supports the lower-right corner instead of jutting straight out to its side.
static func player_grip_frame(relaxed := false) -> Transform3D:
	var roll := Basis(Vector3.FORWARD, deg_to_rad(65.0))
	var authored_thumb := Vector3(.044, -.018, -.012)
	# The district palm rides lower so its little finger can bear the
	# lower rim instead of bunching all four fingers up the case.
	var side_contact := Vector3(.040, -.111 if relaxed else -.074, -.012)
	return Transform3D(roll, side_contact - roll * authored_thumb)

static func _outline(width: float, height: float, radius: float) -> PackedVector2Array:
	var points:=PackedVector2Array()
	for corner in 4:
		var center:=Vector2((width*0.5-radius)*(1.0 if corner in [0,3] else -1.0),(height*0.5-radius)*(1.0 if corner in [0,1] else -1.0))
		for i in 9:
			var angle:=float(corner)*PI*0.5+float(i)*PI/16.0
			points.append(center+Vector2(cos(angle),sin(angle))*radius)
	return points

static func _surface(width: float,height: float,radius: float,z: float) -> ArrayMesh:
	var outline:=_outline(width,height,radius)
	var mesh:=SurfaceTool.new();mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		for p:Vector2 in [Vector2.ZERO,outline[(i+1)%outline.size()],outline[i]]:
			mesh.set_normal(Vector3.FORWARD*-1)
			mesh.set_uv(Vector2(p.x/width+0.5,0.5-p.y/height))
			mesh.add_vertex(Vector3(p.x,p.y,z))
	mesh.index()
	return mesh.commit()

static func build(parent: Node3D, texture: Texture2D = null) -> Dictionary:
	var helper:=Model.new()
	var edges:=_outline(SIZE.x,SIZE.y,0.010)
	var back:=Color("bdd2ea")
	var steel:=Color("7f9bbd")
	var front:=Color("111922")
	for i in edges.size():
		var p:=edges[i];var n:=edges[(i+1)%edges.size()]
		helper.quad(Vector3(p.x,p.y,-0.0031),Vector3(p.x,p.y,0.0031),Vector3(n.x,n.y,0.0031),Vector3(n.x,n.y,-0.0031),steel,"metal")
		var inner_p:=p*Vector2(0.986,0.994);var inner_n:=n*Vector2(0.986,0.994)
		helper.quad(Vector3(p.x,p.y,0.0031),Vector3(inner_p.x,inner_p.y,0.0041),Vector3(inner_n.x,inner_n.y,0.0041),Vector3(n.x,n.y,0.0031),steel,"metal")
		helper.quad(Vector3(inner_n.x,inner_n.y,-0.0041),Vector3(inner_p.x,inner_p.y,-0.0041),Vector3(p.x,p.y,-0.0031),Vector3(n.x,n.y,-0.0031),back,"paint")
		# Cap the back in the opposite winding to the screen.
		helper.triangle(Vector3(0,0,-0.0041),Vector3(inner_p.x,inner_p.y,-0.0041),Vector3(inner_n.x,inner_n.y,-0.0041),back,"paint")
	for y in [0.055,0.033,0.011]:
		helper.rod(Vector3(-0.023,y,-0.0043),Vector3(-0.023,y,-0.0067),0.0072,Color("637286"),"metal",32)
		helper.rod(Vector3(-0.023,y,-0.0068),Vector3(-0.023,y,-0.0071),0.0058,Color("0a1421"),"glass",32)
		helper.rod(Vector3(-0.023,y,-0.0072),Vector3(-0.023,y,-0.0073),0.0032,Color("263c5a"),"paint",24)
		helper.rod(Vector3(-0.0219,y+0.0014,-0.0074),Vector3(-0.0219,y+0.0014,-0.0075),0.0007,Color("5c8ab3"),"paint",12)
	helper.rod(Vector3(-0.008,0.043,-0.0042),Vector3(-0.008,0.043,-0.0046),0.0021,Color("f5e9c9"),"lamps",20)
	helper.soft_box(Vector3(0.03935,0.017,0),Vector3(0.0015,0.014,0.0032),0.0006,steel,"metal")
	helper.soft_box(Vector3(0.03935,0.045,0),Vector3(0.0015,0.023,0.0032),0.0006,steel,"metal")
	helper.soft_box(Vector3(0,-0.0809,0),Vector3(0.009,0.0007,0.0034),0.0003,Color("1c2734"),"rubber")
	for x in [-0.028,-0.025,-0.022,-0.019,-0.016]:
		helper.rod(Vector3(x,-0.0810,0),Vector3(x,-0.0814,0),0.00045,Color("152436"),"rubber",8)
	var body:=helper.finish(parent,"BlueHandset",18.0,true)
	body.layers=LAYER
	var bezel:=MeshInstance3D.new();bezel.name="FrontGlass";bezel.mesh=_surface(SIZE.x*0.986,SIZE.y*0.994,0.009,0.00414)
	var bezel_material:=StandardMaterial3D.new();bezel_material.albedo_color=front;bezel_material.roughness=0.18
	bezel.material_override=bezel_material;bezel.layers=LAYER;parent.add_child(bezel)
	var screen:=MeshInstance3D.new();screen.name="Screen";screen.mesh=_surface(SCREEN.x,SCREEN.y,0.0060,0.0043);screen.layers=LAYER
	var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=Color("101926")
	if texture!=null:material.albedo_texture=texture;material.albedo_color=Color.WHITE
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override=material;screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(screen)
	var details:=Model.new()
	details.rod(Vector3(0,0.0688,0.00435),Vector3(0,0.0688,0.00445),0.00155,Color("11151c"),"rubber",24)
	details.soft_box(Vector3(0,0.0776,0.0041),Vector3(0.009,0.0005,0.0002),0.00008,Color("11151c"),"rubber")
	var trim:=details.finish(parent,"SelfieLensAndSpeaker",18.0,false);trim.layers=LAYER
	return {"body":body,"screen":screen,"bezel":bezel}
