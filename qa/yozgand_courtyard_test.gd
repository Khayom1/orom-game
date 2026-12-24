extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	await physics_frame
	if not area.build_ok or not is_instance_valid(area.panj):
		printerr("Actual route/level did not build.")
		quit(1)
		return
	if not area.panj.build_now():
		printerr("Panj civic court did not build.")
		quit(1)
		return
	var village=area.get_node("YozgandStreetCourts")
	var town=area.panj.get_node("PanjMarketShoulders")
	var n:Dictionary=area.counts
	var m:Dictionary=area.panj.yard_report
	var v:Dictionary=n.street_courts
	var bad:=0
	if n.family_interiors!=20 or n.public_sites!=8 or n.exteriors.buildings!=279:
		bad+=1
	if v.sites<12 or m.sites<3 or v.retained_triangles+m.retained_triangles>14000 or v.source_triangles+m.source_triangles>125000:
		bad+=1
	for group in [village,town]:
		for child in group.get_children():
			if child is not MeshInstance3D or child.mesh.get_surface_count()!=1:
				bad+=1
			if str(child.name).begins_with("SourcedProps_"):
				if child.mesh.surface_get_array_index_len(0)>36000 or not child.get_active_material(0).normal_enabled or child.visibility_range_end!=105.:bad+=1
				var lod:=ImporterMesh.from_mesh(child.mesh)
				if lod.get_surface_lod_count(0)!=2:bad+=1
		for site in group.placements:
			print(group.name," ",site.p," ",site.kind," h=",site.r)
	print("STREET_COURTS_VILLAGE ",v)
	print("STREET_COURTS_PANJ ",m)
	print("STREET_COURTS_BAD ",bad)
	quit(0 if bad==0 else 1)
