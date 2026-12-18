extends Node3D
## User-selected settlement footprint, adapted as an OROM level. Axis x east, z south.
## Roads/terrain are relative to the mosque, never imposed over the legacy main heightfield.

const TERRAIN: PackedScene = preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const STREETS: Script = preload("res://assets/yozgand_real/streets.gd")
const SHELLS: Script = preload("res://assets/yozgand_real/exterior_kit.gd")
const FAMILY: Script = preload("res://world/yozgand/family_placer.gd")
const FOLIAGE: Script = preload("res://assets/yozgand_real/foliage.gd")
const BASE := "res://game/yozgand/"
var terrain: Node3D
var family_layer: Node3D
var build_ok := false
var counts: Dictionary = {}

func _ready() -> void:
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
	terrain.configure_pads(pads)
	add_child(terrain)
	var elevation := Callable(terrain, "height_local")
	$VisitSpawn.position = arrival_marker()
	$VisitSpawn.rotation.y = -PI * 0.5
	var roads: Array = data["roads"].duplicate(true)
	for site in civic:
		roads.append({"id": "service:" + str(site["id"]), "kind": "footway", "width_m": 1.7, "points": [site["gate"], site["join"]]})
	var road_mesh: Node3D = STREETS.new()
	road_mesh.name = "RoadsFieldsAndRills"
	add_child(road_mesh)
	var streets_report: Variant = road_mesh.build(roads, data["fields"], elevation, {"north_ditch": data["north_ditch"]})
	var family_homes: Node3D = FAMILY.new()
	family_layer = family_homes
	family_homes.name = "TwentyEnterableFamilyHomes"
	add_child(family_homes)
	if not family_homes.build(homes["placements"], elevation):
		push_error("Yozgand's family placement failed")
		return
	if not family_homes.make_approaches(homes["placements"], elevation):
		push_error("Yozgand's family gate approaches failed")
		return
	for home in homes["placements"]:
		roads.append({"id": "home:" + str(home["address"]), "kind": "footway", "width_m": 1.45, "points": [home["gate_xz"], home["road_join_xz"]]})
	var civic_layer := Node3D.new()
	civic_layer.name = "CivicDestinations"
	add_child(civic_layer)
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
	var background: Node3D = SHELLS.new()
	background.name = "ExteriorOnlyBuildings"
	add_child(background)
	var shell_report: Variant = background.build(data["buildings"], elevation, excluded, (preload(BASE + "frontages.json") as JSON).data)
	var plants: Node3D = FOLIAGE.new()
	plants.name = "OrchardsCourtyardsAndTreeLines"
	add_child(plants)
	data["roads"] = roads
	var foliage_report: Variant = plants.build(data, elevation, barriers)
	counts = {
		"source_footprints": data["buildings"].size(), "replacement_footprints": excluded.size(),
		"planned_exteriors": data["buildings"].size() - excluded.size(), "family_interiors": homes["placements"].size(),
		"public_sites": civic.size(), "streets": streets_report, "exteriors": shell_report, "foliage": foliage_report,
	}
	build_ok = true

func height_local(x: float, z: float) -> float:
	return terrain.height_local(x, z) if is_instance_valid(terrain) else 0.0

func arrival_marker() -> Vector3:
	return Vector3(-150.0, height_local(-150.0, -18.0) + 0.12, -18.0)

func set_visit_focus(at: Vector3) -> void:
	if is_instance_valid(family_layer) and family_layer.has_method("set_collision_focus"):
		family_layer.set_collision_focus(at.x, at.z)
