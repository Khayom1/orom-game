extends SceneTree
## Original meshes and native Skeleton3D/Skin acceptance; no gameplay spawn,
## GPU readback, external assets, renderer or physics actor in this fixture.
const Rig = preload("res://game/fauna_art/cattle_rig.gd")
const Profiles = preload("res://game/fauna_art/cattle_profiles.gd")
const SIDE:=Vector2i(40,36)
var count:=0
var failed:=0
var summary: Array[Dictionary] = []
var masks := {}
var stamp := ""

func _initialize() -> void: _run.call_deferred()

func check(name: String, ok: bool, detail: Variant="") -> void:
	count+=1
	if not ok: failed+=1
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))

func validate_mesh(rig: Node3D, near: bool) -> Dictionary:
	rig.set_lod(near)
	var geometry: ArrayMesh = rig.model.mesh
	var arrays := geometry.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var stable := weights.size()==points.size()*4 and bones.size()==weights.size() and normals.size()==points.size()
	var fully_weighted := stable
	var blends := 0
	for i in points.size():
		var total := 0.0
		var used := 0
		for k in 4:
			var w := weights[i*4+k]
			var bone := bones[i*4+k]
			total+=w
			if w>.001: used+=1
			fully_weighted=fully_weighted and is_finite(w) and w>=0.0 and bone>=0 and bone<Profiles.NAMES.size()
		fully_weighted=fully_weighted and absf(total-1.0)<.0001 and points[i].is_finite() and normals[i].is_finite() and absf(normals[i].length_squared()-1)<.02
		if used>1: blends+=1
	var limit := (4500 if rig.cohort==&"adult" else 3000) if near else (1100 if rig.cohort==&"adult" else 800)
	var tris := idx.size()/3
	check(rig.morph_id+" LOD "+str(0 if near else 1)+" geometry / weights",
		geometry.get_surface_count()==1 and tris>150 and tris<=limit and fully_weighted and blends>40 and colors.size()==points.size(),
		[tris,points.size(),blends,geometry.get_aabb().size])
	return {"mesh":geometry,"points":points,"triangles":tris,"indices":idx,"blends":blends,"aabb":geometry.get_aabb()}

func edge(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b-a).cross(c-a)

func silhouette(a: Dictionary, front: bool) -> PackedByteArray:
	var bounds: AABB = a.aabb
	var minimum := Vector2(bounds.position.x if front else bounds.position.z,bounds.position.y)
	var size := Vector2(bounds.size.x if front else bounds.size.z,bounds.size.y)
	var screen:=PackedVector2Array()
	for p: Vector3 in a.points:
		screen.append((Vector2(p.x if front else p.z,p.y)-minimum)/size*Vector2(SIDE-Vector2i(2,2))+Vector2.ONE)
	var output:=PackedByteArray()
	output.resize(SIDE.x*SIDE.y)
	var ids: PackedInt32Array=a.indices
	for i in range(0,ids.size(),3):
		var p := screen[ids[i]]
		var q := screen[ids[i+1]]
		var r := screen[ids[i+2]]
		var signed := edge(p,q,r)
		if absf(signed)<.00001: continue
		var bottom := Vector2i(clampi(floori(minf(p.x,minf(q.x,r.x))),0,SIDE.x-1),clampi(floori(minf(p.y,minf(q.y,r.y))),0,SIDE.y-1))
		var top := Vector2i(clampi(ceili(maxf(p.x,maxf(q.x,r.x))),0,SIDE.x-1),clampi(ceili(maxf(p.y,maxf(q.y,r.y))),0,SIDE.y-1))
		for y in range(bottom.y,top.y+1):
			for x in range(bottom.x,top.x+1):
				var at := Vector2(x+.5,y+.5)
				if edge(p,q,at)*signed>=0 and edge(q,r,at)*signed>=0 and edge(r,p,at)*signed>=0:
					output[y*SIDE.x+x]=1
	return output

func different(a: PackedByteArray, b: PackedByteArray) -> int:
	var difference:=0
	for i in a.size():
		if a[i]!=b[i]:difference+=1
	return difference

func paint_projection(id: String, mask: PackedByteArray, row: int, col: int) -> void:
	var x0 := 10+col*175
	var y0 := 20+row*158
	for y in SIDE.y:
		for x in SIDE.x:
			if mask[y*SIDE.x+x]>0:
				stamp+="<rect x='%d' y='%d' width='3' height='3' fill='#473a31' />"%[x0+x*3,y0+(SIDE.y-1-y)*3]
	stamp+="<text x='%d' y='%d' font-family='sans-serif' font-size='11'>%s</text>"%[x0,y0+123,id]

func bind_delta(rig: Node3D, data: Dictionary) -> Dictionary:
	var native := rig.skeleton as Skeleton3D
	var surface := (data.mesh as ArrayMesh).surface_get_arrays(0)
	var vertices: PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array=surface[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=surface[Mesh.ARRAY_WEIGHTS]
	var palette: Array[Transform3D]=[]
	for id in native.get_bone_count():
		palette.append(native.get_bone_global_pose(id)*rig.model.skin.get_bind_pose(id))
	var altered:=0
	var maximum:=0.0
	for i in vertices.size():
		var v := vertices[i]
		var skinned:=Vector3.ZERO
		for j in 4: skinned+=(palette[bones[i*4+j]]*v)*weights[i*4+j]
		var distance := skinned.distance_to(v)
		if distance>.015:altered+=1
		maximum=maxf(maximum,distance)
	return {"altered":altered,"max_delta_m":maximum}

func sample_one(age: StringName, variant: int, ordinal: int) -> void:
	var cow:=Rig.new()
	root.add_child(cow)
	var setup_ok := cow.configure(age,variant,true)
	check(String(age)+" "+str(variant)+" visual rig configured",setup_ok)
	if not setup_ok: return
	await process_frame
	var near := validate_mesh(cow,true)
	var native: Skeleton3D = cow.skeleton
	var authored: Array[Vector3] = Profiles.landmarks(Profiles.get_profile(age,variant))
	var bind_ok := cow.model.skin.get_bind_count()==27 and native.get_bone_count()==27 and cow.model.get_skin_reference()!=null
	for i in authored.size():
		bind_ok=bind_ok and cow.model.skin.get_bind_pose(i).origin.distance_to(-authored[i])<.00001
		bind_ok=bind_ok and native.get_bone_rest(i).origin.is_finite()
	check(cow.morph_id+" real registered skin and coherent bone binds",bind_ok)
	var foot: Array[Vector3] = cow.hoof_tips()
	var rest := bind_delta(cow,near)
	check(cow.morph_id+" identity skin and four low rest anchors",
		foot.size()==4 and foot.all(func(v): return absf(v.y-.003)<.002) and float(rest.max_delta_m)<.0003,rest)
	var position := native.get_bone_global_pose(4).origin
	var ok := cow.apply_rotations({"neck":Quaternion(Vector3.RIGHT,-.43),"head":Quaternion(Vector3.UP,.24),
		"fl_carpus":Quaternion(Vector3.RIGHT,.63),"rr_hock":Quaternion(Vector3.RIGHT,-.33),
		"ear_l":Quaternion(Vector3.FORWARD,.48),"tail_mid":Quaternion(Vector3.FORWARD,-.39)})
	native.force_update_all_bone_transforms()
	var transformed := bind_delta(cow,near)
	var current: Array[Vector3] = cow.hoof_tips()
	check(cow.morph_id+" independent neck/hoof deformation from native poses",
		ok and position.distance_to(native.get_bone_global_pose(4).origin)>.06 and current[0].distance_to(foot[0])>.11
		and current[1].distance_to(foot[1])<.001 and current[3].distance_to(foot[3])>.045
		and transformed.altered>130 and transformed.max_delta_m>.11,[current[0].distance_to(foot[0]),current[3].distance_to(foot[3]),transformed])
	var held := native.get_bone_pose_rotation(3)
	check(cow.morph_id+" rejects unknown pose atomically",
		not cow.apply_rotations({"neck":Quaternion.IDENTITY,"made_up":Quaternion.IDENTITY}) and native.get_bone_pose_rotation(3)==held)
	var far := validate_mesh(cow,false)
	var near_box: AABB=near.aabb
	var far_box: AABB=far.aabb
	var close_bounds := absf(near_box.position.y-far_box.position.y)<.011 and absf(near_box.end.y-far_box.end.y)<.094
	check(cow.morph_id+" far LOD retains contact height and running pose",
		far.triangles<near.triangles*.48 and close_bounds and native.get_bone_pose_rotation(3)==held and cow.model.cast_shadow==0)
	var companion:=Rig.new()
	root.add_child(companion)
	var other_ok:=companion.configure(age,variant,true)
	check(cow.morph_id+" cache reuses meshes but not skeletons",
		other_ok and companion.model.mesh==near.mesh and companion.skeleton!=native and companion.skeleton.get_bone_pose_rotation(3)==Quaternion.IDENTITY)
	var side := silhouette(near,false)
	var front := silhouette(near,true)
	var low_side := silhouette(far,false)
	var low_front := silhouette(far,true)
	masks[cow.morph_id]={"age":age,"side":side,"front":front}
	check(cow.morph_id+" normalized far silhouettes retain volume",
		different(side,low_side)<290 and different(front,low_front)<370,
		[different(side,low_side),different(front,low_front)])
	summary.append({"id":cow.morph_id,"age":String(age),"rest_aabb_m":str(near_box.size),"near_tris":near.triangles,
		"far_tris":far.triangles,"weighted_vertices":near.blends,"max_posed_displacement_m":transformed.max_delta_m})
	paint_projection(cow.morph_id+" profile",side,ordinal/4,ordinal%4)
	paint_projection(cow.morph_id+" front",front,ordinal/4+2,ordinal%4)
	companion.queue_free();cow.queue_free()
	await process_frame

func _run() -> void:
	var invalid:=Rig.new()
	root.add_child(invalid)
	check("Invalid age and out-of-range variant never create art",
		not invalid.configure(&"any",0) and not invalid.configure(&"calf",4) and invalid.get_child_count()==0)
	invalid.queue_free()
	for age in [&"adult",&"calf"]:
		for slot in 4:
			await sample_one(age,slot,4*(1 if age==&"calf" else 0)+slot)
	var names := masks.keys()
	for i in names.size():
		for j in range(i+1,names.size()):
			var a: Dictionary=masks[names[i]]
			var b: Dictionary=masks[names[j]]
			if a.age!=b.age: continue
			var shape := different(a.side,b.side)+different(a.front,b.front)
			check(str(a.age)+" distinct normalized silhouettes: "+names[i]+" / "+names[j],shape>=18,shape)
	check("No actor bodies, animation processing, saves or audio in visual unit",get_nodes_in_group("orom_cattle_actor").is_empty())
	var result := {"passed":failed==0,"checks":count,"failures":failed,"profiles":summary,
		"scope":"Native Skeleton3D pose and bind reconstruction; CPU orthographic silhouette projections, not screenshots or a gameplay herd."}
	var packet:=FileAccess.open("res://build/cattle-art.json",FileAccess.WRITE)
	if packet!=null:
		packet.store_string(JSON.stringify(result,"  "));packet.close()
	var drawing:=FileAccess.open("res://build/cattle-silhouettes.svg",FileAccess.WRITE)
	if drawing!=null:
		drawing.store_string("<svg xmlns='http://www.w3.org/2000/svg' width='710' height='650'><rect width='710' height='650' fill='#f8f4eb' />"+stamp+"</svg>")
		drawing.close()
	print("CATTLE_ART ",count-failed,"/",count)
	quit(0 if failed==0 else 1)
