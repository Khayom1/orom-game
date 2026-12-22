extends Node3D
## Original cloth flour sack, shown only for real carried supply state. This
## module never creates inventory, credits stock or changes walking goals.
const SIDES:=24
const RINGS:=[Vector3(-.22,.12,.075),Vector3(-.17,.19,.12),Vector3(-.05,.215,.145),Vector3(.09,.205,.14),Vector3(.19,.155,.10),Vector3(.245,.052,.044),Vector3(.278,.046,.04)]
static var _shared_mesh: ArrayMesh
static var _shared_material: StandardMaterial3D
var resident: CharacterBody3D
var observer: Node3D
var automatic:=true
var sack: MeshInstance3D
var mark: Label3D
var amount:=0.0
var _owns_pose:=false
var _clock:=0.0

func setup(actor: CharacterBody3D, viewer: Node3D=null) -> void:
	resident=actor;observer=viewer
	name="CarriedFlourSack"
	set_physics_process(automatic)

func _ready() -> void:
	_create_art()
	visible=false

static func _point(ring: int, side: int) -> Vector3:
	var data: Vector3=RINGS[ring]
	var angle:=TAU*float(side%SIDES)/SIDES
	var crease:=1.0+(.045 if ring<4 else .11)*sin(angle*8.0+ring*.32)
	return Vector3(cos(angle)*data.y*crease,data.x,sin(angle)*data.z*crease)

static func mesh_resource() -> ArrayMesh:
	if _shared_mesh!=null:return _shared_mesh
	var mesh:=SurfaceTool.new();mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(RINGS.size()-1):
		for side in SIDES:
			var a:=_point(ring,side);var b:=_point(ring,side+1)
			var c:=_point(ring+1,side+1);var d:=_point(ring+1,side)
			var fabric:=Color("c7b890").darkened(.045*sin(side*2.8+ring*.7))
			if ring==4:fabric=Color("655947")
			for vertex in [a,c,b,a,d,c]:
				mesh.set_color(fabric);mesh.add_vertex(vertex)
	for upper in [false,true]:
		var ring: int=RINGS.size()-1 if upper else 0
		for side in SIDES:
			var a:=_point(ring,side);var b:=_point(ring,side+1)
			for vertex in ([Vector3(0,a.y,0),b,a] if upper else [Vector3(0,a.y,0),a,b]):
				mesh.set_color(Color("b6a77f"));mesh.add_vertex(vertex)
	mesh.generate_normals();mesh.index()
	_shared_mesh=mesh.commit()
	return _shared_mesh

func _create_art() -> void:
	if sack!=null:return
	sack=MeshInstance3D.new();sack.mesh=mesh_resource();sack.name="OriginalClothSack"
	if _shared_material==null:
		_shared_material=StandardMaterial3D.new()
		_shared_material.vertex_color_use_as_albedo=true
		_shared_material.roughness=.96
		_shared_material.cull_mode=BaseMaterial3D.CULL_BACK
	sack.material_override=_shared_material
	sack.visibility_range_end=35
	sack.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sack)
	mark=Label3D.new();mark.text="ОРД";mark.font_size=52;mark.pixel_size=.0026
	mark.position=Vector3(0,.025,-.143);mark.modulate=Color("5f6550")
	mark.rotation.y=PI
	mark.outline_size=0;mark.no_depth_test=false;mark.shaded=true
	mark.visibility_range_end=18
	add_child(mark)

func hand_targets() -> Array[Vector3]:
	return [global_transform*Vector3(.19,-.125,.005),global_transform*Vector3(-.19,-.125,.005)]

func tick(delta: float) -> void:
	if not is_instance_valid(resident):visible=false;return
	_clock+=delta
	var distance: float=resident.global_position.distance_to(observer.global_position) if is_instance_valid(observer) else 0.0
	var needed:=int(resident.get("food_carried"))>0 and not bool(resident.get("seated")) and distance<35
	amount=move_toward(amount,1.0 if needed else 0.0,delta*4.8)
	visible=amount>.02
	var visual: Node3D=resident.get("avatar")
	if not visible:
		if _owns_pose and visual!=null and visual.has_method("set_driving_pose"):
			visual.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		_owns_pose=false
		return
	var facing: float=float(resident.get("facing"))
	var axis:=Basis(Vector3.UP,facing)
	var bob:=sin(_clock*7.0)*minf(resident.velocity.length(),1.5)*.006
	global_transform=Transform3D(axis,resident.global_position+axis*Vector3(0,1.19+bob,-.30))
	if visual!=null and visual.has_method("set_driving_pose"):
		var hands:=hand_targets()
		var grip_bases:Array[Basis]=[]
		visual.set_driving_pose(hands[0],hands[1],amount,.30,grip_bases,false)
		_owns_pose=true

func _physics_process(delta: float) -> void:
	if automatic:tick(delta)

func _exit_tree() -> void:
	if _owns_pose and is_instance_valid(resident):
		var visual: Node3D=resident.get("avatar")
		if is_instance_valid(visual) and visual.has_method("set_driving_pose"):
			visual.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
