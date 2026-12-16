extends RefCounted
## Original metric stylized geometry; every part skinned into one opaque surface per LOD.
var xyz := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var index := PackedInt32Array()


func point(p: Vector3,n: Vector3,color: Color,bone: int) -> int:
	var i := xyz.size()
	xyz.append(p)
	normals.append(n.normalized())
	colors.append(color)
	bones.append_array(PackedInt32Array([bone,0,0,0]))
	weights.append_array(PackedFloat32Array([1,0,0,0]))
	return i


func tri(a: int,b: int,c: int) -> void:
	# Godot's front-face winding is clockwise. Use visible normals to orient.
	var face := (xyz[b]-xyz[a]).cross(xyz[c]-xyz[a])
	if face.length_squared()<1e-15:
		return
	var n := normals[a]+normals[b]+normals[c]
	if face.dot(n)>0.0:
		index.append_array(PackedInt32Array([a,c,b]))
	else:
		index.append_array(PackedInt32Array([a,b,c]))


func ellipsoid(center: Vector3,r: Vector3,col: Color,bone: int,n: int,m: int,taper: float=0.0) -> void:
	var first := xyz.size()
	var top := point(center+Vector3.UP*r.y,Vector3.UP,col.lightened(.045),bone)
	for j: int in range(1,m):
		var phi := PI*float(j)/m
		for k: int in range(n):
			var theta := TAU*float(k)/n
			var u := Vector3(sin(phi)*cos(theta),cos(phi),sin(phi)*sin(theta))
			var local := u*r
			local.x*=1.0+taper*u.z
			var normal := u/r
			var tone := col.lightened(.08*maxf(0.0,u.y)).darkened(.08*maxf(0.0,-u.y))
			point(center+local,normal,tone,bone)
	var bottom := point(center-Vector3.UP*r.y,Vector3.DOWN,col.darkened(.10),bone)
	for k: int in range(n):
		var more := (k+1)%n
		tri(top,first+1+k,first+1+more)
		for j: int in range(m-2):
			var a := first+1+j*n+k
			var b := first+1+j*n+more
			tri(a,b,a+n)
			tri(b,b+n,a+n)
		var end := first+1+(m-2)*n
		tri(bottom,end+more,end+k)


func tube(lo: Vector3,hi: Vector3,r0: float,r1: float,col: Color,bone: int,n: int) -> void:
	var axis := (hi-lo).normalized()
	var guide := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT))<.98 else Vector3.FORWARD
	var normal0 := axis.cross(guide).normalized()
	var normal1 := axis.cross(normal0).normalized()
	var first := xyz.size()
	for j: int in range(n):
		var phi := TAU*float(j)/n
		var radial := normal0*cos(phi)+normal1*sin(phi)
		point(lo+radial*r0,radial,col,bone)
		point(hi+radial*r1,radial,col.lightened(.055),bone)
	var c0:=point(lo,-axis,col,bone)
	var c1:=point(hi,axis,col,bone)
	for j: int in range(n):
		var a := first+j*2
		var b := first+((j+1)%n)*2
		tri(a,b,a+1)
		tri(b,b+1,a+1)
		tri(a,c0,b)
		tri(a+1,b+1,c1)


func flat_face(p: Vector3,q: Vector3,r: Vector3,c: Color,b: int,centroid: Vector3) -> void:
	var n: Vector3 = (q-p).cross(r-p).normalized()
	if ((p+q+r)/3.0-centroid).dot(n)<0.0:
		n=-n
	var a := point(p,n,c,b)
	var z := point(q,n,c,b)
	var w := point(r,n,c,b)
	tri(a,z,w)


func ear(a: Vector3,b: Vector3,tip: Vector3,depth: float,c: Color,inside: Color,joint: int) -> void:
	var off:=Vector3(0,0,depth)
	var middle: Vector3 = (a+b+tip)/3.0+off*.5
	flat_face(a,b,tip,inside,joint,middle)
	flat_face(a+off,b+off,tip+off,c,joint,middle)
	flat_face(a,a+off,b+off,c,joint,middle)
	flat_face(a,b+off,b,c,joint,middle)
	flat_face(b,b+off,tip+off,c,joint,middle)
	flat_face(b,tip+off,tip,c,joint,middle)
	flat_face(tip,tip+off,a+off,c,joint,middle)
	flat_face(tip,a+off,a,c,joint,middle)


func build(m: Material) -> ArrayMesh:
	var output := ArrayMesh.new()
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=xyz
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=index
	output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	output.surface_set_material(0,m)
	return output
