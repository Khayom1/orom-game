extends SceneTree
## Deterministic lifecycle boundary only. Same game constants, no transport.
const Session:=preload("res://game/yozgand/district_lan.gd")
var checks:=0
var failures:=0
func ok(v:bool,why:String)->void:
	checks+=1
	if not v:failures+=1;print("FAIL ",why)
func _initialize()->void:run.call_deferred()
func run()->void:
	var session:=Session.new();var now:=Time.get_ticks_msec()
	ok(session.IDLE_MS==30000 and session.CONNECT_MS==15000 and session.LOAD_MS==120000,"old guest/host game timeout constants")
	session.role="guest";session.phase="playing"
	session._until=now+session.IDLE_MS;ok(not session._expired_playing_guest(),"fresh play continues")
	session._until=Time.get_ticks_msec();ok(session._expired_playing_guest(),"live guest expires exactly on its original deadline")
	session._until=maxi(1,now-1);ok(session._expired_playing_guest(),"past live deadline cannot be renewed by an old frame")
	session._until=0;ok(not session._expired_playing_guest(),"no timer before a live roster")
	for phase:String in ["connecting","lobby","loading",""]:
		session.phase=phase;session._until=maxi(1,now-1)
		ok(not session._expired_playing_guest(),"not a previous-stream playing guest: "+phase)
	session.phase="playing"
	for side:String in ["host",""]:
		session.role=side;ok(not session._expired_playing_guest(),"not the guest's idle deadline: "+side)
	session.free()
	print("GUEST_EXISTING_DEADLINE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
