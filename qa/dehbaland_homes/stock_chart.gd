extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 if not check(await mount_solo(),"stock title and Solo touch"):quit(1);return
 var map=game.session.district_map
 var center:=Vector2(-292,432);var area:=Rect2(-452,292,348,296)
 check(not map.large and map._home_chart.size()==6 and map._visible_home_plots(area,3.).is_empty(),"six canonical game plots in registry; normal round HUD unchanged")
 var original_map_nodes:int=map.get_child_count();var ids:=world.get_node("DehbalandHouseholds").get_instance_id()
 map.open_map();await ticks(5)
 map.map_center=center;map.zoom=2.9;map.queue_redraw()
 var plots:Array[Dictionary]=map._visible_home_plots(area,map.zoom);var blocked:Array[Rect2]=[]
 var labels:Array[Dictionary]=map._home_numbers(plots,map.get_theme_default_font(),Vector2(640,360),center,2.9,blocked)
 check(map.large and plots.size()==6 and labels.size()==6,"standard open district chart with six numbers at local zoom")
 map.zoom=.70;check(map._visible_home_plots(area,map.zoom).is_empty(),"district overview remains uncluttered")
 map.close_map();await ticks(5)
 check(not map.large and map.get_child_count()==original_map_nodes and map._visible_home_plots(area,3.).is_empty(),"close returns directly to the same moving minimap, no extra controls")
 check(world.get_node("DehbalandHouseholds").get_instance_id()==ids and game.session.fleet.cars.size()==4,"chart did not load homes or replace world/fleet")
 print("DEHB_PACK_CHART ",JSON.stringify({"checks":checks,"failed":failures,"chart_lines":map.lines.size(),"open_view_number_count":labels.size(),"extra_nodes":map.get_child_count()-original_map_nodes,"live_building_scenes_at_start":world.get_node("DehbalandHouseholds").loads}))
 game.return_to_menu();await ticks(20);quit(1 if failures else 0)
