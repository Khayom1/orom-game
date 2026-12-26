extends Node3D
## User-selected settlement footprint, adapted as an OROM level. Axis x east, z south.
## Roads/terrain are relative to the mosque, never imposed over the legacy main heightfield.

const TERRAIN: PackedScene = preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const VISUAL_VALLEY = preload("res://assets/panj_yozgand_real/terrain/valley.gd")
const STREETS: Script = preload("res://assets/yozgand_real/streets.gd")
const SHELLS: Script = preload("res://assets/yozgand_real/exterior_kit.gd")
const FAMILY: Script = preload("res://world/yozgand/family_placer.gd")
const FOLIAGE: Script = preload("res://assets/yozgand_real/foliage.gd")
const BASE := "res://game/yozgand/"
const ROUTE: Script = preload(BASE + "route_corridor.gd")
const PANJ: Script = preload(BASE + "panj_civic_arrival.gd")
const ROUTE_DATA: JSON = preload(BASE + "route.json")
const ROAD_RELIEF: JSON = preload(BASE + "corridor-dem.json")
const DISTRICT_CONTEXT: JSON = preload(BASE + "corridor-context.json")
const CONTEXT: Script = preload(BASE + "corridor_context.gd")
const HYDRO: Script = preload(BASE + "roadside_hydrology.gd")
const HYDRO_DATA: JSON = preload(BASE + "roadside_hydrology.json")
const SCHOOL_THRESHOLD: Script = preload("res://assets/yozgand_real/school_threshold.gd")
const WEST:Script=preload("res://game/yozgand/west_neighborhood.gd")
const DEHBALAND_HOMES:Script=preload("res://world/dehbaland/house_placer.gd")
var dehbaland_homes:Node3D
var west_neighborhood:Node3D
var panj_quarter:Node3D
var settlement_plants:Node3D
var solid_landscape:Node3D
var solo_route_signs:Node3D
var hydro_count: Dictionary = {}
var route_context: Node3D
var highway_lights:Node3D
var corridor: Node3D
var panj: Node3D
var terrain: Node3D
var visual_valley: Node3D
var _valley_field_revision:=-1
var family_layer: Node3D
## Off by default for the historical visit and resource/physics QA.
## Primary scene callers opt in before attaching this world to the tree.
signal initial_build_finished(success: bool)
signal initial_build_stage(stage: String)
var stagger_initial_build := false
var build_stage := "idle":
	set(value):
		build_stage = value
		initial_build_stage.emit(value)
var build_ok := false
var route_fit_count := 0
var counts: Dictionary = {}

func _ready() -> void:
	if stagger_initial_build:
		_build_district.call_deferred()
	else:
		_build_district()

func _build_district() -> void:
	build_stage = "terrain"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var data: Dictionary = (preload(BASE + "yozgand.json") as JSON).data.duplicate(true)
	var homes: Dictionary = (preload("res://world/yozgand/family_sites.json") as JSON).data
	var civic: Array = (preload(BASE + "civic.json") as JSON).data
	var pads: Array = homes["pads"].duplicate(true)
	var excluded: Array = []
	var barriers: Array = homes["placements"].duplicate(true) + civic
	for h in homes["placements"]:
		excluded.append(h["source_id"])
	for site in civic:
		pads.append(site["pad"])
		for id in site["removed_ids"]:
			if id not in excluded:
				excluded.append(id)
	terrain = TERRAIN.instantiate()
	DEHBALAND_HOMES.add_pads(pads)
	for row:Dictionary in DEHBALAND_HOMES.SITES.data.sites:
		barriers.append({"polygon":row.corners})
	terrain.configure_pads(pads)
	add_child(terrain)
	var elevation := Callable(terrain, "height_local")
	build_stage = "valley"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	visual_valley=VISUAL_VALLEY.new()
	visual_valley.name="RegionalVisualOnlyTerrain"
	add_child(visual_valley)
	if not visual_valley.build(elevation):
		visual_valley.queue_free()
		visual_valley=null
	$VisitSpawn.position = arrival_marker()
	$VisitSpawn.rotation.y = -PI * 0.5
	var roads: Array = data["roads"].duplicate(true)
	build_stage = "route"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	corridor = ROUTE.new()
	corridor.name = "YozgandToPanjRealRoad"
	add_child(corridor)
	if corridor.setup(ROUTE_DATA.data, elevation, roads, ROAD_RELIEF.data):
		panj = PANJ.new()
		panj.name = "PanjCivicArrival"
		if panj.prepare(corridor.point_at(corridor.length_m), corridor.point_at(corridor.length_m - 24.0)):
			add_child(panj)
			corridor.terrain_modifier = Callable(panj, "shape_underlay")
			panj.terrain_floor = Callable(corridor, "base_height")
		else:
			panj.free()
			panj = null
		route_context = CONTEXT.new()
		route_context.name = "MappedRoadsideContext"
		add_child(route_context)
		route_context.setup(DISTRICT_CONTEXT.data, corridor)
		var drain: Node3D = HYDRO.new()
		drain.name = "DocumentedWaterPoints"
		add_child(drain)
		hydro_count = drain.setup(HYDRO_DATA.data.duplicate(true), corridor)
		var feeder:Node3D=preload("res://game/yozgand/route_utility_line.gd").new()
		feeder.name="RouteDistributionLine"
		corridor.add_child(feeder)
		feeder.setup(corridor)
	else:
		push_error("Panj corridor is unavailable: invalid route manifest")
		corridor.free()
		corridor = null
	for site in civic:
		roads.append({"id": "service:" + str(site["id"]), "kind": "footway", "width_m": 1.7, "points": [site["gate"], site["join"]]})
	build_stage = "streets"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var road_mesh: Node3D = STREETS.new()
	road_mesh.name = "RoadsFieldsAndRills"
	add_child(road_mesh)
	var streets_report: Variant = road_mesh.build(roads, data["fields"], elevation, {"north_ditch": data["north_ditch"]})
	build_stage = "homes"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var family_homes: Node3D = FAMILY.new()
	family_layer = family_homes
	family_homes.name = "TwentyEnterableFamilyHomes"
	add_child(family_homes)
	var mounted: bool = await family_homes.build(homes["placements"], elevation, stagger_initial_build)
	if not is_inside_tree() or is_queued_for_deletion(): return
	if not mounted:
		_initial_build_failure("Yozgand's family placement failed")
		return
	build_stage = "approaches"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	if not family_homes.make_approaches(homes["placements"], elevation):
		_initial_build_failure("Yozgand's family gate approaches failed")
		return
	for home in homes["placements"]:
		roads.append({"id": "home:" + str(home["address"]), "kind": "footway", "width_m": 1.45, "points": [home["gate_xz"], home["road_join_xz"]]})
	build_stage = "public_sites"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var civic_layer := Node3D.new()
	civic_layer.name = "CivicDestinations"
	add_child(civic_layer)
	var threshold_report := {}
	for site in civic:
		var instance: Node3D = (load(site["scene"]) as PackedScene).instantiate()
		var p: Array = site["position"]
		var pad: Array = site["pad"]["center"]
		# Two legacy models have art offset relative to authored scene origin.
		var y: float = elevation.call(pad[0], pad[1])
		instance.position = Vector3(p[0], y, p[1])
		instance.rotation.y = site["yaw"]
		instance.name = site["id"]
		civic_layer.add_child(instance)
		preload("res://assets/yozgand_real/materials/regional_exterior_finish.gd").apply(instance)
		if site["id"] == "school":
			var threshold := SCHOOL_THRESHOLD.new() as Node3D
			threshold.name = "SchoolGroundThreshold"
			civic_layer.add_child(threshold)
			threshold_report = threshold.build(site, roads, elevation)
	# OSM and the non-survey open roof dataset disagree in a few places.
	# Fit only the reviewed exterior-only proxies to the game street; never
	# mutate the underlying source, locked families, civic assets or slots.
	var visual_fits: Dictionary = {}
	for r in (preload(BASE + "route_play_clearance.json") as JSON).data.shells:
		visual_fits[r.id] = r
	var shelter_records: Array = data["buildings"].duplicate(true)
	for proxy in shelter_records:
		if proxy.id in excluded or not visual_fits.has(proxy.id):continue
		var fit: Dictionary = visual_fits[proxy.id]
		proxy["footprint"] = fit.outline
		proxy["center"] = fit.center
		proxy["area_m2"] = fit.area_after_m2
		# Procedural trees and courtyard props must respect the new shell as well.
		barriers.append({"polygon": fit.outline})
		route_fit_count += 1
	build_stage = "exteriors"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var background: Node3D = SHELLS.new()
	background.name = "ExteriorOnlyBuildings"
	background.regional_architecture = true
	add_child(background)
	var shell_report: Dictionary = await background.build(shelter_records, elevation, excluded, (preload(BASE + "frontages.json") as JSON).data, stagger_initial_build)
	if not is_inside_tree() or is_queued_for_deletion(): return
	build_stage = "foliage"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	dehbaland_homes=DEHBALAND_HOMES.new();dehbaland_homes.name="DehbalandHouseholds"
	add_child(dehbaland_homes)
	dehbaland_homes.setup(terrain,road_mesh.get_node("RoadFieldSurface").mesh.surface_get_material(0))
	west_neighborhood=WEST.new();west_neighborhood.name="WesternNeighborhood"
	add_child(west_neighborhood)
	west_neighborhood.setup(background._mat,road_mesh.get_node("RoadFieldSurface").mesh.surface_get_material(0))
	panj_quarter=preload("res://game/yozgand/panj_quarter.gd").new();panj_quarter.name="PanjMappedQuarter"
	add_child(panj_quarter)
	panj_quarter.setup(background._mat,road_mesh.get_node("RoadFieldSurface").mesh.surface_get_material(0),panj,corridor)
	roads=WEST.combined_roads(roads)
	var plants: Node3D = FOLIAGE.new()
	plants.name = "OrchardsCourtyardsAndTreeLines"
	add_child(plants)
	data["roads"] = roads
	var foliage_report: Variant = plants.build(data, elevation, barriers)
	settlement_plants=preload("res://game/yozgand/settlement_landscape.gd").new()
	settlement_plants.name="NeighborhoodShadeAndPlanting";add_child(settlement_plants)
	settlement_plants.setup(plants,self)
	build_stage = "undergrowth"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var understory:Node3D=preload("res://assets/yozgand_real/verge_understory.gd").new()
	understory.name="LaneUnderstory"
	add_child(understory)
	var verge_clusters:int=understory.build(roads,elevation,plants.allowed)
	build_stage = "village_details"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var rural: Node3D = preload("res://assets/yozgand_real/rural_details.gd").new()
	rural.name = "UtilitiesVineyardsAndFarmLife"
	add_child(rural)
	var rural_report: Variant = rural.build(elevation, plants.placed)
	build_stage = "orchard"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var west_orchard:Node3D=preload("res://assets/yozgand_real/western_orchard.gd").new()
	west_orchard.name="WesternOrchardAndWindbreak"
	add_child(west_orchard)
	var orchard_report:Dictionary = west_orchard.build(plants,elevation,rural.pole_positions,preload("res://assets/yozgand_real/rural_sites.json").data.pole_runs)
	build_stage = "courtyards"
	if stagger_initial_build:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return
	var yards: Node3D = preload("res://assets/yozgand_real/courtyard_set.gd").new()
	yards.name = "YozgandStreetCourts"
	add_child(yards)
	var yard_report: Dictionary = yards.build_village(data, (preload(BASE + "frontages.json") as JSON).data, barriers, plants.placed, elevation)
	var lamps:Node3D=preload("res://game/yozgand/settlement_street_fittings.gd").new()
	lamps.name="SettlementStreetLanterns"
	add_child(lamps);lamps.setup(self,plants.placed,rural.pole_positions)
	if is_instance_valid(corridor) and is_instance_valid(route_context):
		highway_lights=preload("res://game/yozgand/route_highway_lights.gd").new()
		highway_lights.name="RouteHighwayStreetLights"
		add_child(highway_lights)
		if not highway_lights.setup(self,route_context,plants,west_orchard,lamps,roads,shelter_records,barriers,rural.pole_positions):
			highway_lights.queue_free();highway_lights=null
	counts = {
		"source_footprints": data["buildings"].size(), "replacement_footprints": excluded.size(),
		"planned_exteriors": data["buildings"].size() - excluded.size(), "family_interiors": homes["placements"].size(),
		"public_sites": civic.size(), "streets": streets_report, "exteriors": shell_report, "foliage": foliage_report, "verge_clusters": verge_clusters, "rural_details": rural_report, "street_courts": yard_report,
	}
	counts["route_fitted_exterior_proxies"] = route_fit_count
	counts["western_orchard"] = orchard_report
	counts["western_exterior_candidates"] = WEST.DATA.data.buildings.size()
	counts["western_added_street_m"] = WEST.MANIFEST.data.road_m
	counts["corridor_m"] = corridor.length_m if is_instance_valid(corridor) else 0.0
	counts["panj_destination"] = is_instance_valid(panj)
	counts["roadside_candidates"] = route_context.admitted if is_instance_valid(route_context) else 0
	counts["side_water"] = hydro_count
	counts["school_threshold"] = threshold_report
	build_ok = true
	build_stage = "ready"
	initial_build_finished.emit(true)

func _initial_build_failure(reason: String) -> void:
	build_stage = "failed"
	push_error(reason)
	initial_build_finished.emit(false)

func height_local(x: float, z: float) -> float:
	return terrain.height_local(x, z) if is_instance_valid(terrain) else 0.0

func arrival_marker() -> Vector3:
	return Vector3(-150.0, height_local(-150.0, -18.0) + 0.12, -18.0)

func install_trunk_contacts(include_solo_utilities:=false)->void:
	if is_instance_valid(solid_landscape):return
	solid_landscape=preload("res://game/yozgand/solid_landscape.gd").new()
	solid_landscape.name="NearbyWoodyStems"
	add_child(solid_landscape)
	solid_landscape.setup(self,include_solo_utilities)
	if is_instance_valid(route_context):route_context.install_solo_road_wood()

func install_solo_landscape()->void:
	install_trunk_contacts(true)
	preload("res://game/yozgand/props/dry_utility_foothold.gd").install(get_node_or_null("CivicDestinations/water") as Node3D)
	if is_instance_valid(corridor):solo_route_signs=corridor.get_node_or_null("RouteRoadsideDetails")

const PAVEMENT_WETNESS := &"district_pavement_wetness"
var district_rain_amount := 0.0
var district_pavement_wetness := 0.0
var _village_pavement: ShaderMaterial

# Local atmosphere only. The district contact map/tires never read this state.
func set_district_weather(rain: float, wetness: float) -> void:
	district_rain_amount = rain
	if district_pavement_wetness == wetness: return
	district_pavement_wetness = wetness
	if not is_instance_valid(_village_pavement):
		var surface := get_node_or_null("RoadsFieldsAndRills/RoadFieldSurface") as MeshInstance3D
		if is_instance_valid(surface) and surface.mesh != null:
			_village_pavement = surface.mesh.surface_get_material(0) as ShaderMaterial
	if is_instance_valid(_village_pavement):
		_village_pavement.set_shader_parameter(PAVEMENT_WETNESS, wetness)
	if is_instance_valid(corridor) and is_instance_valid(corridor.road_mat):
		corridor.road_mat.set_shader_parameter(PAVEMENT_WETNESS, wetness)
	if is_instance_valid(panj): panj.set_pavement_wetness(wetness)

func set_visit_focus(at: Vector3) -> void:
	if is_instance_valid(highway_lights):highway_lights.update_focus(at)
	if is_instance_valid(dehbaland_homes):dehbaland_homes.update_focus(at)
	if is_instance_valid(west_neighborhood):west_neighborhood.update_focus(at)
	if is_instance_valid(settlement_plants):settlement_plants.update_focus(at)
	if is_instance_valid(panj_quarter):panj_quarter.update_focus(at)
	if is_instance_valid(solid_landscape):solid_landscape.update_focus(at)
	if is_instance_valid(solo_route_signs):solo_route_signs.update_solo_contacts(at)
	if is_instance_valid(corridor):
		corridor.set_focus(at)
		if is_instance_valid(visual_valley) and _valley_field_revision!=corridor.field_revision:
			visual_valley.sync_native_ground(corridor.fields)
			_valley_field_revision=corridor.field_revision
	if is_instance_valid(route_context):
		route_context.update_focus(at)
	if is_instance_valid(panj):
		panj.update_focus(at)
	if is_instance_valid(family_layer) and family_layer.has_method("set_collision_focus"):
		family_layer.set_collision_focus(at.x, at.z)

func valid_visit_position(at: Vector3) -> bool:
	if not at.is_finite():
		return false
	# The village grid is a sufficient member of this union. No road-segment
	# search is needed to rediscover membership while already in the village.
	if is_instance_valid(terrain) and absf(at.x)<955.0 and absf(at.z)<955.0:return true
	if is_instance_valid(panj_quarter) and panj_quarter.contains(at):return true
	if is_instance_valid(panj) and panj.contains_position(at):
		return true
	if is_instance_valid(corridor) and corridor.contains_position(at):
		return true
	return false

func visit_floor_at(x: float, z: float) -> float:
	if is_instance_valid(panj) and panj.contains_ground(x, z):
		return panj.height_at(x, z)
	if is_instance_valid(panj_quarter) and is_instance_valid(panj_quarter.access):
		var deck_y:float=panj_quarter.access.support_y(Vector2(x,z))
		if is_finite(deck_y):return deck_y
	if is_instance_valid(corridor):
		var y: float = corridor.height_at(x, z)
		if is_finite(y):
			return y
	return height_local(x, z)
