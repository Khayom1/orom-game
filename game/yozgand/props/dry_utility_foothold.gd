extends RefCounted
## The stock public trough permits an ordinary inward jump over the original
## service fence. This visible concrete support gives the trapped Solo walker
## a way back without opening the service yard or modifying the fence.
const SITE := "res://assets/panj_yozgand/water/water.tscn"
const SIZE := Vector3(1.234,.77,1.44)
const AT := Vector3(-1.688,.365,-4.15)

static func install(site:Node3D)->void:
	if not is_instance_valid(site) or site.scene_file_path!=SITE:return
	var original:=site.get_node_or_null("Static") as StaticBody3D
	if original==null or original.has_node("DryUtilityReturnFoothold"):return
	var fence:=original.get_node_or_null("Hull9") as CollisionShape3D
	if fence==null or not fence.shape is BoxShape3D:return
	if not fence.position.is_equal_approx(Vector3(-1.037,.812,-1.865)) or not (fence.shape as BoxShape3D).size.is_equal_approx(Vector3(.067,1.276,10.53)):return
	# Along the interior face so that no new capsule-sized seam or external
	# gate is created. Existing native world static body retains its layer.
	var support:=BoxShape3D.new();support.size=SIZE
	var hull:=CollisionShape3D.new();hull.name="DryUtilityReturnFoothold"
	hull.shape=support;hull.position=AT;original.add_child(hull)
	var concrete:=StandardMaterial3D.new()
	concrete.albedo_color=Color("#a19e92");concrete.roughness=.90
	var box:=BoxMesh.new();box.size=SIZE;box.material=concrete
	var seen:=MeshInstance3D.new();seen.name="DryUtilityReturnConcrete"
	seen.mesh=box;seen.position=AT;original.add_child(seen)
