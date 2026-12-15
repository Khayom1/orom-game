extends SceneTree
## Read-only spatial survey requested by LEAD-TERRAIN-015. Use the production
## worker and finalizer, not a finer substitute mesh or analytic ray oracle.
const Stream=preload("res://game/world_stream.gd")
const Rural=preload("res://game/rural_layout.gd")
const OFFSETS:=[-6.0,-4.0,-3.0,-2.5,-2.1,-1.9,-1.8,-1.7,-1.65,-1.6,-1.5,-1.3,-1.0,-.5,0.0,.5,1.0,1.3,1.5,1.6,1.65,1.7,1.8,1.9,2.1,2.5,3.0,4.0,6.0]
const SOURCE_FILES:=["game/world_stream.gd","game/rural_layout.gd","game/shore.gd","qa/terrain_quality_bank_sections.gd"]
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var mesh_receipts:Array[Dictionary]=[]
var world:Node3D
var stream:Node3D
var generated:Dictionary={}
var serial:=0
var worker:Thread
var started:=0

func _initialize()->void:run.call_deferred()

func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func v3(at:Vector3)->Array:return [at.x,at.y,at.z]

func source_hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCE_FILES:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func nearest(at:Vector2)->Dictionary:
	var result:Dictionary={};var best:=INF
	for index in Rural.STREAM.size()-1:
		var a:Vector3=Rural.STREAM[index];var b:Vector3=Rural.STREAM[index+1]
		var hit:=Rural._segment(at,a,b)
		if hit.x>=best:continue
		best=hit.x
		result={"center":a.lerp(b,hit.y),"direction":Vector2(b.x-a.x,b.z-a.z).normalized(),"segment":index,"segment_t":hit.y}
	return result

func definitions()->Array[Dictionary]:
	var result:Array[Dictionary]=[
		{"id":"straight-creek","at":Vector2(420,1472.5)},
		{"id":"upper-curve","at":Vector2(385,1325)},
		{"id":"lower-curve","at":Vector2(190,270)},
		{"id":"goat-drinking-approach","at":Vector2(395.7,1362)},
		{"id":"mouth-upstream","at":Vector2(249,26)},
		{"id":"mouth-lake-join","at":Vector2(240.3,6)}]
	for bridge:Dictionary in Rural.BRIDGES:result.append({"id":"bridge-"+str(bridge.id),"at":Vector2(bridge.center.x,bridge.center.z)})
	for row:Dictionary in result:
		var sample:=nearest(row.at)
		row.merge(sample)
		# At a true bend use the bisector only to choose the survey section;
		# every sample independently queries actual nearest-stream authority.
		var i:=int(row.segment);var t:=float(row.segment_t)
		var neighbor:=-1
		if t<.00001 and i>0:neighbor=i-1
		elif t>.99999 and i+2<Rural.STREAM.size():neighbor=i+1
		if neighbor>=0:
			var a:Vector3=Rural.STREAM[neighbor];var b:Vector3=Rural.STREAM[neighbor+1]
			var sum:Vector2=row.direction+Vector2(b.x-a.x,b.z-a.z).normalized()
			if sum.length_squared()>.0001:row.direction=sum.normalized()
	return result

func key(cell:Vector2i,lod:int)->String:return "%d:%d:%d"%[cell.x,cell.y,lod]

func build_actual(cell:Vector2i,lod:int,backdrop:=false)->Dictionary:
	var id:=key(cell,lod)
	if generated.has(id):return generated[id]
	serial+=1
	var request:={"cell":cell,"rect":Rural.BOUNDS if backdrop else stream._cell_rect(cell),"lod":lod,"physics":lod==0 and not backdrop,"visible":true,"backdrop":backdrop,"serial":serial,"height":Rural.height}
	worker=Thread.new()
	var error:=worker.start(Stream.MeshBuilder.build.bind(request),Thread.PRIORITY_LOW)
	if error!=OK:
		check("actual worker starts "+id,false,error);worker=null;return {}
	while worker.is_alive():await process_frame
	var data:Dictionary=worker.wait_to_finish();worker=null
	check("production worker returns its real off-main arrays "+id,not data.is_empty() and not bool(data.worker_main) and int(data.lod)==lod and bool(data.physics)==bool(request.physics))
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(var_to_bytes(data.arrays))
	mesh_receipts.append({"cell":[cell.x,cell.y],"lod":lod,"step_m":Stream.GRID_STEPS[lod],"backdrop":backdrop,"physics":data.physics,"origin":v3(data.origin),"vertices":data.vertices,"triangles":data.triangles,"estimated_array_bytes":data.bytes,"worker_ms":data.worker_ms,"arrays_sha256":digest.finish().hex_encode(),"heightmap":not data.heightmap.is_empty(),"collision_face_vertices":data.faces.size()})
	if lod==0:
		stream._desired[cell]={"lod":0,"physics":true,"visible":true}
		# Native resources are created by the actual production finalizer.
		stream._final=data.duplicate();stream._final.stage=0
		for stage in 3:stream._finalize_one_stage()
		check("production finalizer attaches actual near collision "+id,stream._cells.has(cell) and is_instance_valid(stream._cells[cell].body))
		if stream._cells.has(cell):
			var visual:MeshInstance3D=stream._cells[cell].visual
			var native_arrays:Array=visual.mesh.surface_get_arrays(0)
			check("native near mesh retains worker indices and vertices "+id,native_arrays[Mesh.ARRAY_VERTEX]==data.arrays[Mesh.ARRAY_VERTEX] and native_arrays[Mesh.ARRAY_INDEX]==data.arrays[Mesh.ARRAY_INDEX])
	generated[id]=data
	return data

func triangle_at(data:Dictionary,at:Vector2)->Dictionary:
	if data.is_empty():return {"found":false}
	var vertices:PackedVector3Array=data.arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=data.arrays[Mesh.ARRAY_INDEX]
	var origin:Vector3=data.origin
	var p:=at-Vector2(origin.x,origin.z)
	for index in range(0,indices.size(),3):
		var a:Vector3=vertices[indices[index]];var b:Vector3=vertices[indices[index+1]];var c:Vector3=vertices[indices[index+2]]
		# Ignore vertical render skirts: their projected area is zero.
		var den:=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
		if absf(den)<1e-8:continue
		if p.x<minf(a.x,minf(b.x,c.x))-.00001 or p.x>maxf(a.x,maxf(b.x,c.x))+.00001 or p.y<minf(a.z,minf(b.z,c.z))-.00001 or p.y>maxf(a.z,maxf(b.z,c.z))+.00001:continue
		var wa:=((b.z-c.z)*(p.x-c.x)+(c.x-b.x)*(p.y-c.z))/den
		var wb:=((c.z-a.z)*(p.x-c.x)+(a.x-c.x)*(p.y-c.z))/den
		var wc:=1.0-wa-wb
		if minf(wa,minf(wb,wc))<-.00001 or maxf(wa,maxf(wb,wc))>1.00001:continue
		return {"found":true,"y":wa*a.y+wb*b.y+wc*c.y+origin.y,"triangle":index/3,"indices":[indices[index],indices[index+1],indices[index+2]],"barycentric":[wa,wb,wc],"vertices":[v3(a+origin),v3(b+origin),v3(c+origin)]}
	return {"found":false}

func run()->void:
	started=Time.get_ticks_msec();Engine.max_fps=0
	var output:=""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):output=argument.trim_prefix("--output=")
	if output.is_empty() or FileAccess.file_exists(output):push_error("A fresh --output path is required");quit(2);return
	var before:=source_hashes()
	world=Node3D.new();root.add_child(world)
	stream=Stream.new();world.add_child(stream);stream.configure(null);stream.set_process(false)
	var stations:=definitions()
	var requests:Array[Dictionary]=[]
	for station:Dictionary in stations:
		var across:=Vector2(station.direction.y,-station.direction.x)
		var center:Vector3=station.center
		for offset:float in OFFSETS:
			var at:=Vector2(center.x,center.z)+across*offset
			var cell:Vector2i=stream.cell_for(Vector3(at.x,0,at.y))
			requests.append({"station":station.id,"center":v3(center),"direction":[station.direction.x,station.direction.y],"offset_m":offset,"at":at,"cell":cell,"section_segment":station.segment})
	stream.set_observers([stations[0].center])
	var cells:Array[Vector2i]=[]
	for row:Dictionary in requests:
		if row.cell not in cells:cells.append(row.cell)
	for cell:Vector2i in cells:
		for lod in [0,1,2]:await build_actual(cell,lod)
	var horizon:Dictionary=await build_actual(Vector2i(-1,-1),3,true)
	for frame in 3:await physics_frame;await process_frame
	var max_mesh_ray:=0.0;var max_analytic_ray:=0.0
	var wet_mesh_above_water:=0;var dry_bed_below_nominal:=0
	var complete:=true;var by_station:Dictionary={}
	for request:Dictionary in requests:
		var at:Vector2=request.at;var cell:Vector2i=request.cell
		var analytic:=Rural.height(at.x,at.y);var channel:=Rural.stream_sample(at.x,at.y)
		var water:=Rural.water_height(at.x,at.y);var wet:=is_finite(water)
		var near:Dictionary=triangle_at(generated.get(key(cell,0),{}),at)
		var middle:Dictionary=triangle_at(generated.get(key(cell,1),{}),at)
		var far:Dictionary=triangle_at(generated.get(key(cell,2),{}),at)
		var coarse:Dictionary=triangle_at(horizon,at)
		var ray_top:=maxf(analytic,channel.y)+100.0
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(at.x,ray_top,at.y),Vector3(at.x,minf(analytic,channel.y)-100.0,at.y),1)
		var hit:Dictionary=world.get_world_3d().direct_space_state.intersect_ray(ray)
		var observed:={"station":request.station,"center":request.center,"section_direction":request.direction,"section_offset_m":request.offset_m,"xz":[at.x,at.y],"cell":[cell.x,cell.y],"nearest_stream_distance_m":channel.x,"nominal_stream_water_y":channel.y,"authority_water_finite":wet,"authority_water_y":water if wet else null,"water_owner":"lake" if wet and at.y<=5 else ("stream" if wet else "none"),"analytic_height_y":analytic,"mesh_lod0":near,"mesh_lod1":middle,"mesh_lod2":far,"mesh_backdrop":coarse,"native_ray_hit":not hit.is_empty(),"analytic_bridge_deck_y":Rural.bridge_deck(at.x,at.y) if is_finite(Rural.bridge_deck(at.x,at.y)) else null}
		var valid:bool=near.get("found",false) and middle.get("found",false) and far.get("found",false) and coarse.get("found",false) and not hit.is_empty()
		complete=complete and valid
		if valid:
			var native_y:float=hit.position.y
			var mesh_ray:=absf(float(near.y)-native_y)
			var analytic_ray:=analytic-native_y
			max_mesh_ray=maxf(max_mesh_ray,mesh_ray);max_analytic_ray=maxf(max_analytic_ray,absf(analytic_ray))
			observed.merge({"native_ray_y":native_y,"native_ray_normal":v3(hit.normal),"native_collider_class":hit.collider.get_class(),"native_collider_name":str(hit.collider.name),"near_mesh_minus_ray_m":float(near.y)-native_y,"analytic_minus_ray_m":analytic_ray,"nominal_minus_native_bed_m":channel.y-native_y,"authority_signed_native_depth_m":water-native_y if wet else null,"authority_signed_analytic_depth_m":water-analytic if wet else null})
			if wet and native_y>water+.005:wet_mesh_above_water+=1
			if not wet and native_y<channel.y-.005:dry_bed_below_nominal+=1
		var name:String=request.station
		if not by_station.has(name):by_station[name]={"samples":0,"negative_bank":0,"positive_bank":0,"complete":true}
		by_station[name].samples+=1;by_station[name].complete=by_station[name].complete and valid
		if float(request.offset_m)<0:by_station[name].negative_bank+=1
		elif float(request.offset_m)>0:by_station[name].positive_bank+=1
		observations.append(observed)
	check("all representative sections and both banks observed",stations.size()==9 and observations.size()==stations.size()*OFFSETS.size() and by_station.values().all(func(row):return row.samples==OFFSETS.size() and row.negative_bank>0 and row.positive_bank>0 and row.complete),by_station)
	check("all actual near/mid/far/horizon triangles and native rays found",complete,observations.size())
	check("production terrain render triangles match native collision at original5mm bound",complete and max_mesh_ray<.005,{"maximum_abs_mesh_minus_ray_m":max_mesh_ray})
	check("near cells really use the native production heightmap path",stream._cells.values().any(func(row):return row.heightmap and row.physics),stream.diagnostics())
	check("shared source unchanged during read-only survey",before==source_hashes())
	var diagnostics:Dictionary=stream.diagnostics()
	stream.shutdown();world.queue_free()
	for frame in 3:await process_frame
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"sections":observations,"meshes":mesh_receipts,"source_hashes":before,"engine":Engine.get_version_info(),"diagnostics":diagnostics,"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"maximum_abs_mesh_minus_ray_m":max_mesh_ray,"maximum_abs_analytic_minus_ray_m":max_analytic_ray,"wet_authority_samples_with_terrain_above_water":wet_mesh_above_water,"dry_authority_samples_below_nominal_stream":dry_bed_below_nominal,"analytic_depth_is_physical_depth":false,"physical_edge_fixed":false,"physical_A35":false,"scope":"Actual production worker arrays at2/4/8m and full32m horizon; actual production native finalizer/heightmap or triangle collision. Nine fixed sections/both banks. No substitute fine mesh. Analytic error and signed water depths are observations without a completion threshold. Terrain-only world: bridge decks are analytic labels, actual bridge/actor/wade/swim/drink/motion gates remain separate. Nominal/authority waterY excludes rendered wave displacement; no pixel/art/FPS acceptance."}
	var file:=FileAccess.open(output,FileAccess.WRITE)
	if file==null:push_error("Cannot write native section evidence");quit(2);return
	file.store_string(JSON.stringify(report,"\t"));file.flush();file.close()
	print("OROM_TERRAIN_BANK_SECTIONS_"+("OK " if passed else "FAILED ")+str(checks.size()))
	quit(0 if passed else 1)
