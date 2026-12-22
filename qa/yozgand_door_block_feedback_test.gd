extends "res://qa/yozgand_real_life_cross_region_test.gd"
## Stock title, normal key movement, the actual HUD context touch, real swept shape.
func run()->void:
	root.size=Vector2i(640,360)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tick(5);game=current_scene
	var button:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(button) and button.is_visible_in_tree(),"stock Solo title on small screen"):await finish();return
	await tap_at(root.get_final_transform()*button.get_global_rect().get_center())
	for i in 2500:
		await tick()
		visit=game.get("session")
		if is_instance_valid(visit) and visit.active() and not game._loading and visit.fleet.parking_ready:break
	if not check(is_instance_valid(visit) and visit.active(),"normal title touch mounts Solo"):await finish();return
	world=visit.world;actor=visit.visitor;controls=visit.visit_controls
	var openings:Node=visit.solo_openings
	var row:Dictionary=openings.leaves[3]
	var leaf:AnimatableBody3D=row.body
	var house:=leaf.get_parent_node_3d()
	var z:=-5.12
	var outside:=house.to_global(Vector3(0,.10,z-1.30))
	var inside:=house.to_global(Vector3(0,.10,z+1.60))
	await place(outside)
	var leg:=await along(inside,.16,75)
	check(not leg.arrived and house.to_local(actor.global_position).z<z-.10,"native capsule cannot pass the shut door")
	var standing:=actor.global_position
	var caption_before:String=controls.context_label
	var keys_before:Array=controls.action_centers().keys()
	check(caption_before=="Дар: кушодан" and openings.candidate==3 and await tap_action(&"context"),"real normal context touch from close to the closed leaf")
	await tick(65)
	var hint:String=controls.context_label
	var hold:bool=row.blocked and not row.moving and absf(leaf.rotation.y-float(row.closed))<.0001
	check(hold and standing.distance_to(actor.global_position)<.002,"swept hinge holds at the same angle without moving the visitor")
	var hud_size:Vector2=controls.viewport_size()
	var k:float=controls.control_scale()
	var caption_px:=maxi(12,roundi(16.*k))
	var width_px:=roundi(204.*k)
	var font:=controls.get_theme_default_font()
	var ink:=font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,caption_px).x
	var action_at:Vector2=controls.action_centers().get(&"context",Vector2.INF)
	var left:=action_at.x+(50.*k)-ink
	var right:=action_at.x+50.*k
	check(hint=="Каме ақиб равед" and ink<width_px and left>0. and right<hud_size.x and action_at.y-49.*k-font.get_ascent(caption_px)>0.,"single existing hint text fits into the small viewport context area")
	var repeated:=true
	for i in 3:
		repeated=(await tap_action(&"context")) and repeated
		await tick(7)
		repeated=repeated and controls.context_label==hint and row.blocked and not row.moving and openings._busy.is_empty()
	check(repeated and keys_before==controls.action_centers().keys(),"repeated blocked taps preserve one caption and never restart physics or add touch targets")
	var back:=await along(outside,.15,85)
	await tick(14)
	var retry_caption:String=controls.context_label
	check(back.arrived and retry_caption=="Дар: идомаи кушодан" and row.blocked and absf(leaf.rotation.y-float(row.closed))<.0001,"actual back-off replaces hint with continue only; leaf never opens by itself")
	check(await tap_action(&"context"),"one new touch retries the original opening")
	await tick(68)
	check(row.goal_open and not row.blocked and not row.moving and absf(leaf.rotation.y-float(row.opened))<.01 and controls.context_label!="Каме ақиб равед","first retry after retreat opens cleanly and clears hint")
	var entry:=await along(inside,.15,125)
	var exit:=await along(outside,.15,125)
	check(entry.arrived and exit.arrived and not entry.discontinuous and not exit.discontinuous and placements==1,"native walk enters and leaves the original opening without reposition")
	result={"physical_screen":str(root.size),"logical_hud":str(hud_size),"hint_width_px":ink,"slot_width_px":width_px,"back_off_m":back.distance,"opening_taps_after_retreat":1,"existing_action_count":keys_before.size()}
	print("DOOR_BLOCK_FEEDBACK ",checks-failures,"/",checks," ",JSON.stringify(result))
	await finish()
