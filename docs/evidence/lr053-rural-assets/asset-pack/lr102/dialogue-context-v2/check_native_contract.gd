extends SceneTree
## Staged but unexecuted. Run only on the authorized native lease when permitted.
const NUMBERS := ["minute","rain","wind","fog","distance_mm","audience_mm","event_id","event_age_ms","turn"]

func different(x: Variant, y: Variant) -> bool:
	if x is float or x is int:
		if not y is float and not y is int: return true
		return float(x) != float(y)
	if x is Dictionary:
		if not y is Dictionary or x.size() != y.size(): return true
		for k: Variant in x:
			if not y.has(k) or different(x[k],y[k]): return true
		return false
	if x is Array:
		if not y is Array or x.size() != y.size(): return true
		for n: int in x.size():
			if different(x[n],y[n]): return true
		return false
	return x != y

func _initialize() -> void:
	var p: PackedStringArray = OS.get_cmdline_user_args()
	if p.size()!=3:
		push_error("Expected portable policy .gd, pinned corpus .json, and native fixture .json")
		quit(1)
		return
	var script: Variant = load(p[0])
	if script == null:
		quit(1)
		return
	var core: Variant = script.new()
	if not core.configure(p[1]):
		quit(1)
		return
	var t: Variant = JSON.parse_string(FileAccess.get_file_as_string(p[2]))
	if not t is Dictionary or t.get("schema","")!="orom.lr102.dialogue-native-trace/2":
		quit(1)
		return
	var tested := 0
	for case: Dictionary in t["cases"]:
		var op: String = case["call"]
		var raw: Dictionary = case.get("frame",{}).duplicate(true)
		for k: String in NUMBERS:
			if raw.has(k): raw[k]=int(raw[k])
		var tick := int(case.get("now",0))
		var authority := bool(case.get("authority",false))
		var actual: Variant
		match op:
			"propose": actual=core.propose(raw,tick,authority)
			"commit": actual=core.commit(int(case["token"]),raw,tick,bool(case["ready"]),authority)
			"cancel": actual=core.cancel(int(case["token"]),str(case["reason"]),tick,str(case["audience"]),authority)
			"restore": actual=core.load_state(case["state"],tick,authority)
			"legacy": actual=core.import_legacy(case["state"],tick,str(case["audience"]),authority)
			"state": actual=core.export_state()
			_:
				push_error("Unknown fixture case")
				quit(1)
				return
		if different(actual,case["expected"]):
			print("LR102_NATIVE_TRACE_FAIL ",tested," ",op," actual ",actual," expected ",case["expected"])
			quit(1)
			return
		tested+=1
	print("LR102_NATIVE_TRACE_PASS ",tested)
	quit(0)
