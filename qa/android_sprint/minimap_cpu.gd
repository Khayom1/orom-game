extends SceneTree
## Paired, deterministic local queries from a moving world-space map; excludes rendering.
func _initialize()->void:run.call_deferred()
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	var g=current_scene
	g.find_child("SoloButton",true,false).pressed.emit()
	var s:CanvasLayer
	for i in 1500:
		await physics_frame;s=g.session
		if is_instance_valid(s) and not g._loading and is_instance_valid(s.district_map):break
	if not is_instance_valid(s) or not is_instance_valid(s.district_map):quit(2);return
	var map:Control=s.district_map
	var route:PackedVector2Array=map.route_points
	var queries:Array[Rect2]=[]
	for j in [1,roundi(route.size()*.36),route.size()-2]:
		var start:=route[j] as Vector2
		for i in 480:
			# Walking + driving + a return leg, with ordinary pans straddling cells.
			var offset:=Vector2(sin(i*.006)*157.+i*.085,sin(i*.01)*74.)
			queries.append(Rect2(start+offset-Vector2(132.,132.),Vector2(264.,264.)))
	var us:Array[int]=[];var total:int=0;var checksum:int=0
	for repeat in 7:
		var mark:=Time.get_ticks_usec()
		var batch_total:=0;var ordered_hash:=0
		for area:Rect2 in queries:
			var ids:Array[int]=map._map_line_ids(area)
			batch_total+=ids.size()
			if not ids.is_empty():ordered_hash=(ordered_hash*31+ids.front()*7+ids.back())%2147483629
		var elapsed:=Time.get_ticks_usec()-mark
		if repeat>0:us.append(elapsed)
		total=batch_total;checksum=ordered_hash
	us.sort()
	print("MOVING_MAP_CPU ",JSON.stringify({"queries":queries.size(),"ordered_fingerprint":checksum,"candidate_count":total,"map_lines":map.lines.size(),"median_usec":(us[2]+us[3])*.5,"p50_of_six_runs_usec":us,"physical_fps":false}))
	g.queue_free();await process_frame;await process_frame;quit()
