extends SceneTree
## Compare with the original neighborhood scan and per-vertex terrain samples.
## CPU sampler timing is not rendered FPS, Android performance or GPU timing.
const AREA = preload("res://game/yozgand/yozgand_real.tscn")
var failed := 0
var comparisons := 0

func _initialize()->void: run.call_deferred()

func same(ok:bool,label:String)->void:
	comparisons+=1
	if not ok:
		failed+=1
		if failed<15:printerr("ROUTE_LOSSLESS_FAIL ",label)

func reference(route:Node3D,p:Vector2)->Vector3:
	var k:=Vector2i(floori(p.x/100.),floori(p.y/100.))
	var best:=INF
	var out:=Vector3(INF,INF,INF)
	for j in range(k.y-1,k.y+2):
		for i in range(k.x-1,k.x+2):
			for q in route.segments.get(Vector2i(i,j),[]):
				var f:Vector3=route.frames[q];var g:Vector3=route.frames[q+1]
				var a:=Vector2(f.x,f.z);var b:=Vector2(g.x,g.z);var d:=b-a
				var t:=clampf((p-a).dot(d)/d.length_squared(),0.,1.)
				var ds:=p.distance_squared_to(a+d*t)
				if ds<best:
					best=ds
					out=Vector3(lerpf(route.station[q],route.station[q+1],t),lerpf(f.y,g.y,t),sqrt(ds))
	return out

func query_batch(route:Node3D,all:PackedVector2Array,previous:bool)->int:
	var consumed:=0.
	var start:=Time.get_ticks_usec()
	for p in all:
		var answer:Vector3=reference(route,p) if previous else route.nearest(p)
		if answer.is_finite():consumed+=answer.y
	assert(is_finite(consumed))
	return Time.get_ticks_usec()-start

func run()->void:
	var w:=AREA.instantiate() as Node3D
	root.add_child(w)
	var route:Node3D=w.corridor
	if not is_instance_valid(route) or not w.build_ok:quit(2);return
	var inputs:=PackedVector2Array()
	for frame:Vector3 in route.frames:
		for offset:float in [-173.,-99.99,-38.8,-3.5,0.,3.5,38.8,99.99,173.]:
			inputs.append(Vector2(frame.x+offset, frame.z-0.618*offset))
	for bin:Vector2i in route.segments:
		for d:Vector2 in [Vector2(-.0001,0),Vector2.ZERO,Vector2(.0001,.0001),Vector2(99.9999,99.9999),Vector2(100.0001,100.0001)]:
			inputs.append(Vector2(bin)*100.+d)
	# Out-of-scope positions preserve the INF sentinel and don't grow the cache.
	for p:Vector2 in [Vector2(-15000,-18000),Vector2(15000,18000),Vector2(-0.000001,-0.000001),Vector2.ZERO]:
		inputs.append(p)
	for p in inputs:
		same(reference(route,p)==route.nearest(p),"query "+str(p))
	var checked_tiles:={}
	for ratio:float in [.17,.31,.54,.71,.92,1.]:
		var point:Vector3=route.point_at(route.length_m*ratio)
		w.set_visit_focus(point)
		for key:Vector2i in route.fields:
			if checked_tiles.has(key):continue
			checked_tiles[key]=true
			var node:MeshInstance3D=route.fields[key]
			var arrays:Array=node.mesh.surface_get_arrays(0)
			var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var rebuilt:=(node.mesh as ArrayMesh).duplicate() as ArrayMesh
			rebuilt.clear_surfaces()
			var expected_n:=PackedVector3Array()
			var expected_v:=PackedVector3Array()
			for iz in 17:
				for ix in 17:
					var x:=key.x*16+ix;var z:=key.y*16+iz
					expected_v.append(Vector3(x*15.,route._cached_grid(x,z),z*15.))
					expected_n.append(Vector3(route._cached_grid(x-1,z)-route._cached_grid(x+1,z),30.,route._cached_grid(x,z-1)-route._cached_grid(x,z+1)).normalized())
					same(uv[iz*17+ix]==Vector2(x*15.,z*15.),"material world UV")
			arrays[Mesh.ARRAY_VERTEX]=expected_v
			arrays[Mesh.ARRAY_NORMAL]=expected_n
			rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var expected:=rebuilt.surface_get_arrays(0)
			same(verts==expected[Mesh.ARRAY_VERTEX],"terrain vertices "+str(key))
			same(normals==expected[Mesh.ARRAY_NORMAL],"terrain normals "+str(key))
	await physics_frame
	var old:Array[int]=[];var current:Array[int]=[]
	for k in 5:
		if k%2==0:
			old.append(query_batch(route,inputs,true));current.append(query_batch(route,inputs,false))
		else:
			current.append(query_batch(route,inputs,false));old.append(query_batch(route,inputs,true))
	old.sort();current.sort()
	print("PANJ_ROUTE_LOSSLESS ",comparisons-failed,"/",comparisons," queries=",inputs.size()," tiles=",checked_tiles.size()," old_median_us=",old[2]," new_median_us=",current[2]," grid_lookups_per_tile=1445->361")
	quit(1 if failed else 0)
