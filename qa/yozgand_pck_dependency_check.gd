extends SceneTree
## External probe. Only run from an empty project directory via verify_district_pck.sh.
## Missing hard dependencies used to let the title load and leave Solo unplayable.

const MAIN := "res://game/yozgand/district_main.tscn"
const CHARACTER_MIPS := {
	"res://assets/panj_workwear/grocer.webp": 10,
	"res://assets/panj_workwear/hospital.webp": 10,
	"res://assets/panj_workwear/pharmacy.webp": 10,
	"res://assets/panj_workwear/seller.webp": 10,
	"res://assets/characters/textures/player_m017_body_color.png": 10,
	"res://assets/characters/textures/player_m017_head_color.png": 10,
	"res://assets/characters/textures/kamol_m002_body_color.png": 10,
}
const REQUIRED := {
	"res://assets/yozgand_real/field_swale.gd": "GDScript",
	"res://assets/yozgand_real/streets.gd": "GDScript",
	"res://game/yozgand/district_minimap.gd": "GDScript",
	"res://game/yozgand/panj_lower_homes.gd": "GDScript",
	"res://game/yozgand/panj_lower_homes.scn": "PackedScene",
	"res://game/yozgand/panj_market_customers.gd": "GDScript",
	"res://game/yozgand/panj_market_taxi.gd": "GDScript",
	"res://game/yozgand/panj_workwear.gd": "GDScript",
	"res://assets/panj_workwear/grocer.webp": "CompressedTexture2D",
	"res://assets/panj_workwear/hospital.webp": "CompressedTexture2D",
	"res://assets/panj_workwear/pharmacy.webp": "CompressedTexture2D",
	"res://assets/panj_workwear/seller.webp": "CompressedTexture2D",
	"res://game/yozgand/paved_after_rain.gdshaderinc": "ShaderInclude",
	"res://game/yozgand/district_weather.gd": "GDScript",
	"res://game/yozgand/district_drizzle.gdshader": "Shader",
	"res://assets/yozgand_real/streets_surface.gdshader": "Shader",
	"res://game/yozgand/route_surface.gdshader": "Shader",
	"res://game/yozgand/route_ground.gdshader": "Shader",
	"res://game/yozgand/route_corridor.gd": "GDScript",
	"res://assets/yozgand_real/courtyard_set.gd": "GDScript",
	"res://assets/yozgand_real/exterior.gdshader": "Shader",
	"res://game/yozgand/region_sky.gdshader": "Shader",
	"res://game/yozgand/panj_reception_footpath.gdshader": "Shader",
	"res://assets/characters/textures/player_m017_body_color.png": "CompressedTexture2D",
	"res://assets/characters/textures/player_m017_head_color.png": "CompressedTexture2D",
	"res://assets/characters/textures/kamol_m002_body_color.png": "CompressedTexture2D",
	"res://assets/panj_housing/H18/h18_window_return.gdshader": "Shader",
	"res://assets/panj_yozgand/mosque/ayvon_entry_spill.gd": "GDScript",
	"res://game/yozgand/visit_lighting.gd": "GDScript",
	"res://game/yozgand/panj_school_pavers.gdshader": "Shader",
	"res://game/yozgand/panj_arrival_surface.gdshader": "Shader",
	"res://assets/yozgand_real/wall_root_ecology.gd": "GDScript",
	"res://game/yozgand/panj_civic_arrival.gd": "GDScript",
	"res://assets/yozgand_real/verge_understory.gd": "GDScript",
	"res://game/yozgand/solo_openings.gd": "GDScript",
	"res://game/yozgand/props/dry_utility_foothold.gd": "GDScript",
	"res://game/yozgand/props/solo_glass_pane.gd": "GDScript",
	"res://game/yozgand/props/solo_cargo_contact.gd": "GDScript",
	"res://game/yozgand/props/salvaged_casement.gd": "GDScript",
	"res://game/yozgand/solo_ground_traces.gd": "GDScript",
	"res://game/yozgand/sole_print.gdshader": "Shader",
	"res://game/yozgand/tire_dust.gdshader": "Shader",
	"res://game/yozgand/solid_landscape.gd": "GDScript",
	"res://game/yozgand/world_contact.gd": "GDScript",
	"res://game/yozgand/ground_step.gd": "GDScript",
	"res://game/yozgand/crouch_motion.gd": "GDScript",
	"res://game/yozgand/world_contact_catalog.gd": "GDScript",
	"res://game/yozgand/roadside_shallow_film.gdshader": "Shader",
	"res://game/npc.gd": "GDScript",
	"res://game/npc_obstacle_steering.gd": "GDScript",
	"res://game/yozgand/solo_verge_walk.gd": "GDScript",
	"res://game/yozgand/district_market_life.gd": "GDScript",
	"res://game/yozgand/market_day.gd": "GDScript",
	"res://game/yozgand/market_checkpoint.gd": "GDScript",
	"res://game/yozgand/fleet/runtime/stage/impact_finish.gdshader": "Shader",
	"res://game/yozgand/solo_verge_resident.gd": "GDScript",
	"res://assets/characters/player.glb": "PackedScene",
	"res://assets/characters/player_arms.glb": "PackedScene",
	"res://assets/characters/kamol.glb": "PackedScene",
	"res://game/yozgand/yozgand_real.tscn": "PackedScene",
	"res://game/people/district_people.gd": "GDScript",
	"res://game/people/village_classroom.gd": "GDScript",
	"res://game/people/village_passage.gd": "GDScript",
	"res://game/people/village_home_verge.gd": "GDScript",
	"res://game/people/village_route_follower.gd": "GDScript",
	"res://game/yozgand/panj_service_traffic.gd": "GDScript",
	"res://game/yozgand/west_shared_taxi.gd": "GDScript",
	"res://game/yozgand/district_room_civilians.gd": "GDScript",
	"res://game/yozgand/west_neighborhood.gd": "GDScript",
	"res://assets/yozgand_west/base.scn": "PackedScene",
	"res://assets/panj_quarter/base.scn": "PackedScene",
	"res://game/yozgand/panj_quarter.gd": "GDScript",
	"res://game/yozgand/room_weather.gd": "GDScript",
	MAIN: "PackedScene",
}

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	if ProjectSettings.get_setting("application/run/main_scene", "") != MAIN:
		printerr("PCK_DEP_FAIL expected the district start scene from the mounted pack")
		quit(1)
		return
	var failures := 0
	var checked := 0
	for path: String in REQUIRED:
		var type: String = REQUIRED[path]
		checked += 1
		if not ResourceLoader.exists(path, type):
			failures += 1
			printerr("PCK_DEP_FAIL missing ", path)
			continue
		var item := ResourceLoader.load(path, type)
		if item == null or not item.is_class(type) or (item is Script and not item.can_instantiate()):
			failures += 1
			printerr("PCK_DEP_FAIL cannot load ", type, " ", path)
			continue
		if CHARACTER_MIPS.has(path):
			var image := (item as Texture2D).get_image()
			if image == null or image.get_size() != Vector2i(1024,1024) or image.get_mipmap_count() != CHARACTER_MIPS[path]:
				failures += 1
				printerr("PCK_DEP_FAIL original-size 10-level mip chain required ", path)
				continue
		print("PCK_DEP_PASS ", path)
	# These arbitrary binary files do not appear in the Godot resource graph.
	# A stale raw pack + current art index can pass every scene/script test
	# while both (identically sourced) Corollas silently fail to spawn.
	var bank = load("res://game/yozgand/fleet/runtime/stage/stage_visual.gd").new()
	for model: String in ["opel_astra_g","toyota_corolla_s_2012"]:
		for role: String in ["premium_near","premium_far"]:
			checked += 1
			# Use the actual game's bounded decompressor, hash and GLTF loader.
			var model_root := bank._source(model,role) as Node3D
			var loaded := is_instance_valid(model_root) and not model_root.find_children("*", "MeshInstance3D", true, false).is_empty()
			if is_instance_valid(model_root): model_root.free()
			if not loaded:
				failures += 1
				printerr("PCK_DEP_FAIL raw fleet data/mesh mismatch ", model, " ", role)
			else: print("PCK_DEP_PASS raw fleet ", model, " ", role)
	# Validate string-addressed resources as well as explicit preloads. Don't
	# keep dozens of actor/roof meshes resident during this closure probe.
	var west_json:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/yozgand_west/cells.json"))
	var west:Dictionary=west_json if west_json is Dictionary else {}
	var lines_json:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://game/people/dialogue.json"))
	var lines:Dictionary=lines_json if lines_json is Dictionary else {}
	var dynamic := {
		"res://game/people/NOTICE.txt": "",
		"res://game/yozgand/WEST-APPROACH.md": "",
		"res://game/people/roster.json": "",
		"res://game/people/chairs.json": "",
	}
	checked+=2
	if west.get("cells",[]).is_empty():
		failures+=1;printerr("PCK_DEP_FAIL missing west tile inventory")
	if lines.is_empty():
		failures+=1;printerr("PCK_DEP_FAIL missing Tajik dialogue inventory")
	for cell:Dictionary in west.get("cells",[]):
		dynamic["res://assets/yozgand_west/"+str(cell.file)]="PackedScene"
	var quarter_json:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/panj_quarter/cells.json"))
	var quarter:Dictionary=quarter_json if quarter_json is Dictionary else {}
	checked+=1
	if quarter.get("cells",[]).is_empty():
		failures+=1;printerr("PCK_DEP_FAIL missing Panj tile inventory")
	for cell:Dictionary in quarter.get("cells",[]):
		dynamic["res://assets/panj_quarter/"+str(cell.file)]="PackedScene"
	dynamic["res://game/yozgand/PANJ-QUARTER.md"]=""
	for title:String in lines:
		for phrase in lines[title].size():
			dynamic["res://game/people/voices/%s_%d.res"%[title,phrase]]="AudioStream"
	for actor:String in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04"]:
		for tier in range(2):
			dynamic["res://game/people/rigs/%s_LOD%d.scn"%[actor,tier]]="PackedScene"
	for actor:String in ["F01M03","F01M04","F02M04"]:
		for pose:String in ["listen","write"]:
			dynamic["res://game/people/rigs/%s_%s.res"%[actor,pose]]="ArrayMesh"
	for path:String in dynamic:
		checked+=1
		var kind:String=dynamic[path]
		if not (FileAccess.file_exists(path) if kind.is_empty() else ResourceLoader.exists(path,kind)):
			failures+=1;printerr("PCK_DEP_FAIL missing dynamic asset ",path)
	print("PCK_DEPENDENCIES ", checked - failures, "/", checked)
	quit(0 if failures == 0 else 1)
