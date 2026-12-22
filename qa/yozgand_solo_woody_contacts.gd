extends SceneTree
## Stock Solo menu, full world, real broad-phase contacts, movement, culling and exit.
var total:=0
var bad:=0
var game:Node
var session:CanvasLayer
var world:Node3D
var index:Node3D
var actor:CharacterBody3D

func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	total+=1
	if not ok:bad+=1;printerr("WOOD_FAIL ",label)
	else:print("WOOD_PASS ",label)
func frames(n:int)->void:
	for _i in n:await physics_frame
func place(p:Vector3)->void:
	actor.global_position=p
	actor.last_safe_position=p
	actor.velocity=Vector3.ZERO
	world.set_visit_focus(p)
func ray(p:Vector3,q:Vector3)->Dictionary:
	var params:=PhysicsRayQueryParameters3D.create(p,q,1,[actor.get_rid()])
	return actor.get_world_3d().direct_space_state.intersect_ray(params)
func is_wood(result:Dictionary)->bool:
	var body:=result.get("collider") as Node
	return is_instance_valid(body) and body.get_parent()==index and body.get_meta("impact_material",&"")==&"wood"
func sign_ray(target:Node3D,x:float,y:float)->bool:
	var a:=target.to_global(Vector3(x,y,.5))
	var b:=target.to_global(Vector3(x,y,-.6))
	var result:=ray(a,b)
	var body:=result.get("collider") as Node
	return is_instance_valid(body) and body.get_parent()==target and body.get_meta("impact_material",&"")==&"metal"

func test_route_signs()->void:
	var signs:=world.get("solo_route_signs") as Node3D
	check(is_instance_valid(signs) and signs.placements.size()==9,"nine signs installed from real route meshes")
	if not is_instance_valid(signs) or signs.placements.is_empty():return
	var panels:=0
	var posts:=0
	var clear_air:=0
	var clear_lanes:=0
	var maximum:=0
	var minimum_edge_gap:=INF
	var targets:=[]
	for row:Dictionary in signs.placements:
		var target:MeshInstance3D=row.node
		targets.append(target)
		var w:=float(row.spec.panel_w_m)
		var h:=2.18 if row.spec.style=="blue" else 1.97
		var feet:Array=[0.] if w<1.72 else [-w*.30,w*.30]
		place(target.to_global(Vector3(0.,.12,1.8)))
		await frames(4)
		if sign_ray(target,0.,h):panels+=1
		var all_posts:=true
		for x:float in feet:
			if not sign_ray(target,x,.85):all_posts=false
		if all_posts:posts+=1
		var gap:=w*.31 if feet.size()==1 else 0.
		if not sign_ray(target,gap,1.12):clear_air+=1
		var route:Node3D=world.corridor
		# Bound every sign part against the actual local paved half-width,
		# not just a ray on the centerline.
		for box:Array in signs._solid_parts(row.spec):
			var center:Vector3=box[0];var size:Vector3=box[1]
			for sx:float in [-.5,.5]:
				for sz:float in [-.5,.5]:
					var corner:=target.to_global(center+Vector3(sx*size.x,0.,sz*size.z))
					var near:Vector3=route.nearest(Vector2(corner.x,corner.z))
					var i:=clampi(route.station.bsearch(near.x)-1,0,route.frames.size()-2)
					var t:float=(near.x-route.station[i])/(route.station[i+1]-route.station[i])
					minimum_edge_gap=minf(minimum_edge_gap,near.z-lerpf(route.widths[i],route.widths[i+1],t))
		var lane:Vector3=route.point_at(float(row.spec.station_m))
		var hit:=ray(lane+Vector3.UP*1.9,lane+Vector3.UP*.2)
		var other:=hit.get("collider") as Node
		if not is_instance_valid(other) or other.get_parent()!=target:clear_lanes+=1
		maximum=maxi(maximum,signs._contact_bodies.size())
	check(panels==9 and posts==9,"village, junctions and Panj approach: all nine board faces and every matching steel foot stop native rays")
	check(clear_air==9 and clear_lanes==9,"all nine signs leave clear air below the board, and no new collider in the driven lane")
	check(minimum_edge_gap>.1,"all steel part footprints stay outside the local paved edge")
	check(maximum<=2,"only nearby compound sign bodies stay materialized")
	place(world.arrival_marker()+Vector3(2000,0,-1800));await frames(4)
	check(signs._contact_bodies.is_empty(),"distant road contacts unload")
	var last:MeshInstance3D=targets.back()
	var row:Dictionary=signs.placements.back()
	place(last.to_global(Vector3(0.,.12,1.8)));await frames(4)
	check(sign_ray(last,0.,2.18 if row.spec.style=="blue" else 1.97),"arriving back at Panj restores correctly rotated sign collision")
	print("ROUTE_SIGN_BUDGET total=",panels," max_active=",maximum," shared_shape_sizes=",signs._contact_shapes.size()," minimum_paved_edge_gap_m=",minimum_edge_gap)

func walk_steps(dir:Vector2,n:int)->int:
	actor.yaw=atan2(-dir.x,-dir.y)
	session.visit_controls.move_vector=Vector2.UP*.78
	var stops:=0
	for _i in n:
		await physics_frame
		for j in actor.get_slide_collision_count():
			var obj:=actor.get_slide_collision(j).get_collider() as Node
			if obj and obj.get_parent()==index:stops+=1;break
	session.visit_controls.move_vector=Vector2.ZERO
	return stops

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	game=current_scene
	var btn:Button=game.find_child("SoloButton",true,false)
	var sr:=btn.get_global_rect()
	for press in [true,false]:
		var tap:=InputEventScreenTouch.new();tap.index=3;tap.position=sr.get_center()*Vector2(root.size)/btn.get_viewport_rect().size;tap.pressed=press
		Input.parse_input_event(tap);Input.flush_buffered_events()
		await frames(2)
	for _i in 2500:
		await physics_frame
		if is_instance_valid(game.session) and game.mount_stage=="ready" and not game._loading and game.session.fleet.parking_ready:break
	session=game.session
	if not is_instance_valid(session) or not is_instance_valid(session.world):
		check(false,"stock title tap mounts Solo");quit(2);return
	world=session.world;actor=session.visitor
	index=world.get_node_or_null("NearbyWoodyStems")
	check(session.lan_role.is_empty() and is_instance_valid(index),"stock title tap entered Solo with streamed landscape")
	if not is_instance_valid(index):quit(2);return
	var foliage:Node3D=world.get_node("OrchardsCourtyardsAndTreeLines")
	var utility:Node3D=world.get_node("UtilitiesVineyardsAndFarmLife")
	var orchard:Node3D=world.get_node("WesternOrchardAndWindbreak")
	var count:=0
	var points:={}
	var target:=Vector3.ZERO
	var nearest:=INF
	for tile:Array in foliage._records.values():
		for k in 5:
			for row:Array in tile[k]:
				var tf:Transform3D=row[0]
				if not points.has(k):points[k]=tf.origin
				if k>2:continue
				count+=1
				var d:=tf.origin.distance_squared_to(actor.global_position)
				if d<nearest:nearest=d;target=tf.origin
	check(index.stem_count==count+orchard.placed.size()+utility.pole_positions.size() and count>30,"coverage follows all rendered woody species, west orchard and utility positions")
	for k in 5:
		if not points.has(k):continue
		var at:Vector3=points[k]
		place(at+Vector3(0,.08,2.))
		await frames(5)
		var center:=at+Vector3.UP*.75
		var hit:=ray(center+Vector3.RIGHT*1.2,center-Vector3.RIGHT*1.2)
		check(is_wood(hit)==(k<3),"native solid trunk, passable soft growth: "+str(k))
	for raw in [{"p":Vector2(utility.pole_positions[0][0],utility.pole_positions[0][1]),"label":"utility pole"},{"p":orchard.placed[0].point,"label":"western orchard"}]:
		var p:Vector2=raw.p
		var center:=Vector3(p.x,world.height_local(p.x,p.y)+.85,p.y)
		place(center+Vector3(0,.08,2.))
		await frames(5)
		check(is_wood(ray(center+Vector3.RIGHT,center-Vector3.RIGHT)),str(raw.label)+" has native wood contact")
		check(not is_wood(ray(center+Vector3(1.2,0,.8),center-Vector3(1.2,0,-.8))),str(raw.label)+" has no invisible canopy box")
	# Single setup reposition, then walk into and around the solid with normal input.
	place(target+Vector3(0,.08,2.4));await frames(15)
	var stopped:=await walk_steps(Vector2.UP,85)
	var rel:=actor.global_position-target
	check(stopped>1 and rel.z>.16 and rel.z<1.,"real on-foot capsule cannot walk through tree")
	await walk_steps(Vector2.RIGHT,32)
	await walk_steps(Vector2.UP,55)
	check(actor.global_position.z<target.z-.35,"walk around narrow trunk via open ground")
	var transitions:int=index.transitions
	var nodes:=index.get_child_count()
	for _i in 35:index.update_focus(actor.global_position)
	check(index.transitions==transitions and nodes==index.get_child_count() and nodes<=9,"same-tile idle does no construction; <=9 compound bodies")
	var at:=target+Vector3(0,.85,0)
	place(world.arrival_marker()+Vector3(1500,0,1500));await frames(5)
	check(index.get_child_count()==0 and not is_wood(ray(at+Vector3.RIGHT,at-Vector3.RIGHT)),"distant scenery bodies release completely")
	place(target+Vector3(0,.08,2.));await frames(5)
	check(is_wood(ray(at+Vector3.RIGHT,at-Vector3.RIGHT)),"revisit restores collision at same trunk")
	print("WOOD_BUDGET stems=",index.stem_count," grid=",index.cells.size()," active_cells=",index.get_child_count()," primitive_shapes_cached=",index.sizes.size()," global ticks=0")
	await test_route_signs()
	game.queue_free();await frames(4)
	check(not is_instance_valid(index),"session teardown releases all local contact state")
	print("SOLO_WOOD ",total-bad,"/",total)
	quit(1 if bad else 0)
