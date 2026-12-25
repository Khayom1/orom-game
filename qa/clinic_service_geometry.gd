extends SceneTree
const FleetSkin=preload("res://game/yozgand/panj_service_skin.gd")
const TT=preload("res://game/yozgand/panj_service_timetable.gd")
func _initialize():run.call_deferred()
func vertices(car:Node3D,model:Node3D)->PackedVector3Array:
	var points:=PackedVector3Array();var high:=-INF
	for n:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not n.skin or not n.mesh:continue
		var sk:=n.get_node_or_null(n.skeleton) as Skeleton3D
		if not sk:continue
		var binds:Array[Transform3D]=[];var rig:=car.global_transform.affine_inverse()*sk.global_transform
		for j in n.skin.get_bind_count():
			var idx:=sk.find_bone(n.skin.get_bind_name(j)) if n.skin.get_bind_name(j)!=&"" else n.skin.get_bind_bone(j)
			binds.append(rig*sk.get_bone_global_pose(idx)*n.skin.get_bind_pose(j) if idx>=0 else Transform3D.IDENTITY)
		for s in n.mesh.get_surface_count():
			var a:=n.mesh.surface_get_arrays(s);var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			if verts.is_empty() or w.is_empty():continue
			@warning_ignore("integer_division")
			var stride:=int(w.size()/verts.size())
			for i in verts.size():
				var p:=Vector3.ZERO
				for k in stride:
					var b:=i*stride+k
					if w[b]>.00001:p+=(binds[bones[b]]*verts[i])*w[b]
				high=maxf(high,p.y);points.append(p)
	return points

func gap(car:Node3D,shell:Node3D,points:PackedVector3Array)->float:
	if points.is_empty():return -INF
	var bounds:=AABB(points[0],Vector3.ZERO)
	for p in points:bounds=bounds.expand(p)
	var tops:=PackedFloat32Array();tops.resize(points.size());tops.fill(-INF)
	var meshes:=shell.find_children("*","MeshInstance3D",true,false)
	if shell is MeshInstance3D:meshes.append(shell)
	for n:MeshInstance3D in meshes:
		if not n.is_visible_in_tree() or not n.mesh:continue
		var t:=car.global_transform.affine_inverse()*n.global_transform
		var b:=t*n.get_aabb()
		if b.end.x<bounds.position.x or b.position.x>bounds.end.x or b.end.z<bounds.position.z or b.position.z>bounds.end.z or b.end.y<bounds.position.y-.12:continue
		var faces:=n.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var a:=t*faces[i];var c:=t*faces[i+1];var d:=t*faces[i+2]
			if maxf(a.y,maxf(c.y,d.y))<bounds.position.y-.15:continue
			var x0:=minf(a.x,minf(c.x,d.x));var x1:=maxf(a.x,maxf(c.x,d.x))
			var z0:=minf(a.z,minf(c.z,d.z));var z1:=maxf(a.z,maxf(c.z,d.z))
			if x1<bounds.position.x or x0>bounds.end.x or z1<bounds.position.z or z0>bounds.end.z:continue
			var u:=c-a;var v:=d-a;var det:=u.x*v.z-v.x*u.z
			if absf(det)<.00000001:continue
			for j in points.size():
				var p:=points[j]
				if p.x<x0 or p.x>x1 or p.z<z0 or p.z>z1:continue
				var w:=p-a;var s:=(w.x*v.z-v.x*w.z)/det;var h:=(u.x*w.z-w.x*u.z)/det
				if s>=0. and h>=0. and s+h<=1.:tops[j]=maxf(tops[j],a.y+u.y*s+v.y*h)
	var out:=INF
	for j in points.size():out=minf(out,tops[j]-points[j].y)
	return out

func run()->void:
	var body:=Node3D.new();root.add_child(body)
	var skin:=FleetSkin.new();var role:=&"market_supply" if "--market" in OS.get_cmdline_user_args() else &"clinic_transport"
	assert(skin.mount(body,RefCounted.new(),role,TT.RUNS[role]));assert(skin.set_detail(true))
	for i in 4:await process_frame
	var points:=vertices(body,skin.driver.body);var bb:=AABB(points[0],Vector3.ZERO)
	for pt in points:bb=bb.expand(pt)
	var crest:=PackedVector3Array()
	var bins:={}
	for pt in points:
		if pt.y<bb.end.y-.1:continue
		var k:=Vector2i(floori(pt.x/.025),floori(pt.z/.025));if not bins.has(k) or pt.y>bins[k].y:bins[k]=pt
	crest=PackedVector3Array(bins.values())
	var vertical:=gap(body,skin.shell,crest)
	print("SERVICE RIG ",role," ",points.size()," vertices swept AABB ",bb," min roof clearance ",vertical)
	var safe:=points.size()>500 and bb.position.x>-.719 and bb.end.y<1.89 and bb.position.y>(.775 if role==&"clinic_transport" else .17) and bb.position.z>(-1.99 if role==&"clinic_transport" else -1.09) and vertical>.012
	# Entire visible rig stays inside the measured cab envelope before vehicle motion.
	body.rotation=Vector3(.23,.6,PI);body.position=Vector3(112,8,-54)
	await process_frame
	var rotated:=vertices(body,skin.driver.body);var d:=0.
	for i in points.size():d=maxf(d,points[i].distance_to(rotated[i]))
	print("SERVICE RIG ",role," chassis roll local drift ",d)
	safe=safe and d<.002
	body.free()
	quit(0 if safe else 1)
