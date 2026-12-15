extends SceneTree
## Native topology, curved-ground mismatch and real resource/collision proof.
const Stream=preload("res://game/world_stream.gd")
const Rural=preload("res://game/rural_layout.gd")
var checks:Array[Dictionary]=[]
var started:=0
func _initialize() -> void:
	started=Time.get_ticks_msec();run.call_deferred()
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func coverage_lines() -> Array:
	var lines:Array=[]
	for rect:Rect2 in Stream.MeshBuilder.parts(Rural.BOUNDS):
		var xs:=Stream.MeshBuilder.axis(rect.position.x,rect.end.x,32,Rural.BOUNDS.position.x)
		var zs:=Stream.MeshBuilder.axis(rect.position.y,rect.end.y,32,Rural.BOUNDS.position.y)
		for x in xs:
			if x<=rect.position.x+.001 or x>=rect.end.x-.001:continue
			if absf((x-Rural.BOUNDS.position.x)/64-roundf((x-Rural.BOUNDS.position.x)/64))>.0001:continue
			for i in zs.size()-1:lines.append([Vector2(x,zs[i]),Vector2(x,zs[i+1])])
		for z in zs:
			if z<=rect.position.y+.001 or z>=rect.end.y-.001:continue
			if absf((z-Rural.BOUNDS.position.y)/64-roundf((z-Rural.BOUNDS.position.y)/64))>.0001:continue
			for i in xs.size()-1:lines.append([Vector2(xs[i],z),Vector2(xs[i+1],z)])
	return lines
func run() -> void:
	Engine.max_fps=0
	var request:={"cell":Vector2i(-1,-1),"rect":Rural.BOUNDS,"lod":3,"physics":false,"visible":true,"backdrop":true,"serial":1,"height":Rural.height}
	var data:Dictionary=Stream.MeshBuilder.build(request)
	var arrays:Array=data.arrays
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var edges:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2]!=null else PackedVector2Array()
	var lines:=coverage_lines()
	var peak:=0.0
	var worst:Dictionary={}
	var sampling_local:=true
	for line:Array in lines:
		var a:Vector2=line[0];var b:Vector2=line[1]
		var ya:=Stream.MeshBuilder.height_at(Rural.height,a.x,a.y)
		var yb:=Stream.MeshBuilder.height_at(Rural.height,b.x,b.y)
		var midpoint:=a.lerp(b,.5)
		var side:=Vector2(.02,0) if a.x==b.x else Vector2(0,.02)
		var first:=Vector2i(((midpoint-side-Rural.BOUNDS.position)/64).floor())
		var second:=Vector2i(((midpoint+side-Rural.BOUNDS.position)/64).floor())
		var delta:=second-first
		sampling_local=sampling_local and delta in [Vector2i(1,0),Vector2i(0,1)] and first.x>=0 and first.y>=0 and second.x<24 and second.y<32
		for i in range(1,maxi(2,roundi(a.distance_to(b)/2))):
			var t:=float(i)/maxi(2,roundi(a.distance_to(b)/2))
			var at:=a.lerp(b,t)
			var coarse:=lerpf(ya,yb,t)
			var fine:=Stream.MeshBuilder.height_at(Rural.height,at.x,at.y)
			if coarse-fine>peak:peak=coarse-fine;worst={"position":at,"coarse_y":coarse,"fine_y":fine}
	check("actual curved district has coarse edges above fine terrain between shared vertices",peak>.05,{"maximum_gap_m":peak,"worst":worst,"edge_segments":lines.size()})
	check("render-only skirt depth covers the measured district boundary gap",peak<Stream.SKIRT_DEPTH-.5)
	check("every internal coverage-grid segment owns one native skirt quad",int(data.get("coverage_skirt_quads",0))==lines.size() and lines.size()>2000,{"expected":lines.size(),"actual":data.get("coverage_skirt_quads",0)})
	check("native mesh carries dedicated internal-edge shader coordinates",edges.size()==vertices.size() and edges.count(Vector2.ZERO)<edges.size())
	check("shader2cm coverage samples remain inside the immediate two neighbour cells",sampling_local)
	var skirts:=0;var positive:=0;var negative:=0
	var vertical:=true;var nondegenerate:=true
	if edges.size()==vertices.size():
		for i in range(0,indices.size(),3):
			var a:=indices[i];var b:=indices[i+1];var c:=indices[i+2]
			if edges[a]==Vector2.ZERO and edges[b]==Vector2.ZERO and edges[c]==Vector2.ZERO:continue
			var normal:Vector3=(vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])
			nondegenerate=nondegenerate and normal.length_squared()>.001
			vertical=vertical and absf(normal.y)<.001
			var sign:=normal.x if absf(normal.x)>absf(normal.z) else normal.z
			if sign>0:positive+=1
			else:negative+=1
			skirts+=1
	check("coverage skirts render from either side without degenerate or sloping walls",vertical and nondegenerate and skirts==lines.size()*4 and positive==negative,{"triangles":skirts,"positive":positive,"negative":negative})
	var lower_count:=0;var height_exact:=true;var axis_exact:=true;var internal:=true
	if edges.size()==vertices.size():
		for i in vertices.size():
			if edges[i]==Vector2.ZERO:continue
			var at:Vector3=vertices[i]+data.origin
			var y:=Stream.MeshBuilder.height_at(Rural.height,at.x,at.z)
			height_exact=height_exact and absf(at.y+Stream.SKIRT_DEPTH-y)<.001
			axis_exact=axis_exact and (edges[i]==Vector2.RIGHT or edges[i]==Vector2.DOWN)
			var horizontal:=Vector2(at.x,at.z)
			var across:float=at.x-Rural.BOUNDS.position.x if edges[i]==Vector2.RIGHT else at.z-Rural.BOUNDS.position.y
			var extent:float=Rural.BOUNDS.size.x if edges[i]==Vector2.RIGHT else Rural.BOUNDS.size.y
			internal=internal and across>.001 and across<extent-.001 and absf(across/64-roundf(across/64))<.0001 and not Rural.LEGACY_BOUNDS.grow(-.001).has_point(horizontal)
			lower_count+=1
	check("lower skirt vertices retain exact coarse-edge height and axis metadata",height_exact and axis_exact and lower_count>2000,lower_count)
	check("added walls stay on internal64m lines and outside resident legacy terrain",internal and lower_count>2000)
	check("whole-world horizon remains below12000 vertices and1MiB mesh-array memory",vertices.size()<12000 and int(data.bytes)<1024*1024,{"vertices":vertices.size(),"triangles":indices.size()/3,"array_bytes":data.bytes,"edge_attribute_bytes":edges.size()*8})
	check("horizon skirts contain no physics faces or heightmap",data.faces.is_empty() and data.heightmap.is_empty() and not data.physics)
	var near_request:={"cell":Vector2i(8,12),"rect":Rect2(-256,744,64,64),"lod":0,"physics":true,"visible":true,"backdrop":false,"serial":2,"height":Rural.height}
	var near:Dictionary=Stream.MeshBuilder.build(near_request)
	var heights:PackedFloat32Array=near.heightmap.data
	var same:bool=near.heightmap.width==33 and near.heightmap.depth==33 and near.heightmap.step==2
	for z in 33:
		for x in 33:same=same and absf(heights[z*33+x]*2-Stream.MeshBuilder.height_at(Rural.height,-256+x*2,744+z*2))<.0001
	check("near physical heightmap samples and dimensions stay unchanged",same)
	check("ordinary detail cells do not allocate internal HLOD edge data",near.arrays[Mesh.ARRAY_TEX_UV2]==null and int(near.get("coverage_skirt_quads",0))==0)
	var world:=Node3D.new();root.add_child(world)
	var stream:=Stream.new();world.add_child(stream);stream.configure(null);stream.set_process(false)
	stream.set_observers([Vector3(-250,34,760)])
	data.stage=0;stream._final=data
	for i in 3:stream._finalize_one_stage()
	check("actual native horizon finalization adds only one MeshInstance3D",stream._backdrop!=null and stream._backdrop.get_child_count()==1 and stream._backdrop.get_child(0) is MeshInstance3D)
	var visual:MeshInstance3D=stream._backdrop.get_child(0)
	var saved:WeakRef=weakref(visual.mesh)
	var native_arrays:=visual.mesh.surface_get_arrays(0)
	check("RenderingServer retains the real edge attribute buffer",native_arrays[Mesh.ARRAY_TEX_UV2]!=null and native_arrays[Mesh.ARRAY_TEX_UV2].size()==vertices.size())
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(-250,100,760),Vector3(-250,-100,760),1)
	check("render-only horizon creates no hidden collision wall",world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
	stream.shutdown();world.queue_free()
	for i in 3:await process_frame
	check("native horizon mesh retires after shutdown and SceneTree teardown",saved.get_ref()==null)
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/world-stream-seam.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"elapsed_seconds":(Time.get_ticks_msec()-started)/1000.0,"scope":"Native topology, actual district boundary mismatch, RenderingServer allocation and physics absence; actual renders separately validate appearance."},"\t"))
	print("OROM_WORLD_STREAM_SEAM_OK" if passed else "OROM_WORLD_STREAM_SEAM_FAILED")
	quit(0 if passed else 1)
