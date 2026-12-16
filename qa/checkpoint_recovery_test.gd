extends SceneTree
## Real WorldSave.setup, files and assembled world. Use a disposable user://.
const Scene=preload("res://game/main.tscn")
const Save=preload("res://game/world_save.gd")
var game:Node3D
var original:Node
var initial:Dictionary
var older:Dictionary
var checks:Array[Dictionary]=[]
var run:String

func _initialize() -> void:
	_run.call_deferred()

func check(label:String,ok:bool) -> void:
	checks.append({"test":label,"passed":ok})
	print(("PASS " if ok else "FAIL ")+label)

func bytes(path:String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

func write_bytes(path:String,data:PackedByteArray) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(data)
	file.close()

func prepare(label:String,kind:String,backup:bool) -> String:
	var path:=run+label+".save"
	if backup:assert(Save.write_file(path+".bak",older)==OK)
	var state:=initial.duplicate(true)
	match kind:
		"absent":return path
		"interrupted":
			assert(Save.write_file(path+".tmp",state)==OK)
			return path
		"future":state.version=3
		"future_revision":state.ridge_revision=2
		"invalid":state.cars[0].id="unknown"
		"bad_time":state.time="noon"
	assert(Save.write_file(path,state)==OK)
	if kind=="checksum" or kind=="future_header":
		var data:=bytes(path)
		if kind=="checksum":data[data.size()-1]^=0x20
		else:data[Save.MAGIC.length()-1]=51 # OROMWORLD3
		write_bytes(path,data)
	return path

func start(path:String) -> Node:
	var checkpoint:=Save.new()
	checkpoint.path=path
	game.world_save=checkpoint
	game.add_child(checkpoint)
	# Only this isolated checkpoint node takes the ordinary startup path.
	game.inspection=false
	checkpoint.setup(game)
	game.inspection=true
	var deadline:=Time.get_ticks_msec()+12000
	while not checkpoint._pending.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	return checkpoint

func finish(checkpoint:Node) -> void:
	checkpoint.enabled=false
	game.world_save=original
	checkpoint.free()

func generations(path:String) -> Array:
	return [bytes(path),bytes(path+".bak"),bytes(path+".tmp"),bytes(path+".rejected")]

func protect(kind:String,backup:=false) -> void:
	var path:=prepare("protect-"+kind,kind,backup)
	if kind=="future_backup":
		var newer:=initial.duplicate(true)
		newer.version=3
		assert(Save.write_file(path+".bak",newer)==OK)
	if kind=="both_bad":
		write_bytes(path,"truncated".to_utf8_buffer())
		write_bytes(path+".bak","truncated".to_utf8_buffer())
	var before:=generations(path)
	var checkpoint:=await start(path)
	if kind=="future":
		await process_frame
		await process_frame
		check("unsupported world warns the player in Tajik",game.subtitle.text.contains("Сабти нав ғайрифаъол аст"))
	var held:bool=checkpoint.restores==0 and not checkpoint.last_error.is_empty() and before==generations(path)
	checkpoint._process(46.0)
	checkpoint._notification(NOTIFICATION_APPLICATION_PAUSED)
	check("unreadable "+kind+" cannot be replaced by timer, pause or save",held and checkpoint.save_now()==ERR_UNAVAILABLE and before==generations(path))
	if kind=="future":
		# Leaving a remote session normally restores a memory snapshot. This
		# must not clear a disk hold protecting a newer persisted world.
		checkpoint._session_changed("connecting","")
		checkpoint._session_changed("offline","")
		var deadline:=Time.get_ticks_msec()+12000
		while not checkpoint._pending.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
		check("offline session return cannot release the disk hold",checkpoint._pending.is_empty() and checkpoint.save_now()==ERR_UNAVAILABLE and before==generations(path))
	finish(checkpoint)

func recover(kind:String,occupied:=false) -> void:
	var path:=prepare(("occupied-" if occupied else "recovery-")+kind,kind,true)
	if occupied:write_bytes(path+".rejected","preserve me".to_utf8_buffer())
	var before:=generations(path)
	var checkpoint:=await start(path)
	var loaded:bool=checkpoint.restores==1 and absf(game.player.yaw-older.player.yaw)<.002 and before==generations(path)
	check(kind+" loads the valid older world without modifying disk",loaded)
	if kind=="invalid":
		await process_frame
		await process_frame
		check("successful fallback tells the player which world loaded",game.subtitle.text.contains("нусхаи эҳтиётӣ"))
	if occupied:
		check("occupied quarantine never loses either generation",checkpoint.save_now()==ERR_UNAVAILABLE and before==generations(path))
	else:
		var saved:bool=checkpoint.save_now()==OK
		var current:=Save.read_file(path)
		check(kind+" first recovery write retains old backup and rejected bytes",saved and checkpoint._valid(current) and before[0]==bytes(path+".rejected") and before[1]==bytes(path+".bak"))
		var fresh:=bytes(path)
		check(kind+" next write rotates the good generation normally",checkpoint.save_now()==OK and bytes(path+".bak")==fresh and bytes(path+".rejected")==before[0])
	finish(checkpoint)

func _run() -> void:
	run="user://recovery-qa-"+str(Time.get_ticks_usec())+"-"
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	original=game.world_save
	for i in 20:await physics_frame
	initial=original.capture_state()
	initial.player.yaw=.25
	older=initial.duplicate(true)
	older.erase("ridge_revision")
	older.player.yaw=.84
	var clean:=await start(run+"clean")
	check("new empty world remains writable",clean.restores==0 and clean.save_now()==OK)
	finish(clean)
	var path:=prepare("normal","valid",true)
	var before:=bytes(path)
	var normal:=await start(path)
	check("primary wins over an older valid backup",normal.restores==1 and absf(game.player.yaw-.25)<.002 and normal.save_now()==OK and bytes(path+".bak")==before)
	finish(normal)
	for kind in ["future","future_revision","future_header","future_backup"]:await protect(kind,true)
	for kind in ["checksum","invalid","bad_time","interrupted","both_bad"]:await protect(kind)
	for kind in ["checksum","invalid","absent"]:await recover(kind)
	await recover("checksum",true)
	var ok:=checks.all(func(item):return item.passed)
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free()
	for i in 12:await physics_frame
	var report:=FileAccess.open("res://build/checkpoint-recovery.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"passed":ok,"checks":checks,"engine":Engine.get_version_info().string},"\t"))
	report.close()
	print("OROM_CHECKPOINT_RECOVERY_"+("OK" if ok else "FAIL")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
