extends SceneTree
## Verifies a connected upper-watershed lane under the unchanged metre budget.
## Pass copied exact prior layout with --base=<res:// path> for byte comparison.
const Rural=preload("res://game/rural_layout.gd")
const ROOT_PATHS=["game/rural_layout.gd","game/rural_world.gd","game/world_stream.gd",
	"game/phone_map.gd","qa/upper_watershed_layout_test.gd"]
var checks:Array[Dictionary]=[]

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant=null)->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func sources()->Dictionary:
	var result:={}
	for path in ROOT_PATHS:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func run()->void:
	var before:=sources()
	var base_path:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--base="):base_path=arg.trim_prefix("--base=")
	check("new playable development retains all original terrain bounds and rural settlements",
		Rural.PREVIOUS_DISTRICT==Rect2(-768,-24,1536,2048) and Rural.BOUNDS.encloses(Rural.PREVIOUS_DISTRICT)
		and Rural.BOUNDS.size.y>=2176.0 and Rural.VILLAGES.size()==2)
	var base_script:Script=load(base_path) if not base_path.is_empty() else null
	var base:RefCounted=base_script.new() if base_script!=null else null
	var samples:=0
	if base!=null:
		check("original inland settlement definitions remain exact",
			Rural.VILLAGES==base_script.get_script_constant_map()["VILLAGES"])
		var exact:=true
		for row in range(-24,2024,21):
			for col in range(-768,768,19):
				if row>Rural.RIDGE_ENTRY_Z and Rural.RIDGE_BOUNDS.has_point(Vector2(col,row)):continue
				exact=exact and Rural.height(col,row)==base.call("height",col,row) 					and Rural.road_sample(col,row)==base.call("road_sample",col,row) 					and Rural.stream_sample(col,row)==base.call("stream_sample",col,row) 					and Rural.water_height(col,row)==base.call("water_height",col,row)
				samples+=1
		for p:Vector3 in Rural.STREAM:
			exact=exact and Rural.height(p.x,p.z)==base.call("height",p.x,p.z) 					and Rural.water_height(p.x,p.z)==base.call("water_height",p.x,p.z)
		check("all probed old elevations, roads, and water are exact outside the intentional extension; existing stream bed preserved",
			exact and samples>7200,{"grid_probes":samples,"base_sha256":FileAccess.get_sha256(base_path)})
		check("old valley-to-spring navigation is unchanged",
			Rural.road_path(Vector3(0,7.2,216),Vector3(505,109,1770))==base.call("road_path",Vector3(0,7.2,216),Vector3(505,109,1770)))
	var extra_metres:=0.0
	var max_grade:=0.0
	var max_height_error:=0.0
	var mature_samples:=0
	var mature_gravel:=0
	var original_approach_rise:=0.0
	for road in Rural.RIDGE_ROADS:
		var points:Array=road.points
		for i in range(points.size()-1):
			var a:Vector3=points[i]
			var b:Vector3=points[i+1]
			var dist:=Vector2(a.x-b.x,a.z-b.z).length()
			extra_metres+=dist
			max_grade=maxf(max_grade,absf(a.y-b.y)/dist)
			var divisions:=ceili(dist)
			var last_y:=Rural.height(a.x,a.z)
			for j in divisions+1:
				var p:=a.lerp(b,float(j)/divisions)
				var terrain:=Rural.height(p.x,p.z)
				if p.z>=1810:
					max_height_error=maxf(max_height_error,absf(terrain-p.y))
					mature_samples+=1
					if Rural.surface(Vector3(p.x,terrain+.01,p.z))==&"gravel" and not is_finite(Rural.water_height(p.x,p.z)):
						mature_gravel+=1
				elif j>0:
					original_approach_rise=maxf(original_approach_rise,absf(terrain-last_y)/(dist/divisions))
				last_y=terrain
	check("upper lane and footpath add useful continuous distance at a modest surveyed grade",
		extra_metres>650 and max_grade<.15,{"added_m":extra_metres,"max_grade":max_grade})
	check("new road and footpath centerlines meet actual dry gravel terrain after the natural spring approach",
		max_height_error<.16 and mature_gravel==mature_samples,{"samples":mature_samples,"gravel":mature_gravel,"max_error_m":max_height_error})
	check("original spring approach is still continuous, with no wall at the grading transition",
		original_approach_rise<.48,original_approach_rise)
	var points:={}
	for place in Rural.points():points[place.id]=place
	for stop in Rural.RIDGE_STOPS:
		var at:Vector3=stop.position
		var from:=Vector3(280,92,1578)
		var route:=Rural.road_path(from,at)
		var toward:=false
		var safe:=route.size()>5 and route[0]==from and route[-1]==at
		for p:Vector3 in route:
			safe=safe and Rural.contains_position(p)
			toward=toward or p.is_equal_approx(Vector3(500,109,1770))
		check("connected shipped navigation reaches "+str(stop.id)+" from Chashmasor",
			safe and toward and points.has(stop.id) and (route[-2] as Vector3).distance_to(at)<16,route)
		check("level, dry and usable stop pad at "+str(stop.id),
			absf(Rural.height(at.x,at.z)-at.y)<.12 and not is_finite(Rural.water_height(at.x,at.z)))
	check("source held steady",before==sources())
	var passed:=checks.all(func(entry):return entry.passed)
	var output:=FileAccess.open("res://build/upper-watershed-layout.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"passed":passed,"checks":checks,"source":before,"engine":Engine.get_version_info().string}, "\t",true,true))
	output.close()
	print("OROM_UPPER_WATERSHED_LAYOUT_OK" if passed else "OROM_UPPER_WATERSHED_LAYOUT_FAIL")
	quit(0 if passed else 1)
