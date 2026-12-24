extends SceneTree
## Godot headless geometry regression; exit 1 if any clinical room is clipped.
## Run from the repo root:
## godot --headless --path . --script res://qa/chashmasor_clinical_tree_clearance_test.gd
const Town=preload("res://game/chashmasor_town.gd")
const Layout=preload("res://game/rural_layout.gd")
const ORIGIN:=Vector3(280.0,92.0,1530.0)
# Walkable room interiors, padded horizontally .16 m for the maximum live
# wind shader excursion. Test complete triangles, not only their vertices,
# and count cutout cards conservatively without relying on alpha.
const HOSPITAL_VOLUME:=AABB(Vector3(-7.84,.18,-4.54),Vector3(15.68,3.07,9.08))
const PHARMACY_VOLUME:=AABB(Vector3(-4.30,.05,-3.02),Vector3(8.60,3.16,6.04))

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var town:=Town.new()
	root.add_child(town)
	town.position=ORIGIN
	town._body=StaticBody3D.new()
	town.add_child(town._body)
	town._groves(Callable())
	var grove:=town.get_node("GroveRenderer")
	var shapes:Array=[]
	for group in ["CrownNear","CrownMid","CrownFar"]:
		var batch:=grove.get_node(group) as MultiMeshInstance3D
		var mesh:=batch.multimesh.mesh as ArrayMesh
		var arrays:=mesh.surface_get_arrays(0)
		shapes.append({"bounds":mesh.get_aabb(),"vertices":arrays[Mesh.ARRAY_VERTEX],"indices":arrays[Mesh.ARRAY_INDEX]})
	var hi:ArrayMesh=grove._geometry.high
	var hi_arrays:=hi.surface_get_arrays(0)
	shapes.append({"bounds":hi.get_aabb(),"vertices":hi_arrays[Mesh.ARRAY_VERTEX],"indices":hi_arrays[Mesh.ARRAY_INDEX]})
	var tested:=0
	var issues:Array=[]
	for pair in [[Layout.CHASHMASOR_HOSPITAL,HOSPITAL_VOLUME],[Layout.CHASHMASOR_PHARMACY,PHARMACY_VOLUME]]:
		var site:Dictionary=pair[0]
		var box:AABB=pair[1]
		var inverse:=Transform3D(Basis(Vector3.UP,site.yaw),site.position).affine_inverse()
		for id in town._tree_points.size():
			var world:Transform3D=town.global_transform*town._tree_points[id]
			var local:Transform3D=inverse*world
			for lod in shapes.size():
				tested+=1
				var triangles:=_hits(local,shapes[lod],box)
				if triangles>0:
					issues.append({"room":site.id,"tree":id,"at":str(world.origin),"lod":lod,"triangles":triangles})
	var okay:=town._tree_points.size()==45 and tested==360 and issues.is_empty()
	print("CHASHMASOR_CLINICAL_CLEARANCE ",JSON.stringify({"passed":okay,"trees":town._tree_points.size(),"tree_lod_room_pairs":tested,"issues":issues}))
	town.queue_free()
	await process_frame
	quit(0 if okay else 1)

func _hits(pose:Transform3D,shape:Dictionary,box:AABB)->int:
	var bounds:AABB=shape.bounds
	if not (pose*bounds).intersects(box):
		return 0
	var source:PackedVector3Array=shape.vertices
	var index:PackedInt32Array=shape.indices
	var placed:=PackedVector3Array()
	placed.resize(source.size())
	for i in source.size():
		placed[i]=pose*source[i]
	var count:=0
	for i in range(0,index.size(),3):
		var a:=placed[index[i]]
		var b:=placed[index[i+1]]
		var c:=placed[index[i+2]]
		var lo:=a.min(b).min(c)
		var hi:=a.max(b).max(c)
		if hi.x<box.position.x or lo.x>box.end.x or hi.y<box.position.y or lo.y>box.end.y or hi.z<box.position.z or lo.z>box.end.z:
			continue
		if _clips(a,b,c,box.position,box.end):
			count+=1
	return count

func _clips(a:Vector3,b:Vector3,c:Vector3,lo:Vector3,hi:Vector3)->bool:
	var polygon:Array[Vector3]=[a,b,c]
	for axis in 3:
		for side in 2:
			var level:float=lo[axis] if side==0 else hi[axis]
			var orientation:=1.0 if side==0 else -1.0
			var next:Array[Vector3]=[]
			var u:Vector3=polygon.back()
			var d0:float=(u[axis]-level)*orientation
			for v:Vector3 in polygon:
				var d1:float=(v[axis]-level)*orientation
				if (d0>=0.0)!=(d1>=0.0):
					next.append(u.lerp(v,d0/(d0-d1)))
				if d1>=0.0:next.append(v)
				u=v
				d0=d1
			if next.is_empty():
				return false
			polygon=next
	return true
