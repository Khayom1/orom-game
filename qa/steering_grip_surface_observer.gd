extends RefCounted
## Read-only actual surface observer. The math below is copied byte-for-byte
## from the separately executed 0eaa native oracle; the source-scope test binds
## that exact block. No SceneTree instance, pose write or synthetic contact.
const HandSkin=preload("res://qa/hand_skin.gd")
var triangles:Array[Dictionary]=[]
var ray_triangles:Array=[]
var ray_directions:Array[Vector3]=[]
var rim_min:=Vector3(INF,INF,INF)
var rim_max:=Vector3(-INF,-INF,-INF)
func v3(point:Vector3)->Array:return [point.x,point.y,point.z]
func closest_triangle(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
	# Voronoi regions of the actual triangle, independently of driving targets.
	var ab:=b-a;var ac:=c-a;var ap:=p-a
	var d1:=ab.dot(ap);var d2:=ac.dot(ap)
	if d1<=0 and d2<=0:return a
	var bp:=p-b;var d3:=ab.dot(bp);var d4:=ac.dot(bp)
	if d3>=0 and d4<=d3:return b
	var vc:=d1*d4-d3*d2
	if vc<=0 and d1>=0 and d3<=0:return a+ab*(d1/(d1-d3))
	var cp:=p-c;var d5:=ab.dot(cp);var d6:=ac.dot(cp)
	if d6>=0 and d5<=d6:return c
	var vb:=d5*d2-d1*d6
	if vb<=0 and d2>=0 and d6<=0:return a+ac*(d2/(d2-d6))
	var va:=d3*d6-d5*d4
	if va<=0 and d4-d3>=0 and d5-d6>=0:return b+(c-b)*((d4-d3)/((d4-d3)+(d5-d6)))
	var inverse:=1.0/(va+vb+vc)
	return a+ab*(vb*inverse)+ac*(vc*inverse)
func rim_mesh(car:Node3D)->bool:
	triangles.clear()
	ray_triangles.clear();ray_directions.clear()
	rim_min=Vector3(INF,INF,INF);rim_max=Vector3(-INF,-INF,-INF)
	var edges:Dictionary={}
	var mesh:=car.steering_wheel as MeshInstance3D
	if mesh==null or mesh.mesh==null:return false
	for surface:int in mesh.mesh.get_surface_count():
		var material:=mesh.mesh.surface_get_material(surface)
		if material==null or material.resource_name!="Dark leather":continue
		var arrays:=mesh.mesh.surface_get_arrays(surface)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for index:int in range(0,indices.size(),3):
			var a:Vector3=vertices[indices[index]];var b:Vector3=vertices[indices[index+1]];var c:Vector3=vertices[indices[index+2]]
			rim_min=rim_min.min(a).min(b).min(c);rim_max=rim_max.max(a).max(b).max(c)
			for edge:int in 3:
				var first:int=indices[index+edge];var second:int=indices[index+(edge+1)%3]
				var key:=Vector3i(surface,mini(first,second),maxi(first,second))
				edges[key]=int(edges.get(key,0))+1
			var normal:Vector3=(b-a).cross(c-a).normalized()
			if normal.dot(normals[indices[index]]+normals[indices[index+1]]+normals[indices[index+2]])<0:normal=-normal
			triangles.append({"a":a,"b":b,"c":c,"normal":normal,"min":a.min(b).min(c),"max":a.max(b).max(c)})
	# Geometry remains the actual imported mesh. Precompute ray/triangle terms,
	# not a replacement torus or an assumed face-normal solid classification.
	for raw:Vector3 in [Vector3(1,.371,.213),Vector3(.191,1,.419),Vector3(.337,.127,1)]:
		var direction:=raw.normalized();ray_directions.append(direction)
		var candidates:Array[Dictionary]=[]
		for triangle:Dictionary in triangles:
			var ab:Vector3=triangle.b-triangle.a;var ac:Vector3=triangle.c-triangle.a
			var cross:=direction.cross(ac);var determinant:=ab.dot(cross)
			if absf(determinant)<.0000000001:continue
			candidates.append({"a":triangle.a,"ab":ab,"ac":ac,"cross":cross,"inverse":1.0/determinant})
		ray_triangles.append(candidates)
	return triangles.size()>100 and not edges.is_empty() and edges.values().all(func(count:int)->bool:return count==2)

func ray_reaches_bounds(point:Vector3,direction:Vector3)->bool:
	var near:=0.0;var far:=INF
	for axis:int in 3:
		if absf(direction[axis])<.0000000001:
			if point[axis]<rim_min[axis] or point[axis]>rim_max[axis]:return false
			continue
		var a:float=(rim_min[axis]-point[axis])/direction[axis]
		var b:float=(rim_max[axis]-point[axis])/direction[axis]
		near=maxf(near,minf(a,b));far=minf(far,maxf(a,b))
		if far<near:return false
	return far>.0000001

func solid_membership(point:Vector3)->Dictionary:
	# A nearest face plane is not a reliable inside test at a concave/twisted
	# edge. Three independent rays use every nonparallel actual triangle;
	# duplicate shared-edge hits count once. Disagreement is an explicit fail.
	var counts:Array[int]=[]
	for ray:int in ray_directions.size():
		var direction:Vector3=ray_directions[ray]
		var hits:Array[float]=[]
		if ray_reaches_bounds(point,direction):
			for triangle:Dictionary in ray_triangles[ray]:
				var offset:Vector3=point-triangle.a
				var u:float=offset.dot(triangle.cross)*triangle.inverse
				if u<-.0000001 or u>1.0000001:continue
				var cross:Vector3=offset.cross(triangle.ab)
				var v:float=direction.dot(cross)*triangle.inverse
				if v<-.0000001 or u+v>1.0000001:continue
				var distance:float=(triangle.ac as Vector3).dot(cross)*triangle.inverse
				if distance>.0000001:hits.append(distance)
		hits.sort()
		var unique:=0;var previous:=-INF
		for distance:float in hits:
			if distance-previous>.000001:unique+=1;previous=distance
		counts.append(unique)
	var inside:bool=counts.size()==3 and counts[0]%2==1
	var ambiguous:bool=counts.size()!=3 or counts[1]%2!=counts[0]%2 or counts[2]%2!=counts[0]%2
	return {"inside":inside,"ambiguous":ambiguous,"intersections":counts}
func nearest(point:Vector3)->Dictionary:
	var best:=INF;var contact:=Vector3.ZERO;var normal:=Vector3.ZERO
	for triangle:Dictionary in triangles:
		var low:Vector3=triangle.min;var high:Vector3=triangle.max
		var bounds:=Vector3(clampf(point.x,low.x,high.x),clampf(point.y,low.y,high.y),clampf(point.z,low.z,high.z))
		if point.distance_squared_to(bounds)>best:continue
		var candidate:=closest_triangle(point,triangle.a,triangle.b,triangle.c)
		var distance:=point.distance_squared_to(candidate)
		if distance<best:best=distance;contact=candidate;normal=triangle.normal
	var magnitude:=sqrt(best)
	return {"distance":magnitude,"signed":-magnitude if (point-contact).dot(normal)<0 else magnitude,"point":contact,"normal":normal}
func finger_lengths(avatar:Node3D,side:String)->float:
	var rig:Skeleton3D=avatar.skeleton;var error:=0.0
	for digit:int in 5:
		var prior:=-1
		for joint:int in 3:
			var index:=rig.find_bone("Bip01 %s Finger%d%s"%[side,digit,"" if joint==0 else str(joint)])
			if index<0:return INF
			if prior>=0:
				var rest:float=(rig.global_transform*rig.get_bone_global_rest(index)).origin.distance_to((rig.global_transform*rig.get_bone_global_rest(prior)).origin)
				var now:float=(rig.global_transform*rig.get_bone_global_pose(index)).origin.distance_to((rig.global_transform*rig.get_bone_global_pose(prior)).origin)
				error=maxf(error,absf(rest-now))
			prior=index
	return error
func contact_metrics(avatar:Node3D,car:Node3D,side:String,vertices:Array[Dictionary])->Dictionary:
	var rig:Skeleton3D=avatar.skeleton
	var index:=rig.find_bone("Bip01 "+side+" Hand")
	var rest:Transform3D=rig.global_transform*rig.get_bone_global_rest(index)
	var inverse:Transform3D=car.steering_wheel.global_transform.affine_inverse()
	var measured:Dictionary=HandSkin.palm_surface(avatar,side,vertices)
	var curl:Vector3=measured.curl_local
	var result:Dictionary={"vertices":vertices.size(),"inside_2mm":0,"membership_ambiguous":0,"maximum_penetration_m":0.0,"palm_vertices":0,"palm_near_6mm":0,"palm_minimum_m":INF,"palm_opposition":-1.0,"digits":{},"surface_samples":[]}
	for vertex:Dictionary in vertices:
		var world:Vector3=HandSkin.world_point(rig,vertex)
		var local:Vector3=inverse*world
		var contact:=nearest(local)
		var membership:=solid_membership(local)
		var signed:float=-float(contact.distance) if membership.inside else float(contact.distance)
		if membership.ambiguous:result.membership_ambiguous+=1
		result.maximum_penetration_m=maxf(result.maximum_penetration_m,-signed)
		if signed<-.002:result.inside_2mm+=1
		result.surface_samples.append({"label":vertex.label,"skin":v3(local),"nearest":v3(contact.point),"distance_m":contact.distance,"nearest_face_signed_m":contact.signed,"solid_signed_m":signed,"inside":membership.inside,"ambiguous":membership.ambiguous,"ray_intersections":membership.intersections})
		for digit:int in 5:
			if str(vertex.label).begins_with("Bip01 %s Finger%d"%[side,digit]):
				var key:=str(digit)
				if not result.digits.has(key) or float(contact.distance)<float(result.digits[key].distance_m):
					result.digits[key]={"distance_m":contact.distance,"skin":v3(local),"rim":v3(contact.point)}
		if not vertex.palm:continue
		var before:Vector3=rest.affine_inverse()*HandSkin.world_point(rig,vertex,true)
		if before.x<.015 or before.x>.085:continue
		var rest_normal:=Vector3.ZERO;var current_normal:=Vector3.ZERO
		for influence:Dictionary in vertex.influences:
			var rest_matrix:Basis=rig.global_basis*rig.get_bone_global_rest(influence.bone).basis*influence.bind.basis
			var current_matrix:Basis=rig.global_basis*rig.get_bone_global_pose(influence.bone).basis*influence.bind.basis
			rest_normal+=(rest_matrix.inverse().transposed()*influence.normal)*influence.weight
			current_normal+=(current_matrix.inverse().transposed()*influence.normal)*influence.weight
		rest_normal=(rest.basis.inverse()*rest_normal).normalized()
		if rest_normal.dot(curl)<.7:continue
		result.palm_vertices+=1
		result.palm_minimum_m=minf(result.palm_minimum_m,contact.distance)
		if float(contact.distance)<.006:
			result.palm_near_6mm+=1
			var actual:Vector3=(inverse.basis*current_normal).normalized()
			result.palm_opposition=maxf(result.palm_opposition,actual.dot(-(contact.normal as Vector3)))
	return result
