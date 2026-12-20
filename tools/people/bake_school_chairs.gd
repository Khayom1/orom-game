extends SceneTree
## Extract occupied seat surfaces from the actual stock school near scene.
## Archival model names, transform and geometry are the reproducible source.
func _initialize()->void:go.call_deferred()
func go()->void:
	var school:Node3D=load("res://assets/school/orom_school_near.scn").instantiate()
	root.add_child(school)
	var d:=[]
	var meshes:=school.find_children("*","MeshInstance3D",true,false)
	meshes.sort_custom(func(a:Node,b:Node)->bool:return String(a.name)<String(b.name))
	for mesh:MeshInstance3D in meshes:
		if not "Double desk and two chairs" in mesh.name:continue
		var verts:PackedVector3Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for sign_z:float in [-1.,1.]:
			var lo:=Vector2.INF;var hi:=-Vector2.INF
			for v:Vector3 in verts:
				if v.x>=-.30 or v.y<.399 or v.y>.433 or v.z*sign_z<.06:continue
				lo=lo.min(Vector2(v.x,v.z));hi=hi.max(Vector2(v.x,v.z))
			assert(lo.is_finite())
			var c:=(lo+hi)*.5
			var p:=mesh.global_transform*Vector3(c.x,.418,c.y)
			var front:=mesh.global_basis.x
			d.append([p.x,p.y,p.z,atan2(front.x,front.z)])
	assert(d.size()==24)
	var f:=FileAccess.open("res://game/people/chairs.json",FileAccess.WRITE);f.store_line(JSON.stringify(d));f.close()
	school.free();quit()
