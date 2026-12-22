extends SceneTree
## Verify the shipped scene, native presentation nodes, and physical ground.
## Optional argument: exact pre-change corridor_landscape.gd for cold A/B.
const World = preload("res://game/yozgand/yozgand_real.tscn")
var bad:=0
var n:=0
func _initialize()->void:run.call_deferred()
func test(v:bool,label:String)->void:
	n+=1
	if not v:bad+=1;printerr("VIEW_STREAM_FAIL ",label)
func tick(count:int)->void:
	for _k in count:await process_frame
func pause(s:float)->void:await create_timer(s,true,false,true).timeout
func cape(layer:Node3D)->Dictionary:
	var hash_p:= {}
	for chunk:Node3D in layer.get_children():
		var node:=chunk.get_node_or_null("Far") as MultiMeshInstance3D
		if node==null:continue
		hash_p[chunk.name]=[node.get_instance_id(),node.multimesh.instance_count,hash(node.multimesh.buffer)]
	return hash_p
func audit_layer(layer:Node3D)->void:
	for chunk:Node3D in layer.get_children():
		var far:=chunk.get_node_or_null("Far") as MultiMeshInstance3D
		if far==null:continue
		var near:=chunk.get_node_or_null("Near") as MultiMeshInstance3D
		test(far.multimesh.instance_count>0,"every mounted canopy has real native instances")
		if near==null:
			test(far.visibility_range_begin==0. and far.visibility_range_end>=365.,"coarse-only canopy has no near-range gap")
		else:
			test(near.multimesh.instance_count==far.multimesh.instance_count and near.multimesh.buffer==far.multimesh.buffer and far.visibility_range_begin==near.visibility_range_end,"native high/coarse instance identity and seamless handoff")
func floor_at(world:Node3D,p:Vector3)->Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*20.,p-Vector3.UP*30.))
func camera_at(view:Camera3D,p:Vector3,q:Vector3)->void:
	view.position=p+Vector3.UP*2.5
	view.look_at(Vector3(q.x,p.y+2.5,q.z))
func capture(label:String)->void:
	var out:=OS.get_environment("OROM_CORRIDOR_CAPTURE")
	if out.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	test(image!=null and image.get_width()>100 and image.save_png(out.path_join(label+".png"))==OK,"rendered proof image "+label)
func run()->void:
	var world:=World.instantiate() as Node3D
	root.add_child(world)
	var cam:=Camera3D.new();cam.far=5200.;cam.fov=65.;root.add_child(cam);cam.current=true
	root.size=Vector2i(1280,720)
	var route:Node3D=world.corridor
	var context:Node3D=world.route_context
	var layer:Node3D=context.landscape
	test(world.build_ok and route.length_m>7190. and route.length_m<7206.,"real source route over seven km")
	test(world.visual_valley.get_child_count()>0,"unchanged always-present visual horizon")
	var stock_path:=""
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():stock_path=args[0]
	var old_script:=load(stock_path) as Script if not stock_path.is_empty() else null
	for station:float in [2138.,4282.,5498.]:
		var pt:Vector3=route.point_at(station)
		var forward:Vector3=route.point_at(station+18.)
		var reverse:Vector3=route.point_at(station-18.)
		camera_at(cam,pt,forward)
		world.set_visit_focus(pt)
		await physics_frame
		await physics_frame
		await tick(20)
		var floor_before:=floor_at(world,pt)
		test(not floor_before.is_empty() and absf(floor_before.position.y-pt.y)<.35,"route physics support after streaming move")
		var coarse:=cape(layer)
		var context_ids:Dictionary=context.active.duplicate()
		var roads:Dictionary=route.roads.duplicate();var fields:Dictionary=route.fields.duplicate()
		var cold:Dictionary=layer.usage()
		await capture(str(roundi(station))+"-forward")
		print("VIEW_STREAM_COLD station=",station," stats=",cold," highway=",route.highway_stations)
		if old_script!=null:
			var stock:Node3D=old_script.new()
			world.add_child(stock)
			stock.setup(route);stock.update_focus(pt)
			var base:Dictionary=stock.usage()
			print("VIEW_STREAM_STOCK station=",station," stats=",base)
			test(cold.live_batches<=base.live_batches and cold.near_triangle_capacity<=base.upper_bound_simultaneous_triangles_before_frustum,"resident mesh count no larger than exact stock A/B")
			stock.queue_free()
		test(coarse.size()>0 and cold.near_triangle_capacity>0 and cold.fallback_canopy_instances>0,"has substantive forward detail and all-around fallback")
		test(cold.max_near_builds_per_process_frame<=4,"construction limited to four near batches each frame")
		audit_layer(layer)
		var started:=Time.get_ticks_msec()
		var before_turn_clock:float=layer._grace_clock
		camera_at(cam,pt,reverse)
		await pause(.32)
		var turning:Dictionary=layer.usage()
		await capture(str(roundi(station))+"-reverse")
		print("VIEW_STREAM_TURN station=",station," stats=",turning," elapsed_ms=",Time.get_ticks_msec()-started)
		test(turning.detail_built>cold.detail_built or not layer._want.is_empty(),"rapid view reversal resolves eligible detail work")
		test(layer._asked.is_empty(),"reverse jobs drain without character movement")
		test(cape(layer)==coarse,"camera turn doesn't invalidate any coarse canopy mesh or transforms")
		var floor_after:=floor_at(world,pt)
		test(floor_after.get("rid",RID())==floor_before.get("rid",RID()) and floor_after.position.is_equal_approx(floor_before.position),"same exact physics support, no collision replacement on rotation")
		test(roads==route.roads and fields==route.fields and context_ids==context.active,"road, terrain and collidable exterior retain exact nodes")
		while layer._grace_clock<before_turn_clock+.60:await process_frame
		camera_at(cam,pt,forward)
		await pause(.18)
		var grace:Dictionary=layer.usage()
		test(grace.detail_built==turning.detail_built,"sub-second return reuses cached original direction")
		audit_layer(layer)
		# Same position with an unsupported camera mode exercises safe fallback.
		cam.name="PhoneFocus"
		await pause(.35)
		var omni:Dictionary=layer.usage()
		test(layer._view==Vector4.ZERO and omni.live_batches>=cold.live_batches,"in-game phone focus camera uses all-direction stock detail selection")
		test(cape(layer)==coarse,"fallback leaves all far canopy identities intact")
		cam.name="CorridorGameplayCamera"
		# The grace advances only outward displayed frames, not stalled wall time.
		var settled_at:float=layer._grace_clock+1.0
		while layer._grace_clock<settled_at:await process_frame
		var stable:Dictionary=layer.usage()
		print("VIEW_STREAM_SETTLED station=",station," stats=",stable)
		test(stable.detail_discarded>0 and stable.live_batches<=omni.live_batches,"expired details release from bounded residency after settled direction")
		audit_layer(layer)
	# Approach the Panj arrival using the actual route focus, including support.
	var end:Vector3=route.point_at(route.length_m-32.)
	camera_at(cam,end,route.point_at(route.length_m-20.))
	world.set_visit_focus(end)
	await physics_frame
	await physics_frame
	test(not floor_at(world,end).is_empty() and world.visual_valley.get_child_count()>0,"Panj arrival retains ground and horizon")
	print("CORRIDOR_VIEW_STREAM ",n-bad,"/",n)
	world.queue_free();cam.queue_free()
	await tick(15)
	quit(1 if bad else 0)
