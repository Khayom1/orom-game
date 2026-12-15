extends SceneTree
## Pure native policy checks. Actual full-scene GPU/visual acceptance is separate.
const Budget=preload("res://game/render_budget.gd")
const SOURCES:=["game/render_budget.gd","game/main.gd","qa/render_budget_test.gd"]
var checks:Array[Dictionary]=[]
var before:Dictionary={}

func _initialize()->void:run.call_deferred()
func hashes()->Dictionary:
	var value:Dictionary={}
	for path:String in SOURCES:value[path]=FileAccess.get_sha256("res://"+path)
	return value
func check(label:String,passed:bool,detail:Variant=null)->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func run()->void:
	before=hashes()
	var sizes:Array[Vector2i]=[Vector2i(1280,720),Vector2i(2340,1080),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160),Vector2i(720,1280),Vector2i(1080,2340)]
	for panel:Vector2i in sizes:
		for quality in 3:
			var adaptive:Dictionary=Budget.limits(panel,quality,true)
			var manual:Dictionary=Budget.limits(panel,quality,false)
			var rotated:Dictionary=Budget.limits(Vector2i(panel.y,panel.x),quality,true)
			check("ordered finite budget "+str(panel)+" quality"+str(quality),is_finite(adaptive.ceiling) and adaptive.floor>0.0 and adaptive.floor<=adaptive.ceiling and adaptive.ceiling<=Budget.BASE_SCALES[quality] and is_equal_approx(adaptive.ceiling,rotated.ceiling),adaptive)
			check("manual preset ceiling unchanged "+str(panel)+" quality"+str(quality),is_equal_approx(manual.ceiling,Budget.BASE_SCALES[quality]) and not manual.bounded,manual)
			if quality<2:
				var pixels:Vector2i=Budget.estimated_pixels(panel,adaptive.ceiling)
				check("automatic pixel limits "+str(panel)+" quality"+str(quality),mini(pixels.x,pixels.y)<=adaptive.maximum_short_edge and maxi(pixels.x,pixels.y)<=adaptive.maximum_long_edge,pixels)
			else:check("High keeps its full native ceiling "+str(panel),is_equal_approx(adaptive.ceiling,1.0) and not adaptive.bounded)
	var standard:Dictionary=Budget.limits(Vector2i(1280,720),1,true)
	var phone:Dictionary=Budget.limits(Vector2i(2340,1080),1,true)
	check("existing720p Balanced ceiling stays0.85",is_equal_approx(standard.ceiling,.85))
	check("2340x1080 adaptive Balanced yields1560x720",Budget.estimated_pixels(Vector2i(2340,1080),phone.ceiling)==Vector2i(1560,720),phone)
	check("unrelated setting retains settled adaptive scale",is_equal_approx(Budget.resize_scale(.73,.85,standard,false),.73))
	var resized:float=Budget.resize_scale(.73,.85,phone,false)
	check("resize retains valid quality fraction without exceeding new budget",is_equal_approx(resized,clampf(.73/.85*phone.ceiling,phone.floor,phone.ceiling)),resized)
	check("explicit quality selection resets to its chosen ceiling",is_equal_approx(Budget.resize_scale(.60,.85,standard,true),.85))
	var invalid:Dictionary=Budget.limits(Vector2i.ZERO,1,true)
	check("zero-size minimized surface is finite and does not divide",is_equal_approx(invalid.ceiling,.85) and not invalid.bounded,invalid)
	check("policy code and fixture stay unchanged",before==hashes())
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/render-budget-native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_before":before,"source_after":hashes(),"scope":"Pure native policy/property checks only. No actual large-screen framebuffer, graphics performance, image quality or physical A35 acceptance."},"\t"))
	print("OROM_RENDER_BUDGET_NATIVE_OK" if passed else "OROM_RENDER_BUDGET_NATIVE_FAILED")
	quit(0 if passed else 1)
