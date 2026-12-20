extends "res://qa/yozgand_real_life_cross_region_test.gd"
## Production stock Solo, single staging to the existing services walk. Then actual pedestrian input.
const Layout=preload("res://game/yozgand/panj_lower_homes.gd")
var town:Node3D
var lane:Node3D
var space:PhysicsDirectSpaceState3D
func at(x:float,z:float,h:=.06)->Vector3:return town.to_global(Vector3(x,h,z))
func ray(a:Vector3,b:Vector3)->Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()]))
func shell_at(p:Vector2,side:Vector2)->bool:
	var h:=ray(at(p.x+side.x*.82,p.y+side.y*.82,1.24),at(p.x-side.x*.5,p.y-side.y*.5,1.24))
	return not h.is_empty() and lane.is_ancestor_of(h.collider) and h.collider.name==&"ClosedShell" and h.normal.dot(town.global_basis*Vector3(side.x,0,side.y))>.91
func clear_box(p:Vector2,size:Vector2)->bool:
	var q:=PhysicsShapeQueryParameters3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(size.x,1.5,size.y);q.shape=box;q.transform=Transform3D(town.global_basis,at(p.x,p.y,.98))
	q.collision_mask=1;q.exclude=[actor.get_rid()]
	return space.intersect_shape(q,1).is_empty()
func chart_has(i:int)->bool:
	var r:=Layout.footprint(i);var lines:Array=visit.district_map.lines
	var a2:=town.to_global(Vector3(r[0].x,0,r[0].y))
	for entry:Dictionary in lines:
		if entry.layer!=visit.district_map.Layer.BUILDING or entry.points.size()!=r.size()+1:continue
		if entry.points[0].distance_to(Vector2(a2.x,a2.z))>.002:continue
		var same:=true
		for j in r.size():
			var p:=town.to_global(Vector3(r[j].x,0.,r[j].y))
			same=same and Vector2(p.x,p.z).distance_to(entry.points[j])<.002
		if same:return true
	return false
func run()->void:
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tick(5);game=current_scene
	var button:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(button) and button.is_visible_in_tree(),"stock title Solo button"):await finish();return
	await tap_at(root.get_final_transform()*button.get_global_rect().get_center())
	for k in 2450:
		await tick();visit=game.get("session")
		if is_instance_valid(visit) and visit.active() and not game._loading and visit.fleet.parking_ready:break
	if not check(is_instance_valid(visit) and visit.active() and visit.lan_role.is_empty(),"stock touch entered Solo"):await finish();return
	world=visit.world;actor=visit.visitor;controls=visit.visit_controls;town=world.panj
	check(town.lower_homes_enabled and not town.built and not ResourceLoader.has_cached("res://game/yozgand/panj_lower_homes.scn"),"housing art is not loaded at village spawn")
	var cmap:=0
	for i in Layout.LOTS.size():cmap+=int(chart_has(i))
	check(cmap==6,"six canonical outlines visible in real player map before any housing meshes load")
	var start:=at(Layout.START.x,Layout.START.y)
	await place(start+Vector3.UP*.08)
	for k in 480:
		if town.built:break
		await tick()
	lane=town.get_node_or_null("LowerResidentialLane")
	if not check(is_instance_valid(lane) and town.art.size()==6,"stock arrival loads six unchanged civic sites and separate housing lane"):await finish();return
	await tick(3);space=town.get_world_3d().direct_space_state
	var good_roads:=true;var passed_gates:=0;var sampled_edges:=0;var supported:=0
	var corridor:=await along(at(0,Layout.STREET_Z),.19,420)
	check(corridor.arrived and not corridor.discontinuous and corridor.grounded>=corridor.ticks-3,"existing service walk connects to new lane without a jump")
	for i in Layout.LOTS.size():
		var r:=Layout.footprint(i);var d:=Layout.door(i);var l:Vector4=Layout.LOTS[i]
		var h:=ray(at(l.x,l.y,12),at(l.x,l.y,.2))
		check(not h.is_empty() and lane.is_ancestor_of(h.collider) and h.position.y-town.approach_origin.y>float(Layout.FLOORS[i])*2.8,"independent solid roof matches storeys "+str(i+1))
		var edges:=0
		for j in r.size():
			var a:=r[j];var b:=r[(j+1)%r.size()]
			var outward:=Vector2((b-a).y,-(b-a).x).normalized()
			if shell_at((a+b)*.5,outward):edges+=1
		check(edges==r.size() and shell_at(d,Vector2.DOWN),"all solid exterior walls and door seat "+str(i+1))
		sampled_edges+=edges
		var gate:=Vector2(d.x,Layout.STREET_Z-3.8)
		var approach_mid:=(Vector2(d.x,Layout.STREET_Z)+d+Vector2(0,.8))*.5
		var approach_depth:=absf(Layout.STREET_Z-d.y)-.8
		var accessible:=clear_box(gate,Vector2(1.40,.5)) and clear_box(approach_mid,Vector2(.65,approach_depth))
		passed_gates+=int(accessible)
		var go:=ray(at(d.x,Layout.STREET_Z,.48),at(d.x,Layout.STREET_Z,-.19))
		supported+=int(not go.is_empty() and go.collider.name==&"PadSupport")
	check(passed_gates==6 and supported==6,"all six gate openings and frontages have clear walkable access")
	for z in [-98.,-97.,-96.]:
		good_roads=good_roads and clear_box(Vector2(-.5,z),Vector2(104.,.75))
	check(good_roads,"whole 104 m pedestrian lane swept clear at torso height")
	var d:=Layout.door(3)
	var leg:=await along(at(d.x,Layout.STREET_Z),.21,400)
	var through:=await along(at(d.x,d.y+.83),.22,400)
	check(leg.arrived and through.arrived and not through.discontinuous and through.grounded>=through.ticks-3,"native player walks from service walkway into a house yard")
	var blocked:=await along(at(d.x,d.y-.84),.1,75)
	var final_local:=town.to_local(actor.global_position)
	check(not blocked.arrived and final_local.z>d.y+.1 and final_local.z<d.y+.8,"player cannot enter the closed house")
	var returned:=await along(at(d.x,Layout.STREET_Z),.21,410)
	check(returned.arrived and not returned.discontinuous and returned.grounded>=returned.ticks-3,"player exits same yard without getting stuck")
	print("LOWER_HOMES_EVIDENCE ",JSON.stringify({"map_polygons":cmap,"solid_wall_faces_sampled":sampled_edges,"clear_gates":passed_gates,"pad_supported_yards":supported,"clear_pedestrian_lane_m":104.,"staged_player_placements":placements,"contact_local":str(final_local),"front_yard_walk_ticks":through.ticks,"exit_walk_ticks":returned.ticks,"active_static_bodies":lane.find_children("*","StaticBody3D",true,false).size()}))
	await finish()
