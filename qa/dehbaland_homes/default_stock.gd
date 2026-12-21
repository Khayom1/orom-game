extends "res://qa/yozgand_world_physics_stress.gd"
## Same exported Android-profile content, without any review setting or argument.
func run()->void:
 if not check(await mount_solo(),"ordinary title and Solo boot"):quit(1);return
 world=game.session.world
 check(world.build_ok and world.family_layer.houses.size()==20,"original village has exactly 20 native home records")
 check(game.session.fleet.cars.size()==4 and game.session.fleet.failures.is_empty(),"original four playable vehicles")
 check(not is_instance_valid(world.get_node_or_null("OptionalDehbalandHouseholds")) and world.staged_households==null,"review architecture does not mount by default")
 actor=game.session.visitor
 var at:=Vector3(-205.11,world.visit_floor_at(-205.11,480.08)+.15,480.08)
 place(at);await ticks(180)
 check(world.staged_households==null and not is_instance_valid(world.get_node_or_null("OptionalDehbalandHouseholds")),"travel to locality does not enable review or spawn its assets")
 print("DEHB_DEFAULT ",checks," failed ",failures)
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
