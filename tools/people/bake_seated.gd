extends SceneTree
## Native offline CPU skin bake. One static geometry per age-art/pose; all
## chairs reuse it. Only the material table is taken from the matching rig.
const SeatPose:=preload("res://game/people/seat_pose.gd")
func _initialize()->void:bake.call_deferred()
func bake()->void:
	for model:String in ["F01M03","F01M04","F02M04"]:
		for note:bool in [false,true]:
			var p:Node3D=load("res://game/people/rigs/%s_LOD1.scn"%model).instantiate()
			root.add_child(p)
			var rig:Skeleton3D=p.find_children("*","Skeleton3D",true,false)[0]
			var mi:MeshInstance3D=p.find_children("*","MeshInstance3D",true,false)[0]
			var ap:AnimationPlayer=p.find_children("*","AnimationPlayer",true,false)[0]
			ap.play("idle");ap.advance(.42 if note else .18)
			var hip:=SeatPose.solve(rig,note)
			var baked:=ArrayMesh.new()
			var xf:Array[Transform3D]=[]
			var skin:=mi.skin
			for ix in skin.get_bind_count():
				var k:=skin.get_bind_bone(ix)
				if k<0:k=rig.find_bone(skin.get_bind_name(ix))
				assert(k>=0)
				xf.append(rig.get_bone_global_pose(k)*skin.get_bind_pose(ix))
			for j in mi.mesh.get_surface_count():
				var a:=mi.mesh.surface_get_arrays(j)
				var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
				var tang:PackedFloat32Array=a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
				var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
				var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
				assert(weights.size()==vs.size()*4)
				for i in vs.size():
					var pos:=Vector3.ZERO;var n:=Vector3.ZERO;var t:=Vector3.ZERO
					for k in 4:
						var w:=weights[4*i+k];if w<=0.:continue
						var b:=xf[bones[4*i+k]];pos+=(b*vs[i])*w;n+=(b.basis*ns[i])*w
						if not tang.is_empty():t+=(b.basis*Vector3(tang[4*i],tang[4*i+1],tang[4*i+2]))*w
					# Ground origin for the mesh is the center of the actual seat.
					vs[i]=pos-Vector3(0,hip-.075,0);ns[i]=n.normalized()
					if not tang.is_empty():t=t.normalized();tang[4*i]=t.x;tang[4*i+1]=t.y;tang[4*i+2]=t.z
				a[Mesh.ARRAY_VERTEX]=vs;a[Mesh.ARRAY_NORMAL]=ns
				if not tang.is_empty():a[Mesh.ARRAY_TANGENT]=tang
				a[Mesh.ARRAY_BONES]=null;a[Mesh.ARRAY_WEIGHTS]=null
				baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
			var path:="res://game/people/rigs/"+model+("_write.res" if note else "_listen.res")
			assert(ResourceSaver.save(baked,path,ResourceSaver.FLAG_COMPRESS)==OK)
			print("BAKED ",path," AABB: ",baked.get_aabb()," surfaces ",baked.get_surface_count())
			p.free()
	quit()
