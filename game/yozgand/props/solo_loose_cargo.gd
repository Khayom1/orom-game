extends Node3D
## Ordinary carry-sized scenery. Mounted only by the stock local Solo controller.
## No custom force integrator, per-frame polling, spawned fragments or network state.
const GROUP := &"orom_solo_reactive"
const ROWS := [
	["GateProduceCrate", false, Vector2(-145.8,-17.7)],
	["GateReturnCan", true, Vector2(-143.7,-17.5)],
	["YardProduceCrate", false, Vector2(-4.4,2.2)],
	["YardReturnCan", true, Vector2(-2.3,2.7)],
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

func _ready()->void:
	var land:=get_parent()
	if land.has_signal("initial_build_finished") and not land.get("build_ok"):
		land.connect("initial_build_finished",_after_mount,CONNECT_ONE_SHOT)
	else:_after_mount(true)

func _after_mount(ok:bool)->void:
	if ok:set_physics_process(true)
	else:set_physics_process(false)

var installed:=false
func _physics_process(_dt:float)->void:
	if installed or not get_parent().get("build_ok"):return
	installed=true
	set_physics_process(false)
	var land:=get_parent() as Node3D
	var yard:=land.get_node_or_null("CivicDestinations/waste") as Node3D
	var shapes:=[BoxShape3D.new(),CylinderShape3D.new()]
	shapes[0].size=Vector3(.65,.42,.49)
	shapes[1].radius=.225;shapes[1].height=.59
	var surfaces:=[PhysicsMaterial.new(),PhysicsMaterial.new()]
	surfaces[0].friction=.73;surfaces[0].bounce=.035
	surfaces[1].friction=.48;surfaces[1].bounce=.11
	var meshes:=[_mesh(false),_mesh(true)]
	var space:=get_world_3d().direct_space_state
	for i in ROWS.size():
		if i>=2 and yard==null:continue
		var row:Array=ROWS[i]
		var steel:bool=row[1]
		var k:=int(steel)
		var xz:Vector2=row[2]
		var approx:=yard.to_global(Vector3(xz.x,0.,xz.y)) if i>=2 else land.to_global(Vector3(xz.x,land.height_local(xz.x,xz.y),xz.y))
		var ray:=PhysicsRayQueryParameters3D.create(approx+Vector3.UP*.65,approx-Vector3.UP*1.45,1)
		var floor:=space.intersect_ray(ray)
		if floor.is_empty() or floor.normal.y<.93:continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(floor.position+Vector3.UP*.03,floor.position+Vector3.UP*6.,1)).is_empty():continue
		var n:Vector3=floor.normal
		var tangent:=Vector3.FORWARD.slide(n).normalized()
		var orient:=Basis.looking_at(tangent,n)
		var centre:Vector3=floor.position+n*(.295 if steel else .21)
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=shapes[k];q.collision_mask=1|2|4|8|16
		q.transform=Transform3D(orient,centre+n*.045)
		if not space.intersect_shape(q,1).is_empty():continue # No stacking on a stale map.
		var body:=Package.new()
		body.name=row[0];body.transform=global_transform.affine_inverse()*Transform3D(orient,centre+n*.003)
		body.collision_layer=8;body.collision_mask=1|2|4|8|16
		body.mass=3.8 if steel else 6.2
		body.physics_material_override=surfaces[k]
		body.can_sleep=true;body.linear_damp=.4;body.angular_damp=.55
		body.continuous_cd=true
		body.add_to_group(GROUP)
		body.set_meta("impact_material",&"metal" if steel else &"wood")
		var hull:=CollisionShape3D.new()
		hull.shape=shapes[k];body.add_child(hull)
		var visual:=MeshInstance3D.new()
		visual.mesh=meshes[k];visual.visibility_range_end=90.;body.add_child(visual)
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
