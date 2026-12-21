extends RefCounted
## Local visual lifetime only. A node can have renderer registrations for its
## mesh, skin, surface paint overrides and instance-wide materials. Retain
## their resources until queued deletion, but detach each renderer base while
## all its dependencies are still alive. No ownership/collision changes.
static func detach(group:Node3D)->void:
	if not is_instance_valid(group):return
	group.hide()
	group.process_mode=Node.PROCESS_MODE_DISABLED
	var meshes:Array[Node]=group.find_children("*","MeshInstance3D",true,false)
	if group is MeshInstance3D:meshes.append(group)
	for obj:Node in meshes:
		var n:=obj as MeshInstance3D
		if n.mesh==null:continue
		var pins:Array[Resource]=[n.mesh]
		if n.skin!=null:pins.append(n.skin)
		if n.material_override!=null:pins.append(n.material_override)
		if n.material_overlay!=null:pins.append(n.material_overlay)
		for i in n.get_surface_override_material_count():
			var m:=n.get_surface_override_material(i)
			if m!=null:pins.append(m)
		n.set_meta(&"_transit_retiring_dependencies",pins)
		n.mesh=null
