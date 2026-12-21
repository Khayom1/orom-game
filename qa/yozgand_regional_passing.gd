extends "res://qa/yozgand_world_physics_stress.gd"
## Hostile-road fixture: two naturally scheduled commuters meet head-on in
## their respective lanes. Only the observer's clock/location are staged.
const Day:=preload("res://game/yozgand/regional_traffic_day.gd")
func capture_pair(a:RefCounted,b:RefCounted,file:String)->void:
	game.session._set_clean_view(true)
	var view:SubViewport=game.session.viewport
	var cam:=Camera3D.new();cam.fov=52.;view.add_child(cam)
	var wa:Transform3D=a.body.global_transform
	var mid:Vector3=wa.origin.lerp(b.body.global_position,.45)
	cam.global_position=mid+wa.basis.x*9.3+wa.basis.z*5.8+Vector3.UP*1.9
	cam.look_at(mid+Vector3.UP*.86);cam.make_current()
	await process_frame;RenderingServer.force_draw(false);await process_frame;RenderingServer.force_draw(false)
	var photo:=view.get_texture().get_image()
	check(photo!=null and not photo.is_empty() and photo.save_png(file)==OK,"actual native Solo two-way traffic capture saved")
	print("REGIONAL_FRAME ",{"path":file,"pixels":str(photo.get_size()),"adapter":RenderingServer.get_video_adapter_name(),"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"vis_prims":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"scope":"stock district native desktop, arranged camera; not handset"})
	cam.queue_free()
func run()->void:
	var picture:=OS.get_environment("OROM_TRAFFIC_PNG")
	if not picture.is_empty():
		if not picture.is_absolute_path() or DisplayServer.get_name()=="headless":quit(2);return
		RenderingServer.set_render_loop_enabled(false)
	if not check(await mount_solo(),"stock Solo title/schedule mounted"):quit(1);return
	var mgr:Node=world.get_node("PanjMarketTaxi/RegionalRoadTraffic");await ticks(150)
	if not check(mgr.route.ready,"native commuter scheduler initialized"):quit(1);return
	var out:RefCounted=mgr.route.outbound;var back:RefCounted=mgr.route.inbound
	var is_trunk:bool=not "--narrow" in OS.get_cmdline_user_args()
	var low:=2000. if is_trunk else 155.;var high:=4900. if is_trunk else 440.
	var pair:Dictionary
	for minute in range(535,1475):
		var outgoing:Array=[];var incoming:Array=[]
		for row:Dictionary in Day.candidates(float(minute),mgr.route):
			var home_section:bool=row.station>low and row.station<high
			var town_section:bool=not is_trunk and row.station>6670. and row.station<7070.
			if row.direction==0 and (home_section or town_section):outgoing.append(row)
			elif row.direction==1:incoming.append(row)
		for a:Dictionary in outgoing:
			var ta:Transform3D=out.pose(a.station)
			for b:Dictionary in incoming:
				var tb:Transform3D=back.pose(b.station)
				var rel:=ta.affine_inverse()*tb.origin
				if rel.z< -35. and rel.z> -95. and absf(rel.x)<(6. if is_trunk else 27.):
					pair={"a":a,"b":b,"t":minute,"p":ta.origin.lerp(tb.origin,.5),"r":ta.basis.x};break
			if not pair.is_empty():break
		if not pair.is_empty():break
	if not check(not pair.is_empty(),"independent departures predict one approaching pair in this road class"):quit(1);return
	var ids:=[int(pair.a.id),int(pair.b.id)];var chord:Vector3=(back.point(pair.b.station)-out.point(pair.a.station)).normalized();var right:=Vector3(-chord.z,0.,chord.x).normalized()
	var point:Vector3=pair.p+right*14.
	var empty_minute:=-1
	for m in range(0,1440,2):
		var quiet:=true
		for time:float in [float(m),float(m)+2.]:
			for row:Dictionary in Day.candidates(time,mgr.route):
				var way:RefCounted=out if row.direction==0 else back
				if point.distance_to(way.point(row.station))<131.:quiet=false;break
			if not quiet:break
		if quiet:empty_minute=m;break
	if not check(empty_minute>=0,"native observer can stand here during a natural gap before sampled departures"):quit(1);return
	mgr.clock.elapsed=empty_minute-mgr.clock.START
	place(point+Vector3.UP*.1)
	actor.yaw=atan2(-right.x,-right.z);actor.pivot.rotation.y=actor.yaw
	await ticks(70);mgr.clock.elapsed=pair.t-mgr.clock.START
	for i in 200:
		await physics_frame
		if mgr.live.has(ids[0]) and mgr.live.has(ids[1]):break
	if not mgr.live.has(ids[0]) or not mgr.live.has(ids[1]):
		print("REGIONAL_PAIR_DIAG ",{"pair":str(pair),"viewer":str(actor.global_position),"live_ids":mgr.live.keys(),"clock":mgr._now,"seenA":mgr._visible(out.point(pair.a.station)),"seenB":mgr._visible(back.point(pair.b.station)),"spawns":mgr.materializations,"refusals":mgr.rejected_visibility,"distA":point.distance_to(out.point(pair.a.station)),"distB":point.distance_to(back.point(pair.b.station))})
	if not check(mgr.live.has(ids[0]) and mgr.live.has(ids[1]),"both scheduled cars were created naturally off camera"):quit(1);return
	var a:RefCounted=mgr.live[ids[0]];var b:RefCounted=mgr.live[ids[1]]
	var s:=[a.s,b.s];var lowest:=INF;var at_side:=INF;var turns:=false;var overlaps:=0;var still0:=0;var still1:=0
	for i in 1780:
		await physics_frame
		if not is_instance_valid(a.body) or not is_instance_valid(b.body):break
		var rel:Vector3=a.body.to_local(b.body.global_position)
		if not picture.is_empty() and absf(rel.z)<4.9:
			await capture_pair(a,b,picture);picture=""
		lowest=minf(lowest,a.body.global_position.distance_to(b.body.global_position))
		if absf(rel.z)<1.2:at_side=minf(at_side,absf(rel.x))
		turns=turns or rel.z>3.
		if a.speed<.1:still0+=1
		if b.speed<.1:still1+=1
		if absf(rel.z)<4.9 and absf(rel.x)<1.86:
			var query:=PhysicsShapeQueryParameters3D.new()
			query.shape=a._shape;query.transform=Transform3D(a.body.global_basis,a.body.global_transform*a._up)
			query.exclude=[a.body.get_rid()];query.collision_mask=16
			for h:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query,8):
				if h.collider==b.body:overlaps+=1
		if turns and rel.z>88. and a.s-s[0]>65. and b.s-s[1]>65.:break
	check(turns and a.s-s[0]>60. and b.s-s[1]>60.,"neither oncoming lane deadlocks: original two bodies pass then separate")
	check(at_side<(3.55 if is_trunk else 2.45) and at_side>1.82 and overlaps==0 and lowest>1.82,"door-to-door lateral clearance, no car/car hull overlap")
	check(still0<18 and still1<18 and mgr.peak_live==2 and mgr.peak_detail<=1,"passing pair does not cross-stop or exceed CPU/rig cap")
	print("REGIONAL_PASS ",{"trunk":is_trunk,"departure_ids":ids,"out_station":s[0],"lateral_min":at_side,"center_min":lowest,"overlap_count":overlaps,"zero_speed_ticks":[still0,still1],"advanced":[a.s-s[0],b.s-s[1]]})
	game.return_to_menu();await ticks(8);print("REGIONAL_PASSING ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
