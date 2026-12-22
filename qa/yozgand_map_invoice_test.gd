extends SceneTree
## Existing Solo title and real map taps, anchored to the real bazaar catalog.
const Day=preload("res://game/yozgand/market_day.gd")
const Rural=preload("res://game/rural_layout.gd")
var n:=0
var failed:=0
func _initialize()->void:run.call_deferred()

func check(ok:bool,label:String)->bool:
	n+=1
	if not ok:failed+=1;printerr("FAIL ",label)
	return ok

func tap_at(node:Control,p:Vector2)->void:
	for held in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.pressed=held;e.index=0;e.position=root.get_final_transform()*node.get_global_transform_with_canvas()*p
		Input.parse_input_event(e);Input.flush_buffered_events()
		await process_frame

func run()->void:
	root.size=Vector2i(640,360)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	var game:=current_scene
	var b:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(b),"stock Solo title"):end();return
	await tap_at(b,b.size*.5)
	var s:CanvasLayer
	for _i in 1700:
		await process_frame
		s=game.get("session")
		if is_instance_valid(s) and s.active() and not game._loading:break
	if not check(is_instance_valid(s) and s.active(),"real Solo assembled"):end();return
	var map:Control=s.district_map
	var director:Node=s.world.get_node_or_null("DistrictMarketLife")
	var clock:RefCounted=director.clock
	var first:Vector3=s.visitor.global_position
	await tap_at(map,map.mini_center())
	check(map.is_large_open() and not map.invoice_destination().is_finite(),"opening normal map starts without an unaccepted objective")
	map.close_map()
	clock.advance(513.-Day.START)
	var shift:Dictionary=Day.at(clock.now())
	check(clock.handle_docket(&"loader",shift)==&"accepted","genuine errand ledger accepts one stock invoice")
	check(not map.invoice_pin_pixel().is_finite(),"small round overlay never carries the task marker")
	await tap_at(map,map.mini_center())
	var panj:Node3D=s.world.panj
	var gate:Vector3=panj.to_global(Rural.CHASHMASOR_BAZAAR.entrance-panj.LEGACY_ARRIVAL)
	var expected:=Vector2(gate.x,gate.z)
	check(map.is_large_open() and map.invoice_destination().is_equal_approx(expected),"full map points to the actual bazaar even before Panj streams")
	check(map.invoice_pin_pixel().is_finite() and map.world_at(map.invoice_pin_pixel()).distance_to(expected)<.01,
		"shown marker round-trips to the exact destination at normal full-district scale")
	var p:Vector2=map.invoice_pin_pixel()
	var before:=s.visitor.global_position as Vector3
	await tap_at(map,p)
	check(map.is_large_open() and s.visitor.global_position.distance_to(before)<.045 and clock.docket_day>=0,
		"tapping objective does not move the player, accept or complete the task")
	check(map.get_child_count()==2,"no extra map button was introduced")
	await tap_at(map,map.close_button.position+map.close_button.size*.5)
	check(not map.is_large_open() and not map.invoice_pin_pixel().is_finite(),"existing X closes actual touch map")
	check(clock.handle_docket(&"seller",shift)==&"paid","genuine completion clears active invoice")
	await tap_at(map,map.mini_center())
	check(map.is_large_open() and not map.invoice_pin_pixel().is_finite() and s.visitor.global_position.distance_to(first)<.15,
		"no stale map marker and no teleport after delivery")
	end()

func end()->void:
	print("INVOICE_MAP_NATIVE ",n-failed,"/",n)
	quit(0 if failed==0 else 1)
