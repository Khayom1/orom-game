extends RefCounted
## An old window resting on the sorting yard's return stand, not on a drivable
## street. The glazing sits just in front of its backing supports as modeled.
const Pane:=preload("res://game/yozgand/props/solo_glass_pane.gd")
static func install(yard:Node3D)->void:
	var at:=Vector3(2.50,0.,3.66)
	var space:=yard.get_world_3d().direct_space_state
	var r:=PhysicsRayQueryParameters3D.create(yard.to_global(at+Vector3.UP*.24),yard.to_global(at-Vector3.UP*.25),1)
	var floor:=space.intersect_ray(r)
	if floor.is_empty() or floor.normal.y<.92 or absf(yard.to_local(floor.position).y)>.12:return
	at.y=yard.to_local(floor.position).y
	var q:=PhysicsShapeQueryParameters3D.new()
	var clearance:=BoxShape3D.new();clearance.size=Vector3(1.12,1.17,.49)
	q.shape=clearance;q.collision_mask=1|2|4|8|16
	q.transform=yard.global_transform*Transform3D(Basis.IDENTITY,at+Vector3(0,.63,.045))
	if not space.intersect_shape(q,1).is_empty():return
	var holder:=StaticBody3D.new();holder.name="CasementReturnStand";holder.position=at
	holder.collision_layer=1;holder.collision_mask=0;holder.set_meta("impact_material",&"wood")
	yard.add_child(holder)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x:float in [-.49,.49]:
		_timber(st,holder,Vector3(.061,1.20,.067),Vector3(x,.60,.052))
		_timber(st,holder,Vector3(.11,.055,.39),Vector3(x,.0275,.055))
	for y:float in [.31,1.15]:
		_timber(st,holder,Vector3(.98,.049,.045),Vector3(0,y,.05))
	var wood:=StandardMaterial3D.new();wood.albedo_color=Color("#8c7660");wood.roughness=.92;st.set_material(wood)
	var frame:=MeshInstance3D.new();frame.name="Timber";frame.mesh=st.commit();holder.add_child(frame)
	var n:=Pane.new();n.name="ReturnedPane";n.sync_to_physics=false;n.collision_layer=1;n.collision_mask=0
	holder.add_child(n)
	var col:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=Vector3(1.018,.88,.012);col.shape=shape;col.position=Vector3(0,.735,.014)
	n.add_child(col)
	var glass:=StandardMaterial3D.new();glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color=Color(.39,.60,.61,.34);glass.roughness=.16;glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	var box:=BoxMesh.new();box.size=shape.size;box.material=glass
	var visual:=MeshInstance3D.new();visual.name="OldGlass";visual.position=col.position;visual.mesh=box
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;n.add_child(visual)
	n.configure(visual,col)

static func _timber(st:SurfaceTool,body:StaticBody3D,s:Vector3,at:Vector3)->void:
	var box:=BoxMesh.new();box.size=s;st.append_from(box,0,Transform3D(Basis.IDENTITY,at))
	var shape:=BoxShape3D.new();shape.size=s;var col:=CollisionShape3D.new();col.shape=shape
	body.add_child(col);col.position=at
