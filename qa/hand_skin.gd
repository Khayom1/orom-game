extends RefCounted
## QA-only actual glTF skin evaluation. No proxy capsule or assumed palm axis.
## Bind indices/names/weights are taken from each shipped MeshInstance3D skin.
static func points(avatar:Node3D,side:String)->Array[Dictionary]:
	var rig:Skeleton3D=avatar.skeleton
	var output:Array[Dictionary]=[]
	var hand_name:="Bip01 "+side+" Hand"
	for node in avatar.body.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		if mesh.skin==null:continue
		for surface in mesh.mesh.get_surface_count():
			var data:=mesh.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
			var weights:PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
			var bones:PackedInt32Array=data[Mesh.ARRAY_BONES]
			if weights.is_empty():continue
			for vi in vertices.size():
				var weight_sum:=0.0;var palm_weight:=0.0;var highest:=0.0;var label:="";var influences:Array[Dictionary]=[]
				for b in 4:
					var index:int=bones[vi*4+b];var weight:float=weights[vi*4+b]
					var name:=str(mesh.skin.get_bind_name(index));var bone:=rig.find_bone(name)
					if name==hand_name:palm_weight+=weight
					if name==hand_name or name.begins_with("Bip01 "+side+" Finger"):weight_sum+=weight
					if weight>highest:highest=weight;label=name
					if bone>=0 and weight>.0001:
						var bind:Transform3D=mesh.skin.get_bind_pose(index)
						influences.append({"bone":bone,"bind":bind,"point":bind*vertices[vi],"normal":normals[vi],"weight":weight})
				if weight_sum>.8:output.append({"label":label,"palm":palm_weight>.85,"influences":influences})
	return output

static func world_point(rig:Skeleton3D,point:Dictionary,rest:=false)->Vector3:
	var at:=Vector3.ZERO
	for influence in point.influences:
		var pose:Transform3D=rig.get_bone_global_rest(influence.bone) if rest else rig.get_bone_global_pose(influence.bone)
		at+=(pose*influence.point)*influence.weight
	return rig.global_transform*at

static func palm_surface(avatar:Node3D,side:String,vertices:Array[Dictionary])->Dictionary:
	var rig:Skeleton3D=avatar.skeleton
	var index:=rig.find_bone("Bip01 "+side+" Hand")
	var rest:Transform3D=rig.global_transform*rig.get_bone_global_rest(index)
	var pose:Transform3D=rig.global_transform*rig.get_bone_global_pose(index)
	var curl:=Vector3.ZERO;var forward:=Vector3.ZERO
	for digit in range(1,5):
		var bone:=rig.find_bone("Bip01 %s Finger%d2"%[side,digit])
		var before:Vector3=rest.affine_inverse()*(rig.global_transform*rig.get_bone_global_rest(bone)).origin
		var after:Vector3=pose.affine_inverse()*(rig.global_transform*rig.get_bone_global_pose(bone)).origin
		curl+=after-before
		var base:=rig.find_bone("Bip01 %s Finger%d"%[side,digit])
		forward+=before-rest.affine_inverse()*(rig.global_transform*rig.get_bone_global_rest(base)).origin
	# Rest-space skin faces on the finger-curl side are the palm surface.
	# This measurement would reject swapping hand Y and Z in the runtime helper.
	curl=curl.slide(forward.normalized()).normalized()
	var total:=Vector3.ZERO;var count:=0
	for vertex in vertices:
		if not vertex.palm:continue
		var at:Vector3=rest.affine_inverse()*world_point(rig,vertex,true)
		if at.x<.015 or at.x>.085:continue
		var normal:=Vector3.ZERO
		for influence in vertex.influences:
			var matrix:Basis=rig.global_basis*rig.get_bone_global_rest(influence.bone).basis*influence.bind.basis
			normal+=(matrix.inverse().transposed()*influence.normal)*influence.weight
		normal=(rest.basis.inverse()*normal).normalized()
		if normal.dot(curl)>.7:total+=normal;count+=1
	return {"sampled_vertices":count,"curl_local":curl,"normal":(pose.basis*total.normalized()).normalized() if count>0 else Vector3.ZERO}

static func phone_contacts(avatar:Node3D,handset:Transform3D,vertices:Array[Dictionary])->Dictionary:
	var rig:Skeleton3D=avatar.skeleton;var inverse:=handset.affine_inverse()
	var result:={"vertices":vertices.size(),"screen_intrusions":0,"deep_case_intrusions":0,"maximum_case_penetration":0.0,"near_case_vertices":0,"digits":{}}
	for vertex in vertices:
		var at:Vector3=inverse*world_point(rig,vertex)
		var excess:=at.abs()-Vector3(.039,.08085,.0041)
		var signed:float=maxf(excess.x,maxf(excess.y,excess.z))
		var distance:=Vector3(maxf(excess.x,0),maxf(excess.y,0),maxf(excess.z,0)).length()
		if signed<0:result.maximum_case_penetration=maxf(result.maximum_case_penetration,-signed)
		if signed<-.0015:result.deep_case_intrusions+=1
		if distance<.003:result.near_case_vertices+=1
		if absf(at.x)<.03475 and absf(at.y)<.07475 and at.z>.0043:result.screen_intrusions+=1
		if str(vertex.label).begins_with("Bip01 R Finger"):
			var digit:=str(vertex.label).substr(0,15)
			result.digits[digit]=minf(float(result.digits.get(digit,INF)),distance)
	return result
