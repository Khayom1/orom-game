extends SceneTree
## Deterministic renderer-bin, shadow and two-player-view contract on the
## actual authored grove model, camera math and GPU instance pools.
const Grove = preload("res://game/chashmasor_grove.gd")
var checks:=0
var failures:=0
var cameras:Array[Camera3D]=[]

func _initialize()->void:_run.call_deferred()

func verify(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func _sources()->Array[Camera3D]:return cameras

func _run()->void:
	var grove:=Grove.new()
	root.add_child(grove)
	var main:=Camera3D.new()
	root.add_child(main)
	main.far=245.0
	main.fov=74.0
	var phone_view:=SubViewport.new()
	phone_view.size=Vector2i(640,360)
	root.add_child(phone_view)
	var phone:=Camera3D.new()
	phone.fov=62.0
	phone.far=200.0
	phone_view.add_child(phone)
	var poses:Array[Transform3D]=[]
	for x in range(-4,5):
		for z in 5:
			poses.append(Transform3D(Basis(Vector3.UP,float(x*5+z)*.293),Vector3(x*7.4,0.,z*12.0)))
	grove.position=Vector3(280,92,1530)
	grove.configure(poses,_sources)
	var stats:=grove.diagnostics()
	verify("no active cameras submits nothing",stats.total_culled==45 and stats.color_batches==0 and stats.shadow_count==0)
	var original:=_positions(grove)
	cameras=[main]
	_pose(main,Vector3(280,94.2,1525),Vector3(280,95.0,1548))
	grove.update_from_cameras(0.0,true)
	stats=grove.diagnostics()
	var sizes:=(stats.lod_triangle_count as Array)
	verify("native meshes use a richer immediate model and aggressively reduced far",sizes[0]<=480 and sizes[1]<=480 and sizes[2]<172 and grove._geometry.high.surface_get_array_index_len(0)/3>35000,sizes)
	verify("near field is visible in all three distance buckets",min(stats.lod_counts[0],stats.lod_counts[1],stats.lod_counts[2])>0,stats.lod_counts)
	verify("45 authored instances are exclusive and stable across batches",_exclusive(grove,45),stats.lod_counts)
	verify("main camera close tree quality",stats.membership[20]==0)
	verify("shadows are only local compact low geometry",stats.shadow_count>0 and stats.shadow_count<18 and stats.shadow_resource_triangles<7200)
	var uploads:int=stats.uploads
	for j in 36:grove.update_from_cameras(.032)
	verify("stationary views do not upload unchanged transforms",grove.diagnostics().uploads==uploads)
	_pose(main,Vector3(280,94.2,1525),Vector3(280,95.0,1510))
	grove.update_from_cameras(.001)
	verify("a camera turn reclassifies bins with unchanged eye",grove.diagnostics().total_culled>=44)
	_pose(phone,Vector3(280,95.35,1549),Vector3(280,95.35,1567))
	cameras=[main,phone]
	grove.update_from_cameras(.001)
	stats=grove.diagnostics()
	verify("phone uses own projection and gains close leaves with main facing away",stats.camera_count==2 and stats.membership[22]==0 and stats.color_resource_triangles>0)
	verify("dual-camera union submits no duplicate tree",_exclusive(grove,45))
	cameras=[main]
	_pose(main,Vector3(280,193,1566.5),Vector3(280,92,1552),Vector3.FORWARD)
	grove.update_from_cameras(.001)
	stats=grove.diagnostics()
	verify("aerial view keeps silhouette but no close branches or mobile shadow batches",stats.lod_counts[0]==0 and stats.lod_counts[1]==0 and stats.lod_counts[2]>=34 and stats.shadow_count==0,stats.lod_counts)
	verify("all-far authored resource submission is below 14 per cent of legacy fixed trees",stats.color_resource_triangles<10294,stats.color_resource_triangles)
	_pose(main,Vector3(725,260,1660),Vector3(280,92,1530))
	grove.update_from_cameras(.001)
	stats=grove.diagnostics()
	verify("out of range stops every tree draw",stats.total_culled==45 and stats.shadow_count==0)
	verify("all render tests preserve surveyed root transforms",original==_positions(grove))
	print("CHASHMASOR_GROVE %d/%d pass"%[checks-failures,checks])
	quit(1 if failures else 0)

func _pose(camera:Camera3D,eye:Vector3,target:Vector3,up:=Vector3.UP)->void:
	camera.global_position=eye
	camera.look_at(target,up)

func _positions(grove:Node3D)->Array[Transform3D]:
	var indexed:Array[Transform3D]=[]
	indexed.assign(grove._poses)
	return indexed

func _exclusive(grove:Node3D,count:int)->bool:
	var seen:={}
	for lod in 3:
		for id in grove._members[lod]:
			if seen.has(id) or id<0 or id>=count:return false
			var index:int=grove._members[lod].find(id)
			if DisplayServer.get_name()!="headless":
				var render:Transform3D=grove._buckets[lod].multimesh.get_instance_transform(index)
				if not render.is_equal_approx(grove._poses[id]):return false
			seen[id]=1
	return seen.size()+grove.diagnostics().total_culled==count

