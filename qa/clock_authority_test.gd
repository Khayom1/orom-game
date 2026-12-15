extends SceneTree
## Deterministic full-main clock integration with explicitly staged guest roles.
## Actual socket snapshot transport is separately covered by the rural LAN gate.
const Scene=preload("res://game/main.tscn")
var game:Node3D
var checks:Array[Dictionary]=[]

func _initialize() -> void:_run.call_deferred()

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func _run() -> void:
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;Engine.max_fps=0
	# Let real scene initialization and server registration finish before
	# exercising immediate session transitions and the final teardown.
	for i in 8:await physics_frame
	var lan:Node=game.products.lan
	var before:float=game.climate.elapsed_seconds
	game._update_climate(1.25)
	check("offline active time advances exactly at the existing one-second rate",lan.state=="offline" and is_equal_approx(game.climate.elapsed_seconds,before+1.25))
	check("isolated host uses a real local ENet listener",lan.host("CLOCK_PROOF",44379)==OK)
	before=game.climate.elapsed_seconds;game._update_climate(2.0)
	check("host remains the active clock authority",lan.is_host() and is_equal_approx(game.climate.elapsed_seconds,before+2.0))
	lan.leave()
	# Only the transport role is staged for this synchronous causality test.
	# The real ProductWorld snapshot callback and main climate path are used.
	lan.state="connected"
	game.products._world_state({"clock":1200.0})
	check("production guest snapshot callback installs the host clock",game.climate.elapsed_seconds==1200.0)
	for interval in [.016,1.25,2.0]:
		before=game.climate.elapsed_seconds
		game._update_climate(interval)
		check("guest render interval cannot advance received world time: "+str(interval),game.climate.elapsed_seconds==before,{"interval":interval,"before":before,"after":game.climate.elapsed_seconds})
	game.products._world_state({"clock":1210.0});game._update_climate(1.0)
	check("next host snapshot still updates guest clock and weather",game.climate.elapsed_seconds==1210.0 and is_equal_approx(float(game.climate.conditions.hour),fposmod(game.Climate.START_HOUR+1210.0/60.0,24.0)))
	lan.state="disconnected";before=game.climate.elapsed_seconds;game._update_climate(1.0)
	check("disconnected single-player world resumes its own active clock",game.climate.elapsed_seconds==before+1.0)
	lan.state="offline";before=game.climate.elapsed_seconds;game._update_climate(0.0)
	check("zero foreground interval preserves paused time",game.climate.elapsed_seconds==before)
	var ok:=checks.all(func(row):return row.passed)
	var result:={"passed":ok,"checks":checks,"engine":Engine.get_version_info().string,"scope":"Full main scene; real host socket, explicitly staged guest/disconnected role, production snapshot callback and injected measured-frame intervals. This deterministic causality test is not two-device LAN evidence."}
	game.queue_free()
	for i in 15:await physics_frame
	FileAccess.open("res://build/clock-authority.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("OROM_CLOCK_AUTHORITY_OK" if ok else "OROM_CLOCK_AUTHORITY_FAILED");quit(0 if ok else 1)
