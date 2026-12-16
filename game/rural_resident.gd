extends "res://game/village_resident.gd"
## Same physical capsule and authored motion as the established household NPC.
## RuralLife owns food, work and durable history across near/far transitions.
var hunger := 0.22
var job := "garden"
var site_id := ""
var food_carried := 0

func _ready() -> void:
	super._ready()
	if visuals_enabled:
		if avatar != null and ecosystem != null and ecosystem.get("profiles") is Array:
			preload("res://game/household_appearance.gd").equip(avatar, actor_id, ecosystem.profiles)
		var prop:=preload("res://game/rural_carry_visual.gd").new()
		prop.setup(self,ecosystem.player if ecosystem!=null else null)
		add_child(prop)

func lending_offer() -> String:
	if bool(get_meta("npc_trip_active",false)):return ""
	for vehicle in get_tree().get_nodes_in_group("orom_owned_vehicle"):
		if str(vehicle.get("owner_id"))==actor_id and not bool(vehicle.get("guest_access")):
			return str(vehicle.get("vehicle_id"))
	return ""
