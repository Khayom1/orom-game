extends RefCounted
## One original test-only courtyard on a surveyed stock shelf. Not a roster
## binding, world registration, lot transfer, building standard or save hook.
const Rural = preload("res://game/rural_layout.gd")
const Model = preload("res://game/model.gd")
const SITE := "chashmasor"
const CANDIDATE := "household_p033"
const ANCHOR := Vector3(258.0,92.0,1536.2)
const PLOT := Rect2(253.1,1530.6,11.0,10.8)
const APPROACH := Rect2(264.1,1536.8,12.9,1.5)
const ROAD_START := Vector3(277.0,92.05,1537.8)
const FLOOR := 0.070
const WALL_HEIGHT := 2.70
const MAX_TRIANGLES := 4000
const MAX_MESH_INSTANCES := 3
const MAX_SURFACES := 4
const MAX_COLLIDERS := 32
const BAYS: Array[Vector2] = [Vector2(291,1487),Vector2(260,1524),Vector2(292,1572)]
const WEST_PLOTS: Array[Rect2] = [Rect2(239.8,1497.65,22.9,16.7),Rect2(239.8,1545.65,22.9,16.7)]
const EAST_SHEEP_PAD := Rect2(304.70,1526.15,9.00,7.70)
const PASSAGE := 1.76
const CLAY := Color("#c9ac87")
const STONE := Color("#a09179")
const MORTAR := Color("#dfceb1")
const OAK := Color("#79503a")
const DARK := Color("#4d392d")
const JADE := Color("#4c756b")
const WARM := Color("#a4553e")
const COVER := Color("#e5d9bd")
const FLOOR_WARM := Color("#ad8c68")
const ROOF := Color("#615e50")
const BED_TOPS: Array[Vector3] = [
	Vector3(-3.62,.53,-3.05),Vector3(-3.97,.52,3.12),Vector3(-2.44,.52,3.12)]

class CourtHome:
	extends Node3D
	var structure: StaticBody3D
	var sitting: Node3D
	var veranda_seat: Node3D

## Inspect the pinned stock terrain and overlap volumes first. Refusal never
## removes stock collisions, moves a neighbor vehicle or stamps any floor.
func attach_for_inspection(game: Node3D) -> Dictionary:
	if not is_instance_valid(game) or not game.inspection or not game.initialized \
			or game.world_save.enabled or game.products.lan.is_host() \
			or game.products.lan.state in ["hosting","connecting","connected"]:
		return _hold("wrong_inspection_authority")
	if game.rural_world.has_node("P033InspectionCourt"):
		return _hold("already_staged")
	# A single known QA observer stands at the outside road endpoint. Do
	# not ignore any other actor or vehicle, or a player standing inside.
	if game.player.global_position.distance_to(ROAD_START)>.55:
		return _hold("observer_not_at_stock_approach")
	var site: Variant = game.rural_world.sites.get(SITE)
	if not site is Node3D or not is_instance_valid(site) or site.site_id!=SITE \
			or not game.world_stream.is_area_ready(ANCHOR,10.5):
		return _hold("stock_site_and_collision_not_ready")
	var previous := _source_plot(site.nav_region)
	if not previous.get("ok",false):
		return previous
	var state: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for area: Rect2 in [PLOT,APPROACH]:
		if not _prism_clear(state,area,game.player.get_rid()):
			return _hold("stock_body_or_vehicle_overlaps_site_or_approach")
		if not _supported(state,area):
			return _hold("stock_walkable_floor_not_verified")
	var house := _build_court()
	var facts := proxy_budget(house)
	if facts["triangles"]>MAX_TRIANGLES or facts["mesh_instances"]>MAX_MESH_INSTANCES \
			or facts["surfaces"]>MAX_SURFACES or facts["colliders"]>MAX_COLLIDERS:
		house.free()
		return _hold("geometry_budget_refused")
	game.rural_world.add_child(house)
	house.global_position = ANCHOR
	return {"ok":true,"house":house,"parcel":previous,"proxy_budget":facts}

static func _source_plot(nav: Rect2i) -> Dictionary:
	for neighbour in WEST_PLOTS:
		if PLOT.intersects(neighbour) or APPROACH.intersects(neighbour):
			return _hold("existing_stock_house_overlap")
	if PLOT.intersects(EAST_SHEEP_PAD) or APPROACH.intersects(EAST_SHEEP_PAD):
		return _hold("reserved_sheep_site_overlap")
	var min_road := INF
	var min_bay := INF
	var min_water := INF
	var sample_count := 0
	for area: Rect2 in [PLOT,APPROACH]:
		var samples := Vector2i(ceili(area.size.x/.5),ceili(area.size.y/.5))
		for x in samples.x+1:
			for z in samples.y+1:
				var p := area.position + Vector2(float(x)/samples.x,float(z)/samples.y)*area.size
				if not nav.has_point(Vector2i(roundi(p.x),roundi(p.y))) \
						or absf(Rural.height(p.x,p.y)-ANCHOR.y)>.025:
					return _hold("grade_or_site_out_of_bounds")
				var road: Vector3 = Rural.road_sample(p.x,p.y)
				if area==PLOT and road.x-road.z<8.0:
					return _hold("road_envelope_too_close")
				if area==PLOT:
					min_road = minf(min_road,road.x-road.z)
				for bay in BAYS:
					min_bay = minf(min_bay,p.distance_to(bay))
					if p.distance_to(bay)<4.25:
						return _hold("known_reserved_vehicle_envelope")
				var bank: Vector2 = Rural.stream_sample(p.x,p.y)
				min_water = minf(min_water,bank.x)
				if bank.x<20.0 or is_finite(Rural.water_height(p.x,p.y)):
					return _hold("surface_water_buffer")
				sample_count += 1
	return {"ok":true,"source_probes":sample_count,"distance_to_pad_road_edge":min_road,
		"nearest_pinned_bay_centre":min_bay,"nearest_stream":min_water}

static func _prism_clear(state: PhysicsDirectSpaceState3D, area: Rect2, observer: RID) -> bool:
	var shape := BoxShape3D.new()
	# Excludes stock ground below +0.11, not raised rocks, posts, facades,
	# actors, or the real collision envelope of a parked/moving vehicle.
	shape.size = Vector3(area.size.x,3.60,area.size.y)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY,Vector3(area.get_center().x,ANCHOR.y+1.91,area.get_center().y))
	q.collide_with_bodies = true
	q.collide_with_areas = false
	q.collision_mask = 1|2|4|8|16
	q.exclude = [observer]
	return state.intersect_shape(q,1).is_empty()

static func _supported(state: PhysicsDirectSpaceState3D, area: Rect2) -> bool:
	var steps := Vector2i(ceili(area.size.x/1.5),ceili(area.size.y/1.5))
	for x in steps.x+1:
		for z in steps.y+1:
			var at := area.position+Vector2(float(x)/steps.x,float(z)/steps.y)*area.size
			var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,92.31,at.y),Vector3(at.x,91.78,at.y),1)
			var hit: Dictionary = state.intersect_ray(ray)
			if hit.is_empty():
				return false
			var normal: Vector3 = hit["normal"]
			var point: Vector3 = hit["position"]
			if normal.y < .94 or absf(point.y-ANCHOR.y)>.065:
				return false
	return true

static func _build_court() -> CourtHome:
	var house := CourtHome.new()
	house.name = "P033InspectionCourt"
	var physics := StaticBody3D.new()
	physics.name = "CourtyardFootingAndColliders"
	physics.collision_layer = 1
	house.add_child(physics)
	house.structure = physics
	var shell := Model.new()
	var furniture := Model.new()
	var panes := Model.new()
	# Shallow raised masonry plinth and an actual gentle ramp along the
	# open approach. Raised shade/floor is one physical continuous slab.
	_solid(shell,physics,"Plinth",Vector3(-.77,FLOOR-.11,0),Vector3(8.00,.22,9.16),STONE)
	var incline := -atan2(FLOOR,1.0)
	var ramp_basis := Basis(Vector3.BACK,incline)
	_solid(shell,physics,"SillRamp",Vector3(3.73,FLOOR*.5-.065*cos(incline),1.38),
		Vector3(1.012,.13,2.10),STONE.lightened(.10),ramp_basis)
	shell.box(Vector3(-.77,FLOOR+.006,0),Vector3(7.96,.012,9.10),FLOOR_WARM)
	for axis: float in [1.0,-1.0]:
		_solid(shell,physics,"LongWall",Vector3(-1.84,(WALL_HEIGHT+FLOOR)*.5,axis*4.49),
			Vector3(5.98,WALL_HEIGHT-FLOOR,.22),CLAY)
		shell.box(Vector3(-1.77,.31,axis*4.615),Vector3(5.93,.40,.038),STONE)
		# A continuous dark plinth seam reads at distance without any textures.
		shell.box(Vector3(-1.77,.54,axis*4.617),Vector3(5.93,.036,.035),MORTAR)
	_solid(shell,physics,"WestWall",Vector3(-4.68,(WALL_HEIGHT+FLOOR)*.5,0),
		Vector3(.23,WALL_HEIGHT-FLOOR,9.16),CLAY.darkened(.045))
	# East face: three expressive openings; window physics matches the
	# intact glazing, and the central entrance is a genuine 1.62 m void.
	for range_z: Array in [[-4.56,-3.60],[-2.35,-.24],[1.38,2.47],[3.71,4.56]]:
		_facade(shell,physics,"JambWall",range_z[0],range_z[1],FLOOR,WALL_HEIGHT,CLAY)
	_facade(shell,physics,"DoorLintel",-.24,1.38,2.34,WALL_HEIGHT,CLAY)
	_window(shell,panes,physics,-3.60,-2.35)
	_window(shell,panes,physics,2.47,3.71)
	for z: float in [-.24,1.38]:
		shell.box(Vector3(1.25,1.20,z),Vector3(.15,2.28,.075),OAK)
	shell.box(Vector3(1.27,2.39,.57),Vector3(.22,.12,1.78),DARK)
	# Two quiet private rooms beyond a broad east living hall, both reached
	# via offset 1.30+ m headings rather than a shared Bogiston corridor.
	for span: Array in [[-4.49,-1.87],[-.51,.48],[1.85,4.49]]:
		_solid(shell,physics,"PrivacyWall",Vector3(-1.30,1.343,(float(span[0])+float(span[1]))*.5),
			Vector3(.15,2.55,float(span[1])-float(span[0])),MORTAR)
	_solid(shell,physics,"SleepPartition",Vector3(-3.05,1.34,.07),Vector3(3.38,2.54,.15),CLAY.lightened(.06))
	_roofs(shell,physics)
	_enclosure(shell,physics)
	_room_props(house,shell,furniture,physics)
	shell.finish(house,"Courtyard masonry and original ayvon",120.0)
	furniture.finish(house,"Household furniture and textile geometry",70.0)
	panes.finish(house,"Two recessed courtyard panes",72.0,false)
	return house

static func _roofs(shell:RefCounted, physics:StaticBody3D) -> void:
	var lean := Basis(Vector3.BACK,-.055)
	_solid(shell,physics,"MainRoof",Vector3(-1.86,2.91,0),Vector3(6.34,.19,9.71),ROOF,lean)
	# Break the silhouette with a lower, shallower covered veranda, not a
	# duplicate Bogiston gable. The overhang and underside shape coincide.
	_solid(shell,physics,"AyvonCanopy",Vector3(2.245,2.66,0),Vector3(2.34,.17,7.82),OAK.darkened(.12))
	for z: float in [-3.70,3.70]:
		_solid(shell,physics,"AyvonPost",Vector3(3.18,1.32,z),Vector3(.19,2.51,.19),OAK)
		shell.box(Vector3(3.18,.25,z),Vector3(.26,.36,.26),STONE)
		shell.beam(Vector3(3.18,2.02,z),Vector3(3.18,2.55,z-signf(z)*.56),.11,.12,OAK)
	shell.box(Vector3(3.43,2.62,0),Vector3(.13,.24,7.85),DARK)
	for i in 19:
		var z := -3.46+float(i)*.38
		var pigment := JADE if i%3==0 else MORTAR
		shell.box(Vector3(3.505,2.63,z),Vector3(.02,.11,.11),pigment,"matte",Basis(Vector3.RIGHT,PI*.25))
	for z: float in [-4.59,4.59]:
		# Small closed visual fascia against the sloped solid roof.
		shell.quad(Vector3(-4.74,2.62,z),Vector3(1.20,2.62,z),
			Vector3(1.20,2.91,z),Vector3(-4.74,3.15,z),CLAY.darkened(.10))
		shell.quad(Vector3(1.19,2.62,z),Vector3(-4.73,2.62,z),
			Vector3(-4.73,3.15,z),Vector3(1.19,2.91,z),CLAY.darkened(.10))
	for x: float in [-4.64,1.24]:
		shell.box(Vector3(x,2.81 if x>0 else 3.02,0),Vector3(.10,.20,9.37),DARK)

static func _facade(mesh:RefCounted, body:StaticBody3D, name:String, z0:float,z1:float,
		y0:float,y1:float,tint:Color) -> void:
	_solid(mesh,body,name,Vector3(1.12,(y0+y1)*.5,(z0+z1)*.5),Vector3(.22,y1-y0,z1-z0),tint)

static func _window(mesh:RefCounted, panes:RefCounted, body:StaticBody3D,z0:float,z1:float) -> void:
	var centre := (z0+z1)*.5
	_visual_sill(mesh,z0,z1,FLOOR,1.03,CLAY)
	_visual_sill(mesh,z0,z1,2.03,WALL_HEIGHT,CLAY)
	panes.box(Vector3(1.10,1.53,centre),Vector3(.062,1.00,z1-z0),Color(.33,.49,.48,.51),"glass")
	var block: CollisionShape3D = Model.collider(body,Vector3(1.12,(WALL_HEIGHT+FLOOR)*.5,centre),
		Vector3(.21,WALL_HEIGHT-FLOOR,z1-z0))
	block.name = "GlazedWallColumn"
	for z: float in [z0,centre,z1]:
		mesh.box(Vector3(1.26,1.52,z),Vector3(.16,1.12,.064),JADE)
	for y: float in [1.04,1.53,2.03]:
		mesh.box(Vector3(1.27,y,centre),Vector3(.20,.064,z1-z0+.11),OAK)
	mesh.box(Vector3(1.31,1.01,centre),Vector3(.31,.10,z1-z0+.22),STONE)

static func _visual_sill(mesh:RefCounted,z0:float,z1:float,y0:float,y1:float,tint:Color) -> void:
	mesh.box(Vector3(1.12,(y0+y1)*.5,(z0+z1)*.5),Vector3(.22,y1-y0,z1-z0),tint)

static func _enclosure(shell:RefCounted,physics:StaticBody3D) -> void:
	for side: float in [-1.0,1.0]:
		var z := side*5.14
		_solid(shell,physics,"SideCourtWall",Vector3(2.33,.53,z),Vector3(7.22,1.04,.17),CLAY.darkened(.13))
		shell.box(Vector3(2.33,1.06,z),Vector3(7.27,.11,.27),STONE)
	# Static open court entry in this reversible QA proposal, no gate state or
	# permission bypass. The path never approaches another home's fence.
	for span: Array in [[-5.14,.72],[2.48,5.14]]:
		var width: float = span[1]-span[0]
		var mid: float = (span[0]+span[1])*.5
		_solid(shell,physics,"CourtScreen",Vector3(5.90,.54,mid),Vector3(.22,1.06,width),CLAY)
		shell.box(Vector3(5.90,1.10,mid),Vector3(.30,.11,width),STONE)
	for z: float in [.53,2.67]:
		shell.box(Vector3(5.91,.67,z),Vector3(.32,1.31,.30),OAK)
		shell.box(Vector3(5.91,1.34,z),Vector3(.38,.09,.36),STONE)
	for i in 6:
		var x := 3.65+float(i)*.38
		var z := 1.36+sin(float(i)*1.13)*.19
		shell.box(Vector3(x,.012,z),Vector3(.31,.017,1.46),STONE.lightened(.045 if i%2==0 else .0))
	# A shallow planted clay ledge is decorative only, not a working field,
	# feeder or farm resource. Its broad obstacle has one simple collider.
	_solid(shell,physics,"CourtPlanter",Vector3(4.22,.19,-3.49),Vector3(2.31,.36,.68),CLAY.darkened(.27))
	shell.box(Vector3(4.22,.375,-3.49),Vector3(2.02,.022,.46),Color("#654f3b"))
	for i in 7:
		var origin := Vector3(3.43+.255*float(i),.386,-3.53)
		for j in 3:
			var a := float(j)*TAU/3.0+float(i)*.15
			shell.beam(origin,origin+Vector3(cos(a)*.12,.24+.03*sin(float(i)),sin(a)*.10),
				.035,.058,JADE.lightened(.16))

static func _room_props(house:CourtHome,shell:RefCounted,mesh:RefCounted,body:StaticBody3D)->void:
	var hall_at := Vector3(.03,FLOOR,3.27)
	var ayvon_at := Vector3(1.84,FLOOR,-2.81)
	house.sitting = _bench(house,mesh,body,"P033IndoorRest",hall_at,JADE,0.0)
	house.veranda_seat = _bench(house,mesh,body,"P033AyvonRest",ayvon_at,WARM,PI)
	for i in BED_TOPS.size():
		var mark: Vector3 = BED_TOPS[i]
		var w := .94 if i==0 else .87
		var depth := 2.06 if i==0 else 1.92
		var accent: Color = [JADE,WARM,Color("#a88749")][i]
		var base_y := FLOOR+(mark.y-FLOOR)*.5
		_solid(mesh,body,"SolidSleepPlatform",Vector3(mark.x,base_y,mark.z),
			Vector3(w,mark.y-FLOOR,depth),OAK)
		mesh.soft_box(mark+Vector3.UP*.052,Vector3(w-.04,.101,depth-.045),.030,COVER)
		mesh.box(mark+Vector3(0,.108,.23),Vector3(w-.09,.040,depth*.62),accent)
		for s: float in [-.22,.0,.22]:
			mesh.box(mark+Vector3(s,.131,.42),Vector3(.09,.008,.10),MORTAR,"matte",
				Basis(Vector3.UP,PI*.25))
		mesh.soft_box(mark+Vector3(0,.122,-depth*.32),Vector3(w*.75,.06,.34),.025,COVER.lightened(.06))
		mesh.box(mark+Vector3(0,.206,-depth*.46),Vector3(w,.41,.062),DARK)
	# Quiet original visual accents: textile steps and wall-mounted shelf;
	# keep ceiling uncluttered and the two-way aisle footprint clear.
	mesh.box(Vector3(-.25,FLOOR+.016,.65),Vector3(1.70,.012,2.88),WARM.darkened(.17))
	for k in 7:
		var z := -.44+float(k)*.35
		for x: float in [-.83,.33]:
			mesh.box(Vector3(x,FLOOR+.024,z),Vector3(.12,.006,.15),MORTAR,"matte",Basis(Vector3.UP,PI*.25))
	shell.box(Vector3(-.63,1.53,4.24),Vector3(1.26,.10,.41),OAK)
	for x: float in [-1.00,-.63,-.30]:
		mesh.rod(Vector3(x,1.59,4.19),Vector3(x,1.72,4.19),.06,COVER,"matte",9,.045)

static func _bench(house: CourtHome, mesh: RefCounted, body: StaticBody3D,
		id: String, at: Vector3, accent: Color, yaw: float) -> Node3D:
	var basis := Basis(Vector3.UP,yaw)
	_solid(mesh,body,"RestSeat",at+basis*Vector3(0,.38,0),Vector3(1.66,.16,.59),OAK,basis)
	_solid(mesh,body,"RestBack",at+basis*Vector3(0,.68,.225),Vector3(1.66,.60,.15),DARK,basis)
	for x: float in [-.66,.66]:
		mesh.box(at+basis*Vector3(x,.18,-.03),Vector3(.17,.36,.47),DARK,"matte",basis)
	mesh.soft_box(at+basis*Vector3(0,.485,-.015),Vector3(1.50,.072,.49),.023,accent,"matte",basis)
	for x: float in [-.47,.00,.47]:
		mesh.box(at+basis*Vector3(x,.526,-.03),Vector3(.065,.007,.31),MORTAR,"matte",basis)
	var seat := Node3D.new()
	seat.name = id
	seat.position = at+basis*Vector3(0,.02,-.75)
	seat.set_meta("facing",yaw)
	seat.add_to_group("orom_seat")
	house.add_child(seat)
	return seat

static func _solid(mesh:RefCounted,body:StaticBody3D,name:String,at:Vector3,size:Vector3,
		pigment:Color,basis:=Basis.IDENTITY) -> void:
	mesh.box(at,size,pigment,"matte",basis)
	var shape: CollisionShape3D = Model.collider(body,at,size,basis)
	shape.name = name

static func proxy_budget(house: CourtHome) -> Dictionary:
	var tris := 0
	var instances := 0
	var surfaces := 0
	for child in house.get_children():
		if not child is MeshInstance3D or child.mesh==null:
			continue
		instances += 1
		for i in child.mesh.get_surface_count():
			surfaces += 1
			var index_size: int = child.mesh.surface_get_array_index_len(i)
			var vertex_size: int = child.mesh.surface_get_array_len(i)
			tris += int(float(index_size if index_size>0 else vertex_size)/3.0)
	return {"triangles":tris,"mesh_instances":instances,"surfaces":surfaces,
		"colliders":house.structure.get_child_count()}

static func _hold(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}
