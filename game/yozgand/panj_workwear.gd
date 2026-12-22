extends Node
## Clothes use the original skinned body & UVs. One replacement material;
## no duplicate rig/mesh or outline draw. Lazy per role: Yozgand loads none.
const OUTFITS := {
	&"seller":"seller", &"panj_grocery_clerk":"grocer",
	&"panj_pharmacy_assistant":"pharmacy", &"panj_hospital_orderly":"hospital"
}
const NAMES := {"grocer":"StockLedger","pharmacy":"SupplyCarton","hospital":"FoldedLinen"}
var wearer: CharacterBody3D
var visual: Node3D
var rig: Skeleton3D
var hand := -1
var inspection := 0.0
var working := false
var still := 0.0
var sample_time := 0.0
var item: MeshInstance3D
var kind := ""

static func dress(worker: CharacterBody3D, role: StringName) -> void:
	if not OUTFITS.has(role) or not is_instance_valid(worker.get("avatar")): return
	var v: Node3D = worker.get("avatar")
	if v.model_index!=4 or not v.ready_for_animation:return
	var tag:String=OUTFITS[role]
	for obj: MeshInstance3D in v.body.find_children("*","MeshInstance3D",true,false):
		for i in obj.mesh.get_surface_count():
			var mat:=obj.mesh.surface_get_material(i) as StandardMaterial3D
			if mat==null or mat.albedo_texture==null or not "kamol_m002_body_color" in mat.albedo_texture.resource_path:continue
			var texture:=load("res://assets/panj_workwear/"+tag+".webp") as Texture2D
			if texture==null:return
			var uniform:=mat.duplicate(false) as StandardMaterial3D
			uniform.resource_name="PanjWorkwear_"+String(role)
			uniform.albedo_texture=texture
			uniform.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			obj.set_surface_override_material(i,uniform)
			if tag=="seller":return # market seller's hands belong to the sale gesture.
			var work:=new()
			work.name="PanjShiftKit";work.kind=tag;work.wearer=worker;work.visual=v;work.rig=v.skeleton
			worker.add_child(work)
			return

func _ready()->void:
	hand=rig.find_bone("Bip01 R Hand")
	if hand<0:set_physics_process(false);return
	process_physics_priority=1
	# Attach to the animated palm, never to an estimated position in the street.
	var socket:=BoneAttachment3D.new()
	socket.name="WorkKitGrip";socket.bone_name="Bip01 R Hand"
	rig.add_child(socket)
	item=MeshInstance3D.new()
	item.name=NAMES[kind]
	item.mesh=_kit_mesh()
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	socket.add_child(item)
	item.hide()
	visual.accessory_contact=_wrist_frame

func _physics_process(delta:float)->void:
	if not wearer.is_physics_processing():return
	sample_time+=delta
	if sample_time>=.12:
		var h:Vector3=wearer.get_real_velocity()
		var busy:bool=wearer.get_meta(&"market_duty",&"")==&"inspection" and wearer.is_on_floor() and Vector2(h.x,h.z).length()<.16 and wearer.global_position.distance_to(wearer.destination)<.55
		still=still+sample_time if busy else 0.
		working=still>.26 and still<3.65 and not wearer.has_meta(&"market_phase")
		item.visible=working
		sample_time=0.
	inspection=move_toward(inspection,float(working),delta*(1.25 if working else 1.65))
	if inspection>.05 and wearer.global_position.distance_squared_to(wearer.ecosystem.player.global_position)<144.:
		visual.set_gaze_target(item.global_position)

func _wrist_frame()->Transform3D:
	# Callback is evaluated only at the NPC's normal animation LOD. At rest
	# retain the authored free wrist (no snapping the hand down on departure).
	var current:=rig.global_transform*rig.get_bone_global_pose(hand)
	var w:=smoothstep(0.,1.,inspection)
	if w<=.0001:return current
	var side:=-.17 if kind!="hospital" else -.24
	var pos:=visual.to_global(Vector3(side,1.20 if kind!="hospital" else 1.10,.32))
	var aim:Basis=visual.global_basis*Basis(Vector3(.86,.32,.40).normalized(),Vector3.UP,Vector3.BACK).orthonormalized()
	return Transform3D(current.basis.orthonormalized().slerp(aim,w),current.origin.lerp(pos,w))

func _kit_mesh()->ArrayMesh:
	# One vertex-coloured surface, no collider or physics body.
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true;mat.roughness=.93
	surface.set_material(mat)
	match kind:
		"grocer":
			_box(surface,Vector3(.114,0,0),Vector3(.16,.021,.114),Color("#78533e"))
			_box(surface,Vector3(.114,.012,0),Vector3(.152,.006,.106),Color("#ddd2a9"))
			_box(surface,Vector3(.074,.016,0),Vector3(.010,.004,.10),Color("#946343"))
		"pharmacy":
			_box(surface,Vector3(.093,.014,.005),Vector3(.101,.055,.066),Color("#e5dfc8"))
			_box(surface,Vector3(.109,.014,.005),Vector3(.019,.056,.067),Color("#658174"))
		"hospital":
			_box(surface,Vector3(.119,.014,0),Vector3(.175,.030,.118),Color("#c7d7cd"))
			_box(surface,Vector3(.122,.039,0),Vector3(.171,.021,.116),Color("#e6e3d3"))
			_box(surface,Vector3(.186,.052,0),Vector3(.009,.005,.111),Color("#7ea39f"))
	return surface.commit()

func _box(s:SurfaceTool,c:Vector3,d:Vector3,col:Color)->void:
	var b:=BoxMesh.new();b.size=d
	var a:=b.surface_get_arrays(0);var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	for idx:int in a[Mesh.ARRAY_INDEX]:
		s.set_color(col.srgb_to_linear());s.set_normal(ns[idx]);s.add_vertex(c+vs[idx])
