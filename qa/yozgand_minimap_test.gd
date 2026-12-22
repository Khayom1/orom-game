extends SceneTree
## Native input goes through the root viewport (not a direct call to the handler).
const Rural = preload("res://game/rural_layout.gd")
var checks:=0
var failures:=0
var events: Array[bool] = []
var button_presses:=0
var map: Control
func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("DISTRICT_MAP_FAIL: ",label)
func ticks(n: int) -> void:
	for _i in n:
		await physics_frame
func touch(id:int,p:Vector2,down:bool,canceled:=false) -> void:
	var e:=InputEventScreenTouch.new()
	e.device=0
	e.index=id
	e.position=map.get_global_transform_with_canvas()*p
	e.pressed=down
	e.canceled=canceled
	root.push_input(e,true)
func drag(id:int,p:Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.device=0
	e.index=id
	e.position=map.get_global_transform_with_canvas()*p
	root.push_input(e,true)
func mouse_button(p:Vector2,key:MouseButton,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.device=0
	e.position=map.get_global_transform_with_canvas()*p
	e.button_index=key
	e.pressed=down
	root.push_input(e,true)
func run() -> void:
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
	for _i in 1600:
		await physics_frame
		var pending:CanvasLayer=current_scene.get("session")
		if is_instance_valid(pending) and is_instance_valid(pending.get("district_map")) and is_instance_valid(pending.get("visit_controls")) and pending.visit_controls.enabled:
			break
	var s:CanvasLayer=current_scene.get("session")
	map=s.get("district_map")
	if not is_instance_valid(map):
		printerr("DISTRICT_MAP_FAIL: not mounted in primary game")
		quit(2)
		return
	var actor: Node3D=s.visitor
	var controls:Control=s.visit_controls
	var tr:Node3D=s.world.corridor
	var mini:Vector2=map.mini_center()
	var c:Vector2=map.size*.5
	var close:Button=map.get_node("CloseMap")
	var locate:Button=map.get_node("LocatePlayer")
	check(map.is_visible_in_tree() and not map.is_large_open() and not close.visible,"collapsed gameplay HUD")
	check(mini.x<map.size.x*.25 and mini.y<map.size.y*.25 and mini.x>=map.mini_radius() and mini.y>=map.mini_radius(),"circle within upper left")
	check(not s.menu_button.get_global_rect().intersects(Rect2(mini-Vector2.ONE*map.mini_radius(),Vector2.ONE*map.mini_radius()*2)),"no options overlap")
	check(map.route_points.size()==tr.frames.size() and map.route_points.size()>1000,"all real route vertices")
	for j in [0,tr.frames.size()/2,tr.frames.size()-1]:
		var v:Vector3=tr.to_global(tr.frames[j])
		check(map.route_points[j].distance_to(Vector2(v.x,v.z))<.002,"route coordinate "+str(j))
	check(map.pins.size()==14,"eight village / six Panj civic entrances")
	var gate:Vector3=s.world.panj.to_global(Rural.CHASHMASOR_HOSPITAL.entrance-s.world.panj.LEGACY_ARRIVAL)
	var found:=false
	for pin in map.pins:
		if pin.label=="Беморхона" and pin.p.distance_to(Vector2(gate.x,gate.z))<.002:found=true
	check(found,"Panj hospital actual entrance transform")
	check(map.lines.size()>500,"native streets, shells, lots and fields")
	_test_draw_index()
	map.map_open_changed.connect(func(state:bool): events.append(state))
	close.pressed.connect(func(): button_presses+=1)
	# The gate enables controls before the avatar's initial fall settles.
	for _i in 120:
		if actor.is_on_floor():break
		await physics_frame
	check(actor.is_on_floor(),"avatar grounded before isolating map input")
	await ticks(4)
	var old_pose:=actor.global_position
	var old_yaw:float=actor.yaw
	check(map.player_point().distance_to(Vector2(old_pose.x,old_pose.z))<.001,"live visitor tracked")
	check(map._facing().distance_to(Vector2(-sin(old_yaw),-cos(old_yaw)))<.001,"initial player heading, not body origin")
	touch(6,mini,true)
	drag(6,mini+Vector2(30,0))
	touch(6,mini,false)
	check(not map.is_large_open(),"drag across mini is not tap")
	touch(6,mini,true)
	touch(6,mini,false,true)
	check(not map.is_large_open(),"canceled touch stays closed")
	touch(6,mini,true)
	touch(6,mini,false)
	check(map.is_large_open() and controls.menu_open and events==[true],"actual HUD tap opens and locks controls")
	check(close.is_visible_in_tree() and close.text=="×" and close.size.x>=48 and close.size.y>=48 and close.get_rect().get_center().x>map.size.x*.75,"visible reachable upper right X")
	var before:Vector2=map.map_center
	var z:float=map.zoom
	touch(2,c,true)
	drag(2,c+Vector2(28,15))
	touch(2,c+Vector2(28,15),false)
	check(map.map_center.distance_to(before-Vector2(28,15)/z)<.04,"one finger drag exact metre conversion")
	var left:=c+Vector2(-60,0)
	var right:=c+Vector2(60,0)
	var end:=c+Vector2(150,40)
	var anchor:Vector2=map.world_at((left+right)*.5)
	touch(7,left,true)
	touch(11,right,true)
	drag(11,end)
	check(map.zoom>z,"two real finger IDs enlarge map")
	check(map.world_at((left+end)*.5).distance_to(anchor)<.04,"moving pinch centroid anchored in world")
	var zoomed:float=map.zoom
	drag(11,right)
	check(map.zoom<zoomed and absf(z-map.zoom)<.0001,"reverse pinch reduces map")
	touch(11,right,false)
	var after:Vector2=map.map_center
	drag(7,left+Vector2(9,11))
	check(map.map_center.distance_to(after-Vector2(9,11)/map.zoom)<.04,"remaining finger pans without jump")
	touch(7,left+Vector2(9,11),false)
	touch(9,c,true)
	touch(9,c,false)
	check(map.is_large_open() and button_presses==0,"ordinary tap does not close or travel")
	mouse_button(c,MOUSE_BUTTON_WHEEL_UP,true)
	check(map.zoom>z,"desktop wheel works")
	touch(4,locate.get_rect().get_center(),true)
	touch(4,locate.get_rect().get_center(),false)
	check(map.map_center.distance_to(map.player_point())<.002 and map.zoom>=.48,"recenter changes chart only")
	await ticks(4)
	check(actor.global_position.distance_to(old_pose)<.02 and absf(actor.yaw-old_yaw)<.001,"modal gestures moved neither actor nor camera")
	check(controls.move_vector.is_zero_approx() and controls.look_delta.is_zero_approx() and controls.movement_finger<0 and controls.look_finger<0,"no joystick or camera ownership")
	touch(12,c,true)
	touch(10,close.get_rect().get_center(),true)
	touch(10,close.get_rect().get_center(),false)
	check(events==[true,false] and button_presses==1 and not close.visible and not map.is_large_open() and map.is_visible_in_tree(),"pressing actual X returns to small map")
	drag(12,c+Vector2(28,0))
	touch(12,c+Vector2(28,0),false)
	check(not controls.menu_open and controls.movement_finger<0 and controls.look_finger<0 and controls.look_delta.is_zero_approx(),"closing retires outstanding modal fingers")
	var stick:Vector2=controls.stick_rest()
	touch(3,stick,true)
	drag(3,stick+Vector2(0,-46))
	check(controls.movement_finger==3 and controls.move_vector.length()>.1,"touch outside closed map reaches gameplay")
	await ticks(20)
	touch(3,stick+Vector2(0,-46),false)
	var now:=actor.global_position
	check(Vector2(now.x,now.z).distance_to(Vector2(old_pose.x,old_pose.z))>.1 and map.player_point().distance_to(Vector2(now.x,now.z))<.002,"minimap follows actual gameplay movement after close")
	mouse_button(mini,MOUSE_BUTTON_LEFT,true)
	mouse_button(mini,MOUSE_BUTTON_LEFT,false)
	check(map.is_large_open(),"circle remains reopenable with mouse")
	mouse_button(close.get_rect().get_center(),MOUSE_BUTTON_LEFT,true)
	mouse_button(close.get_rect().get_center(),MOUSE_BUTTON_LEFT,false)
	check(not map.is_large_open() and events==[true,false,true,false] and button_presses==2,"mouse closes via same actual button")
	print("YOZGAND_MINIMAP ",checks-failures,"/",checks,"; frames=",map.route_points.size(),"; lines=",map.lines.size(),"; pins=",map.pins.size())
	current_scene.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)


func _visible_ids(candidates: Array[int], area: Rect2, scale_m: float) -> Array[int]:
	var out: Array[int] = []
	for i in candidates:
		var line: Dictionary = map.lines[i]
		if area.intersects(line.box, true) and not (scale_m < .15 and (line.layer == map.Layer.BUILDING or line.layer == map.Layer.WALK)):
			out.append(i)
	return out

func _test_draw_index() -> void:
	var all: Array[int] = []
	for i in map.lines.size(): all.append(i)
	var queries: Array[Rect2] = []
	var scales: Array[float] = []
	var mesh: PackedVector2Array = map.route_points
	var radius: float = map.mini_radius() / map.MINI_SCALE
	var count := 512
	for i in count:
		var at := mesh[roundi(float(i) / (count - 1) * (mesh.size() - 1))]
		var half := Vector2.ONE * radius
		var zoom_: float = map.MINI_SCALE
		if i % 4 == 0:
			at += Vector2(float(i % 13 - 6) * 29., float(i % 11 - 5) * 36.)
		elif i % 4 == 1:
			zoom_ = .06 + float(i % 15) * .1
			half = map.size * .5 / zoom_
		queries.append(Rect2(at - half, half * 2.))
		scales.append(zoom_)
	# Explicit boundary and overflow cases; Rect2's border is inclusive.
	for x in range(-4, 9):
		queries.append(Rect2(Vector2(float(x) * map.MAP_CELL, -map.MAP_CELL), Vector2.ONE * map.MAP_CELL))
		scales.append(.48)
	queries.append(map.extent.grow(5.))
	scales.append(.1)
	var indexed_boxes := 0
	var full_boxes := 0
	var matched := true
	for j in queries.size():
		var ids: Array[int] = map._map_line_ids(queries[j])
		if _visible_ids(ids, queries[j], scales[j]) != _visible_ids(all, queries[j], scales[j]):
			matched = false
		if scales[j] == map.MINI_SCALE:
			indexed_boxes += ids.size()
			full_boxes += all.size()
	check(matched, "exact ordered draw paths for 526 route, zoom and cell boundary views")
	check(full_boxes > 0 and indexed_boxes * 3 < full_boxes,"moving minimap tests fewer than one third of original boxes")
	var original: Array[int] = []
	var indexed: Array[int] = []
	for batch in 5:
		for order in 2:
			var indexed_run := (batch + order) % 2 == 0
			var begin := Time.get_ticks_usec()
			for j in queries.size():
				if scales[j] != map.MINI_SCALE: continue
				var ids: Array[int] = map._map_line_ids(queries[j]) if indexed_run else all
				_visible_ids(ids, queries[j], scales[j])
			(indexed if indexed_run else original).append(Time.get_ticks_usec() - begin)
	original.sort()
	indexed.sort()
	print("OROM_MAP_CPU_PROOF ", JSON.stringify({"queries":queries.size(),"full_boxes":full_boxes,"indexed_boxes":indexed_boxes,"original_median_us":original[2],"indexed_median_us":indexed[2],"not_device_fps":true}))
