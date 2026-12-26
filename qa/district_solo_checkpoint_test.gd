extends SceneTree
const Save:=preload("res://game/yozgand/district_solo_checkpoint.gd")
const FIXTURE:="user://checkpoint-qa/active.json"
var passed:=0
var failed:=0

func _init()->void:
	call_deferred("run")

func check(value:bool,label:String)->void:
	if value:passed+=1
	else:failed+=1;push_error(label)

func sample()->Dictionary:
	return {"district":"panj","foot":[118.25,3.52,-621.5],"yaw":-1.23,"pitch":.25,"clock":793.5,
		"velocity":[0.0,0.0,1.2],"first_person":true,"sitting":false,"crouching":true,
		"occupied":"panj_bmw_m5_cs","seat":1,
		"cars":[{"id":"panj_bmw_m5_cs","at":[120.25,3.45,-622.20],"origin":[120.25,3.88,-622.20],
			"yaw":0.1,"basis":_basis(.1),"linear":[0.,0.,0.],"angular":[0.,0.,0.],"beam":2,
			"condition":"abcd0156","engine":true,"gear":1,"interior":true}]}

func _basis(angle:float)->Array:
	var b:=Basis(Vector3.UP,angle)
	return [Save.values(b.x),Save.values(b.y),Save.values(b.z)]

func _matches(a:Variant,b:Variant)->bool:
	# Verify actual precision after JSON decimal conversion, not double bit
	# identity of a formatted decimal. Gameplay uses Vector3 single precision.
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size():return false
		for key:Variant in a:
			if not b.has(key) or not _matches(a[key],b[key]):return false
		return true
	if a is Array and b is Array:
		if a.size()!=b.size():return false
		for i in a.size():
			if not _matches(a[i],b[i]):return false
		return true
	if (a is float or a is int) and (b is float or b is int):return absf(float(a)-float(b))<1e-10
	return a==b

func run()->void:
	var exists:=DirAccess.make_dir_recursive_absolute(FIXTURE.get_base_dir())
	check(exists in [OK,ERR_ALREADY_EXISTS],"fixture opens")
	var args:=OS.get_cmdline_user_args()
	if "--verify-solo-process" in args:
		var state:=Save.read_save(FIXTURE)
		check(not state.is_empty() and state.district=="yozgand" and state.seat==3 and _matches(state.foot,[432.5,4.3,-29.6]),"another process reads exact promoted checkpoint")
		_end("relaunch")
		return
	DirAccess.make_dir_recursive_absolute(FIXTURE.get_base_dir().path_join("solo-archives"))
	for name:String in DirAccess.get_files_at(ProjectSettings.globalize_path(FIXTURE.get_base_dir().path_join("solo-archives"))):
		DirAccess.remove_absolute(FIXTURE.get_base_dir().path_join("solo-archives").path_join(name))
	for path:String in [FIXTURE,FIXTURE+".new"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	check(not Save.valid_save(FIXTURE),"empty install has no Continue")
	check(Save.preserve_previous(FIXTURE)==OK,"New without prior save")
	var first:=sample()
	check(Save.save(first,FIXTURE)==OK,"base save writes")
	check(_matches(Save.read_save(FIXTURE),Save.validate(first)),"exact base actor/cabin/clock round trip")
	var first_bytes:=FileAccess.get_file_as_bytes(FIXTURE)
	check(Save.preserve_previous(FIXTURE)==OK,"archive before new mount")
	check(FileAccess.get_file_as_bytes(FIXTURE)==first_bytes,"prior state intact at New confirmation")
	var archive_dir:=FIXTURE.get_base_dir().path_join("solo-archives")
	var leaves:=DirAccess.get_files_at(ProjectSettings.globalize_path(archive_dir))
	check(leaves.size()==1 and FileAccess.get_file_as_bytes(archive_dir.path_join(leaves[0]))==first_bytes,"archived bytes exact")
	check(Save.preserve_previous(FIXTURE)==OK and DirAccess.get_files_at(ProjectSettings.globalize_path(archive_dir)).size()==1,"same prior snapshot archived once")
	var next:=first.duplicate(true)
	next.district="yozgand";next.foot=[432.5,4.3,-29.6];next.seat=3
	check(Save.save(next,FIXTURE)==OK and _matches(Save.read_save(FIXTURE),Save.validate(next)),"atomic replacement uses new selected district")
	check(FileAccess.get_file_as_bytes(archive_dir.path_join(leaves[0]))==first_bytes,"older world copy survives new save")
	var changed:=next.duplicate(true)
	changed.foot=[20001.,0.,0.]
	check(Save.save(changed,FIXTURE)==ERR_INVALID_DATA,"outside map bounds rejected")
	check(_matches(Save.read_save(FIXTURE),Save.validate(next)),"invalid replay cannot overwrite old state")
	changed=next.duplicate(true);changed.cars[0].basis=[[1,0,0],[0,1,1],[0,0,1]]
	check(Save.validate(changed).is_empty(),"scaled/skewed chassis rejected")
	changed=next.duplicate(true);changed.cars[0].id="../other"
	check(Save.validate(changed).is_empty(),"arbitrary car identities rejected")
	changed=next.duplicate(true);changed.cars.append(changed.cars[0])
	check(Save.validate(changed).is_empty(),"duplicate cars rejected")
	changed=next.duplicate(true);changed.foot=[INF,0,0]
	check(Save.validate(changed).is_empty(),"non-finite vectors rejected")
	changed=next.duplicate(true);changed.seat=9
	check(Save.validate(changed).is_empty(),"no nonexistent seat accepted")
	changed=next.duplicate(true);changed.cars[0].origin[0]+=7.5
	check(Save.validate(changed).is_empty(),"visual anchor cannot load a distant car")
	changed=next.duplicate(true);changed.cars[0].condition="eeut"
	check(Save.validate(changed).is_empty(),"condition accepts bounded hex only")
	var output:=FileAccess.open(FIXTURE,FileAccess.WRITE)
	var raw:=JSON.parse_string(FileAccess.get_file_as_string(archive_dir.path_join(leaves[0]))) as Dictionary
	raw.sha256="different"
	output.store_string(JSON.stringify(raw));output.close()
	check(not Save.valid_save(FIXTURE),"corruption hides Continue")
	var temp:=FileAccess.open(FIXTURE+".new",FileAccess.WRITE)
	temp.store_string("interrupted");temp.close()
	check(not Save.valid_save(FIXTURE),"incomplete temporary write never becomes Continue")
	check(Save.save(next,FIXTURE)==OK and Save.valid_save(FIXTURE),"valid snapshot after corruption")
	var roster:=sample()
	roster.occupied="";roster.seat=-1;roster.cars=[]
	for id:String in ["yozgand_parked_01","yozgand_corolla_01","panj_bmw_m5_cs","panj_porsche_911_gt3_rs","panj_daewoo_nexia","panj_vaz_2107","panj_lada_niva","panj_mercedes_w202","panj_sprinter","panj_uaz_452","panj_izh_2715"]:
		var row:Dictionary=sample().cars[0];row.id=id;row.condition="ab".repeat(2048);roster.cars.append(row)
	var full_path:=FIXTURE.get_base_dir().path_join("eleven-cars.json")
	check(Save.save(roster,full_path)==OK and Save.read_save(full_path).cars.size()==11,"all eleven distinct identity slots persist without trimming")
	var excess:=roster.duplicate(true)
	for i:int in range(6):
		var row:Dictionary=sample().cars[0];row.id="too_many_"+str(i);excess.cars.append(row)
	check(Save.validate(excess).is_empty(),"bounded fleet cap still rejects oversized snapshots")
	_end("initial")

func _end(phase:String)->void:
	print("SOLO_CHECKPOINT ",phase," ",passed,"/",passed+failed)
	quit(0 if failed==0 else 1)
