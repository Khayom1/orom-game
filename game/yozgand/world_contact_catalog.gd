extends RefCounted
## Solo-only acoustic identities for authored native collision shapes. Never
## derives material from an art name or changes collider geometry. Unknown
## shapes of a reviewed compound deliberately use the ordinary masonry bank.
const SOURCE := &"orom_impact_source"
const COMPOUND := &"orom_impact_compound"
const MATERIAL := &"impact_material"
const UNKNOWN := &""
const VILLAGE := {
	"bus": {
		"Solids/C13": [&"wood", &"y.bus.cedar_seat_w"], "Solids/C16": [&"wood", &"y.bus.cedar_seat_e"],
		"Solids/C14": [&"masonry", &"y.bus.seat_support_w"], "Solids/C17": [&"masonry", &"y.bus.seat_support_e"],
	},
	"power": {
		"Static/Hull8": [&"masonry", &"y.power.front_w_base"], "Static/Hull9": [&"metal", &"y.power.front_w_wire"],
		"Static/Hull10": [&"masonry", &"y.power.front_e_base"], "Static/Hull11": [&"metal", &"y.power.front_e_wire"],
		"Static/Hull12": [&"masonry", &"y.power.north_base"], "Static/Hull13": [&"metal", &"y.power.north_wire"],
		"Static/Hull14": [&"masonry", &"y.power.south_base"], "Static/Hull15": [&"metal", &"y.power.south_wire"],
	},
}
const HOME := {
	121: {
		"Static/Hull4": [&"masonry", &"y.121.front_plaster_w"], "Static/Hull7": [&"masonry", &"y.121.front_plaster_e"],
		"Static/Hull50": [&"masonry", &"y.121.stone_doorstep"],
		"Static/Hull51": [&"wood", &"y.121.painted_post_w"], "Static/Hull52": [&"wood", &"y.121.painted_post_e"],
	},
}
const PANJ := {
	"school": {
		"SchoolCollision/ColumnL": [&"masonry", &"p.school.column_l"], "SchoolCollision/ColumnR": [&"masonry", &"p.school.column_r"],
	},
	"public_reception": {
		"ReceptionCollision/RailL": [&"metal", &"p.reception.rail_l"], "ReceptionCollision/RailR": [&"metal", &"p.reception.rail_r"],
		"ReceptionCollision/ColumnL": [&"masonry", &"p.reception.column_l"], "ReceptionCollision/ColumnR": [&"masonry", &"p.reception.column_r"],
	},
	"hospital": {
		"HospitalCollision/RailL": [&"metal", &"p.hospital.rail_l"], "HospitalCollision/RailR": [&"metal", &"p.hospital.rail_r"],
		"HospitalCollision/ColumnL": [&"masonry", &"p.hospital.column_l"], "HospitalCollision/ColumnR": [&"masonry", &"p.hospital.column_r"],
		"HospitalCollision/Landing": [&"masonry", &"p.hospital.stone_landing"],
	},
	"bazaar": {
		"BazaarCollision/WNCounter0": [&"wood", &"p.bazaar.w_n_counter_0"],
		"BazaarCollision/ENCounter0": [&"wood", &"p.bazaar.e_n_counter_0"],
		"BazaarCollision/WSCounter0": [&"wood", &"p.bazaar.w_s_counter_0"],
		"BazaarCollision/ESCounter0": [&"wood", &"p.bazaar.e_s_counter_0"],
	},
	"pharmacy": {
		"PharmacyCollision/FrontL": [&"masonry", &"p.pharmacy.front_l"], "PharmacyCollision/FrontR": [&"masonry", &"p.pharmacy.front_r"],
	},
	"shop": {
		"GroceryCollision/FrontL": [&"masonry", &"p.shop.front_l"], "GroceryCollision/FrontR": [&"masonry", &"p.shop.front_r"],
	},
}
const SIGN_IDS := [&"village_return", &"rb08_join", &"yozgand_turn", &"local_choice_w", &"local_choice_e",
	&"panj_turn", &"panj_entry", &"chapayev_turn", &"final_wayfind"]

static func tag_yozgand(world:Node3D)->void:
	var civics:=world.get_node_or_null("CivicDestinations") as Node3D
	if civics:
		for site:String in VILLAGE:_tag_shapes(civics.get_node_or_null(site),VILLAGE[site])
	var families:Node=world.get("family_layer")
	if families:
		for address:int in HOME:_tag_shapes(families.houses.get(address),HOME[address])

static func tag_panj(site:Node,kind:String)->void:
	if PANJ.has(kind):_tag_shapes(site,PANJ[kind])

static func tag_sign(body:StaticBody3D,sign_key:StringName)->void:
	if sign_key not in SIGN_IDS:return
	body.set_meta(MATERIAL,&"metal")
	body.set_meta(SOURCE,StringName("r.sign."+String(sign_key)))
	body.set_meta(COMPOUND,true)

static func _tag_shapes(site:Node,rows:Dictionary)->void:
	if not is_instance_valid(site):return
	for path:String in rows:
		var shape:=site.get_node_or_null(path) as CollisionShape3D
		# Ignore changed/missing authored geometry without substituting a proxy.
		if shape==null or shape.shape==null or not shape.get_parent() is StaticBody3D:continue
		shape.set_meta(MATERIAL,rows[path][0]);shape.set_meta(SOURCE,rows[path][1])
		shape.get_parent().set_meta(COMPOUND,true)
