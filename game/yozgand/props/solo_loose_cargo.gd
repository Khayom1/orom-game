extends Node3D
## Ordinary carry-sized scenery. Mounted only by the stock local Solo controller.
## No custom force integrator, per-frame polling, spawned fragments or network state.
const GROUP := &"orom_solo_reactive"
const Contact=preload("res://game/yozgand/world_contact.gd")
const SoloCargoContact=preload("solo_cargo_contact.gd")
const ROWS := [
	["GateProduceCrate", false, Vector2(-145.8,-17.7)],
	["GateReturnCan", true, Vector2(-143.7,-17.5)],
	["YardProduceCrate", false, Vector2(-4.4,2.2)],
	["YardReturnCan", true, Vector2(-2.3,2.7)],
]
# Off the east edge of the actual stalls; not on the arch, walk axis,
# lookout line or the two paved bypasses. Points are in the bazaar frame.
const PANJ_MARKET_ROWS := [
	["PanjMarketProduceCrate", false, Vector2(10.70,-3.55)],
]

class Package extends RigidBody3D:
	func apply_solo_impact(kind:StringName,dir:Vector3,strength:float)->bool:
		if kind not in [&"punch",&"arcade"] or not dir.is_finite() or not is_finite(strength) or strength<=0.:return false
		var flat:=Vector3(dir.x,0.,dir.z)
		if flat.length_squared()<.0001:return false
		var travel:=flat.normalized()
		# Equal gameplay input delivers equal impulse, not equal speed. A moving
		# object cannot be accelerated without bound by repeated inputs.
		var requested_impulse:=clampf(strength,0.,1.)*10.0
		var speed_reserve:=maxf(0.,3.2-maxf(0.,linear_velocity.dot(travel)))
		var impulse:=minf(requested_impulse,speed_reserve*mass)
		if impulse<=.02*mass:return false
		sleeping=false
		apply_impulse(travel*impulse,Vector3.UP*.12)
		return true

var installed:=false
var _market_done:=false
var _panj:Node3D
var _pending_market:Node3D
var _shapes:Array[Shape3D]=[]
var _materials:Array[PhysicsMaterial]=[]
var _meshes:Array[ArrayMesh]=[]

func _ready()->void:
	var land:=get_parent()
	if land.has_signal("initial_build_finished") and not land.get("build_ok"):
		land.connect("initial_build_finished",_after_mount,CONNECT_ONE_SHOT)
	else:_after_mount(true)

func _after_mount(ok:bool)->void:
	set_physics_process(ok)
	if not ok:return
	_panj=get_parent().get("panj") as Node3D
	if not is_instance_valid(_panj):return
	_panj.child_entered_tree.connect(_market_entered)
	var existing:=_panj.get_node_or_null("Bazaar")
	if existing:_market_entered(existing)

func _market_entered(child:Node)->void:
	if _market_done or child.name!=&"Bazaar" or not child is Node3D:return
	_pending_market=child
	# Run placement once on the next native physics step, after civic solids
	# are registered. No road observers or per-object polling.
	set_physics_process(true)
	if is_instance_valid(_panj):_panj.child_entered_tree.disconnect(_market_entered)

func _physics_process(_dt:float)->void:
	var land:=get_parent() as Node3D
	if not land.get("build_ok"):return
	if not installed:
		installed=true
		_build_profiles()
		var yard:=land.get_node_or_null("CivicDestinations/waste") as Node3D
		for i in ROWS.size():
			var row:Array=ROWS[i]
			var xz:Vector2=row[2]
			if i>=2:
				if yard:_place(row,yard.to_global(Vector3(xz.x,0.,xz.y)),Vector3.FORWARD)
			else:_place(row,land.to_global(Vector3(xz.x,land.height_local(xz.x,xz.y),xz.y)),Vector3.FORWARD)
	if is_instance_valid(_pending_market):
		var market:=_pending_market
		_pending_market=null
		_market_done=true
		var context:=Contact.for_world(land)
		for row:Array in PANJ_MARKET_ROWS:
			var xz:Vector2=row[2]
			_place(row,market.to_global(Vector3(xz.x,0.,xz.y)),-market.global_basis.z,context)
	set_physics_process(false)

func _build_profiles()->void:
	var crate:=BoxShape3D.new();crate.size=Vector3(.65,.42,.49)
	var can:=CylinderShape3D.new();can.radius=.225;can.height=.59
	_shapes=[crate,can]
	for steel:bool in [false,true]:
		var surf:=PhysicsMaterial.new()
		surf.friction=.48 if steel else .73
		surf.bounce=.11 if steel else .035
		_materials.append(surf);_meshes.append(_mesh(steel))

func _place(row:Array,approx:Vector3,facing:Vector3,context:RefCounted=null)->void:
	var steel:bool=row[1]
	var k:=int(steel)
	var space:=get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.create(approx+Vector3.UP*.65,approx-Vector3.UP*1.45,1)
	var floor:=space.intersect_ray(ray)
	if floor.is_empty() or floor.normal.y<.93:return
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(floor.position+Vector3.UP*.03,floor.position+Vector3.UP*6.,1)).is_empty():return
	var n:Vector3=floor.normal
	var orient:=Basis.looking_at(facing.slide(n).normalized(),n)
	var centre:Vector3=floor.position+n*(.295 if steel else .21)
	# Nothing initially occupies the aisle, crossing or paved by-pass, even
	# when an authored pad moves. Check the full collidable footprint plus
	# a small placement tolerance, not just the object's centre pixel.
	if context!=null:
		var half:=Vector2(.255,.255) if steel else Vector2(.355,.275)
		for v:Vector2 in [Vector2.ZERO,half,-half,Vector2(-half.x,half.y),Vector2(half.x,-half.y)]:
			var sample:Vector3=floor.position+orient*Vector3(v.x,0.,v.y)
			if context.outdoor_material_at(sample)!=&"earth":return
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=_shapes[k];q.collision_mask=1|2|4|8|16
	q.transform=Transform3D(orient,centre+n*.045)
	if not space.intersect_shape(q,1).is_empty():return
	var body:=Package.new()
	body.name=row[0];body.transform=global_transform.affine_inverse()*Transform3D(orient,centre+n*.003)
	body.collision_layer=8|SoloCargoContact.LAYER;body.collision_mask=1|2|4|8|16
	body.mass=3.8 if steel else 6.2
	body.physics_material_override=_materials[k]
	body.can_sleep=true;body.linear_damp=.4;body.angular_damp=.55
	body.continuous_cd=true
	body.add_to_group(GROUP)
	body.set_meta("impact_material",&"metal" if steel else &"wood")
	var hull:=CollisionShape3D.new()
	hull.shape=_shapes[k];body.add_child(hull)
	var visual:=MeshInstance3D.new()
	visual.mesh=_meshes[k];visual.visibility_range_end=90.;body.add_child(visual)
	add_child(body)
	body.sleeping=true

func _mesh(steel:bool)->ArrayMesh:
	# Bake trim and silhouette to one mesh/surface per family; shared by its instances.
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=true
	mat.roughness=.55 if steel else .92
	mat.metallic=.42 if steel else 0.
	s.set_material(mat)
	if steel:
		# Closed galvanized return can, two rolled seams, lid and folded handle.
		for ring in [[-.295,.265,.211,.214,Color("#708b8c")],[-.19,-.167,.224,.224,Color("#a8bbb5")],[.16,.185,.224,.224,Color("#a8bbb5")],[.264,.279,.219,.217,Color("#afc1ba")]]:
			var cy:=CylinderMesh.new()
			cy.radial_segments=16;cy.rings=0
			cy.height=float(ring[1])-float(ring[0]);cy.bottom_radius=ring[2];cy.top_radius=ring[3]
			_append(s,cy,Vector3.UP*(float(ring[1])+float(ring[0]))*.5,ring[4])
		_box(s,Vector3(.11,.017,.036),Vector3(0,.286,0),Color("#576b68"))
	else:
		var pale:=Color("#ad804e");var dark:=Color("#765232")
		_box(s,Vector3(.61,.046,.46),Vector3(0,-.185,0),dark)
		for x in [-1.,1.]:
			for z in [-1.,1.]:
				_box(s,Vector3(.046,.405,.044),Vector3(x*.293,-.004,z*.214),dark)
		for j in 3:
			var y:float=-.127+j*.145
			var shade:=pale.darkened(.085*float(j%2))
			for sign_v in [-1.,1.]:
				_box(s,Vector3(.65,.107,.026),Vector3(0,y,sign_v*.232),shade)
				_box(s,Vector3(.026,.107,.424),Vector3(sign_v*.310,y,0),shade.lightened(.04))
	s.index()
	return s.commit()

func _box(s:SurfaceTool,size:Vector3,at:Vector3,color:Color)->void:
	var b:=BoxMesh.new()
	b.size=size
	_append(s,b,at,color)

func _append(s:SurfaceTool,mesh:PrimitiveMesh,at:Vector3,color:Color)->void:
	var data:=mesh.get_mesh_arrays()
	var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	for i:int in data[Mesh.ARRAY_INDEX]:
		s.set_color(color);s.set_normal(normals[i]);s.add_vertex(verts[i]+at)
