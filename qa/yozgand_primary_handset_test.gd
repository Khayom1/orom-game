extends SceneTree
var checks:=0
var errors:=0
func _initialize()->void:go.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: errors+=1;printerr("PRIMARY_HANDSET_FAIL ",label)
func ticks(n:int)->void:
	for _i in n:await physics_frame
func go()->void:
	check(ProjectSettings.get_setting("application/run/main_scene").ends_with("/district_main.tscn"),"default district")
	if OS.get_environment("OROM_DISTRICT_PACK_ONLY")=="1":
		check(not ResourceLoader.exists("res://game/main.tscn"),"coast omitted from Android pack")
		check(not ResourceLoader.exists("res://game/product_world.gd"),"old vehicle/NPC services omitted")
		check(not ResourceLoader.exists("res://game/rural_life.gd"),"old resident runtime omitted")
		check(not ResourceLoader.exists("res://assets/characters/companion.glb"),"unused coastal actor art omitted")
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	await process_frame
	await process_frame
	for _i in 1200:
		await physics_frame
		if is_instance_valid(current_scene.session) and is_instance_valid(current_scene.session.visitor) and current_scene.session.active():break
	if not is_instance_valid(current_scene.session) or not is_instance_valid(current_scene.session.visitor):quit(2);return
	var game:=current_scene as Node3D
	if game==null or not is_instance_valid(game.get("session")):quit(2);return
	var s:CanvasLayer=game.session
	check(s.primary and s.active() and s.world.build_ok,"cold playable village")
	check(s.visitor.global_position.distance_to(s.world.arrival_marker())<2.,"walk from authored village spawn")
	check(root.find_children("RuralLives","",true,false).is_empty() and root.find_children("WorldSystems","",true,false).is_empty(),"no suspended old world")
	check(s.world.family_layer.get_child_count()>=20,"houses still mounted")
	check(s.back_button==null,"no menu link to old world")
	check(s.visit_controls.action_centers().has(&"phone"),"native phone button")
	check(s.handset.phone==null,"no handset initialization on ordinary walk")
	s.handset.directory="user://qa-primary-handset"
	s.visit_controls.action_requested.emit(&"phone")
	await ticks(100)
	var ph:Node3D=s.handset.phone
	if ph==null:quit(2);return
	check(ph.is_open and ph.model.visible and ph.screen_mesh.mesh!=null,"real 3D handset")
	check(not ph.focus_mode and s.viewport.get_camera_3d()==s.visitor.camera,"drawing alone leaves walking camera unchanged")
	s.visit_controls._activate(&"camera")
	await ticks(8)
	check(ph.focus_mode and s.viewport.get_camera_3d()==ph.focus_camera,"focus camera after physical grip")
	check(ph.camera_viewport.world_3d==s.viewport.world_3d,"camera sees district not coast")
	check(ph.store.root=="user://qa-primary-handset","isolated media path")
	var weather_home:=ph.ui.find_child("OpenDistrictWeather",true,false) as Button
	check(is_instance_valid(weather_home),"district has a working dry-weather widget")
	if is_instance_valid(weather_home):
		var point:Vector2=weather_home.get_global_rect().get_center()
		var projected:Vector2=ph.focus_camera.unproject_position(ph.screen_to_global(point))
		check(point.distance_to(ph.screen_coordinates(projected))<1.,"weather widget is visible on the real handset touchscreen")
		for pressed in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.position=projected;event.index=0;event.pressed=pressed
			Input.parse_input_event(event);Input.flush_buffered_events()
			await process_frame
			await process_frame
		check(ph.ui.current_app=="weather","real handset touch opens district weather")
	var report:=ph.ui.find_child("DistrictDryWeather",true,false) as Label
	check(ph.ui.current_app=="weather" and is_instance_valid(report) and report.text=="Бе борон","weather app reports dry district without calling the absent coast forecast")
	check(root.find_children("*Rain*","",true,false).is_empty(),"no rain emitter or overlay mounted in gameplay")
	if OS.get_environment("OROM_DISTRICT_PACK_ONLY")=="1":
		check(not ResourceLoader.exists("res://shaders/rain.gdshader"),"legacy rain shader is absent from district package")

	ph.open_app("maps")
	await ticks(3)
	var map:Control=ph.ui._district_map
	check(is_instance_valid(map) and map.land==s.world and map.route_points.size()>200,"real district route in phone")
	check(map.distance_text().contains("Панҷ"),"district route distance")
	ph.open_app("camera")
	check(ph.camera_viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"actual district camera app")
	ph.open_app("gallery")
	check(ph.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"idle lens paused")
	ph.open_app("notes")
	check(ph.ui.current_app=="notes","native notes app")
	s.visit_controls.action_requested.emit(&"phone")
	await ticks(55)
	check(not ph.is_open and not ph.focus_mode and not ph.model.visible,"reversible pocket gesture")
	check(s.viewport.get_camera_3d()==s.visitor.camera and not s.visit_controls.phone_focus,"camera and touch returned")
	check(ph.camera_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED and ph.screen_viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"no handset rendering when pocketed")
	check(s.options_rows.get_node_or_null("StartDistrictDrive")==null and s.visit_drive==null,"no archived car entry in the primary menu")
	if OS.get_environment("OROM_DISTRICT_PACK_ONLY")=="1":
		check(not ResourceLoader.exists("res://assets/vehicles/sarband_4x4.glb"),"old stock car not packaged")
		for model:String in ["daewoo_nexia","lada_niva_4x4","mercedes_s_class_1999","toyota_prado_120","vaz_2106","vaz_2107","vaz_2110"]:
			check(not FileAccess.file_exists("res://assets/yozgand_fleet/%s.orom"%model),model+" absent from active package")
	print("YOZGAND_PRIMARY_HANDSET ",checks-errors,"/",checks)
	game.queue_free()
	for _i in 30:await process_frame
	quit(1 if errors else 0)
