extends SceneTree
## Validate the real startup fence state transitions independently of GPU,
## model imports, and game clock. End-to-end checks live in code37_spawn_preparation.
const Fence:=preload("res://game/yozgand/solo_spawn_preparation.gd")
var passed:=0
var failed:=0

func _initialize()->void:
	checks.call_deferred()

func need(ok:bool,label:String)->void:
	passed+=int(ok)
	failed+=int(not ok)
	print("OROM_SPAWN_SUPPORT ", "PASS " if ok else "FAIL ", label)

func checks()->void:
	var fence:=Fence.new()
	var spawn:=Vector3(12.,4.,36.)
	need(fence._observe_support(false,spawn,10)==0,"no grounded physics, no readiness")
	need(fence._observe_support(true,spawn,11)==1 and fence._observe_support(true,spawn,11)==1,"two draw observations in one physics tick count once")
	need(fence._observe_support(true,spawn,13)==2,"advance only on a distinct native physics frame")
	need(fence._observe_support(false,spawn,14)==0 and fence._observe_support(true,spawn,14)==0,"any air observation invalidates the streak even within the frame")
	need(fence._observe_support(true,spawn,15)==1 and fence._observe_support(true,Vector3.INF,16)==0,"nonfinite solver coordinates cannot release controls")
	need(fence._observe_support(true,spawn,17)==1 and fence._observe_support(true,spawn,18)==2 and fence._observe_support(true,spawn,20)==3,"three valid distinct observations unlock the collision gate")
	need(fence._observe_support(true,spawn,21)==3,"counter remains bounded")
	fence._reset_support()
	need(fence._observe_support(true,spawn,22)==1,"background interruption cannot keep stale support evidence")
	print("OROM_SPAWN_SUPPORT_", "OK" if failed==0 else "FAILED"," ",passed,"/",passed+failed)
	quit(int(failed!=0))
