extends "res://qa/yozgand_world_physics_stress.gd"
## Stock Panj content. No camera/physics changes or tool actions needed.
## Setup places the logged start of each route; only normal movement follows.
const EXPECTED := 45
var old:=false
var town:Node3D
var furniture:StaticBody3D
var cores:=0
var probes:=0
var bark_overruns:=0
var misses:=0
var max_overrun:=-INF

func ray(a:Vector3,b:Vector3)->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()]))

func owner(hit:Dictionary)->Node:
	var body:=hit.get("collider") as StaticBody3D
	return body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as Node if is_instance_valid(body) else null

func inspect_tree(i:int,pose:Transform3D,verts:PackedVector3Array,index:PackedInt32Array)->void:
	# Exactly the first three segments of the live near-LOD bark surface,
	# not the hull input. This excludes roots and all decorative leaf cards.
	for height:float in [.24,.73,1.21,1.49]:
		var t:=height/5.32
		var axis:=Vector3(.15*sin(4.5*t)+.14*t*t,height,.05*cos(t*5.2)-.24*t*t)
		for j in 12:
			var xy:=Vector2.from_angle(TAU*float(j)/12.)*.49
			var outer:=axis+Vector3(xy.x,0.,xy.y)
			var skin:=INF
			for k in range(0,3*9*6,3):
				var cross_point:Variant=Geometry3D.segment_intersects_triangle(outer,axis,verts[index[k]],verts[index[k+1]],verts[index[k+2]])
				if cross_point is Vector3:skin=minf(skin,(pose*(cross_point as Vector3)).distance_to(pose*outer))
			if not is_finite(skin):continue
			probes+=1
			var edge:=town.to_global(pose*outer)
			var contact:=ray(edge,town.to_global(pose*axis))
			var node:=owner(contact)
			if not is_instance_valid(node) or node.get_parent()!=furniture or (not old and node.name!="BarkCore%02d"%i):
				misses+=1
				continue
			var overrun:=skin-edge.distance_to(contact.position)
			max_overrun=maxf(max_overrun,overrun)
			if overrun>.007:bark_overruns+=1

func bench_samples()->void:
	var back:=0;var empty:=0;var gaps:=0;var seats:=0
	for row:Array in [[275.6,1533.65,PI],[284.4,1533.65,PI],[285.9,1544.92,PI],[274.3,1549.08,0.0],[302.,1488.7,PI/2.]]:
		var f:=town.global_transform*Transform3D(Basis(Vector3.UP,row[2]),Vector3(float(row[0])-280.,0.,float(row[1])-1530.))
		if ray(f*Vector3(0,.636,-.35),f*Vector3(0,.636,-.14)).get("collider")==furniture:back+=1
		if ray(f*Vector3(0,.55,-.35),f*Vector3(0,.55,-.14)).is_empty():empty+=1
		if ray(f*Vector3(0,.691,-.35),f*Vector3(0,.691,-.14)).is_empty():gaps+=1
		var hit:=ray(f*Vector3(0,.85,.0),f*Vector3(0,.30,.0))
		if hit.get("collider")==furniture and absf((f.affine_inverse()*hit.position).y-.485)<.004:seats+=1
	print("PANJ_BENCH boards=",back," lower_empty=",empty," slat_gaps=",gaps," seats=",seats)
	check(back==5 and seats==5,"five unchanged usable bench seats and solid visible boards")
	check(empty==(0 if old else 5) and gaps==(0 if old else 5),"five authored lower air gaps and slat gaps agree with visible boards")

func go(at:Vector3,limit:=240,k:=.83)->bool:
	var controls:Control=game.session.visit_controls
	var grounded:=0
	for n in limit:
		var d:Vector3=(at-actor.global_position).slide(Vector3.UP)
		if d.length()<.095:
			controls.move_vector=Vector2.ZERO
			await ticks(5)
			return actor.is_on_floor() and grounded>0
		actor.yaw=atan2(-d.x,-d.z)
		controls.move_vector=Vector2.UP*clampf(d.length()*1.9,.20,k)
		await physics_frame
		grounded+=int(actor.is_on_floor())
	controls.move_vector=Vector2.ZERO
	print("PANJ_EGRESS_HOLD target=",town.to_local(at)," actual=",town.to_local(actor.global_position))
	return false

func stage(at:Vector3)->bool:
	var hit:=ray(at+Vector3.UP*.7,at-Vector3.UP*.6)
	if hit.is_empty():return false
	place(hit.position+Vector3.UP*.065)
	await ticks(28)
	return actor.is_on_floor()

func t16_walk()->void:
	var p:Vector3=town._tree_points[16].origin
	var frame:=town.global_transform*Transform3D(Basis.IDENTITY,p)
	if not check(await stage(frame*Vector3(-2.15,.0,.02)),"T16 approach from public western side"):return
	var controls:Control=game.session.visit_controls
	var dir:=town.global_basis.x
	var stops:=0
	actor.yaw=atan2(-dir.x,-dir.z)
	controls.move_vector=Vector2.UP*.75
	for i in 100:
		await physics_frame
		for hit in actor.get_slide_collision_count():
			var collision:=actor.get_slide_collision(hit)
			if collision.get_collider()==furniture and collision.get_normal().dot(dir)<-.5:
				stops+=1
				break
	controls.move_vector=Vector2.ZERO
	var limited:=frame.affine_inverse()*actor.global_position
	check(stops>5 and limited.x<-.18 and limited.x>-.64,"stock capsule stops on T16 instead of entering bark")
	var reverse:=await go(frame*Vector3(-2.2,0.,.0))
	var around:=await go(frame*Vector3(-2.2,0.,-1.8)) and await go(frame*Vector3(1.19,0.,-1.8)) and await go(frame*Vector3(1.19,0.,.7))
	print("PANJ_T16 location=",frame.origin," stop=",limited," contacts=",stops," reverse=",reverse," side_exit=",around)
	check(reverse and around,"a normal reverse and walking detour both retain a way out near the police and market")

func building_exits(panj:Node3D)->void:
	var police:Node3D=panj.art.public_reception
	var market:Node3D=panj.art.bazaar
	if not check(await stage(police.to_global(Vector3(.0,.0,8.45))),"reception ramp begins on public ground"):return
	var came_in:=await go(police.to_global(Vector3(0.,0.,1.6)),285)
	var came_out:=await go(police.to_global(Vector3(0.,0.,8.45)),285)
	check(came_in and came_out,"walk in and out of the actual reception through the same door")
	if not check(await stage(market.to_global(Vector3(.0,.0,8.7))),"market public start has physical ground"):return
	came_in=await go(market.to_global(Vector3(0.,0.,0.0)),330)
	came_out=await go(market.to_global(Vector3(0.,0.,8.7)),330)
	check(came_in and came_out,"walk down public market spine and back without hidden collision")

func run()->void:
	old=OS.get_cmdline_user_args().has("--baseline")
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	if not check(await mount_solo(),"stock Title→Solo"):quit(1);return
	var panj:Node3D=world.panj
	place(panj.approach_origin)
	for i in 300:
		if panj.built:break
		await ticks(1)
	await ticks(20)
	town=panj.get_node_or_null("PanjPublicRealm")
	if not check(is_instance_valid(town) and panj.built,"Panj stages real civic geometry"):quit(1);return
	furniture=town.get_node("FootwayFurniture")
	var actual_batch:=town.get_node("GroveRenderer/CrownNear") as MultiMeshInstance3D
	var arrays:=actual_batch.multimesh.mesh.surface_get_arrays(0)
	for col:Node in furniture.get_children():
		if str(col.name).begins_with("BarkCore"):
			cores+=1
	check(town._tree_points.size()==EXPECTED and cores==(0 if old else EXPECTED),"45 original placements; exactly one fitted hull per tree when enabled")
	for i in town._tree_points.size():
		inspect_tree(i,town._tree_points[i],arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_INDEX])
	print("PANJ_BARK comparison=",probes," outside=",bark_overruns," unavailable=",misses," max_overrun_m=",max_overrun)
	check(probes==EXPECTED*4*12 and misses==0,"all live near-mesh bark rays have continuous native physical cores")
	check(bark_overruns>0 if old else bark_overruns==0,"confirms old invisible square corners or new hull staying within visible bark")
	bench_samples()
	await t16_walk()
	await building_exits(panj)
	game.return_to_menu()
	await ticks(7)
	print("PANJ_BARK_EXITS_NATIVE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
