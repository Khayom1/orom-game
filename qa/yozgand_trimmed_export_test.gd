extends SceneTree
## Run as an external script against the actual Android PCK (not the checkout).
var passed:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if ok:passed+=1
	else:printerr("DISTRICT_TRIM_FAIL ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func run()->void:
	root.size=Vector2i(1280,720)
	for path in [
		"res://assets/surfaces/wood_floor_deck.jpg","res://assets/surfaces/roof_slates_02.jpg",
		"res://assets/vehicles/audio/engine.ogg","res://assets/vehicles/audio/horn.ogg",
		"res://assets/vehicles/audio/latch.ogg","res://assets/vehicles/audio/open.ogg","res://assets/vehicles/audio/tyres.ogg",
		"res://assets/dialogue/tg.json",
		"res://assets/vehicles/instruments/model_patch.json","res://assets/vehicles/instruments/rim_patch.json",
		"res://game/yozgand/corridor-ditch-assessment.json"]:
		check(not FileAccess.file_exists(path) and not ResourceLoader.exists(path),"%s absent from PCK"%path)
	# The notice contains provenance and clip identifiers, not speech media.
	var notice_path:="res://assets/audio/speech.json"
	var notice:Variant=JSON.parse_string(FileAccess.get_file_as_string(notice_path)) if FileAccess.file_exists(notice_path) else {}
	var absent_clips:=notice is Dictionary
	if absent_clips:
		for entry in notice.get("clips",{}):
			for prefix:String in ["res://assets/audio/","res://assets/audio/speech/","res://assets/dialogue/"]:
				var clip_path:=prefix+str(entry)
				if FileAccess.file_exists(clip_path) or ResourceLoader.exists(clip_path):
					absent_clips=false
	check(absent_clips,"speech provenance may remain, but no retired clip is bundled")
	for old_model in ["daewoo_nexia","lada_niva_4x4","mercedes_s_class_1999","toyota_prado_120","vaz_2106","vaz_2107","vaz_2110"]:
		check(not FileAccess.file_exists("res://assets/yozgand_fleet/"+old_model+".orom"),"retired art is not packaged: "+old_model)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(3)
	var game:Node3D=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	check(is_instance_valid(solo),"actual shipped start scene")
	if solo==null:quit(2);return
	solo.pressed.emit()
	var session:CanvasLayer
	for frame in 1600:
		await physics_frame
		session=game.session
		if is_instance_valid(session) and is_instance_valid(session.get("fleet")) and session.fleet.parking_ready and session.visit_controls.enabled:break
	check(is_instance_valid(session) and session.active(),"solo gameplay loads")
	if not is_instance_valid(session):quit(2);return
	var world:Node3D=session.world
	check(world.build_ok and world.family_layer.houses.size()==20,"20 native houses and village geometry")
	check(is_instance_valid(world.corridor) and world.corridor.length_m>7000.,"original passable path to Panj remains mounted")
	check(session.fleet.cars.size()==4,"four current cars load")
	var family_counts:Dictionary={}
	for car:RigidBody3D in session.fleet.cars:
		family_counts[car.model_key]=int(family_counts.get(car.model_key,0))+1
		car.far_visual(false)
		check(car.has_near_visual(),"packed game can instantiate detailed "+str(car.instance_id))
		car.far_visual(true)
		check(not car.has_near_visual() and not car._art.far.is_empty(),"packed game can return to distant "+str(car.instance_id))
	check(family_counts=={"opel_astra_g":2,"toyota_corolla_s_2012":2},"only two rebuilt Opels and two Corollas in the pack roster")
	check(is_instance_valid(session.district_sound) and session.district_sound.get_node("InlandWind").playing,"district ambience still plays")
	var panj:Node3D=world.panj
	check(is_instance_valid(panj) and panj.build_now(),"active Panj plaza and public realm build on arrival")
	check(panj.art.size()==6 and panj.gates.size()==6,"all six civic buildings and entrances")
	var view:=Camera3D.new()
	session.viewport.add_child(view)
	view.current=true
	for kind:String in panj.art:
		var site:Node3D=panj.art[kind]
		view.global_position=site.global_position+Vector3(0.,2.4,13.)
		view.look_at(site.global_position+Vector3.UP*1.7)
		site.update_for_observer(view.global_position)
		var found:=false
		for i in 180:
			if is_instance_valid(site.get("_near")):found=true;break
			await process_frame
		check(found,kind+" full close geometry lands from the Android pack")
	check(ResourceLoader.exists("res://assets/surfaces/japanese_cedar_planks.jpg") 		and ResourceLoader.exists("res://assets/surfaces/dry_river_pebbles_normal.jpg"),"Panj textures retained")
	print("DISTRICT_TRIMMED_EXPORT ",passed,"/",checks)
	game.queue_free()
	await frames(30)
	quit(0 if passed==checks else 1)
