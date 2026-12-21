extends SceneTree
## Dedicated, non-networked collision/material QA on the existing rural medical point.
func _initialize()->void:go.call_deferred()
func go()->void:
	var site=(load("res://assets/panj_yozgand/first_aid/first_aid.tscn") as PackedScene).instantiate()
	root.add_child(site);await physics_frame
	var original=[];var hulls=site.get_node("Static").get_children()
	for n:CollisionShape3D in hulls:
		var value=str(n.shape.size) if n.shape is BoxShape3D else str(n.shape.points)
		original.append([n.name,str(n.transform),value])
	var surf:=0;var tri:=0;var transparent=[];var surfaces=[]
	for i:MeshInstance3D in site.get_node("Visuals").find_children("*","MeshInstance3D",true,false):
		for k in i.mesh.get_surface_count():
			surf+=1;tri+=i.mesh.surface_get_array_index_len(k)/3
			var mat=i.mesh.surface_get_material(k)
			surfaces.append([i.name,mat.resource_name,i.mesh.surface_get_array_index_len(k)/3])
			if mat is StandardMaterial3D and mat.resource_name=="WindowGlass" and mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
				transparent.append([i.name,mat.albedo_color.a,mat.metallic,mat.roughness,mat.transparency])
	var anchors=[]
	for m in site.get_node("Anchors").get_children():anchors.append([m.name,str(m.transform)])
	var dig=JSON.stringify(original).sha256_text();var ag=JSON.stringify(anchors).sha256_text()
	var errors=[];if hulls.size()!=76:errors.append("75 box hulls + ramp")
	if surf!=5 or tri!=6290:errors.append("protected surfaces/triangles")
	if dig!="64534c8f7351cc67d4ee5b6561390305b16276b64f6a71c04682e64cfe7cb75e" or ag!="045e461342187f90307944220f9aa4483fd83c0e750b82926636036a5e075f14":errors.append("authored transforms changed")
	if not site.has_node("Anchors/StepFreeEntry") or not site.has_node("Anchors/WaitingSeatB"):errors.append("missing entry/seat")
	if transparent.size()!=1:errors.append("there must be one existing window surface")
	if site.get_meta("waiting_capacity")!=2 or site.get_meta("consult_rooms")!=1:errors.append("capacity changed")
	print("CLINIC_NATIVE ",JSON.stringify({"errors":errors,"collision_shapes":hulls.size(),"collider_sha256":dig,"anchor_sha256":ag,"anchors":anchors.size(),"triangles":tri,"surfaces":surfaces,"glass":transparent}))
	site.queue_free();await process_frame;await process_frame;quit(0 if errors.is_empty() else 1)
