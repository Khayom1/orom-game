extends SceneTree
## Old numbers are a lower bound, never substituted for playable evidence.
const Rural=preload("res://game/rural_layout.gd")
const Stream=preload("res://game/world_stream.gd")
const PRE_SHA256:="324670d140f6080de84d4482bb9f76888c35be246c989ff165db119d1159c6ae"
var checks:Array[bool]=[]

func _initialize()->void:_run.call_deferred()

func pass_if(label:String,value:bool,detail:Variant=null)->void:
	checks.append(value)
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))

func _run()->void:
	var path:="res://build/lr042_review_layout.gd"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--prior="):path=arg.trim_prefix("--prior=")
	if FileAccess.get_sha256(path)!=PRE_SHA256:
		push_error("Missing exact PR #20 pre-extension layout fixture")
		quit(2)
		return
	var old:=load(path) as Script
	var prior:Dictionary=old.get_script_constant_map()
	var old_bounds:Rect2=prior.BOUNDS
	var delta:=Rural.BOUNDS.get_area()-old_bounds.get_area()
	pass_if("two new streamed rows with the entire old rectangle contained",
		Rural.PREVIOUS_DISTRICT==old_bounds and Rural.BOUNDS.encloses(old_bounds)
		and Rural.BOUNDS.position==old_bounds.position and Rural.BOUNDS.size.x==old_bounds.size.x
		and Rural.BOUNDS.end.y-old_bounds.end.y==Stream.CELL_SIZE*2 and delta==196608.0,delta)
	var old_height:=Callable(old,"height")
	var old_road:=Callable(old,"road_sample")
	var old_water:=Callable(old,"water_height")
	var old_road_path:=Callable(old,"road_path")
	var n:=0
	var terrain:=true
	var water:=true
	var stray_marks:=0
	var original_plots:=true
	var seam:=0.0
	for z in range(-24,2025,11):
		for x in range(-768,769,11):
			terrain=terrain and Rural.height(x,z)==old_height.call(x,z)
			water=water and Rural.water_height(x,z)==old_water.call(x,z)
			original_plots=original_plots and Rural.prior_road_sample(x,z)==old_road.call(x,z)
			if not Rural.HIGHLAND_PATH_BOUNDS.has_point(Vector2(x,z)) and Rural.road_sample(x,z)!=old_road.call(x,z):
				stray_marks+=1
			n+=1
	for x in range(-768,769,2):
		terrain=terrain and Rural.height(x,old_bounds.end.y)==old_height.call(x,old_bounds.end.y)
		seam=maxf(seam,absf(Rural.height(x,old_bounds.end.y+.01)-float(old_height.call(x,old_bounds.end.y+.01))))
	pass_if("existing world heights and waters unchanged; no stray spur classification",
		terrain and water and original_plots and n>=26000 and stray_marks==0 and seam<.002,
		{"old_probes":n,"seam_difference_m":seam,"stray_marks":stray_marks})
	pass_if("old road, bridge, village and landmark definitions preserved",
		prior.ROADS==Rural.BASE_ROADS+Rural.RIDGE_ROADS and prior.BRIDGES==Rural.BRIDGES
		and prior.VILLAGES==Rural.VILLAGES and prior.LANDMARKS==Rural.BASE_LANDMARKS+Rural.RIDGE_STOPS)
	var retained:=true
	for stop in prior.LANDMARKS:
		var start:=Vector3(0,7.2,216)
		retained=retained and Rural.road_path(start,stop.position)==old_road_path.call(start,stop.position)
	pass_if("previous surveyed destinations keep their connected routes",retained)
	var track:Array=Rural.HIGHLAND_ROADS[0].points
	var len_m:=0.0
	var actual_grade:=0.0
	var gravel:=0
	var checked:=0
	for i in range(track.size()-1):
		var a:Vector3=track[i]
		var b:Vector3=track[i+1]
		var span:=Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
		len_m+=span
		var count:=ceili(span)
		var prev:=Rural.height(a.x,a.z)
		for step in range(1,count+1):
			var p:=a.lerp(b,float(step)/count)
			var y:=Rural.height(p.x,p.z)
			actual_grade=maxf(actual_grade,absf(y-prev)/(span/count))
			if Rural.surface(Vector3(p.x,y+.005,p.z))==&"gravel" and not is_finite(Rural.water_height(p.x,p.z)):
				gravel+=1
			prev=y;checked+=1
	pass_if("real dry gravel is continuous in both old and new terrain",
		len_m>146 and actual_grade<.87 and checked==gravel,
		{"route_m":len_m,"samples":checked,"gravel":gravel,"rise_run_peak":actual_grade})
	var itinerary:=Rural.road_path(Vector3(0,7.2,216),Rural.HIGHLAND_STOP)
	var bent:=itinerary.has(track[0]) and itinerary.has(track[6]) and itinerary[-1]==Rural.HIGHLAND_STOP
	pass_if("normal road graph connects shoreline, old ridge and real new destination",
		bent and not old_bounds.has_point(Vector2(Rural.HIGHLAND_STOP.x,Rural.HIGHLAND_STOP.z)),itinerary)
	var stream:=Stream.new()
	root.add_child(stream)
	stream.configure(null)
	var old_coverage:=ceili(old_bounds.size.x/Stream.CELL_SIZE)*ceili(old_bounds.size.y/Stream.CELL_SIZE)
	var coverage:int=stream._coverage.get_width()*stream._coverage.get_height()
	pass_if("coverage adds only 48 raster bytes and retains shipped queue/physics/detail caps",
		old_coverage==768 and coverage==816 and stream.diagnostics().estimated_array_bytes==coverage
		and Stream.MAX_CELLS==384 and Stream.MAX_PHYSICS_CELLS==240
		and Stream.VIEW_RADIUS==384.0 and Stream.PHYSICS_RADIUS==80.0,
		{"old_coverage_bytes":old_coverage,"new_coverage_bytes":coverage})
	stream.shutdown()
	stream.queue_free()
	await process_frame
	var passed:=checks.all(func(ok):return ok)
	print("OROM_HIGHLAND_LAYOUT_OK" if passed else "OROM_HIGHLAND_LAYOUT_FAIL")
	quit(0 if passed else 1)
