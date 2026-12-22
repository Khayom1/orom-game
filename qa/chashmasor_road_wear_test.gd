extends SceneTree
const Aprons=preload("res://game/chashmasor_road_wear.gd")
const Layout=preload("res://game/rural_layout.gd")
const ORIGIN:=Vector3(280,92,1530)

func _initialize()->void:_run.call_deferred()
func _run()->void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var body:MeshInstance3D=Aprons.mount(stage)
	var mesh:=body.mesh as ArrayMesh
	var surface:Array=mesh.surface_get_arrays(0)
	var positions:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=surface[Mesh.ARRAY_INDEX]
	var floor_error:=Vector2(INF,0.)
	for p in positions:
		var at:=p+ORIGIN
		var cm:=at.y-Layout.height(at.x,at.z)
		floor_error.x=minf(floor_error.x,cm)
		floor_error.y=maxf(floor_error.y,cm)
	var reversed:=0
	for k in range(0,indices.size(),3):
		var a:=positions[indices[k]]
		var b:=positions[indices[k+1]]
		var c:=positions[indices[k+2]]
		if (c-a).cross(b-a).y<=0.:reversed+=1
	var triangles:=indices.size()/3
	var bounds:=mesh.get_aabb()
	var control:=stage.find_children("*","CollisionObject3D",true,false).is_empty()
	var ok:=triangles<=600 and floor_error.x>=.028 and floor_error.y<=.069 and reversed==0 and bounds.position.z<-53.5 and bounds.end.z>51.9 and bounds.end.x>44.5 and control
	print("OROM_NATIVE_APRONS ",{"ok":ok,"triangles":triangles,"bounds":bounds,"drape":floor_error,"wrong_winding":reversed,"collision_objects":not control})
	quit(0 if ok else 1)

