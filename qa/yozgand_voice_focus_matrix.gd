extends SceneTree
## Fast lifecycle unit gate, not a device test. Use the actual capture/player
## cleanup and a silent generated signal; peers/geometry are tested separately.
class Pair extends "res://game/yozgand/district_proximity_voice.gd":
	func _ready()->void:set_physics_process(false);set_process(false)
	func _notify_mode()->void:pass
	func _can_send()->bool:return _foreground and _warm and opted_in

class Trio extends "res://game/yozgand/district_three_voice.gd":
	func _ready()->void:set_physics_process(false);set_process(false)
	func _has_trio()->bool:return false

var checks:=0
var failures:=0
func check(condition:bool,why:String)->void:
	checks+=1
	if not condition:failures+=1;printerr("VOICE_FOCUS_FAIL ",why)

func _initialize()->void:call_deferred("run")

func run()->void:
	var pair:=Pair.new()
	var trio:=Trio.new()
	root.add_child(pair);root.add_child(trio)
	var session:=CanvasLayer.new()
	root.add_child(session)
	pair.session=session
	pair.opted_in=true;pair._warm=true
	pair.capture_player=AudioStreamPlayer.new()
	pair.add_child(pair.capture_player)
	pair._test_source=AudioStreamGenerator.new()
	pair._start_mic()
	trio._source=AudioStreamPlayer.new()
	trio.add_child(trio._source)
	trio._qa_source=AudioStreamGenerator.new()
	trio._launch_capture()
	for service:Node in [pair,trio]:
		var player:AudioStreamPlayer=service.capture_player if service==pair else service._source
		check(service.capturing and player.playing,"capture started before interruption")
		service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(not service.capturing and not player.playing and player.stream==null,"focus loss closes existing capture immediately")
		check(not service._foreground,"focus loss marks background without pause")
		service.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		check(not service._foreground and not service.capturing,"focus cannot override pending pause")
		service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		check(not service._foreground and not service.capturing,"resume cannot override missing focus")
		service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		check(service._foreground,"both focus and resume restore normal eligibility")
		service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		check(service._foreground,"duplicate signal is harmless")
	pair.session=null
	pair.queue_free();trio.queue_free();session.queue_free()
	await process_frame
	await process_frame
	print("VOICE_FOCUS_MATRIX ",checks-failures,"/",checks)
	quit(1 if failures else 0)
