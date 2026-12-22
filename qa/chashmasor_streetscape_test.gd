extends SceneTree
## Check the actual merged kerb/crossing geometry, not the art rubric.
const Art=preload("res://game/model.gd")
const Street=preload("res://game/chashmasor_streetscape.gd")
var passed:=0
var total:=0

func _initialize()->void:_run.call_deferred()

func _verify(label:String,ok:bool,detail:Variant="")->void:
	total+=1
	if ok:passed+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func _run()->void:
	var preset:=Art.new()
	var stats:Dictionary=Street.new().finish_geometry(preset)
	var stage:=Node3D.new();root.add_child(stage)
	var instance:MeshInstance3D=preset.finish(stage,"MergedCivicTrim",0.0,false)
	var mesh:=instance.mesh as ArrayMesh
	var tri:=0
	var finite:=true
	for surface in mesh.get_surface_count():
		tri+=mesh.surface_get_array_index_len(surface)/3
		var array:=mesh.surface_get_arrays(surface)
		for v:Vector3 in array[Mesh.ARRAY_VERTEX]:
			finite=finite and v.is_finite() and absf(v.x)<23.0 and v.z>-34.0 and v.z<45.0 and absf(v.y)<.50
	_verify("continuous authored edges on both bypasses, cut at each crosswalk",stats.stones>200 and stats.stones<400 and stats.flush_cut_stones>=25 and stats.linear_m>260.0,stats)
	_verify("street/pedestrian trim occupies the existing town envelope",finite,mesh.get_aabb())
	_verify("foliage, kerb, tactile plates and drains use at most three shared surface batches",mesh.get_surface_count()==3 and tri<4000,tri)
	var stone:=mesh.surface_get_arrays(mesh.surface_find_by_name("stone"))
	var vertices:PackedVector3Array=stone[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=stone[Mesh.ARRAY_NORMAL]
	var curb_top:=0
	var sawn:=0
	for i in vertices.size():
		var p:=vertices[i]
		var near_curb:=absf(absf(p.x+13.6)-2.20)<.095
		if near_curb and absf(p.z+10.75)<.88 and p.y<.027 and normals[i].y>.84:
			sawn+=1
		if near_curb and p.z>-7.45 and p.z<-6.05 and p.y>.071 and normals[i].y>.84:
			curb_top+=1
	_verify("real normal-facing upper faces with lowered crossing cut, not painted ribbons",curb_top>=4 and sawn>=4,[curb_top,sawn])
	_verify("trim keeps original collision bodies untouched",instance.find_children("*","CollisionObject3D",true,false).is_empty())
	print("CHASHMASOR_STREETSCAPE %d/%d"%[passed,total]);quit(0 if total==passed else 1)

