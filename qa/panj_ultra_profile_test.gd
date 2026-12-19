extends SceneTree
## Fast exact-resource-profile regression. Real school and police constructors; no renderer/FPS claim.
const VINES:="res://game/yozgand/panj_school_vines.res"
const ARRIVAL:=preload("res://game/yozgand/panj_civic_arrival.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	var high_counts:=PackedInt32Array()
	for profile:int in [0,1,2,3]:
		var sub:=SubViewport.new()
		sub.set_meta(&"orom_ultra",profile==3)
		root.add_child(sub)
		var pad:=ARRIVAL.new()
		sub.add_child(pad)
		pad._build_schools()
		var school:=pad.art.school as Node3D
		var model:=school.get_node_or_null("PanjSchoolVineTrellis") as MeshInstance3D
		var col:=school.find_children("*","CollisionShape3D",true,false)
		if profile<3:
			if is_instance_valid(model) or ResourceLoader.has_cached(VINES):quit(2);return
			high_counts.append(col.size())
		else:
			if not is_instance_valid(model) or not ResourceLoader.has_cached(VINES) or col.size() not in high_counts:quit(3);return
			if model.mesh.get_surface_count()!=1 or model.visibility_range_end!=40.:quit(4);return
			print("PANJ_PROFILES low/medium/high: no actor or cached vines; Ultra: 1 surface, range 40 m; school colliders=",col.size()," lower=",high_counts)
		sub.free()
	quit(0)
